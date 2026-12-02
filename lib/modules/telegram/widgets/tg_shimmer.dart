import 'package:flutter/material.dart';

/// Skeleton loading with a light sweeping across the placeholder shapes.
///
/// A spinner says "wait"; a skeleton says "the list is coming, here is its
/// shape". The sweep is painted over whatever the child draws, so any opaque
/// box below becomes a shimmering placeholder.
class TgShimmer extends StatefulWidget {
  const TgShimmer({super.key, required this.child});

  final Widget child;

  @override
  State<TgShimmer> createState() => _TgShimmerState();
}

class _TgShimmerState extends State<TgShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Respect "remove animations" (Android accessibility): the skeleton then
    // stays static instead of sweeping forever.
    final animate = !MediaQuery.disableAnimationsOf(context);
    if (animate && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!animate && _controller.isAnimating) {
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
    final scheme = Theme.of(context).colorScheme;
    final base = scheme.surfaceContainerHighest.withValues(alpha: 0.7);
    final highlight = Color.lerp(base, scheme.surface, 0.65)!;

    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) => ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (bounds) => LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [base, highlight, base],
          stops: const [0.3, 0.5, 0.7],
          transform: _SlidingGradient(_controller.value),
        ).createShader(bounds),
        child: child,
      ),
    );
  }
}

/// Moves the gradient window from one full width left of the box to one full
/// width right of it, so the highlight enters and leaves instead of popping.
class _SlidingGradient extends GradientTransform {
  const _SlidingGradient(this.progress);

  final double progress;

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(bounds.width * (progress * 2 - 1), 0, 0);
}

/// One rounded placeholder box.
class TgBar extends StatelessWidget {
  const TgBar({
    super.key,
    this.width,
    required this.height,
    this.radius = 8,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(radius),
    ),
  );
}

/// Shape of the channel list: account card, search field, then rows.
class TgChannelSkeleton extends StatelessWidget {
  const TgChannelSkeleton({super.key, this.rows = 7});

  final int rows;

  @override
  Widget build(BuildContext context) {
    return TgShimmer(
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(
              children: [
                const TgBar(width: 44, height: 44, radius: 22),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      TgBar(width: 160, height: 14),
                      SizedBox(height: 8),
                      TgBar(width: 100, height: 10),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: TgBar(height: 44, radius: 12),
          ),
          for (var i = 0; i < rows; i++)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: Row(
                children: [
                  const TgBar(width: 40, height: 40, radius: 20),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TgBar(width: 120 + (i % 3) * 40.0, height: 12),
                        const SizedBox(height: 8),
                        TgBar(width: 70 + (i % 2) * 30.0, height: 9),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Shape of the media list of one channel: thumbnail plus two text lines.
class TgMediaSkeleton extends StatelessWidget {
  const TgMediaSkeleton({super.key, this.rows = 8});

  final int rows;

  @override
  Widget build(BuildContext context) {
    return TgShimmer(
      child: ListView.builder(
        physics: const NeverScrollableScrollPhysics(),
        itemCount: rows,
        itemBuilder: (context, i) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              const TgBar(width: 56, height: 56, radius: 10),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TgBar(width: 180 + (i % 3) * 45.0, height: 12),
                    const SizedBox(height: 8),
                    TgBar(width: 90 + (i % 2) * 40.0, height: 9),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
