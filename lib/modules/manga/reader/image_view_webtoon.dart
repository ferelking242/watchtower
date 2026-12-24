import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:watchtower/modules/manga/reader/tv/tv_ambient_background.dart';
import 'package:watchtower/modules/manga/reader/widgets/double_page_view.dart';
import 'package:watchtower/modules/manga/reader/image_view_vertical.dart';
import 'package:watchtower/modules/manga/reader/u_chap_data_preload.dart';
import 'package:watchtower/modules/manga/reader/widgets/transition_view_vertical.dart';
import 'package:watchtower/modules/more/settings/reader/reader_screen.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view/photo_view_gallery.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:watchtower/models/settings.dart';

/// Main widget for virtual reading that replaces ScrollablePositionedList
class ImageViewWebtoon extends StatelessWidget {
  final List<UChapDataPreload> pages;
  final ItemScrollController itemScrollController;
  final ScrollOffsetController scrollOffsetController;
  final ItemPositionsListener itemPositionsListener;
  final Axis scrollDirection;
  final double minCacheExtent;
  final int initialScrollIndex;
  final ScrollPhysics physics;
  final Function(UChapDataPreload data) onLongPressData;
  final Function(bool) onFailedToLoadImage;
  final BackgroundColor backgroundColor;
  final bool isDoublePageMode;
  final bool isHorizontalContinuous;
  final ReaderMode readerMode;
  final PhotoViewController photoViewController;
  final PhotoViewScaleStateController photoViewScaleStateController;
  final Alignment scalePosition;
  final Function(ScaleEndDetails) onScaleEnd;
  final Function(Offset) onDoubleTapDown;
  final VoidCallback onDoubleTap;
  final int webtoonSidePadding;
  final bool showPageGaps;
  final bool reverse;

  /// TV cinema builds a vertical strip even when the saved mode is paged.
  /// The strip still needs one shared page width, otherwise the cinema pages
  /// zigzag exactly like a regular vertical-continuous chapter.
  final bool forceFitWidth;

  /// TV layout: no pinch-zoom wrapper, no forced viewport width (which would
  /// upscale a 800 px strip to 1920 px and blur it), and optional ambient
  /// sides.
  final bool tvMode;
  final bool ambient;
  final int currentPageIndex;
  /// Available content width when the TV panel is visible. The strip must not
  /// be capped at the full window width or it slides under the panel.
  final double? viewportWidth;
  /// TV volume zoom applied to the strip.
  final double zoom;

  /// Called once a page has resolved its intrinsic size, so the shared strip
  /// width can be recomputed without waiting for an unrelated rebuild.
  final VoidCallback? onPageSized;

  const ImageViewWebtoon({
    super.key,
    required this.pages,
    required this.itemScrollController,
    required this.scrollOffsetController,
    required this.itemPositionsListener,
    required this.scrollDirection,
    required this.minCacheExtent,
    required this.initialScrollIndex,
    required this.physics,
    required this.onLongPressData,
    required this.onFailedToLoadImage,
    required this.backgroundColor,
    required this.isDoublePageMode,
    required this.isHorizontalContinuous,
    required this.readerMode,
    required this.photoViewController,
    required this.photoViewScaleStateController,
    required this.scalePosition,
    required this.onScaleEnd,
    required this.onDoubleTapDown,
    required this.onDoubleTap,
    this.webtoonSidePadding = 0,
    this.showPageGaps = false,
    this.reverse = false,
    this.forceFitWidth = false,
    this.tvMode = false,
    this.ambient = false,
    this.currentPageIndex = 0,
    this.viewportWidth,
    this.zoom = 1.0,
    this.onPageSized,
  });

  @override
  Widget build(BuildContext context) {
    final list = ScrollablePositionedList.separated(
      scrollDirection: scrollDirection,
      reverse: reverse,
      minCacheExtent: minCacheExtent,
      initialScrollIndex: initialScrollIndex,
      itemCount: pages.length,
      physics: physics,
      itemScrollController: itemScrollController,
      scrollOffsetController: scrollOffsetController,
      itemPositionsListener: itemPositionsListener,
      itemBuilder: (context, index) => _buildItem(context, index),
      separatorBuilder: _buildSeparator,
    );

    if (tvMode) {
      final index = pages.isEmpty
          ? 0
          : currentPageIndex.clamp(0, pages.length - 1).toInt();
      final content = zoom == 1.0
          ? list
          : ClipRect(
              child: Transform.scale(
                scale: zoom,
                alignment: Alignment.center,
                child: list,
              ),
            );
      if (!ambient) return content;
      return Stack(
        fit: StackFit.expand,
        children: [
          TvAmbientBackground(
            page: pages.isEmpty ? null : pages[index],
            backgroundColor: backgroundColor,
          ),
          content,
        ],
      );
    }

    return PhotoViewGallery.builder(
      itemCount: 1,
      builder: (_, _) => PhotoViewGalleryPageOptions.customChild(
        controller: photoViewController,
        scaleStateController: photoViewScaleStateController,
        basePosition: scalePosition,
        onScaleEnd: (context, details, controllerValue) => onScaleEnd(details),
        child: list,
      ),
    );
  }

  Widget _buildItem(BuildContext context, int index) {
    if (shouldUseDoublePageLayout(
      isDoublePageMode: isDoublePageMode,
      readerMode: readerMode,
      isHorizontalContinuous: isHorizontalContinuous,
    )) {
      return _buildDoublePageItem(context, index);
    } else {
      return _buildSinglePageItem(context, index);
    }
  }

