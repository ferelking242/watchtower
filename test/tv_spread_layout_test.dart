import 'package:flutter_test/flutter_test.dart';

import 'package:watchtower/modules/manga/reader/tv/tv_spread_layout.dart';
import 'package:watchtower/modules/manga/reader/u_chap_data_preload.dart';

UChapDataPreload _page(
  int index, {
  double width = 800,
  double height = 1200,
  bool transition = false,
}) {
  final page = UChapDataPreload(
    null,
    null,
    null,
    null,
    null,
    index,
    null,
    index,
    isTransitionPage: transition,
  );
  page.loadedWidth = width;
  page.loadedHeight = height;
  return page;
}

void main() {
  group('buildTvSpreadPairs', () {
    test('keeps the cover alone and then pairs pages', () {
      final pages = List.generate(6, (index) => _page(index));
      expect(buildTvSpreadPairs(pages), [
        [0],
        [1, 2],
        [3, 4],
        [5],
      ]);
    });

    test('pairs from the first page when the cover rule is off', () {
      final pages = List.generate(6, (index) => _page(index));
      expect(
        buildTvSpreadPairs(pages, coverAlone: false),
        [
          [0, 1],
          [2, 3],
          [4, 5],
        ],
      );
    });

    test('a landscape page always gets its own view', () {
      final pages = List.generate(6, (index) => _page(index));
      pages[2] = _page(2, width: 2000, height: 1000);
      expect(buildTvSpreadPairs(pages), [
        [0],
        [1],
        [2],
        [3, 4],
        [5],
      ]);
    });

    test('a transition page closes the spread', () {
      final pages = List.generate(6, (index) => _page(index));
      pages[3] = _page(3, transition: true);
      expect(buildTvSpreadPairs(pages), [
        [0],
        [1, 2],
        [3],
        [4, 5],
      ]);
    });

    test('empty chapter has no views', () {
      expect(buildTvSpreadPairs([]), isEmpty);
    });
  });

  group('tvSpreadIndexForPage', () {
    test('maps an actual page to its view', () {
      final pages = List.generate(6, (index) => _page(index));
      final pairs = buildTvSpreadPairs(pages);
      expect(tvSpreadIndexForPage(pairs, 0), 0);
      expect(tvSpreadIndexForPage(pairs, 2), 1);
      expect(tvSpreadIndexForPage(pairs, 4), 2);
      expect(tvSpreadIndexForPage(pairs, 5), 3);
    });

    test('falls back inside the pair list', () {
      expect(tvSpreadIndexForPage(const [], 7), 0);
      expect(tvSpreadIndexForPage(const [
        [0],
        [1, 2],
      ], 99), 1);
    });
  });
}
