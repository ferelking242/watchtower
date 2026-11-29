import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:watchtower/modules/music/design/music_design.dart';

/// Motion vocabulary for the music surfaces: three durations, two curves and
/// the three gestures the reference app leans on (press-to-shrink, staggered
/// entrance, bar meter).
class MusicMotion {
  const MusicMotion._();

  static const fast = Duration(milliseconds: 140);
  static const normal = Duration(milliseconds: 240);
  static const slow = Duration(milliseconds: 420);

  /// Decelerating curve for anything that moves into place.
  static const emphasized = Curves.easeOutCubic;

  /// Slight overshoot, for play/pause and heart toggles.
  static const spring = Cubic(0.2, 0.9, 0.1, 1.06);
}

/// Hero tag shared by the mini player, the player and the artwork previews.
String musicArtworkHeroTag(String? trackId) => 'music-artwork-${trackId ?? 'none'}';

/// Shrinks its child while pressed. Used instead of `InkWell` because the
/// surfaces here are artwork and gradients, where ripples read as noise.
class PressableScale extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double pressedScale;

  const PressableScale({
    super.key,
    required this.child,
    this.onTap,
    this.pressedScale = 0.96,
  });

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _pressed = false;

  void _set(bool value) {
    if (widget.onTap == null || _pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed ? widget.pressedScale : 1,
        duration: MusicMotion.fast,
        curve: MusicMotion.emphasized,
        child: widget.child,
      ),
    );
  }
}

/// Fades and lifts its child into place, delayed by its position in a list.
///
/// The delay is capped so a long playlist does not spend a second animating
/// rows that are still below the fold.
class StaggeredEntrance extends StatefulWidget {
  final Widget child;
  final int index;
  final Duration step;
  final double offset;

  const StaggeredEntrance({
    super.key,
    required this.child,
    required this.index,
    this.step = const Duration(milliseconds: 28),
    this.offset = 12,
  });

  @override
  State<StaggeredEntrance> createState() => _StaggeredEntranceState();
}

class _StaggeredEntranceState extends State<StaggeredEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: MusicMotion.slow,
  );
  late final Animation<double> _curve = CurvedAnimation(
    parent: _controller,
    curve: MusicMotion.emphasized,
  );
  bool _scheduled = false;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  void _schedule() {
    if (_scheduled) return;
    _scheduled = true;
    final delay = widget.step * math.min(widget.index, 8);
    Future<void>.delayed(delay, () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _curve,
      builder: (context, child) {
        return Opacity(
          opacity: _curve.value,
          child: Transform.translate(
            offset: Offset(0, widget.offset * (1 - _curve.value)),
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// Three bars that bounce while [playing] and freeze at rest.
class EqualizerBars extends StatefulWidget {
  final bool playing;
  final Color? color;
  final double height;
  final double barWidth;

  const EqualizerBars({
    super.key,
    required this.playing,
    this.color,
    this.height = 14,
    this.barWidth = 2.5,
  });

  @override
  State<EqualizerBars> createState() => _EqualizerBarsState();
}

class _EqualizerBarsState extends State<EqualizerBars>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    if (widget.playing) _controller.repeat();
  }

  @override
  void didUpdateWidget(EqualizerBars oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.playing && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.playing && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? MusicColors.accent;
    return SizedBox(
      height: widget.height,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: List.generate(3, (i) {
              // Quarter-bar at rest keeps the meter legible while paused.
              final phase = _controller.value * 2 * math.pi + i * 0.9;
              final level = widget.playing ? (math.sin(phase) + 1) / 2 : 0.25;
              return Padding(
                padding: EdgeInsets.only(left: i == 0 ? 0 : widget.barWidth),
                child: Container(
                  width: widget.barWidth,
                  height: widget.height * (0.3 + 0.7 * level),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(widget.barWidth),
                  ),
                ),
              );
            }),
          );
        },
      ),
    );
  }
}

/// Pill-shaped filter/segment used across the music module.
class MusicPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;

  const MusicPill({
    super.key,
    required this.label,
    this.selected = false,
    this.onTap,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final foreground = selected ? scheme.onPrimary : scheme.onSurface;
    return Material(
      color: selected ? MusicColors.accent : MusicColors.hairline,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: MusicSpace.lg,
            vertical: MusicSpace.sm,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: MusicSizes.iconSmall, color: foreground),
                const SizedBox(width: MusicSpace.xs + 2),
              ],
              Text(
                label,
                style: MusicType.label.copyWith(
                  color: foreground,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
