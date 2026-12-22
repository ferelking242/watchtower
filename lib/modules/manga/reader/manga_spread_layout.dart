import 'package:flutter/foundation.dart';

/// One double-page spread: the page indexes rendered side by side.
///
/// [leftPage] and [rightPage] are indexes in the flat page list, or `null`
/// when that half of the spread is empty (first page shown alone, last page
/// without a partner). The reader's page-view index is [viewIndex].
@immutable
class MangaSpread {
  const MangaSpread({required this.viewIndex, this.leftPage, this.rightPage});

  final int viewIndex;
  final int? leftPage;
  final int? rightPage;

  bool get isEmpty => leftPage == null && rightPage == null;

  /// Pages in reading order (left to right on screen).
  List<int?> get pages => <int?>[leftPage, rightPage];
}

/// Number of page-view entries a chapter needs in double-page mode.
///
/// With [firstPageSolo] the cover occupies the first view alone, so the pairs
/// start at page 1 (1-2, 3-4, …). Without it the pairs start at page 0
/// (0-1, 2-3, …), which is the historical behaviour of the paged reader.
int mangaSpreadViewCount(int pageCount, {required bool firstPageSolo}) {
  if (pageCount <= 0) return 0;
  if (!firstPageSolo) return (pageCount + 1) ~/ 2;
  return 1 + pageCount ~/ 2;
}

/// Page-view index that displays [pageIndex].
int mangaSpreadViewIndexForPage(
  int pageIndex, {
  required bool firstPageSolo,
}) {
  if (pageIndex <= 0) return 0;
  if (!firstPageSolo) return pageIndex ~/ 2;
  return (pageIndex + 1) ~/ 2;
}

/// First page of the spread at [viewIndex].
int mangaSpreadFirstPage(int viewIndex, {required bool firstPageSolo}) {
  if (viewIndex <= 0) return 0;
  return firstPageSolo ? 2 * viewIndex - 1 : 2 * viewIndex;
}

/// Resolves the two pages of [viewIndex].
///
/// [rightToLeft] puts the lower page index on the right, as manga is read in
/// Japanese. A spread with only one page keeps that page on the side it would
/// occupy in reading order (right for RTL, left for LTR).
MangaSpread mangaSpreadForView(
  int viewIndex,
  int pageCount, {
  required bool firstPageSolo,
  required bool rightToLeft,
}) {
  if (pageCount <= 0 || viewIndex < 0) {
    return MangaSpread(viewIndex: viewIndex);
  }
  final first = mangaSpreadFirstPage(viewIndex, firstPageSolo: firstPageSolo);
  if (first >= pageCount) {
    return MangaSpread(viewIndex: viewIndex);
  }
  final second = first + 1;
  final hasSecond = second < pageCount;
  if (rightToLeft) {
    return MangaSpread(
      viewIndex: viewIndex,
      leftPage: hasSecond ? second : null,
      rightPage: first,
    );
  }
  return MangaSpread(
    viewIndex: viewIndex,
    leftPage: first,
    rightPage: hasSecond ? second : null,
  );
}

/// Label shown by the page indicator for [pageIndex] (an index in the flat
/// page list): `4` for a single page, `4-5` for a spread.
String mangaSpreadPageLabel(
  int pageIndex,
  int pageCount, {
  required bool firstPageSolo,
  required bool rightToLeft,
}) {
  if (pageCount <= 0) return '1';
  final clamped = pageIndex.clamp(0, pageCount - 1);
  final view = mangaSpreadViewIndexForPage(
    clamped,
    firstPageSolo: firstPageSolo,
  );
  final spread = mangaSpreadForView(
    view,
    pageCount,
    firstPageSolo: firstPageSolo,
    rightToLeft: rightToLeft,
  );
  final indexes = spread.pages.whereType<int>().toList()..sort();
  if (indexes.isEmpty) return '${clamped + 1}';
  if (indexes.length == 1) return '${indexes.first + 1}';
  return '${indexes.first + 1}-${indexes.last + 1}';
}
