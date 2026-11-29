import 'package:flutter/material.dart';

import 'package:watchtower/modules/media/app_ui_components.dart';

/// Placeholders that reserve exactly the box the real section will occupy.
///
/// Every skeleton here reuses the geometry of the widget it stands for
/// (`MediaPosterRail`, `MediaGridSection`, `MediaBannerRail`…). A generic
/// shimmer with its own height made the feed jump by 30–60 px the moment a
/// section arrived, which read as "the page reloaded". If the real widget's
/// metrics change, change them here in the same commit.
class MediaPosterRailSkeleton extends StatelessWidget {
  const MediaPosterRailSkeleton({
    required this.title,
    this.itemCount = 6,
    this.onSeeAll,
    super.key,
  });

  final String title;
  final int itemCount;
  final bool? onSeeAll;

  @override
  Widget build(BuildContext context) {
    final cardWidth = AppUI.horizontalCardWidth(context);
    return Column(
      children: [
        AppSectionHeader(
          title: title,
          actionLabel: (onSeeAll ?? false) ? ' ' : null,
        ),
        SizedBox(
          width: double.infinity,
          height: cardWidth * 1.5 + 62,
          child: ListView.separated(
            physics: const NeverScrollableScrollPhysics(),
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: AppUI.pagePadding(context)),
            itemCount: itemCount,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (_, _) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: SizedBox(
                width: cardWidth,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AspectRatio(
                      aspectRatio: AppUI.posterAspectRatio,
                      child: AppShimmerBlock(radius: AppUI.cardRadius),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: cardWidth * .82,
                      height: 13,
                      child: const AppShimmerBlock(radius: 6),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      width: cardWidth * .55,
                      height: 11,
                      child: const AppShimmerBlock(radius: 6),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Mirrors `MediaRankedRail` (a fixed 208 px row of rank cards).
class MediaRankedRailSkeleton extends StatelessWidget {
  const MediaRankedRailSkeleton({required this.title, super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSectionHeader(title: title),
        SizedBox(
          height: 208,
          child: ListView.separated(
            physics: const NeverScrollableScrollPhysics(),
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: AppUI.pagePadding(context)),
            itemCount: 6,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, _) => SizedBox(
              width: 132,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: AspectRatio(
                  aspectRatio: AppUI.posterAspectRatio,
                  child: AppShimmerBlock(radius: AppUI.cardRadius),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Mirrors `MediaLandscapeRail`: 238 px cards, `height` is the floor and the
/// row grows to fit a 16:9 card plus its text block.
class MediaLandscapeRailSkeleton extends StatelessWidget {
  const MediaLandscapeRailSkeleton({required this.title, super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    const width = 238.0;
    // Worst case reserve (title + description + rating) so the placeholder is
    // never shorter than the real row.
    final height = width * 9 / 16 + 65;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSectionHeader(title: title),
        SizedBox(
          height: height < 184 ? 184 : height,
          child: ListView.separated(
            physics: const NeverScrollableScrollPhysics(),
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: AppUI.pagePadding(context)),
            itemCount: 5,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (_, _) => SizedBox(
              width: width,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AspectRatio(
                    aspectRatio: 16 / 9,
                    child: AppShimmerBlock(radius: AppUI.cardRadius),
                  ),
                  const SizedBox(height: 8),
                  const SizedBox(
                    width: double.infinity,
                    height: 13,
                    child: AppShimmerBlock(radius: 6),
                  ),
                  const SizedBox(height: 6),
                  const SizedBox(
                    width: 96,
                    height: 11,
                    child: AppShimmerBlock(radius: 6),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Mirrors `MediaBannerRail`: a 2.05 banner plus the 58 px thumbnail strip.
class MediaBannerRailSkeleton extends StatelessWidget {
  const MediaBannerRailSkeleton({required this.title, super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    final padding = AppUI.pagePadding(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSectionHeader(title: title),
        Padding(
          padding: EdgeInsets.fromLTRB(padding, 0, padding, 10),
          child: AspectRatio(
            aspectRatio: 2.05,
            child: AppShimmerBlock(radius: 18),
          ),
        ),
        SizedBox(
          height: 58,
          child: ListView.separated(
            physics: const NeverScrollableScrollPhysics(),
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: padding),
            itemCount: 5,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, _) => SizedBox(
              width: 84,
              child: AppShimmerBlock(radius: 10),
            ),
          ),
        ),
      ],
    );
  }
}

/// Mirrors `MediaHeroCarousel`'s height so the first section never shifts.
class MediaHeroSkeleton extends StatelessWidget {
  const MediaHeroSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final height = (MediaQuery.sizeOf(context).height * .56).clamp(480.0, 590.0);
    return SizedBox(
      width: double.infinity,
      height: height,
      child: const AppShimmerBlock(radius: 0),
    );
  }
}

/// Mirrors `MediaGridSection`, including its adaptive column count, so the
/// placeholder cells line up with the real poster cells.
class MediaGridSectionSkeleton extends StatelessWidget {
  const MediaGridSectionSkeleton({
    required this.title,
    this.columns,
    this.rows,
    this.scrollDirection,
    this.cardStyle,
    this.cardWidth,
    this.mainAxisSpacing,
    this.crossAxisSpacing,
    super.key,
  });

  final String title;
  final int? columns;
  final int? rows;
  final String? scrollDirection;
  final String? cardStyle;
  final double? cardWidth;
  final double? mainAxisSpacing;
  final double? crossAxisSpacing;

  @override
  Widget build(BuildContext context) {
    final columnCount = (columns ?? 3).clamp(2, 5).toInt();
    final rowCount = (rows ?? 2).clamp(1, 4).toInt();
    final horizontal = scrollDirection == 'horizontal';
    final isTagGrid = cardStyle == 'tag';
    final isLandscapeGrid = cardStyle == 'landscape';
    final rowSpacing = mainAxisSpacing ?? (isTagGrid ? 10.0 : 16);
    final childAspectRatio = isLandscapeGrid
        ? 1.25
        : cardWidth == null
        ? .5
        : .52;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSectionHeader(title: title),
        LayoutBuilder(
          builder: (context, constraints) {
            final horizontalPadding = AppUI.pagePadding(context);
            final effectiveCrossAxisSpacing = crossAxisSpacing ?? 12.0;
            final effectiveCardWidth = cardWidth ?? 132.0;
            final effectiveColumnCount = horizontal
                ? columnCount
                : _adaptiveColumns(
                    availableWidth: constraints.maxWidth,
                    horizontalPadding: horizontalPadding,
                    spacing: effectiveCrossAxisSpacing,
                    requested: columnCount,
                    maxCellWidth: isTagGrid
                        ? 220.0
                        : isLandscapeGrid
                        ? 260.0
                        : 170.0,
                  );
            final cellWidth = horizontal
                ? effectiveCardWidth
                : ((constraints.maxWidth -
                              horizontalPadding * 2 -
                              effectiveCrossAxisSpacing *
                                  (effectiveColumnCount - 1)) /
                          effectiveColumnCount)
                      .clamp(1.0, double.infinity)
                      .toDouble();
            final cellHeight = horizontal
                ? 166.0
                : isTagGrid
                ? 72.0
                : cellWidth / childAspectRatio;
            final gridHeight =
                rowCount * cellHeight + (rowCount - 1) * rowSpacing;

            return SizedBox(
              height: gridHeight,
              child: GridView.builder(
                padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
                scrollDirection: horizontal ? Axis.horizontal : Axis.vertical,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: horizontal
                    ? rowCount * 4
                    : effectiveColumnCount * rowCount,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: horizontal ? rowCount : effectiveColumnCount,
                  mainAxisExtent: horizontal
                      ? effectiveCardWidth
                      : isTagGrid
                      ? 72
                      : null,
                  mainAxisSpacing: rowSpacing,
                  crossAxisSpacing: effectiveCrossAxisSpacing,
                  childAspectRatio: childAspectRatio,
                ),
                itemBuilder: (_, _) => isTagGrid
                    ? const AppShimmerBlock(radius: 12)
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AspectRatio(
                            aspectRatio: isLandscapeGrid
                                ? 16 / 9
                                : AppUI.posterAspectRatio,
                            child: AppShimmerBlock(radius: AppUI.cardRadius),
                          ),
                          const SizedBox(height: 10),
                          const SizedBox(
                            width: double.infinity,
                            height: 13,
                            child: AppShimmerBlock(radius: 6),
                          ),
                          const SizedBox(height: 6),
                          const SizedBox(
                            width: 54,
                            height: 11,
                            child: AppShimmerBlock(radius: 6),
                          ),
                        ],
                      ),
              ),
            );
          },
        ),
      ],
    );
  }
}

int _adaptiveColumns({
  required double availableWidth,
  required double horizontalPadding,
  required double spacing,
  required int requested,
  required double maxCellWidth,
}) {
  final usable = availableWidth - horizontalPadding * 2;
  if (usable <= 0) return requested;
  final fit = ((usable + spacing) / (maxCellWidth + spacing)).floor();
  return fit <= requested ? requested : fit.clamp(requested, 12);
}
