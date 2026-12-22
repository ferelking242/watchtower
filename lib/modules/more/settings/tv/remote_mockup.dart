import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:watchtower/tv/remote_action.dart';
import 'package:watchtower/tv/remote_bindings.dart';

/// Design space for the mockups. Everything is laid out here and then scaled to
/// the available width, so the callouts keep the same proportions on a phone
/// and on a 4K television.
const Size _canvas = Size(900, 640);

/// A 3D mockup of the selected controller with a callout per button.
///
/// Games draw their controller like this because a list of "arrow up → move up"
/// rows tells nobody where the button actually is. Each callout points at its
/// physical button, and tapping either one starts a rebind.
class RemoteMockup extends StatefulWidget {
  const RemoteMockup({
    super.key,
    required this.profile,
    required this.bindings,
    required this.language,
    required this.keyLabel,
    required this.onButton,
  });

  final RemoteProfile profile;
  final RemoteBindings bindings;
  final String language;
  final String Function(LogicalKeyboardKey key) keyLabel;
  final ValueChanged<RemoteAction> onButton;

  @override
  State<RemoteMockup> createState() => _RemoteMockupState();
}

class _RemoteMockupState extends State<RemoteMockup> {
  RemoteAction? _active;

  void _activate(RemoteAction action) => widget.onButton(action);

  void _setActive(RemoteAction? action) {
    if (_active == action) return;
    setState(() => _active = action);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final device = _deviceFor(widget.profile, widget.bindings);

    final callouts = <_Callout>[];
    for (final spot in device.spots) {
      final action = spot.action;
      if (action == null) continue;
      final onLeft = spot.side == null
          ? spot.rect.center.dx < device.size.width / 2
          : spot.side! < 0;
      final anchor = _project(
        device,
        Offset(onLeft ? spot.rect.left : spot.rect.right, spot.rect.center.dy),
      );
      callouts.add(
        _Callout(
          action: action,
          anchor: anchor,
          onLeft: onLeft,
          width: _labelWidth(device, onLeft),
          label: remoteActionLabel(action, widget.language),
          keys: widget.bindings
              .keysFor(action)
              .map(widget.keyLabel)
              .toList(growable: false),
        ),
      );
    }
    _layoutCallouts(callouts);

    final canvas = SizedBox.fromSize(
      size: _canvas,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: device.origin.dx - 6,
            top: device.origin.dy + device.placedSize.height - 30,
            width: device.placedSize.width + 12,
            height: 56,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(60),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.38),
                    blurRadius: 34,
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: device.origin.dx,
            top: device.origin.dy,
            width: device.placedSize.width,
            height: device.placedSize.height,
            child: Transform(
              transform: device.tilt,
              alignment: Alignment.center,
              child: FittedBox(
                fit: BoxFit.fill,
                child: SizedBox.fromSize(
                  size: device.size,
                  child: _DeviceView(
                    device: device,
                    theme: theme,
                    active: _active,
                    onTap: _activate,
                    onActive: _setActive,
                  ),
                ),
              ),
            ),
          ),
          CustomPaint(
            size: _canvas,
            painter: _CalloutPainter(
              callouts: callouts,
              active: _active,
              line: theme.colorScheme.outline.withValues(alpha: 0.55),
              highlight: theme.colorScheme.primary,
            ),
          ),
          for (final callout in callouts)
            Positioned.fromRect(
              rect: callout.labelRect,
              child: _CalloutLabel(
                callout: callout,
                active: _active == callout.action,
                onTap: () => _activate(callout.action),
                onActive: (on) => _setActive(on ? callout.action : null),
              ),
            ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        if (width >= 560) {
          return AspectRatio(
            aspectRatio: _canvas.width / _canvas.height,
            child: FittedBox(fit: BoxFit.contain, child: canvas),
          );
        }
        // Too narrow for readable callouts: keep a legible scale and let the
        // user pan instead of shrinking the text into dust.
        const scale = 0.62;
        return SizedBox(
          height: _canvas.height * scale,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: _canvas.width * scale,
              height: _canvas.height * scale,
              child: FittedBox(fit: BoxFit.contain, child: canvas),
            ),
          ),
        );
      },
    );
  }

  /// Spreads the labels of one side so they never overlap, keeping the reading
  /// order of the buttons they point at.
  /// Room left between the canvas edge and the device, 16 px margin and a
  /// 20 px gap included.
  static double _labelWidth(_Device device, bool onLeft) {
    final room = onLeft
        ? device.origin.dx - 36
        : _canvas.width - (device.origin.dx + device.placedSize.width) - 36;
    return room.clamp(150.0, 300.0);
  }

  void _layoutCallouts(List<_Callout> callouts) {
    const labelHeight = 40.0;
    const gap = 6.0;

    for (final onLeft in [true, false]) {
      final side = callouts.where((c) => c.onLeft == onLeft).toList()
        ..sort((a, b) => a.anchor.dy.compareTo(b.anchor.dy));
      if (side.isEmpty) continue;

      final tops = side.map((c) => c.anchor.dy - labelHeight / 2).toList();
      for (var i = 1; i < tops.length; i++) {
        final minTop = tops[i - 1] + labelHeight + gap;
        if (tops[i] < minTop) tops[i] = minTop;
      }
      final overflow = tops.last + labelHeight - (_canvas.height - 8);
      if (overflow > 0) {
        for (var i = 0; i < tops.length; i++) {
          tops[i] -= overflow;
        }
      }
      for (var i = 0; i < tops.length; i++) {
        tops[i] = tops[i].clamp(8.0, _canvas.height - labelHeight - 8);
      }

      for (var i = 0; i < side.length; i++) {
        final width = side[i].width;
        final left = onLeft ? 16.0 : _canvas.width - 16 - width;
        side[i].labelRect = Rect.fromLTWH(left, tops[i], width, labelHeight);
        side[i].labelEdge = Offset(
          onLeft ? left + width : left,
          tops[i] + labelHeight / 2,
        );
      }
    }
  }

  static Offset _project(_Device device, Offset local) {
    final placed = device.placedSize;
    final center = Offset(placed.width / 2, placed.height / 2);
    final scaled = Offset(
      local.dx * device.scale,
      local.dy * device.scale,
    );
    final projected = MatrixUtils.transformPoint(device.tilt, scaled - center);
    return projected + center + device.origin;
  }
}

