import 'package:flutter/foundation.dart';

import 'package:watchtower/modules/manga/reader/u_chap_data_preload.dart';

/// Groups chapter pages into the views a TV shows at once.
///
/// A view holds one or two page indices. Page 0 is the cover and stays alone,
/// a landscape scan stays alone, and a transition page always closes the
/// current spread so the "next chapter" card never sits next to a page.
List<List<int>> buildTvSpreadPairs(
  List<UChapDataPreload> pages, {
  bool coverAlone = true,
  bool wideAlone = true,
}) {
  final pairs = <List<int>>[];
  if (pages.isEmpty) return pairs;

  var index = 0;
  if (coverAlone && pages.length > 1) {
    pairs.add(const [0]);
    index = 1;
  }

  while (index < pages.length) {
    final page = pages[index];
    if (page.isTransitionPage || (wideAlone && isTvWidePage(page))) {
      pairs.add([index]);
      index++;
      continue;
    }

    if (index + 1 < pages.length) {
      final next = pages[index + 1];
      if (!next.isTransitionPage && !(wideAlone && isTvWidePage(next))) {
        pairs.add([index, index + 1]);
        index += 2;
        continue;
      }
    }

    pairs.add([index]);
    index++;
  }

  return pairs;
}

/// A landscape page (a double-page scan) cannot share a view with a portrait
/// one: squeezed in half a screen it becomes unreadable.
@visibleForTesting
bool isTvWidePage(UChapDataPreload page) {
  final width = page.loadedWidth;
  final height = page.loadedHeight;
  if (width == null || height == null || height <= 0) return false;
  return width / height > 1.08;
}

/// Index of the view that contains [actualPage], or a best-effort fallback.
int tvSpreadIndexForPage(List<List<int>> pairs, int actualPage) {
  if (pairs.isEmpty) return 0;
  for (var i = 0; i < pairs.length; i++) {
    if (pairs[i].contains(actualPage)) return i;
  }
  return (actualPage ~/ 2).clamp(0, pairs.length - 1);
}
