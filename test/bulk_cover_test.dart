import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/eval/model/m_chapter.dart';
import 'package:watchtower/eval/model/m_manga.dart';
import 'package:watchtower/modules/media/bulk_cover.dart';

MManga _manga({
  String? imageUrl,
  String? previewUrl,
  String? link,
  List<MChapter>? chapters,
}) => MManga(
  name: 'entry',
  link: link,
  imageUrl: imageUrl,
  previewUrl: previewUrl,
  chapters: chapters,
);

void main() {
  group('absoluteCoverUrl', () {
    test('keeps an absolute http(s) url', () {
      expect(
        absoluteCoverUrl('https://cdn.test/a.jpg'),
        'https://cdn.test/a.jpg',
      );
    });

    test('repairs a protocol-relative url', () {
      expect(absoluteCoverUrl('//cdn.test/a.jpg'), 'https://cdn.test/a.jpg');
    });

    test('resolves a root-relative url against the entry link', () {
      expect(
        absoluteCoverUrl(
          '/uploads/a.jpg',
          base: 'https://site.test/manga/one',
        ),
        'https://site.test/uploads/a.jpg',
      );
    });

    test('repairs the escaped ampersand of a scraped attribute', () {
      expect(
        absoluteCoverUrl('https://cdn.test/a.jpg?w=1&amp;h=2'),
        'https://cdn.test/a.jpg?w=1&h=2',
      );
    });

    test('rejects blank and non-http values', () {
      expect(absoluteCoverUrl(null), isNull);
      expect(absoluteCoverUrl('   '), isNull);
      expect(absoluteCoverUrl('data:image/png;base64,AAAA'), isNull);
      expect(absoluteCoverUrl('/uploads/a.jpg'), isNull);
    });
  });

  group('bulkCoverUrl', () {
    test('prefers the entry image', () {
      expect(
        bulkCoverUrl(_manga(imageUrl: 'https://cdn.test/a.jpg')),
        'https://cdn.test/a.jpg',
      );
    });

    test('falls back to the preview url', () {
      expect(
        bulkCoverUrl(_manga(previewUrl: 'https://cdn.test/p.jpg')),
        'https://cdn.test/p.jpg',
      );
    });

    test('falls back to the detail cover, then to a chapter thumb', () {
      expect(
        bulkCoverUrl(
          _manga(),
          detail: _manga(imageUrl: 'https://cdn.test/detail.jpg'),
        ),
        'https://cdn.test/detail.jpg',
      );
      expect(
        bulkCoverUrl(
          _manga(),
          detail: _manga(
            chapters: [MChapter(name: 'c1', thumbnailUrl: '//cdn.test/t.jpg')],
          ),
        ),
        'https://cdn.test/t.jpg',
      );
    });

    test('resolves a relative cover from a manga entry', () {
      expect(
        bulkCoverUrl(
          _manga(imageUrl: '/covers/a.jpg', link: 'https://manga.test/series/1'),
        ),
        'https://manga.test/covers/a.jpg',
      );
    });

    test('returns null when nothing usable is published', () {
      expect(bulkCoverUrl(_manga()), isNull);
    });
  });
}