/// One leader line: where it starts (the label) and where it points (a button).
class _Callout {
  _Callout({
    required this.action,
    required this.anchor,
    required this.onLeft,
    required this.width,
    required this.label,
    required this.keys,
  });

  final RemoteAction action;
  final Offset anchor;
  final bool onLeft;
  final double width;
  final String label;
  final List<String> keys;

  Rect labelRect = Rect.zero;
  Offset labelEdge = Offset.zero;
}

class _CalloutPainter extends CustomPainter {
  _CalloutPainter({
    required this.callouts,
    required this.active,
    required this.line,
    required this.highlight,
  });

  final List<_Callout> callouts;
  final RemoteAction? active;
  final Color line;
  final Color highlight;

  @override
  void paint(Canvas canvas, Size size) {
    for (final callout in callouts) {
      final isActive = callout.action == active;
      final color = isActive ? highlight : line;
      final paint = Paint()
        ..color = color
        ..strokeWidth = isActive ? 2.2 : 1.2
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;

      final from = callout.labelEdge;
      final to = callout.anchor;
      final dir = callout.onLeft ? 1.0 : -1.0;
      final path = Path()
        ..moveTo(from.dx, from.dy)
        ..cubicTo(
          from.dx + 54 * dir,
          from.dy,
          to.dx - 54 * dir,
          to.dy,
          to.dx,
          to.dy,
        );
      canvas.drawPath(path, paint);

      canvas.drawCircle(from, isActive ? 3.4 : 2.4, paint..style = PaintingStyle.fill);

      // Arrow head, aimed along the end of the curve.
      final tangent = (to - Offset(to.dx - 54 * dir, to.dy)).direction;
      const head = 9.0;
      final left = to - Offset.fromDirection(tangent + 0.42, head);
      final right = to - Offset.fromDirection(tangent - 0.42, head);
      canvas.drawPath(
        Path()
          ..moveTo(to.dx, to.dy)
          ..lineTo(left.dx, left.dy)
          ..lineTo(right.dx, right.dy)
          ..close(),
        Paint()..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_CalloutPainter old) =>
      old.active != active || old.callouts != callouts || old.line != line;
}

class _CalloutLabel extends StatefulWidget {
  const _CalloutLabel({
    required this.callout,
    required this.active,
    required this.onTap,
    required this.onActive,
  });

  final _Callout callout;
  final bool active;
  final VoidCallback onTap;
  final ValueChanged<bool> onActive;

  @override
  State<_CalloutLabel> createState() => _CalloutLabelState();
}

class _CalloutLabelState extends State<_CalloutLabel> {
  bool _focused = false;
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final lit = widget.active || _focused || _hovered;
    return FocusableActionDetector(
      onShowFocusHighlight: (value) {
        setState(() => _focused = value);
        widget.onActive(value);
      },
      onShowHoverHighlight: (value) {
        setState(() => _hovered = value);
        widget.onActive(value);
      },
      mouseCursor: SystemMouseCursors.click,
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onTap();
            return null;
          },
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh.withValues(alpha: lit ? 0.98 : 0.82),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: lit
                  ? scheme.primary
                  : scheme.outlineVariant.withValues(alpha: 0.5),
              width: lit ? 1.6 : 1,
            ),
            boxShadow: [
              if (lit)
                BoxShadow(
                  color: scheme.primary.withValues(alpha: 0.28),
                  blurRadius: 14,
                ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: widget.callout.onLeft
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              Text(
                widget.callout.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: widget.callout.onLeft ? TextAlign.right : TextAlign.left,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.1,
                  fontWeight: FontWeight.w600,
                  color: lit ? scheme.primary : scheme.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                widget.callout.keys.isEmpty ? '—' : widget.callout.keys.join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  height: 1.1,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The drawn device: shell, decorations and one focusable button per key.
class _DeviceView extends StatelessWidget {
  const _DeviceView({
    required this.device,
    required this.theme,
    required this.active,
    required this.onTap,
    required this.onActive,
  });

  final _Device device;
  final ThemeData theme;
  final RemoteAction? active;
  final ValueChanged<RemoteAction> onTap;
  final ValueChanged<RemoteAction?> onActive;

  @override
  Widget build(BuildContext context) {
    final scheme = theme.colorScheme;
    final shellTop = Color.alphaBlend(
      Colors.white.withValues(alpha: 0.06),
      scheme.surfaceContainerHighest,
    );
    final shellBottom = Color.alphaBlend(
      Colors.black.withValues(alpha: 0.42),
      scheme.surfaceContainerHighest,
    );

    return SizedBox.fromSize(
      size: device.size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (device.shell != null)
            Positioned.fill(child: device.shell!)
          else
            Positioned.fromRect(
              rect: device.body,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [shellTop, shellBottom],
                  ),
                  borderRadius: BorderRadius.circular(device.radius),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.10),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.45),
                      blurRadius: 18,
                      offset: const Offset(-6, 10),
                    ),
                  ],
                ),
              ),
            ),
          for (final decal in device.decals)
            Positioned.fromRect(rect: decal.rect, child: _decal(decal, scheme)),
          for (final spot in device.spots)
            Positioned.fromRect(
              rect: spot.rect,
              child: spot.action == null
                  ? _cap(spot, scheme, dim: true)
                  : _MockButton(
                      circle: spot.circle,
                      active: active == spot.action,
                      onTap: () => onTap(spot.action!),
                      onActive: (on) => onActive(on ? spot.action : null),
                      child: _cap(spot, scheme, dim: false),
                    ),
            ),
        ],
      ),
    );
  }

  Widget _decal(_Decal decal, ColorScheme scheme) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: decal.color ?? Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(decal.radius),
        border: decal.border == null
            ? null
            : Border.all(color: decal.border!, width: 1),
      ),
    );
  }

  Widget _cap(_Spot spot, ColorScheme scheme, {required bool dim}) {
    final shape = spot.circle ? BoxShape.circle : BoxShape.rectangle;
    final glyph = spot.glyph;
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: shape,
        borderRadius: spot.circle ? null : BorderRadius.circular(spot.radius),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: dim
              ? [
                  Colors.white.withValues(alpha: 0.07),
                  Colors.white.withValues(alpha: 0.03),
                ]
              : [
                  Colors.white.withValues(alpha: 0.22),
                  Colors.white.withValues(alpha: 0.06),
                ],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
        boxShadow: dim
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 3,
                  offset: const Offset(0, 1.5),
                ),
              ],
      ),
      child: Center(
        child: glyph == null
            ? null
            : Padding(
                padding: const EdgeInsets.all(2),
                child: FittedBox(fit: BoxFit.scaleDown, child: glyph),
              ),
      ),
    );
  }
}

