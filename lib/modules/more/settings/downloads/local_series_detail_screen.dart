import 'package:flutter/material.dart';

import 'package:watchtower/local_indexer/metadata/local_media_metadata.dart';
import 'package:watchtower/local_indexer/models/local_indexed_item.dart';
import 'package:watchtower/local_indexer/models/local_work.dart';
import 'package:watchtower/modules/home/services/tmdb_discovery_service.dart';
import 'package:watchtower/modules/media/tmdb_media_detail_screen.dart';

/// Opens the same full detail page used by Discovery for a local series.
///
/// The page is seeded with the catalogue match when one exists; otherwise it
/// falls back to the local title. Its episode tab is fed by the indexed files,
/// so playback never depends on TMDB.
class LocalSeriesDetailScreen {
  LocalSeriesDetailScreen._();

  static Future<void> open(
    BuildContext context,
    LocalWork work, {
    required void Function(LocalWork work, LocalIndexedItem item) onPlay,
  }) async {
    final metadata = work.files.isEmpty
        ? null
        : await LocalMediaMetadataStore.instance.get(work.files.first);
    if (!context.mounted) return;

    final catalogue = metadata?.title.trim();
    final title = catalogue != null && catalogue.isNotEmpty
        ? catalogue
        : work.title;
    final media = TmdbMedia(
      id: metadata?.externalId ?? work.canonicalKey.hashCode,
      mediaType: 'tv',
      titleEn: title,
      titleFr: title,
      posterPath: metadata?.posterUrl,
      overview: metadata?.overview,
      firstAirDate: metadata?.year?.toString(),
      originalTitle: title,
    );

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TmdbMediaDetailScreen(
          media: media,
          localWork: work,
          onPlayLocal: (item) => onPlay(work, item),
        ),
      ),
    );
  }
}
