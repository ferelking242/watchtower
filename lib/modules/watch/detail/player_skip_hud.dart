import 'package:flutter/material.dart';

import 'package:watchtower/core/icon_fonts/broken_icons.dart';

/// Tracks one burst of double-taps on a seek zone.
///
/// The HUD label reports the *total* skipped in the burst (`+15`, then `+30`),
/// while the reveal always restarts at a single arrow. An earlier version grew
/// the arrow stack per tap and reached `>>>>`, which the reveal must never do.
class SkipBurst {
  SkipBurst({this.stepSeconds = 15});

  /// Seconds added by one double-tap, mirrored in the label. Mutable because
  /// the seek interval can be changed from the in-player settings panel.
  int stepSeconds;

  bool? _right;
  int _total = 0;
  int _delta = 0;

  /// Registers one double-tap and returns the seconds *this* tap adds.
  ///
  /// The caller seeks by the returned delta and reads [total] for the label, so
  /// a burst of taps seeks 15 then 15 again while the HUD reads `+15` then
  /// `+30` — never `+45` for two taps. Tapping the other side starts a fresh
  /// burst.
  int add({required bool isRight}) {
    if (_right != null && _right != isRight) _total = 0;
    _right = isRight;
    _delta = isRight ? stepSeconds : -stepSeconds;
    _total += _delta;
    return _delta;
  }

  /// Signed seconds skipped so far in the burst; what the label shows.
  int get total => _total;

  /// Seconds added by the most recent double-tap.
  int get lastDelta => _delta;

  void reset() {
    _right = null;
    _total = 0;
    _delta = 0;
  }
}

/// Skip HUD shown on a double-tap: `>` → `>>` → `>> +15`.
///
/// The reveal is drawn with the *single*-chevron glyph, then the *double*
/// chevron one (`Broken.forward` / `Broken.backward` already contain two
/// chevrons each). An earlier version stacked two `Broken.forward` icons, so a
/// double-tap painted four chevrons — `>>>>` — and a second double-tap kept
/// them on screen. There is exactly one icon slot now and only its glyph is
/// swapped by stage, so the sequence cannot grow past `>>`.
///
/// The animation is driven by an [AnimationController] started in `initState`
/// and the parent passes a `ValueKey(token)` so every double-tap mounts a fresh
/// HUD. That is deliberate: `didUpdateWidget` only replays when the widget was
/// already mounted, so a burst of taps landing while the HUD is on screen could
/// otherwise keep the previous frame.
class PlayerSkipHud extends StatefulWidget {
  const PlayerSkipHud({
    super.key,
    required this.isRight,
    required this.seconds,
    this.token = 0,
  });

  final bool isRight;

  /// Seconds skipped in the current burst; rendered as `+N` / `-N`.
  final int seconds;

  /// Bumped on every double-tap so the reveal replays from the first arrow.
  final int token;

  @override
  State<PlayerSkipHud> createState() => _PlayerSkipHudState();
}

class _PlayerSkipHudState extends State<PlayerSkipHud>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  static const _stage = 1 / 3;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    )..forward();
  }

  @override
  void didUpdateWidget(PlayerSkipHud old) {
    super.didUpdateWidget(old);
    // Belt and braces: the parent also re-keys the HUD, but replaying on a
    // token change keeps the reveal correct if the key is ever dropped.
    if (widget.token != old.token ||
        widget.isRight != old.isRight ||
        widget.seconds != old.seconds) {
      _ctrl.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final single = widget.isRight ? Broken.arrow_right : Broken.arrow_left;
    final doubled = widget.isRight ? Broken.forward : Broken.backward;
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, _) {
        final t = _ctrl.value;
        final showDouble = t >= _stage;
        final showLabel = t >= _stage * 2;
        final glyphT = showDouble
            ? ((t - _stage) / _stage).clamp(0.0, 1.0)
            : (t / _stage).clamp(0.0, 1.0);
        final labelT = ((t - _stage * 2) / _stage).clamp(0.0, 1.0);
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Fixed slot, swapped glyph: the row never gains a second icon, so
            // a repeated double-tap replays `>` then `>>` instead of `>>>>`.
            Opacity(
              opacity: showDouble ? 0.4 + 0.6 * glyphT : glyphT,
              child: Transform.scale(
                scale: showDouble ? 0.85 + 0.15 * glyphT : 0.7 + 0.3 * glyphT,
                child: Icon(
                  showDouble ? doubled : single,
                  color: Colors.white,
                  size: widget.isRight ? 26 : 28,
                ),
              ),
            ),
            if (showLabel) ...[
              const SizedBox(width: 8),
              Opacity(
                opacity: labelT,
                child: Transform.translate(
                  offset: Offset(0, (1 - labelT) * 6),
                  child: Text(
                    '${widget.isRight ? '+' : '-'}${widget.seconds.abs()}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}
