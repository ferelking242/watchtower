import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:watchtower/modules/library/providers/library_filter_provider.dart';
import 'package:watchtower/modules/library/providers/library_state_provider.dart';
import 'package:watchtower/modules/more/settings/library/providers/library_settings_provider.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/modules/manga/detail/providers/state_providers.dart';
import 'package:watchtower/modules/widgets/custom_extended_image_provider.dart';
import 'package:watchtower/utils/extensions/build_context_extensions.dart';
import 'package:watchtower/utils/constant.dart';
import 'package:watchtower/utils/extensions/others.dart';
import 'package:watchtower/utils/headers.dart';
import 'package:watchtower/modules/widgets/bottom_text_widget.dart';
import 'package:watchtower/modules/widgets/cover_view_widget.dart';
import 'package:watchtower/modules/widgets/gridview_widget.dart';
import 'package:watchtower/modules/library/widgets/library_swipe_wrapper.dart';
import 'package:watchtower/modules/library/widgets/continue_reading_button.dart';
import 'package:watchtower/modules/widgets/manga_image_card_widget.dart';

class LibraryGridViewWidget extends StatefulWidget {
  final bool isCoverOnlyGrid;
  final bool isComfortableGrid;
  final List<int> mangaIdsList;
  final List<Manga> entriesManga;
  final bool language;
  final bool downloadedChapter;
  final bool continueReaderBtn;
  final bool localSource;
  final ItemType itemType;
  const LibraryGridViewWidget({
    super.key,
    required this.entriesManga,
    required this.isCoverOnlyGrid,
    this.isComfortableGrid = false,
    required this.language,
    required this.downloadedChapter,
    required this.continueReaderBtn,
    required this.mangaIdsList,
    required this.localSource,
    required this.itemType,
  });

  @override
  State<LibraryGridViewWidget> createState() => _LibraryGridViewWidgetState();
}

