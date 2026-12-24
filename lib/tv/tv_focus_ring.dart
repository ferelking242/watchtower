import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:watchtower/tv/tv_dock_shortcuts.dart';

/// The gold used by the TV focus cursor.
const Color kTvFocusGold = Color(0xFFFFC857);

/// Draws the single animated gold cursor around whatever currently owns focus.
///
/// Every TV screen already has its own focused widget, but a lot of them only
/// paint a faint grey fill. Rebuilding each widget to add a border is both
/// invasive and easy to miss; this overlay tracks `FocusManager` instead and
/// draws the ten-foot cursor above the whole app. It is pointer-transparent,
/// so it never steals a tap or a D-pad event.
///
/// The ring is a cursor, not a box: it is drawn around the *painted* shape of
/// the focused control — the circular `Material` inside an icon button, the
/// 10 dp corners of a header link, the 16 dp card — not around the focus node's
/// hit area. That is the difference between a ring that hugs an icon and one
/// that floats around its padding.
class TvFocusRing extends StatefulWidget {
  const TvFocusRing({super.key});

  @override
  State<TvFocusRing> createState() => _TvFocusRingState();
}

/// The painted shape a focused control draws, in the coordinates of the focus
/// node's own box.
@immutable
class _RingShape {
  const _RingShape(this.localRect, this.radius);

  /// The painted box, relative to the focus node's render box.
  final Rect localRect;

  /// Corner radius of that box; half its smallest side for a circle.
  final double radius;
}

