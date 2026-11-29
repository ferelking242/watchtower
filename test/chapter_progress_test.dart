import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/utils/chapter_progress.dart';

void main() {
  group('ChapterProgress.parse', () {
    test('reads a manga page number', () {
      final progress = ChapterProgress.parse('12', ItemType.manga);
      expect(progress, isA<ChapterPageProgress>());
      expect((progress as ChapterPageProgress).page, 12);
    });

    test('drops page 1 and the mark-as-read sentinel', () {
      expect(ChapterProgress.parse('1', ItemType.manga), isNull);
      expect(ChapterProgress.parse('0', ItemType.manga), isNull);
    });

    test('reads a novel fraction', () {
      final progress = ChapterProgress.parse('0.35', ItemType.novel);
      expect(progress, isA<ChapterFractionProgress>());
      expect((progress as ChapterFractionProgress).fraction, closeTo(0.35, 1e-9));
    });

    test('drops a finished or unstarted novel', () {
      expect(ChapterProgress.parse('1.0', ItemType.novel), isNull);
      expect(ChapterProgress.parse('0.0', ItemType.novel), isNull);
    });

    test('reads an anime position in milliseconds', () {
      final progress = ChapterProgress.parse('754000', ItemType.anime);
      expect(progress, isA<ChapterPositionProgress>());
      expect(
        (progress as ChapterPositionProgress).position,
        const Duration(minutes: 12, seconds: 34),
      );
    });

    test('ignores empty and non-numeric values', () {
      for (final type in ItemType.values) {
        expect(ChapterProgress.parse(null, type), isNull);
        expect(ChapterProgress.parse('', type), isNull);
        expect(ChapterProgress.parse('  ', type), isNull);
        expect(ChapterProgress.parse('2 jours', type), isNull);
      }
    });
  });
}