  Widget _buildSinglePageItem(BuildContext context, int index) {
    final currentPage = pages[index];
    final double sidePad = !tvMode && webtoonSidePadding > 0
        ? MediaQuery.of(context).size.width * webtoonSidePadding / 100
        : 0;
    final stripWidth = tvMode && forceFitWidth
        ? _tvStripWidth(context)
        : null;

    if (currentPage.isTransitionPage) {
      return GestureDetector(
        behavior: HitTestBehavior.translucent,
        onDoubleTapDown: (details) => onDoubleTapDown(details.globalPosition),
        onDoubleTap: onDoubleTap,
        child: TransitionViewVertical(data: currentPage),
      );
    }

    Widget image = ImageViewVertical(
      data: currentPage,
      failedToLoadImage: onFailedToLoadImage,
      onLongPressData: onLongPressData,
      isHorizontal: isHorizontalContinuous,
      fitWidth:
          forceFitWidth ||
          (tvMode
              ? false
              : readerFitsViewportWidth(
                  readerMode: readerMode,
                  isHorizontalContinuous: isHorizontalContinuous,
                )),
      widthOverride: stripWidth,
      onPageSized: onPageSized,
    );

    if (tvMode && !isHorizontalContinuous) {
      image = Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: stripWidth ??
                viewportWidth ??
                MediaQuery.sizeOf(context).width,
          ),
          child: image,
        ),
      );
    }

    return Padding(
      padding: isHorizontalContinuous
          ? EdgeInsets.zero
          : EdgeInsets.symmetric(horizontal: sidePad),
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onDoubleTapDown: (details) => onDoubleTapDown(details.globalPosition),
        onDoubleTap: onDoubleTap,
        child: image,
      ),
    );
  }

  /// One shared width for every cinema page. Using the largest intrinsic
  /// width (capped at the viewport) keeps pages aligned without magnifying a
  /// strip whose source is narrower than the TV screen.
  double? _tvStripWidth(BuildContext context) {
    final currentIndex = pages.isEmpty
        ? 0
        : currentPageIndex.clamp(0, pages.length - 1).toInt();
    final chapterId = pages.isEmpty
        ? null
        : pages[currentIndex].chapter?.id ??
              pages
                  .where((page) => !page.isTransitionPage)
                  .map((page) => page.chapter?.id)
                  .whereType<int>()
                  .firstOrNull;
    final widths = pages
        .where(
          (page) =>
              !page.isTransitionPage &&
              (chapterId == null || page.chapter?.id == chapterId),
        )
        .map((page) => page.intrinsicWidth)
        .whereType<double>()
        .where((width) => width > 0)
        .toList(growable: false);
    final available = viewportWidth ?? MediaQuery.sizeOf(context).width;
    // A webtoon source is usually ~720-800 px wide. Letting the TV viewport
    // (often 960+ logical px) stretch it is what made the strip look zoomed
    // and blurry on first open. Cap the shared width and let it grow only to
    // the source's real size.
    final cap = math.min(available, 800.0);
    if (widths.isEmpty) return cap;
    final widest = widths.reduce(math.max);
    return widest.clamp(0, cap).toDouble();
  }

  Widget _buildDoublePageItem(BuildContext context, int index) {
    final pageLength = pages.length;
    if (index >= pageLength) {
      return const SizedBox.shrink();
    }

    final int index1 = index * 2 - 1;
    final int index2 = index1 + 1;

    final List<UChapDataPreload?> datas = index == 0
        ? [pages[0], null]
        : [
            index1 < pageLength ? pages[index1] : null,
            index2 < pageLength ? pages[index2] : null,
          ];

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onDoubleTapDown: (details) => onDoubleTapDown(details.globalPosition),
      onDoubleTap: onDoubleTap,
      child: DoublePageView.vertical(
        pages: datas,
        backgroundColor: backgroundColor,
        onFailedToLoadImage: onFailedToLoadImage,
        onLongPressData: onLongPressData,
      ),
    );
  }

  Widget _buildSeparator(BuildContext context, int index) {
    final gap = readerPageGapExtent(showPageGaps: showPageGaps);
    if (gap == 0) {
      return const SizedBox.shrink();
    }

    // Use the *resolved* background: with "Automatique" the raw setting is
    // null, and a null-coloured Divider falls back to the theme divider colour,
    // drawing a visible line between two otherwise joined pages.
    final seam = resolvedReaderBackground(backgroundColor, context);
    if (isHorizontalContinuous) {
      return VerticalDivider(color: seam, width: gap);
    } else {
      return Divider(color: seam, height: gap);
    }
  }
}

/// A vertical strip is one column of panels, so every page must share the same
/// left and right edges. A page left at its natural width is centred on its
/// own, which misaligns it against the next page (the strip visibly zigzags).
/// Both vertical continuous modes therefore fill the viewport width.
@visibleForTesting
bool readerFitsViewportWidth({
  required ReaderMode readerMode,
  required bool isHorizontalContinuous,
}) {
  return !isHorizontalContinuous &&
      (readerMode == ReaderMode.webtoon ||
          readerMode == ReaderMode.verticalContinuous);
}

/// The page-gap preference applies to Webtoon pages as well as other
/// continuous modes. A zero extent means the pages touch.
@visibleForTesting
double readerPageGapExtent({required bool showPageGaps}) {
  return showPageGaps ? 6 : 0;
}

/// Webtoon chapters are already a continuous strip; a saved manga double-page
/// preference must not merge adjacent webtoon images into paired items.
@visibleForTesting
bool shouldUseDoublePageLayout({
  required bool isDoublePageMode,
  required ReaderMode readerMode,
  required bool isHorizontalContinuous,
}) {
  return isDoublePageMode &&
      readerMode != ReaderMode.webtoon &&
      !isHorizontalContinuous;
}