class _TvFocusRingState extends State<TvFocusRing>
    with SingleTickerProviderStateMixin {
  final GlobalKey _overlayKey = GlobalKey();
  late final AnimationController _pulse;
  Rect? _rect;
  double _radius = 13;
  FocusNode? _tracked;
  RenderBox? _targetBox;
  _RingShape? _shape;
  ScrollPosition? _scroll;
  int _settleFrames = 0;

  /// How far into the focused subtree the probe looks for the painted box.
  /// `IconButton → Material → Ink` and `Card → Material → InkWell` are four
  /// levels; eight leaves room for wrappers without walking a whole page.
  static const int _maxProbeDepth = 8;

  /// A candidate must cover this fraction of the focus box to be the cursor's
  /// target. Anything smaller is a badge, a ripple or an icon glyph inside the
  /// control, and ringing it would look like a stray dot.
  static const double _minCoverage = 0.3;

  /// Frames spent re-measuring after a focus change, so the cursor follows the
  /// page transition or the layout animation that came with it. No frames are
  /// requested for this: it only rides frames that were going to happen.
  static const int _settleFramesAfterFocusMove = 24;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
      value: 1,
    );
    FocusManager.instance.addListener(_scheduleUpdate);
    _scheduleUpdate();
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_scheduleUpdate);
    _scroll?.removeListener(_scheduleUpdate);
    _pulse.dispose();
    super.dispose();
  }

  /// Breathes the ring a few times, then rests at full strength.
  ///
  /// The controller used to run `repeat()` from `initState`, which keeps a
  /// frame scheduled for the entire session — on every screen, focused or not.
  /// On a television box that is a warm GPU and a stutter in whatever is
  /// scrolling underneath. Breathing once per focus move keeps the affordance
  /// (the cursor visibly lands) without holding the pipe open forever.
  void _breathe() {
    if (_pulse.isAnimating) _pulse.stop();
    _pulse.value = 0;
    _pulse
        .repeat(reverse: true, count: 3)
        .whenComplete(() {
          if (mounted) _pulse.value = 1;
        })
        .catchError((_) {
          // Cancelled by the next focus move; the newer call owns the value.
        });
  }

  void _rest() {
    if (_pulse.isAnimating) _pulse.stop();
    _pulse.value = 1;
  }

  void _scheduleUpdate() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _update();
    });
  }

  /// Follows the scrollable the focused control lives in.
  ///
  /// Without this the ring stayed at the coordinates it was measured at, so a
  /// rail that scrolls its focused tile into view left the cursor behind — the
  /// report that the gold "does not reach" some icons.
  void _attachScroll(FocusNode focus) {
    final context = focus.context;
    final position = context == null
        ? null
        : Scrollable.maybeOf(context)?.position;
    if (identical(position, _scroll)) return;
    _scroll?.removeListener(_scheduleUpdate);
    _scroll = position;
    _scroll?.addListener(_scheduleUpdate);
  }

  void _clear() {
    if (_rect == null) return;
    setState(() {
      _rect = null;
      _shape = null;
      _targetBox = null;
    });
    _rest();
  }

  void _update() {
    final focus = FocusManager.instance.primaryFocus;
    if (focus == null || focus is FocusScopeNode) {
      _clear();
      return;
    }
    if (_tracked != focus) {
      _tracked = focus;
      _shape = null;
      _targetBox = null;
      _settleFrames = _settleFramesAfterFocusMove;
      _attachScroll(focus);
    }

    final overlayBox =
        _overlayKey.currentContext?.findRenderObject() as RenderBox?;
    final targetBox =
        _targetBox ?? focus.context?.findRenderObject() as RenderBox?;
    if (overlayBox == null ||
        targetBox == null ||
        !overlayBox.attached ||
        !targetBox.attached ||
        !targetBox.hasSize ||
        targetBox.size.isEmpty) {
      _clear();
      return;
    }
    _targetBox = targetBox;

    // Probing walks the subtree, so it runs once per focused control; the
    // per-frame work below is one matrix read.
    _shape ??= _probe(focus.context, targetBox);
    final shape = _shape;
    if (shape == null) {
      _clear();
      return;
    }

    final rootRect = _rectOf(targetBox, overlayBox);
    final rect = shape.localRect.shift(rootRect.topLeft);
    final screen = Offset.zero & overlayBox.size;
    // A scope-sized target is not a cursor, and neither is one that has been
    // scrolled off the panel. A row that spans the panel is still a cursor:
    // both sides have to be nearly the whole screen to be the scope itself.
    final tooBig =
        rect.width > overlayBox.size.width * 0.92 &&
        rect.height > overlayBox.size.height * 0.92;
    if (tooBig || !screen.overlaps(rect)) {
      _clear();
      return;
    }

    if (_rect != rect || _radius != shape.radius) {
      setState(() {
        _rect = rect;
        _radius = shape.radius;
      });
      _breathe();
    }

    if (_settleFrames > 0) {
      _settleFrames--;
      _scheduleUpdate();
    }
  }

  static Rect _rectOf(RenderBox box, RenderBox overlay) {
    return overlay.globalToLocal(box.localToGlobal(Offset.zero)) & box.size;
  }

  /// Finds the box the focused control actually paints.
  ///
  /// The deepest element that declares a shape and still covers most of the
  /// focus box wins: the `Material` inside an [IconButton] (a circle), the
  /// [InkWell] border radius of a header link, the `Material` of a card.
  _RingShape? _probe(BuildContext? context, RenderBox targetBox) {
    final root = context is Element ? context : null;
    if (root == null) return null;
    final rootRect = Offset.zero & targetBox.size;
    _Candidate? best;

    void visit(Element element, int depth) {
      if (depth > _maxProbeDepth) return;
      final object = element.renderObject;
      if (object is RenderBox &&
          object.attached &&
          object.hasSize &&
          !object.size.isEmpty) {
        // Position, not just size: the `Icon` inside an icon button sits at
        // its padding, and a ring drawn at the root's origin would land on the
        // button's corner instead of on the glyph.
        final local =
            targetBox.globalToLocal(object.localToGlobal(Offset.zero)) &
            object.size;
        final coverage =
            (local.width * local.height) /
            (rootRect.width * rootRect.height);
        if (coverage >= _minCoverage && _contains(rootRect, local)) {
          final radius = _radiusOf(element.widget, object.size);
          // The silhouette is the largest painted box: a card's badge or an
          // inner cover is smaller, and equal sizes mean the deeper element
          // carries the shape (the `Material` inside the ink response).
          final area = local.width * local.height;
          if (radius != null &&
              (best == null ||
                  area > best!.area + 0.5 ||
                  (area >= best!.area - 0.5 && depth > best!.depth))) {
            best = _Candidate(area, depth, local, radius);
          }
        }
      }
      element.visitChildren((child) => visit(child, depth + 1));
    }

    visit(root, 0);
    final found = best;
    if (found != null) {
      final max = math.min(found.rect.width, found.rect.height) / 2;
      return _RingShape(found.rect, found.radius.clamp(0.0, max));
    }
    // Nothing declares a shape (a bare `Focus` around a `GestureDetector`):
    // fall back to the focus box with a radius proportional to its size, so a
    // small icon still gets a near-circular ring instead of a fat 13 dp box.
    final side = math.min(rootRect.width, rootRect.height);
    return _RingShape(rootRect, (side * 0.18).clamp(4.0, 16.0));
  }

  static bool _contains(Rect outer, Rect inner) {
    const tolerance = 1.0;
    return inner.left >= outer.left - tolerance &&
        inner.top >= outer.top - tolerance &&
        inner.right <= outer.right + tolerance &&
        inner.bottom <= outer.bottom + tolerance;
  }

  static double? _radiusOf(Widget widget, Size size) {
    final minSide = math.min(size.width, size.height);
    if (widget is Material) {
      if (widget.type == MaterialType.circle) return minSide / 2;
      if (widget.borderRadius != null) {
        return _fromBorderRadius(widget.borderRadius, size);
      }
      return _fromShape(widget.shape, size);
    }
    if (widget is Card) return _fromShape(widget.shape, size);
    if (widget is InkResponse) {
      return _fromBorderRadius(widget.borderRadius, size);
    }
    if (widget is DecoratedBox) {
      return _fromDecoration(widget.decoration, size);
    }
    if (widget is Container) return _fromDecoration(widget.decoration, size);
    if (widget is AnimatedContainer) {
      return _fromDecoration(widget.decoration, size);
    }
    if (widget is Ink) return _fromDecoration(widget.decoration, size);
    if (widget is ClipRRect) {
      return _fromBorderRadius(widget.borderRadius, size);
    }
    if (widget is ClipOval || widget is CircleAvatar) return minSide / 2;
    if (widget is PhysicalModel) {
      return widget.shape == BoxShape.circle ? minSide / 2 : 0;
    }
    return null;
  }

  static double? _fromDecoration(Decoration? decoration, Size size) {
    if (decoration is BoxDecoration) {
      return _fromBorderRadius(decoration.borderRadius, size);
    }
    if (decoration is ShapeDecoration) {
      return _fromShape(decoration.shape, size);
    }
    return null;
  }

  static double? _fromBorderRadius(BorderRadiusGeometry? radius, Size size) {
    if (radius == null) return null;
    return radius.resolve(TextDirection.ltr).topLeft.x;
  }

  static double? _fromShape(ShapeBorder? shape, Size size) {
    if (shape == null) return null;
    final minSide = math.min(size.width, size.height);
    if (shape is CircleBorder || shape is StadiumBorder) return minSide / 2;
    if (shape is RoundedRectangleBorder) {
      return shape.borderRadius.resolve(TextDirection.ltr).topLeft.x;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final rect = _rect;
    final disableAnimations =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    return IgnorePointer(
      child: Stack(
        key: _overlayKey,
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          if (rect != null)
            AnimatedBuilder(
              animation: _pulse,
              builder: (context, _) {
                final t = disableAnimations ? 1.0 : _pulse.value;
                final side = math.min(rect.width, rect.height);
                // A 20 dp icon and a 400 dp hero cannot share one stroke: the
                // ring scales with what it wraps, and always sits just outside
                // the shape's own corner radius so the curves stay parallel.
                final inset = side >= 56 ? 4.0 : 3.0;
                final stroke = (side / 16).clamp(2.0, 3.5);
                final glow = 0.55 + 0.28 * t;
                final radius = (_radius + inset).clamp(
                  0.0,
                  (side + inset * 2) / 2,
                );
                return AnimatedPositioned(
                  duration: const Duration(milliseconds: 120),
                  curve: Curves.easeOutCubic,
                  left: rect.left - inset,
                  top: rect.top - inset,
                  width: rect.width + inset * 2,
                  height: rect.height + inset * 2,
                  // The box is animated by `AnimatedPositioned`; the corner
                  // radius has to follow it, or moving from a round icon to a
                  // square card pops the curve.
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: radius, end: radius),
                    duration: const Duration(milliseconds: 120),
                    curve: Curves.easeOutCubic,
                    builder: (context, animatedRadius, _) => DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(animatedRadius),
                        border: Border.all(
                          color: kTvFocusGold.withValues(
                            alpha: 0.85 + 0.15 * t,
                          ),
                          width: stroke,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: kTvFocusGold.withValues(alpha: glow * 0.55),
                            blurRadius:
                                (side * 0.35).clamp(8.0, 20.0) + 6 * t,
                            spreadRadius: 1.0 + 2 * t,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _Candidate {
  const _Candidate(this.area, this.depth, this.rect, this.radius);

  final double area;
  final int depth;
  final Rect rect;
  final double radius;
}

/// Keeps a text surface out of the dock-number routing.
class TvFocusTextEntry extends StatefulWidget {
  const TvFocusTextEntry({super.key, required this.child});

  final Widget child;

  @override
  State<TvFocusTextEntry> createState() => _TvFocusTextEntryState();
}

class _TvFocusTextEntryState extends State<TvFocusTextEntry> {
  @override
  void initState() {
    super.initState();
    TvDockShortcuts.instance.beginTextEntry();
  }

  @override
  void dispose() {
    TvDockShortcuts.instance.endTextEntry();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