class _MockButton extends StatefulWidget {
  const _MockButton({
    required this.child,
    required this.circle,
    required this.active,
    required this.onTap,
    required this.onActive,
  });

  final Widget child;
  final bool circle;
  final bool active;
  final VoidCallback onTap;
  final ValueChanged<bool> onActive;

  @override
  State<_MockButton> createState() => _MockButtonState();
}

class _MockButtonState extends State<_MockButton> {
  bool _lit = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final lit = _lit || widget.active;
    return FocusableActionDetector(
      onShowFocusHighlight: (value) {
        setState(() => _lit = value);
        widget.onActive(value);
      },
      onShowHoverHighlight: (value) {
        setState(() => _lit = value);
        widget.onActive(value);
      },
      mouseCursor: SystemMouseCursors.click,
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onTap();
            return null;
          },
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: lit ? 1.08 : 1,
          duration: const Duration(milliseconds: 110),
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: widget.circle ? BoxShape.circle : BoxShape.rectangle,
              borderRadius: widget.circle ? null : BorderRadius.circular(8),
              border: Border.all(
                color: lit
                    ? scheme.primary
                    : Colors.white.withValues(alpha: 0.001),
                width: 2,
              ),
              boxShadow: [
                if (lit)
                  BoxShadow(
                    color: scheme.primary.withValues(alpha: 0.55),
                    blurRadius: 16,
                    spreadRadius: 1,
                  ),
              ],
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Device geometry
// ─────────────────────────────────────────────────────────────────────────────

class _Spot {
  _Spot({
    required this.rect,
    required this.action,
    this.glyph,
    this.circle = false,
    this.radius = 8,
    this.side,
  });

