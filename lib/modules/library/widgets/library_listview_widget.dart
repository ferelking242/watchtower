import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:watchtower/modules/library/providers/library_filter_provider.dart';
import 'package:watchtower/modules/library/providers/library_state_provider.dart';
import 'package:watchtower/modules/library/providers/source_status_provider.dart';
import 'package:watchtower/modules/more/settings/library/providers/library_settings_provider.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/modules/manga/detail/providers/state_providers.dart';
import 'package:watchtower/modules/widgets/custom_extended_image_provider.dart';
import 'package:watchtower/utils/extensions/build_context_extensions.dart';
import 'package:watchtower/utils/constant.dart';
import 'package:watchtower/utils/extensions/others.dart';
import 'package:watchtower/utils/headers.dart';
import 'package:watchtower/modules/widgets/listview_widget.dart';
import 'package:watchtower/modules/library/widgets/library_swipe_wrapper.dart';
import 'package:watchtower/modules/library/widgets/continue_reading_button.dart';
import 'package:watchtower/modules/widgets/manga_image_card_widget.dart';
import 'package:watchtower/modules/widgets/cover_view_widget.dart';
import 'package:watchtower/modules/plugin/nfile/core/icon_fonts/broken_icons.dart';

class LibraryListViewWidget extends ConsumerWidget {
  final List<Manga> entriesManga;
  final bool language;
  final bool downloadedChapter;
  final List<int> mangaIdsList;
  final bool continueReaderBtn;
  final bool localSource;
  const LibraryListViewWidget({
    super.key,
    required this.entriesManga,
    required this.language,
    required this.downloadedChapter,
    required this.continueReaderBtn,
    required this.mangaIdsList,
    required this.localSource,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Badge stats come from a provider that re-runs only on a chapter/download
    // write, not on every list rebuild. The old inline `loadChaptersByMangaIds`
    // read every chapter of the library synchronously on each rebuild.
    final showUnread = ref.watch(libraryShowUnreadChaptersProvider);
    final statsByManga =
        ref.watch(libraryChapterStatsProvider).asData?.value ??
        const <int, MangaChapterStats>{};
    final installedSourceKeys = ref
        .watch(installedSourceKeysProvider)
        .asData
        ?.value;
    final isWatch =
        entriesManga.isNotEmpty &&
        entriesManga.first.itemType == ItemType.anime;
    final rowHeight = isWatch ? 104.0 : 132.0;
    final coverWidth = isWatch ? 170.0 : 96.0;
    final coverHeight = isWatch ? 96.0 : 132.0;

    return SuperListViewWidget(
      itemCount: entriesManga.length,
      itemBuilder: (context, index) {
        final entry = entriesManga[index];
        final deadSource = isDeadSource(entry, installedSourceKeys);
        final entryStats =
            statsByManga[entry.id] ??
            const MangaChapterStats(total: 0, unread: 0, downloaded: 0);
        bool isLocalArchive = entry.isLocalArchive ?? false;
        return Consumer(
          builder: (context, ref, child) {
            final overlay = ref.watch(libraryOverlayProvider);
            return LibrarySwipeWrapper(
              manga: entry,
              child: Material(
                borderRadius: BorderRadius.circular(5),
                color: Colors.transparent,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () async {
                    final selecting =
                        ref.read(isLongPressedStateProvider) ||
                        ref.read(mangasListStateProvider).isNotEmpty;
                    if (selecting) {
                      _toggleSelection(ref, entry);
                    } else {
                      await pushToMangaReaderDetail(
                        ref: ref,
                        archiveId: isLocalArchive ? entry.id : null,
                        knownMangaId: entry.id,
                        context: context,
                        lang: entry.lang!,
                        mangaM: entry,
                        source: entry.source!,
                        sourceId: entry.sourceId,
                      );
                      // Both providers are Isar `.watch()` streams: the write
                      // performed inside the detail route re-emits them on its
                      // own. Invalidating here rebuilt the whole library stream
                      // and re-ran the filter/sort provider — a synchronous
                      // read of every chapter of the library — on the tap.
                    }
                  },
                  onLongPress: () => _toggleSelection(ref, entry),
                  onSecondaryTap: () => _toggleSelection(ref, entry),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      color: mangaIdsList.contains(entry.id)
                          ? context.primaryColor.withValues(alpha: 0.14)
                          : Colors.transparent,
                      border: mangaIdsList.contains(entry.id)
                          ? Border.all(color: context.primaryColor, width: 2)
                          : null,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      child: Container(
                        // A list row is the "read the titles" mode: the cover
                        // has to stay legible next to three lines of text, so
                        // it is taller than the old 120 px strip.
                        height: rowHeight,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: coverWidth,
                                    height: coverHeight,
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(6),
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          const CoverShimmer(),
                                          ColoredBox(
                                            color: Theme.of(
                                              context,
                                            ).colorScheme.surfaceContainerHighest,
                                          ),
                                          Image(
                                            fit: isWatch
                                                ? BoxFit.contain
                                                : BoxFit.cover,
                                            image:
                                                entry.hasCustomCover
                                                ? coverMemoryImage(
                                                    entry.customCoverImage
                                                        as Uint8List,
                                                    width: 160,
                                                  )
                                                : CustomExtendedNetworkImageProvider(
                                                    toImgUrl(
                                                      entry.customCoverFromTracker ??
                                                          entry.imageUrl!,
                                                    ),
                                                    headers: ref.watch(
                                                      headersProvider(
                                                        source: entry.source!,
                                                        lang: entry.lang!,
                                                        sourceId:
                                                            entry.sourceId,
                                                      ),
                                                    ),
                                                  ),
                                            frameBuilder:
                                                (context, child, frame, sync) =>
                                                    sync || frame != null
                                                    ? child
                                                    : const SizedBox.shrink(),
                                            errorBuilder: (_, _, _) =>
                                                const ColoredBox(
                                                  color: Color(0xFF1C1C1E),
                                                ),
                                          ),
                                          if (mangaIdsList.contains(entry.id))
                                            ColoredBox(
                                              color: context.primaryColor
                                                  .withValues(alpha: 0.4),
                                            ),
                                          // Overlaid on the cover rather than
                                          // added to the row: the pill used to
                                          // squeeze the counters on the right.
                                          if (continueReaderBtn)
                                            Positioned(
                                              right: 0,
                                              bottom: 0,
                                              child: ContinueReadingButton(
                                                entry: entry,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                      ),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          if (deadSource)
                                            Container(
                                              margin: const EdgeInsets.only(
                                                top: 2,
                                                right: 6,
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 5,
                                                    vertical: 2,
                                                  ),
                                              decoration: BoxDecoration(
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                                color: Colors.redAccent,
                                              ),
                                              child: const Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    Broken.danger,
                                                    color: Colors.white,
                                                    size: 11,
                                                  ),
                                                  SizedBox(width: 2),
                                                  Text(
                                                    'Dead',
                                                    style: TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 10,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          Expanded(
                                            child: Text(
                                              entry.name!,
                                              maxLines: isWatch ? 2 : 3,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 16,
                                                height: 1.3,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 2,
                                vertical: 5,
                              ),
                              child: Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(9),
                                  color: overlay
                                      ? context.primaryColor.withValues(
                                          alpha: 0.85,
                                        )
                                      : context.primaryColor,
                                ),
                                child: SizedBox(
                                  height: 36,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (localSource && !entry.hasRealProvider)
                                        Container(
                                          decoration: BoxDecoration(
                                            borderRadius:
                                                const BorderRadius.only(
                                                  topLeft: Radius.circular(8),
                                                  bottomLeft: Radius.circular(
                                                    8,
                                                  ),
                                                ),
                                            color: Theme.of(context).hintColor,
                                          ),
                                          child: const Padding(
                                            padding: EdgeInsets.symmetric(
                                              horizontal: 11,
                                            ),
                                            child: Center(
                                              child: Text(
                                                "Local",
                                                maxLines: 1,
                                                softWrap: false,
                                                style: TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      if (downloadedChapter)
                                        Consumer(
                                          builder: (context, ref, child) {
                                            final downloadedCount =
                                                entryStats.downloaded;
                                            if (downloadedCount == 0) {
                                              return const SizedBox.shrink();
                                            }
                                            return Container(
                                              decoration: BoxDecoration(
                                                borderRadius:
                                                    const BorderRadius.only(
                                                      topLeft: Radius.circular(
                                                        8,
                                                      ),
                                                      bottomLeft:
                                                          Radius.circular(8),
                                                    ),
                                                color: Theme.of(
                                                  context,
                                                ).hintColor,
                                              ),
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 11,
                                                    ),
                                                child: Center(
                                                  child: Text(
                                                    downloadedCount.toString(),
                                                    maxLines: 1,
                                                    softWrap: false,
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                                      // The total/unread count is the one the
                                      // user reads first, so it gets a wider
                                      // slot than the secondary tags.
                                      ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          minWidth: 46,
                                        ),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                          ),
                                          child: Center(
                                            child: Text(
                                              (showUnread
                                                      ? entryStats.unread
                                                      : entryStats.total)
                                                  .toString(),
                                              maxLines: 1,
                                              softWrap: false,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      if (language && entry.lang!.isNotEmpty)
                                        Container(
                                          decoration: BoxDecoration(
                                            borderRadius:
                                                const BorderRadius.only(
                                                  topRight: Radius.circular(8),
                                                  bottomRight: Radius.circular(
                                                    8,
                                                  ),
                                                ),
                                            color: Theme.of(context).hintColor,
                                          ),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 11,
                                            ),
                                            child: Center(
                                              child: Text(
                                                entry.lang!.toUpperCase(),
                                                maxLines: 1,
                                                softWrap: false,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _toggleSelection(WidgetRef ref, Manga entry) {
    final selecting =
        ref.read(isLongPressedStateProvider) ||
        ref.read(mangasListStateProvider).isNotEmpty;
    ref.read(mangasListStateProvider.notifier).update(entry);
    if (!selecting) {
      ref.read(isLongPressedStateProvider.notifier).update(true);
    }
  }
}
