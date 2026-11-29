import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/services/download_series_metadata.dart';

void main() {
  test('sidecar keeps cover bytes and restores the real extension', () {
    final cover = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4]);
    final source = Manga(
      source: 'watchx',
      author: 'A',
      artist: 'B',
      genre: const ['action'],
      imageUrl: 'https://cdn.example/poster.jpg',
      lang: 'en',
      link: 'https://watchx.example/series/1',
      name: 'Series',
      status: Status.ongoing,
      description: 'Desc',
      sourceId: 7,
      itemType: ItemType.anime,
      customCoverImage: cover,
    );

    final json = SeriesMetadata.fromManga(source).toJson();
    final restored = SeriesMetadata.fromJson(json);
    expect(restored.coverBytes, cover);
    expect(restored.source, 'watchx');
    expect(restored.sourceId, 7);

    final local = Manga(
      source: 'local',
      author: '',
      artist: '',
      genre: const [],
      imageUrl: '',
      lang: '',
      link: '/download/Series',
      name: 'Series',
      status: Status.unknown,
      description: '',
      sourceId: null,
      itemType: ItemType.anime,
      isLocalArchive: true,
    );
    restored.applyTo(local, keepLink: true);

    expect(local.source, 'watchx');
    expect(local.sourceId, 7);
    expect(local.lang, 'en');
    expect(local.customCoverImage, cover);
    expect(local.imageUrl, 'https://cdn.example/poster.jpg');
    expect(local.link, '/download/Series');
    expect(local.hasRealProvider, isTrue);
  });
}