  final Rect rect;
  final RemoteAction? action;
  final Widget? glyph;
  final bool circle;
  final double radius;

  /// Forces the callout to the left (-1) or right (+1) column. Used for the
  /// buttons sitting exactly on the axis, where geometry cannot decide.
  final int? side;
}

class _Decal {
  const _Decal({
    required this.rect,
    this.radius = 6,
    this.color,
    this.border,
  });

  final Rect rect;
  final double radius;
  final Color? color;
  final Color? border;
}

class _Device {
  _Device({
    required this.size,
    required this.origin,
    required this.body,
    required this.radius,
    required this.decals,
    required this.spots,
    required this.tilt,
    this.scale = 1,
    this.shell,
  });

  final Size size;
  final Offset origin;
  final Rect body;
  final double radius;
  final List<_Decal> decals;
  final List<_Spot> spots;
  final Matrix4 tilt;

  /// Drawn size, so a wide gamepad can share the canvas with a slim remote.
  final double scale;

  /// Replaces the rounded rectangle when the device is not a box.
  final Widget? shell;

  Size get placedSize => Size(size.width * scale, size.height * scale);
}

Matrix4 _perspective({double rotateX = 0, double rotateY = 0, double rotateZ = 0}) {
  return Matrix4.identity()
    ..setEntry(3, 2, 0.0016)
    ..rotateX(rotateX)
    ..rotateY(rotateY)
    ..rotateZ(rotateZ);
}

Widget _label(String text, {double size = 12, FontWeight weight = FontWeight.w700}) {
  return Text(
    text,
    textAlign: TextAlign.center,
    style: TextStyle(
      fontSize: size,
      fontWeight: weight,
      color: Colors.white.withValues(alpha: 0.9),
      height: 1,
    ),
  );
}

Icon _icon(IconData data, {double size = 18}) =>
    Icon(data, size: size, color: Colors.white.withValues(alpha: 0.88));

_Device _deviceFor(RemoteProfile profile, RemoteBindings bindings) {
  switch (profile) {
    case RemoteProfile.tvRemote:
      return _remote(bindings);
    case RemoteProfile.ps3:
    case RemoteProfile.ps4:
    case RemoteProfile.ps5:
      return _gamepad(profile);
    case RemoteProfile.keyboard:
      return _keyboard(bindings);
  }
}

_Spot _round(
  RemoteAction action,
  Offset center,
  double diameter, {
  Widget? glyph,
  bool circle = true,
  int? side,
}) {
  return _Spot(
    rect: Rect.fromCenter(center: center, width: diameter, height: diameter),
    action: action,
    glyph: glyph,
    circle: circle,
    side: side,
  );
}

_Spot _square(
  RemoteAction action,
  Offset center,
  double width,
  double height, {
  Widget? glyph,
  double radius = 8,
}) {
  return _Spot(
    rect: Rect.fromCenter(center: center, width: width, height: height),
    action: action,
    glyph: glyph,
    radius: radius,
  );
}

_Device _remote(RemoteBindings bindings) {
  const size = Size(210, 520);
  const origin = Offset(345, 58);

  final spots = <_Spot>[
    _round(RemoteAction.focusUp, const Offset(105, 84), 42,
        glyph: _label('▲', size: 16), side: -1),
    _round(RemoteAction.focusDown, const Offset(105, 216), 42,
        glyph: _label('▼', size: 16), side: -1),
    _round(RemoteAction.focusLeft, const Offset(39, 150), 42,
        glyph: _label('◀', size: 16)),
    _round(RemoteAction.focusRight, const Offset(171, 150), 42,
        glyph: _label('▶', size: 16)),
    _round(RemoteAction.activate, const Offset(105, 150), 58,
        glyph: _label('OK', size: 15), side: -1),
    _square(RemoteAction.back, const Offset(55, 274), 38, 32,
        glyph: _icon(Icons.arrow_back, size: 17)),
    _square(RemoteAction.home, const Offset(105, 274), 38, 32,
        glyph: _icon(Icons.home_outlined, size: 17)),
    _square(RemoteAction.menu, const Offset(155, 274), 38, 32,
        glyph: _icon(Icons.menu, size: 17)),
    _square(RemoteAction.previousItem, const Offset(55, 320), 38, 32,
        glyph: _icon(Icons.skip_previous, size: 18)),
    _square(RemoteAction.playPause, const Offset(105, 320), 38, 32,
        glyph: _icon(Icons.play_arrow, size: 19)),
    _square(RemoteAction.nextItem, const Offset(155, 320), 38, 32,
        glyph: _icon(Icons.skip_next, size: 18)),
    _square(RemoteAction.volumeUp, const Offset(48, 380), 42, 32,
        glyph: _label('VOL +', size: 9)),
    _square(RemoteAction.volumeDown, const Offset(48, 414), 42, 32,
        glyph: _label('VOL −', size: 9)),
    _square(RemoteAction.mute, const Offset(105, 380), 44, 32,
        glyph: _icon(Icons.volume_off, size: 17)),
    _square(RemoteAction.pageUp, const Offset(162, 380), 42, 32,
        glyph: _label('CHA +', size: 9)),
    _square(RemoteAction.pageDown, const Offset(162, 414), 42, 32,
        glyph: _label('CHA −', size: 9)),
    _square(RemoteAction.stats, const Offset(105, 414), 44, 32,
        glyph: _icon(Icons.info_outline, size: 17)),
    _square(RemoteAction.subtitles, const Offset(55, 462), 38, 30,
        glyph: _icon(Icons.subtitles_outlined, size: 16)),
    _square(RemoteAction.audioTrack, const Offset(105, 462), 38, 30,
        glyph: _icon(Icons.language, size: 16)),
    _square(RemoteAction.search, const Offset(55, 500), 38, 30,
        glyph: _icon(Icons.search, size: 17)),
    _square(RemoteAction.settings, const Offset(155, 500), 38, 30,
        glyph: _icon(Icons.settings_outlined, size: 17)),
  ];

  return _Device(
    size: size,
    origin: origin,
    body: Offset.zero & size,
    radius: 30,
    tilt: _perspective(rotateX: 0.07, rotateY: -0.34, rotateZ: 0.015),
    decals: [
      // Speaker slots at the top, like a real handset.
      for (var i = 0; i < 3; i++)
        _Decal(
          rect: Rect.fromLTWH(78.0 + i * 20, 22, 14, 4),
          radius: 2,
          color: Colors.black.withValues(alpha: 0.35),
        ),
      _Decal(
        rect: const Rect.fromLTWH(64, 100, 82, 100),
        radius: 50,
        color: Colors.black.withValues(alpha: 0.22),
        border: Colors.white.withValues(alpha: 0.07),
      ),
      _Decal(
        rect: const Rect.fromLTWH(24, 360, 162, 92),
        radius: 14,
        color: Colors.black.withValues(alpha: 0.14),
      ),
    ],
    spots: spots,
  );
}

_Device _gamepad(RemoteProfile profile) {
  const size = Size(520, 330);
  const scale = 0.74;
  const origin = Offset(258, 178);
  final ps = profile != RemoteProfile.ps3;

  final spots = <_Spot>[
    _round(RemoteAction.focusUp, const Offset(140, 76), 32,
        glyph: _label('▲', size: 12)),
    _round(RemoteAction.focusDown, const Offset(140, 144), 32,
        glyph: _label('▼', size: 12)),
    _round(RemoteAction.focusLeft, const Offset(106, 110), 32,
        glyph: _label('◀', size: 12)),
    _round(RemoteAction.focusRight, const Offset(174, 110), 32,
        glyph: _label('▶', size: 12)),
    _round(RemoteAction.activate, const Offset(380, 74), 34,
        glyph: _label(ps ? '△' : 'Y', size: 14)),
    _round(RemoteAction.back, const Offset(416, 110), 34,
        glyph: _label(ps ? '○' : 'B', size: 14)),
    _round(RemoteAction.menu, const Offset(344, 110), 34,
        glyph: _label(ps ? '□' : 'X', size: 14)),
    _round(RemoteAction.stats, const Offset(380, 146), 34,
        glyph: _label(ps ? '✕' : 'A', size: 14)),
    _square(RemoteAction.seekBackward, const Offset(100, 46), 68, 22,
        glyph: _label('L1', size: 11), radius: 9),
    _square(RemoteAction.seekForward, const Offset(360, 46), 68, 22,
        glyph: _label('R1', size: 11), radius: 9),
    _square(RemoteAction.previousItem, const Offset(100, 20), 68, 18,
        glyph: _label('L2', size: 10), radius: 8),
    _square(RemoteAction.nextItem, const Offset(360, 20), 68, 18,
        glyph: _label('R2', size: 10), radius: 8),
    _round(RemoteAction.pause, const Offset(212, 176), 46,
        glyph: _label('L3', size: 10)),
    _round(RemoteAction.play, const Offset(308, 176), 46,
        glyph: _label('R3', size: 10)),
    _square(RemoteAction.pageUp, const Offset(246, 214), 40, 22,
        glyph: _label('SELECT', size: 8)),
    _square(RemoteAction.pageDown, const Offset(292, 214), 40, 22,
        glyph: _label('START', size: 8)),
    _round(RemoteAction.home, const Offset(269, 168), 28,
        glyph: _label('PS', size: 9)),
  ];

  return _Device(
    size: size,
    origin: origin,
    body: const Rect.fromLTWH(0, 24, 520, 206),
    radius: 60,
    scale: scale,
    shell: const _GamepadShell(),
    tilt: _perspective(rotateX: 0.14, rotateY: -0.24, rotateZ: -0.01),
    decals: [
      _Decal(
        rect: const Rect.fromLTWH(176, 152, 168, 62),
        radius: 24,
        color: Colors.black.withValues(alpha: 0.20),
      ),
      _Decal(
        rect: const Rect.fromLTWH(78, 52, 124, 118),
        radius: 30,
        color: Colors.black.withValues(alpha: 0.16),
      ),
      _Decal(
        rect: const Rect.fromLTWH(318, 52, 124, 118),
        radius: 30,
        color: Colors.black.withValues(alpha: 0.16),
      ),
    ],
    spots: spots,
  );
}

_Device _keyboard(RemoteBindings bindings) {
  const keyWidth = 44.0;
  const keyHeight = 40.0;
  const pitchX = 50.0;
  const pitchY = 46.0;
  const size = Size(520, 230);
  const origin = Offset(247, 216);

  Rect rectFor(int col, int row, {int span = 1}) => Rect.fromLTWH(
    col * pitchX,
    row * pitchY,
    keyWidth + (span - 1) * pitchX,
    keyHeight,
  );

  RemoteAction? actionOf(LogicalKeyboardKey key) => bindings.actionFor(key);

  _Spot key(
    LogicalKeyboardKey code,
    String caption,
    int col,
    int row, {
    int span = 1,
    double fontSize = 12,
  }) {
    final action = actionOf(code);
    return _Spot(
      rect: rectFor(col, row, span: span),
      action: action,
      glyph: _label(caption, size: fontSize),
    );
  }

  final spots = <_Spot>[
    key(LogicalKeyboardKey.escape, 'ESC', 0, 0, fontSize: 10),
    key(LogicalKeyboardKey.f1, 'F1', 1, 0, fontSize: 11),
    key(LogicalKeyboardKey.f2, 'F2', 2, 0, fontSize: 11),
    for (var i = 0; i < _qwertyRow.length; i++)
      key(_qwertyRow[i], _qwertyRow[i].keyLabel.toUpperCase(), i, 1),
    for (var i = 0; i < _homeRow.length; i++)
      key(_homeRow[i], _homeRow[i].keyLabel.toUpperCase(), i, 2),
    for (var i = 0; i < _bottomRow.length; i++)
      key(_bottomRow[i], _bottomRow[i].keyLabel.toUpperCase(), i, 3),
    key(LogicalKeyboardKey.space, 'ESPACE', 0, 4, span: 4, fontSize: 10),
    key(LogicalKeyboardKey.enter, 'ENTRÉE', 4, 4, span: 2, fontSize: 10),
    key(LogicalKeyboardKey.arrowLeft, '←', 6, 4, fontSize: 15),
    key(LogicalKeyboardKey.arrowUp, '↑', 7, 4, fontSize: 15),
    key(LogicalKeyboardKey.arrowDown, '↓', 8, 4, fontSize: 15),
    key(LogicalKeyboardKey.arrowRight, '→', 9, 4, fontSize: 15),
  ];

  return _Device(
    size: size,
    origin: origin,
    body: const Rect.fromLTWH(-10, -10, 540, 250),
    radius: 18,
    scale: 0.78,
    tilt: _perspective(rotateX: 0.30, rotateY: -0.18),
    decals: const [],
    spots: spots,
  );
}

/// The gamepad silhouette: a rounded plate with two grips, drawn as one path
/// so the shell reads as a single moulded piece.
class _GamepadShell extends StatelessWidget {
  const _GamepadShell();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return CustomPaint(
      painter: _GamepadShellPainter(
        top: Color.alphaBlend(
          Colors.white.withValues(alpha: 0.08),
          scheme.surfaceContainerHighest,
        ),
        bottom: Color.alphaBlend(
          Colors.black.withValues(alpha: 0.48),
          scheme.surfaceContainerHighest,
        ),
      ),
    );
  }
}

