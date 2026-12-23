import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/modules/manga/reader/tv/tv_reader_mode.dart';
import 'package:watchtower/modules/manga/reader/tv/tv_reader_prefs.dart';

void main() {
  group('detectTvReaderMode', () {
    test('a 128-page portrait chapter is a webtoon strip', () {
      final mode = detectTvReaderMode(
        pageCount: 128,
        pageAspects: List<double>.filled(12, 1.5),
      );
      expect(mode, TvReaderMode.cinema);
    });

    test('a short portrait manga chapter stays a spread', () {
      final mode = detectTvReaderMode(
        pageCount: 18,
        pageAspects: List<double>.filled(12, 1.45),
      );
      expect(mode, TvReaderMode.spread);
    });

    test('a very tall short strip is still a webtoon', () {
      final mode = detectTvReaderMode(
        pageCount: 8,
        pageAspects: List<double>.filled(6, 3.2),
      );
      expect(mode, TvReaderMode.cinema);
    });

    test('a wide/landscape sample is never a webtoon', () {
      final mode = detectTvReaderMode(
        pageCount: 128,
        pageAspects: const [1.5, 0.8, 1.4, 1.5],
      );
      expect(mode, TvReaderMode.spread);
    });

    test('missing dimensions do not force cinema', () {
      final mode = detectTvReaderMode(
        pageCount: 128,
        pageAspects: const [1.5],
      );
      expect(mode, TvReaderMode.spread);
    });
  });
}
