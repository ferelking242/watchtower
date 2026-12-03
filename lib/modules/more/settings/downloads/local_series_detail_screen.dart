import 'package:flutter/material.dart';

import 'package:watchtower/local_indexer/metadata/local_media_metadata.dart';
import 'package:watchtower/local_indexer/models/local_indexed_item.dart';
import 'package:watchtower/local_indexer/models/local_work.dart';
import 'package:watchtower/modules/home/services/tmdb_discovery_service.dart';
import 'package:watchtower/modules/media/tmdb_media_detail_screen.dart';

/// Opens the same full detail page used by Discovery for a local work.
///
/// Works for both films and series: the page is seeded with the catalogue
/// match when one exists, fetches TMDB details (overview, cast,
/// recommendations) when the match is a TMDB id, and falls back to the local
/// record otherwise. Its episode tab is fed by the indexed files, so playback
/// never depends on the network.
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

    // Keep the exact title the Smart Library card shows. Using the catalogue
    // title here made the page and the player disagree with the card for the
    // same work.
    final title = work.title.trim().isNotEmpty
        ? work.title
        : (metadata?.title.trim().isNotEmpty ?? false)
        ? metadata!.title.trim()
        : work.title;
    final isSeries = work.isSeries;
    final media = TmdbMedia(
      id: metadata?.externalId ?? work.canonicalKey.hashCode,
      mediaType: isSeries ? 'tv' : 'movie',
      titleEn: title,
      titleFr: title,
      posterPath: metadata?.posterUrl,
      overview: metadata?.overview,
      firstAirDate: metadata?.year?.toString(),
      releaseDate: metadata?.year?.toString(),
      originalTitle: title,
    );

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TmdbMediaDetailScreen(
          media: media,
          localWork: work,
          localMetadata: metadata,
          catalogueDetails:
              metadata?.provider == 'tmdb' && metadata!.externalId > 0,
          onPlayLocal: (item) => onPlay(work, item),
        ),
      ),
    );
  }
}
