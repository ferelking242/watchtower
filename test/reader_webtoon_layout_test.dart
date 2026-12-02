import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/models/settings.dart';
import 'package:watchtower/modules/manga/reader/image_view_webtoon.dart';

void main() {
  group('readerPageGapExtent', () {
    test('uses the configured gap in continuous readers', () {
      expect(readerPageGapExtent(showPageGaps: true), 6);
      expect(readerPageGapExtent(showPageGaps: false), 0);
    });
  });

  group('readerFitsViewportWidth', () {
    test('fills the width in both vertical continuous modes', () {
      expect(
        readerFitsViewportWidth(
          readerMode: ReaderMode.webtoon,
          isHorizontalContinuous: false,
        ),
        isTrue,
      );
      expect(
        readerFitsViewportWidth(
          readerMode: ReaderMode.verticalContinuous,
          isHorizontalContinuous: false,
        ),
        isTrue,
      );
    });

    test('leaves paged and horizontal readers at their own width', () {
      expect(
        readerFitsViewportWidth(
          readerMode: ReaderMode.vertical,
          isHorizontalContinuous: false,
        ),
        isFalse,
      );
      expect(
        readerFitsViewportWidth(
          readerMode: ReaderMode.horizontalContinuous,
          isHorizontalContinuous: true,
        ),
        isFalse,
      );
    });
  });

  group('reader defaults', () {
    test('open in vertical continuous without page gaps', () {
      final settings = Settings();
      expect(settings.defaultReaderMode, ReaderMode.verticalContinuous);
      expect(settings.showPageGaps, isFalse);
    });
  });

  group('shouldUseDoublePageLayout', () {
    test('does not pair pages in webtoon mode', () {
      expect(
        shouldUseDoublePageLayout(
          isDoublePageMode: true,
          readerMode: ReaderMode.webtoon,
          isHorizontalContinuous: false,
        ),
        isFalse,
      );
    });

    test('keeps double pages in vertical continuous mode', () {
      expect(
        shouldUseDoublePageLayout(
          isDoublePageMode: true,
          readerMode: ReaderMode.verticalContinuous,
          isHorizontalContinuous: false,
        ),
        isTrue,
      );
    });

    test('does not pair pages in horizontal continuous mode', () {
      expect(
        shouldUseDoublePageLayout(
          isDoublePageMode: true,
          readerMode: ReaderMode.horizontalContinuous,
          isHorizontalContinuous: true,
        ),
        isFalse,
      );
    });
  });
}
