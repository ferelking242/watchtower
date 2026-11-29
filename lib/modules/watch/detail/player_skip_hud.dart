import 'dart:async';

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

/// Skip HUD shown on a double-tap, in three fixed beats: `>` → `>>` → `>> +15`.
///
/// The beats are driven by a stage counter instead of an interpolated curve,
/// because the arrow count is discrete: a curve-based reveal could show the
/// label while the second chevron was still fading in, which read as "the
/// animation never happens". Each beat pops its glyph in from 60 % scale, so
/// the reveal is visible even on a 150 ms beat.
///
/// There is exactly one arrow slot and only its glyph is swapped, so the
/// sequence can never grow into `>>>>`: a second double-tap replays `>` then
/// `>>` again, it does not stack two more chevrons.
///
/// The parent passes a `ValueKey(token)` so every double-tap mounts a fresh
/// HUD and the sequence replays from `>` — `didUpdateWidget` alone would keep
/// the previous frame when a second double-tap lands while the HUD is up.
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
  /// 0 = `>`, 1 = `>>`, 2 = `>> +N`.
  int _stage = 0;
  Timer? _beat;

  /// Drives the pop-in of the current beat. Restarted on every stage change so
  /// each glyph swap is visibly animated instead of appearing as a hard cut.
  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 160),
    value: 1,
  );

  static const _beatDelay = Duration(milliseconds: 130);

  @override
  void initState() {
    super.initState();
    _play();
  }

  @override
  void didUpdateWidget(PlayerSkipHud old) {
    super.didUpdateWidget(old);
    if (widget.token != old.token || widget.isRight != old.isRight) {
      _play();
    }
  }

  void _play() {
    _beat?.cancel();
    _stage = 0;
    _pop.forward(from: 0);
    _beat = Timer(_beatDelay, () {
      if (!mounted) return;
      setState(() => _stage = 1);
      _pop.forward(from: 0);
      _beat = Timer(_beatDelay, () {
        if (!mounted) return;
        setState(() => _stage = 2);
        _pop.forward(from: 0);
      });
    });
  }

  @override
  void dispose() {
    _beat?.cancel();
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final single = widget.isRight ? Broken.arrow_right : Broken.arrow_left;
    final doubled = widget.isRight ? Broken.forward : Broken.backward;
    return AnimatedBuilder(
      animation: _pop,
      builder: (_, _) {
        final t = Curves.easeOutBack.transform(_pop.value.clamp(0.0, 1.0));
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // One fixed slot whose glyph swaps at the second beat: the row can
            // never end up with two arrows side by side (`>>>>`).
            Opacity(
              opacity: _pop.value.clamp(0.0, 1.0),
              child: Transform.scale(
                scale: 0.6 + 0.4 * t,
                child: Icon(
                  _stage == 0 ? single : doubled,
                  color: Colors.white,
                  size: widget.isRight ? 26 : 28,
                ),
              ),
            ),
            if (_stage == 2) ...[
              const SizedBox(width: 8),
              Opacity(
                opacity: _pop.value.clamp(0.0, 1.0),
                child: Transform.translate(
                  offset: Offset(0, (1 - _pop.value) * 6),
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
