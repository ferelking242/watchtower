import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/modules/widgets/custom_extended_image_provider.dart';
import 'package:watchtower/modules/widgets/manga_image_card_widget.dart';
import 'package:watchtower/services/watch_local_recommendations.dart';
import 'package:watchtower/utils/constant.dart';
import 'package:watchtower/utils/headers.dart';

/// Horizontal "Pour vous" shelf shown above the library grid.
///
/// The suggestions come from the library itself ([libraryRecommendations]):
/// the genres of the titles the user keeps downloaded define the taste
/// profile, and the shelf surfaces other library titles that match it. No
/// network call is involved, so the shelf works offline and reflects what the
/// user actually keeps rather than what a source promotes.
class LibraryForYouShelf extends ConsumerWidget {
  const LibraryForYouShelf({super.key, required this.itemType});

  final ItemType itemType;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recommendations = libraryRecommendations(itemType: itemType);
    if (recommendations.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              Icon(
                Icons.auto_awesome_outlined,
                size: 16,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Text(
                'Pour vous',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                'd\'après vos téléchargements',
                style: TextStyle(
                  fontSize: 11,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 196,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: recommendations.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (_, index) {
              final rec = recommendations[index];
              return _ShelfTile(rec: rec, itemType: itemType);
            },
          ),
        ),
        const SizedBox(height: 8),
        Divider(
          height: 1,
          thickness: 1,
          color: theme.colorScheme.onSurface.withValues(alpha: 0.08),
        ),
      ],
    );
  }
}

class _ShelfTile extends ConsumerWidget {
  const _ShelfTile({required this.rec, required this.itemType});

  final LocalRecommendation rec;
  final ItemType itemType;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entry = rec.manga;
    final theme = Theme.of(context);
    return SizedBox(
      width: 112,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => _open(context, ref, entry),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _cover(ref, entry),
                    if (rec.downloadedEpisodes > 0)
                      Positioned(
                        right: 4,
                        bottom: 4,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.72),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.download_rounded,
                                size: 9,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 2),
                              Text(
                                '${rec.downloadedEpisodes}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              entry.name ?? '',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.25,
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cover(WidgetRef ref, Manga entry) {
    final custom = entry.customCoverImage;
    if (custom != null) {
      return Image.memory(custom as Uint8List, fit: BoxFit.cover);
    }
    final url = entry.customCoverFromTracker ?? entry.imageUrl ?? '';
    return Image(
      fit: BoxFit.cover,
      image: CustomExtendedNetworkImageProvider(
        toImgUrl(url),
        headers: entry.hasRealProvider
            ? ref.watch(
                headersProvider(
                  source: entry.source!,
                  lang: entry.lang!,
                  sourceId: entry.sourceId,
                ),
              )
            : null,
      ),
      errorBuilder: (_, _, _) => Container(
        color: Theme.of(ref.context).colorScheme.surfaceContainerHighest,
        child: const Icon(Icons.movie_outlined, size: 22),
      ),
    );
  }

  Future<void> _open(BuildContext context, WidgetRef ref, Manga entry) async {
    if (entry.id == null) return;
    await pushToMangaReaderDetail(
      ref: ref,
      knownMangaId: entry.id,
      context: context,
      lang: entry.lang!,
      mangaM: entry,
      source: entry.source!,
      sourceId: entry.sourceId,
      itemType: itemType,
    );
  }
}