class _GamepadShellPainter extends CustomPainter {
  _GamepadShellPainter({required this.top, required this.bottom});

  final Color top;
  final Color bottom;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(18, 22, 484, 208),
          const Radius.circular(64),
        ),
      )
      ..addOval(Rect.fromCircle(center: const Offset(102, 238), radius: 84))
      ..addOval(Rect.fromCircle(center: const Offset(418, 238), radius: 84));

    canvas.drawPath(
      path.shift(const Offset(0, 12)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 20),
    );
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [top, bottom],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = Colors.white.withValues(alpha: 0.10),
    );
  }

  @override
  bool shouldRepaint(_GamepadShellPainter old) =>
      old.top != top || old.bottom != bottom;
}

const List<LogicalKeyboardKey> _qwertyRow = [
  LogicalKeyboardKey.keyQ,
  LogicalKeyboardKey.keyW,
  LogicalKeyboardKey.keyE,
  LogicalKeyboardKey.keyR,
  LogicalKeyboardKey.keyT,
  LogicalKeyboardKey.keyY,
  LogicalKeyboardKey.keyU,
  LogicalKeyboardKey.keyI,
  LogicalKeyboardKey.keyO,
  LogicalKeyboardKey.keyP,
];
const List<LogicalKeyboardKey> _homeRow = [
  LogicalKeyboardKey.keyA,
  LogicalKeyboardKey.keyS,
  LogicalKeyboardKey.keyD,
  LogicalKeyboardKey.keyF,
  LogicalKeyboardKey.keyG,
  LogicalKeyboardKey.keyH,
  LogicalKeyboardKey.keyJ,
  LogicalKeyboardKey.keyK,
  LogicalKeyboardKey.keyL,
];
const List<LogicalKeyboardKey> _bottomRow = [
  LogicalKeyboardKey.keyZ,
  LogicalKeyboardKey.keyX,
  LogicalKeyboardKey.keyC,
  LogicalKeyboardKey.keyV,
  LogicalKeyboardKey.keyB,
  LogicalKeyboardKey.keyN,
  LogicalKeyboardKey.keyM,
];
