import 'package:flutter/material.dart';

import 'package:watchtower/tv/tv_dock_shortcuts.dart';

/// The gold used by the TV focus cursor.
const Color kTvFocusGold = Color(0xFFFFC857);

/// Draws a single animated gold ring around whatever currently owns focus.
///
/// Every TV screen already has its own focused widget, but a lot of them only
/// paint a faint grey fill. Rebuilding each widget to add a border is both
/// invasive and easy to miss; this overlay tracks `FocusManager` instead and
/// draws the ten-foot cursor above the whole app. It is pointer-transparent,
/// so it never steals a tap or a D-pad event.
class TvFocusRing extends StatefulWidget {
  const TvFocusRing({super.key});

  @override
  State<TvFocusRing> createState() => _TvFocusRingState();
}

class _TvFocusRingState extends State<TvFocusRing>
    with SingleTickerProviderStateMixin {
  final GlobalKey _overlayKey = GlobalKey();
  late final AnimationController _pulse;
  Rect? _rect;
  FocusNode? _tracked;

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

  void _update() {
    final focus = FocusManager.instance.primaryFocus;
    if (focus == null || focus is FocusScopeNode) {
      _tracked = null;
      if (_rect != null) {
        setState(() => _rect = null);
        _rest();
      }
      return;
    }
    final targetBox = focus.context?.findRenderObject() as RenderBox?;
    final overlayBox =
        _overlayKey.currentContext?.findRenderObject() as RenderBox?;
    if (targetBox == null ||
        overlayBox == null ||
        !targetBox.attached ||
        !overlayBox.attached ||
        !targetBox.hasSize ||
        targetBox.size.isEmpty) {
      if (_rect != null) {
        setState(() => _rect = null);
        _rest();
      }
      return;
    }

    final topLeft = overlayBox.globalToLocal(
      targetBox.localToGlobal(Offset.zero),
    );
    final next = topLeft & targetBox.size;
    // A scope-sized or off-screen target is not a ten-foot cursor.
    if (next.width > overlayBox.size.width * 0.92 ||
        next.height > overlayBox.size.height * 0.92 ||
        !overlayBox.size.contains(next.center)) {
      if (_rect != null) {
        setState(() => _rect = null);
        _rest();
      }
      return;
    }
    if (_tracked != focus || _rect != next) {
      _tracked = focus;
      setState(() => _rect = next);
      _breathe();
    }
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
                final glow = 0.55 + 0.28 * t;
                return AnimatedPositioned(
                  duration: const Duration(milliseconds: 120),
                  curve: Curves.easeOutCubic,
                  left: rect.left - 4,
                  top: rect.top - 4,
                  width: rect.width + 8,
                  height: rect.height + 8,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(
                        color: kTvFocusGold.withValues(alpha: 0.85 + 0.15 * t),
                        width: 3,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: kTvFocusGold.withValues(alpha: glow * 0.55),
                          blurRadius: 14 + 6 * t,
                          spreadRadius: 1.5 + 2 * t,
                        ),
                      ],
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