class _LibraryGridViewWidgetState extends State<LibraryGridViewWidget> {
  @override
  Widget build(BuildContext context) {
    return Consumer(
      builder: (context, ref, child) {
        final itemType = widget.itemType;
        final showUnread = ref.watch(libraryShowUnreadChaptersProvider);
        final overlay = ref.watch(libraryOverlayProvider);

        // Badge stats come from a provider that re-runs only when a chapter or
        // download row actually changes — not on every grid rebuild. The old
        // inline `loadChaptersByMangaIds` read every chapter of the library
        // synchronously on each rebuild (long-press, overlay toggle, ...).
        // Nothing subscribes when neither badge is shown, so the whole-library
        // chapter scan is skipped entirely for users who hide them.
        final statsByManga = (showUnread || widget.downloadedChapter)
            ? ref.watch(libraryChapterStatsProvider).asData?.value ??
                  const <int, MangaChapterStats>{}
            : const <int, MangaChapterStats>{};

        final rawGridSize = ref.watch(
          libraryGridSizeStateProvider(itemType: itemType),
        );
        // Default to 3 columns (matching the browse catalog) when the user
        // hasn't set an explicit preference.
        final gridSize = (rawGridSize == null || rawGridSize == 0)
            ? 3
            : rawGridSize;
        // Landscape thumbnails, like the video cards on a streaming site. The
        // comfortable grid is taller because it also carries the title strip;
        // cover-only has no strip, so it can stay a clean 16:9.
        final ratio = widget.isCoverOnlyGrid
            ? 1.78
            : (widget.isComfortableGrid ? 1.38 : 1.66);
        return GridViewWidget(
          gridSize: gridSize,
          childAspectRatio: ratio,
          // A single column must not blow one cover up to full screen: cap the
          // tile and let the grid centre itself. One column gets a roomier cap
          // so the lone card still reads as a card, not a postage stamp.
          maxTileWidth: gridSize == 1
              ? 240
              : (widget.isComfortableGrid ? 210 : 200),
          itemCount: widget.entriesManga.length,
          itemBuilder: (context, index) {
            final entry = widget.entriesManga[index];
            final entryStats =
                statsByManga[entry.id] ??
                const MangaChapterStats(total: 0, unread: 0, downloaded: 0);

            return Builder(
              builder: (context) {
                bool isLocalArchive = entry.isLocalArchive ?? false;
                return LibrarySwipeWrapper(
                  manga: entry,
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: CoverViewWidget(
                      isLongPressed: widget.mangaIdsList.contains(entry.id),
                      bottomTextWidget: BottomTextWidget(
                        maxLines: 1,
                        text: entry.name!,
                        isComfortableGrid: widget.isComfortableGrid,
                      ),
                      isComfortableGrid: widget.isComfortableGrid,
                      image: entry.customCoverImage != null
                          ? coverMemoryImage(
                              entry.customCoverImage as Uint8List,
                            )
                          : CustomExtendedNetworkImageProvider(
                              toImgUrl(
                                entry.customCoverFromTracker ??
                                    entry.imageUrl ??
                                    "",
                              ),
                              // Null-safe: `isLocalArchive` is nullable and the
                              // old `!` crashed the whole grid with a null-check
                              // error as soon as one local entry lacked the flag.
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
                          // No manual `ref.invalidate` here. Both providers are
                          // Isar `.watch()` streams and re-emit on every write,
                          // so the row that just changed already refreshes
                          // itself. Invalidating forced a full teardown and
                          // re-subscription of the whole library stream — which
                          // re-ran `filteredLibraryMangaProvider`, i.e. a
                          // synchronous read of *every* chapter of the library
                          // plus a full re-sort — right on the tap, on the UI
                          // isolate. That is the multi-second stall felt when
                          // opening a title.
                        }
                      },
                      onLongPress: () => _toggleSelection(ref, entry),
                      onSecondaryTap: () => _toggleSelection(ref, entry),
                      children: [
                        Stack(
                          children: [
                            Positioned(
                              top: 0,
                              left: 0,
                              child: Padding(
                                padding: const EdgeInsets.all(6),
                                child: Container(
                                  height: 20,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(7),
                                    color: overlay
                                        ? context.primaryColor.withValues(
                                            alpha: 0.85,
                                          )
                                        : context.primaryColor,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (widget.localSource &&
                                          !entry.hasRealProvider)
                                        Container(
                                          decoration: BoxDecoration(
                                            borderRadius:
                                                const BorderRadius.only(
                                                  topLeft: Radius.circular(7),
                                                  bottomLeft: Radius.circular(
                                                    7,
                                                  ),
                                                ),
                                            color: Theme.of(context).hintColor,
                                          ),
                                          child: const Padding(
                                            padding: EdgeInsets.symmetric(
                                              horizontal: 5,
                                            ),
                                            child: Center(
                                              child: Text(
                                                'Local',
                                                maxLines: 1,
                                                softWrap: false,
                                                style: TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      if (showUnread)
                                        Consumer(
                                          builder: (context, ref, child) {
                                            final downloadedCount =
                                                widget.downloadedChapter
                                                ? entryStats.downloaded
                                                : 0;

                                            return Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                if (downloadedCount > 0 &&
                                                    widget.downloadedChapter)
                                                  Container(
                                                    decoration: BoxDecoration(
                                                      borderRadius:
                                                          const BorderRadius.only(
                                                            topLeft:
                                                                Radius.circular(
                                                                  7,
                                                                ),
                                                            bottomLeft:
                                                                Radius.circular(
                                                                  7,
                                                                ),
                                                          ),
                                                      color: Theme.of(
                                                        context,
                                                      ).hintColor,
                                                    ),
                                                    child: Padding(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 5,
                                                          ),
                                                      child: Center(
                                                        child: Text(
                                                          downloadedCount
                                                              .toString(),
                                                          maxLines: 1,
                                                          softWrap: false,
                                                          style:
                                                              const TextStyle(
                                                                color: Colors
                                                                    .white,
                                                                fontSize: 10.5,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                              ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 6,
                                                      ),
                                                  child: Center(
                                                    child: Text(
                                                      entryStats.unread
                                                          .toString(),
                                                      maxLines: 1,
                                                      softWrap: false,
                                                      style: const TextStyle(
                                                        color: Colors.white,
                                                        fontSize: 10.5,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            );
                                          },
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            if (widget.language && entry.lang!.isNotEmpty)
                              Positioned(
                                top: 0,
                                right: 0,
                                child: Padding(
                                  padding: const EdgeInsets.all(6),
                                  child: Container(
                                    height: 20,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(7),
                                      color: overlay
                                          ? Theme.of(
                                              context,
                                            ).hintColor.withValues(alpha: 0.85)
                                          : Theme.of(context).hintColor,
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 5,
                                      ),
                                      child: Center(
                                        child: Text(
                                          entry.lang!.toUpperCase(),
                                          maxLines: 1,
                                          softWrap: false,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        if (!widget.isComfortableGrid &&
                            !widget.isCoverOnlyGrid)
                          BottomTextWidget(text: entry.name!),
                        if (widget.continueReaderBtn)
                          Positioned(
                            bottom: 0,
                            right: 0,
                            child: Padding(
                              padding: const EdgeInsets.all(9),
                              child: ContinueReadingButton(entry: entry),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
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
