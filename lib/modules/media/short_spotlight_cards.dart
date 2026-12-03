import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'content_cards.dart';

/// Vertical short-drama spotlight.
///
/// Three portrait posters are visible at once: the active one sits centred at
/// full size while its neighbours peek from each edge, scaled down and pushed
/// back. Dragging pages animates every card on the same curve, so the row
/// reads as one strip sliding under the finger instead of a page snapping.
class ShortSpotlightCarousel extends StatefulWidget {
  const ShortSpotlightCarousel({
    required this.items,
    required this.onOpen,
    this.height,
    super.key,
  });

  final List<ContentItem> items;
  final ValueChanged<int> onOpen;

  /// Height of the poster itself. When null the card keeps a 3:4 portrait
  /// ratio derived from the available width.
  final double? height;

  @override
  State<ShortSpotlightCarousel> createState() => _ShortSpotlightCarouselState();
}

class _ShortSpotlightCarouselState extends State<ShortSpotlightCarousel> {
  static const _viewportFraction = .62;
  static const _maxCardWidth = 420.0;

  late final PageController _controller;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _controller = PageController(viewportFraction: _viewportFraction);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final visible = widget.items.take(12).toList(growable: false);
    if (visible.isEmpty) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final current = visible[_index.clamp(0, visible.length - 1)];

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final cardWidth = math.min(width * _viewportFraction, _maxCardWidth);
        final cardHeight = widget.height ?? cardWidth * 1.45;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: cardHeight,
              child: PageView.builder(
                controller: _controller,
                padEnds: true,
                clipBehavior: Clip.none,
                itemCount: visible.length,
                onPageChanged: (index) => setState(() => _index = index),
                itemBuilder: (context, index) {
                  return AnimatedBuilder(
                    animation: _controller,
                    builder: (context, child) {
                      final page =
                          _controller.hasClients &&
                              _controller.position.haveDimensions
                          ? (_controller.page ??
                                _controller.initialPage.toDouble())
                          : _index.toDouble();
                      final offset = (index - page).clamp(-1.0, 1.0);
                      final distance = offset.abs();
                      return Transform.translate(
                        offset: Offset(0, 10 * distance),
                        child: Transform.rotate(
                          angle: offset * .035,
                          child: Transform.scale(
                            scale: 1 - .12 * distance,
                            child: Opacity(
                              opacity: 1 - .4 * distance,
                              child: child,
                            ),
                          ),
                        ),
                      );
                    },
                    child: Center(
                      child: SizedBox(
                        width: cardWidth,
                        height: cardHeight,
                        child: _ShortSpotlightPoster(
                          item: visible[index],
                          onTap: () {
                            if (index == _index) {
                              widget.onOpen(index);
                            } else {
                              _controller.animateToPage(
                                index,
                                duration: const Duration(milliseconds: 320),
                                curve: Curves.easeOutCubic,
                              );
                            }
                          },
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 14),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: _ShortSpotlightCaption(
                key: ValueKey(current.key),
                item: current,
                color: cs,
              ),
            ),
            if (visible.length > 1) ...[
              const SizedBox(height: 12),
              _ShortSpotlightDots(
                count: visible.length,
                index: _index,
                color: cs,
              ),
            ],
          ],
        );
      },
    );
  }
}

class _ShortSpotlightPoster extends StatelessWidget {
  const _ShortSpotlightPoster({required this.item, required this.onTap});

  final ContentItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: .45),
              blurRadius: 24,
              offset: const Offset(0, 14),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(26),
          child: Stack(
            fit: StackFit.expand,
            children: [
              ContentImage(
                url: item.backdropUrl ?? item.posterUrl,
                radius: 0,
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0, .55, 1],
                    colors: [
                      Color(0x33000000),
                      Color(0x00000000),
                      Color(0xB3000000),
                    ],
                  ),
                ),
              ),
              Center(
                child: Container(
                  height: 58,
                  width: 58,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .94),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: .35),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.play_arrow_rounded,
                    size: 34,
                    color: Colors.black,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ShortSpotlightCaption extends StatelessWidget {
  const _ShortSpotlightCaption({
    required this.item,
    required this.color,
    super.key,
  });

  final ContentItem item;
  final ColorScheme color;

  @override
  Widget build(BuildContext context) {
    final kind = item.badge?.trim();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (kind != null && kind.isNotEmpty) ...[
            Text(
              kind.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color.onSurfaceVariant,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.6,
              ),
            ),
            const SizedBox(height: 6),
          ],
          Text(
            item.title,
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color.onSurface,
              fontSize: 23,
              height: 1.15,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

class _ShortSpotlightDots extends StatelessWidget {
  const _ShortSpotlightDots({
    required this.count,
    required this.index,
    required this.color,
  });

  final int count;
  final int index;
  final ColorScheme color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            height: 5,
            width: i == index ? 22 : 6,
            decoration: BoxDecoration(
              color: i == index
                  ? color.onSurface
                  : color.onSurfaceVariant.withValues(alpha: .35),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
      ],
    );
  }
}
