import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/tv/tv_ten_foot.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/models/settings.dart';
import 'package:watchtower/modules/library/providers/library_state_provider.dart';
import 'package:watchtower/modules/more/categories/providers/isar_providers.dart'
    show getMangaCategorieStreamProvider;
import 'package:watchtower/modules/more/settings/library/providers/library_settings_provider.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:watchtower/utils/adaptive_overlay_menu.dart';
import 'package:watchtower/utils/extensions/build_context_extensions.dart';

/// Nested Library "Filter & Sort" overlay — matches the reference architecture:
///
/// ```
/// Select
/// Grid / List
/// Sort ▸        (Name, Date Added, Date Updated, Date Read, Books Count, …)
/// Filter ▸      (Downloaded, Tracking, Unread, Started, Completed,
///                Content Rating ▸, Sources ▸, Categories ▸, Remove Filters)
/// ```
///
/// Drill-down is handled in-place (no extra [OverlayEntry]): each level swaps
/// the panel content and shows a "‹ Back" header, matching the single glass
/// panel that [AdaptiveOverlayMenuButton] already renders.
class LibraryFilterSortMenu extends ConsumerStatefulWidget {
  const LibraryFilterSortMenu({
    super.key,
    required this.itemType,
    required this.settings,
    required this.entries,
    required this.close,
    required this.onSelect,
    this.initialLevel = LibraryMenuLevel.root,
    this.onManageCategories,
  });

  final ItemType itemType;
  final Settings settings;
  final List<Manga> entries;
  final VoidCallback close;

  /// Enters bulk-selection mode ("Select").
  final VoidCallback onSelect;

  /// Opens the panel on a given level instead of the root. Used by the library
  /// sort button and by the long-press category box on the type tabs.
  final LibraryMenuLevel initialLevel;

  /// Optional shortcut to the category manager, shown inside the categories
  /// level. The host closes the overlay before calling it.
  final VoidCallback? onManageCategories;

  @override
  ConsumerState<LibraryFilterSortMenu> createState() =>
      _LibraryFilterSortMenuState();
}

enum LibraryMenuLevel { root, sort, filter, display, contentRating, sources, categories }

class _LibraryFilterSortMenuState extends ConsumerState<LibraryFilterSortMenu> {
  late LibraryMenuLevel _level = widget.initialLevel;

  void _go(LibraryMenuLevel level) => setState(() => _level = level);

  /// When the panel was opened straight on the categories level, "back"
  /// returns to the root so the user does not land on a filter page they
  /// never opened.
  void _leaveCategories() => _go(
    widget.initialLevel == LibraryMenuLevel.categories
        ? LibraryMenuLevel.root
        : LibraryMenuLevel.filter,
  );

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: switch (_level) {
        LibraryMenuLevel.root => _buildRoot(context),
        LibraryMenuLevel.sort => _buildSort(context),
        LibraryMenuLevel.filter => _buildFilter(context),
        LibraryMenuLevel.display => _buildDisplay(context),
        LibraryMenuLevel.contentRating => _buildContentRating(context),
        LibraryMenuLevel.sources => _buildSources(context),
        LibraryMenuLevel.categories => _buildCategories(context),
      },
    );
  }

  // ── Shared bits ────────────────────────────────────────────────────────────

  Widget _backHeader(String title, VoidCallback onBack) {
    return InkWell(
      onTap: onBack,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 10, 16, 6),
        child: Row(
          children: [
            const Icon(Broken.arrow_left_2, size: 16),
            const SizedBox(width: 6),
            Text(
              title,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }

  // ── Level: root ────────────────────────────────────────────────────────────

  Widget _buildRoot(BuildContext context) {
    final l10n = l10nLocalizations(context)!;
    final displayType = ref.watch(
      libraryDisplayTypeStateProvider(
        itemType: widget.itemType,
        settings: widget.settings,
      ),
    );
    final isGrid =
        displayType != DisplayType.list && displayType != DisplayType.wideList;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdaptiveOverlayItem(
          icon: Broken.tick_square,
          label: context.l10n.common_select,
          onTap: () {
            widget.close();
            widget.onSelect();
          },
        ),
        const AdaptiveOverlayDivider(),
        AdaptiveOverlayItem(
          icon: Broken.category,
          label: isGrid ? l10n.common_grid : l10n.list,
          selected: isGrid,
          onTap: () {
            ref
                .read(
                  libraryDisplayTypeStateProvider(
                    itemType: widget.itemType,
                    settings: widget.settings,
                  ).notifier,
                )
                .setLibraryDisplayType(DisplayType.comfortableGrid);
          },
        ),
        AdaptiveOverlayItem(
          icon: Broken.row_vertical,
          label: l10n.list,
          selected: !isGrid,
          onTap: () {
            ref
                .read(
                  libraryDisplayTypeStateProvider(
                    itemType: widget.itemType,
                    settings: widget.settings,
                  ).notifier,
                )
                .setLibraryDisplayType(DisplayType.list);
          },
        ),
        const AdaptiveOverlayDivider(),
        AdaptiveOverlayItem(
          icon: Broken.sort,
          label: l10n.sort,
          trailing: const Icon(Broken.arrow_right_3, size: 14),
          onTap: () => _go(LibraryMenuLevel.sort),
        ),
        AdaptiveOverlayItem(
          icon: Broken.filter,
          label: l10n.filter,
          trailing: const Icon(Broken.arrow_right_3, size: 14),
          onTap: () => _go(LibraryMenuLevel.filter),
        ),
        const AdaptiveOverlayDivider(),
        AdaptiveOverlayItem(
          icon: Broken.element_3,
          label: l10n.display,
          trailing: const Icon(Broken.arrow_right_3, size: 14),
          onTap: () => _go(LibraryMenuLevel.display),
        ),
        const AdaptiveOverlayDivider(),
        AdaptiveOverlayItem(
          icon: Broken.refresh_left_square,
          label: l10n.reset,
          onTap: _resetFilters,
        ),
        AdaptiveOverlayItem(
          icon: Broken.rotate_left,
          label: l10n.library_restore_defaults,
          onTap: _restoreDefaults,
        ),
      ],
    );
  }

  /// Clears every active filter (tri-state filters, sources, categories and
  /// classification) without touching the display settings.
  void _resetFilters() {
    final itemType = widget.itemType;
    final settings = widget.settings;
    final entries = widget.entries;
    ref
        .read(
          mangaFilterDownloadedStateProvider(
            itemType: itemType,
            mangaList: entries,
            settings: settings,
          ).notifier,
        )
        .setType(0);
    ref
        .read(
          mangaFilterTrackingStateProvider(
            itemType: itemType,
            mangaList: entries,
            settings: settings,
          ).notifier,
        )
        .setType(0);
    ref
        .read(
          mangaFilterUnreadStateProvider(
            itemType: itemType,
            mangaList: entries,
            settings: settings,
          ).notifier,
        )
        .setType(0);
    ref
        .read(
          mangaFilterStartedStateProvider(
            itemType: itemType,
            mangaList: entries,
            settings: settings,
          ).notifier,
        )
        .setType(0);
    ref
        .read(
          mangaFilterCompletedStateProvider(
            itemType: itemType,
            mangaList: entries,
            settings: settings,
          ).notifier,
        )
        .setType(0);
    selectedLibrarySourcesFilter(itemType).value = <String>{};
    selectedLibraryCategoriesFilter(itemType).value = <int>{};
    ref.read(libraryContentRatingFilterProvider.notifier).set(<String>{});
    HapticFeedback.lightImpact();
  }

  /// Restores the library display settings to their shipped defaults.
  void _restoreDefaults() {
    final itemType = widget.itemType;
    final settings = widget.settings;
    ref
        .read(
          libraryDisplayTypeStateProvider(
            itemType: itemType,
            settings: settings,
          ).notifier,
        )
        .setLibraryDisplayType(DisplayType.compactGrid);
    ref
        .read(libraryGridSizeStateProvider(itemType: itemType).notifier)
        .set(null, end: true);
    ref
        .read(
          libraryDownloadedChaptersStateProvider(
            itemType: itemType,
            settings: settings,
          ).notifier,
        )
        .set(false);
    ref
        .read(
          libraryLanguageStateProvider(
            itemType: itemType,
            settings: settings,
          ).notifier,
        )
        .set(false);
    ref
        .read(
          libraryLocalSourceStateProvider(
            itemType: itemType,
            settings: settings,
          ).notifier,
        )
        .set(false);
    ref
        .read(
          libraryShowContinueReadingButtonStateProvider(
            itemType: itemType,
            settings: settings,
          ).notifier,
        )
        .set(false);
    ref
        .read(
          libraryShowCategoryTabsStateProvider(
            itemType: itemType,
            settings: settings,
          ).notifier,
        )
        .set(true);
    ref
        .read(
          libraryShowNumbersOfItemsStateProvider(
            itemType: itemType,
            settings: settings,
          ).notifier,
        )
        .set(true);
    ref.read(libraryShowUnreadChaptersProvider.notifier).set(true);
    ref.read(libraryOverlayProvider.notifier).set(true);
    HapticFeedback.lightImpact();
  }

  // ── Level: display ─────────────────────────────────────────────────────────

  Widget _buildDisplay(BuildContext context) {
    final l10n = l10nLocalizations(context)!;
    final itemType = widget.itemType;
    final settings = widget.settings;

    final displayType = ref.watch(
      libraryDisplayTypeStateProvider(itemType: itemType, settings: settings),
    );
    final displayNotifier = ref.read(
      libraryDisplayTypeStateProvider(
        itemType: itemType,
        settings: settings,
      ).notifier,
    );
    final gridSize =
        ref.watch(libraryGridSizeStateProvider(itemType: itemType)) ?? 0;
    final gridSizeNotifier = ref.read(
      libraryGridSizeStateProvider(itemType: itemType).notifier,
    );

    final downloadedChapter = ref.watch(
      libraryDownloadedChaptersStateProvider(
        itemType: itemType,
        settings: settings,
      ),
    );
    final language = ref.watch(
      libraryLanguageStateProvider(itemType: itemType, settings: settings),
    );
    final localSource = ref.watch(
      libraryLocalSourceStateProvider(itemType: itemType, settings: settings),
    );
    final continueReaderBtn = ref.watch(
      libraryShowContinueReadingButtonStateProvider(
        itemType: itemType,
        settings: settings,
      ),
    );
    final showCategoryTabs = ref.watch(
      libraryShowCategoryTabsStateProvider(
        itemType: itemType,
        settings: settings,
      ),
    );
    final showNumbersOfItems = ref.watch(
      libraryShowNumbersOfItemsStateProvider(
        itemType: itemType,
        settings: settings,
      ),
    );
    final showUnread = ref.watch(libraryShowUnreadChaptersProvider);
    final overlay = ref.watch(libraryOverlayProvider);

    Widget displayMode(DisplayType type, String label) => AdaptiveOverlayItem(
      label: label,
      selected: displayType == type,
      onTap: () => displayNotifier.setLibraryDisplayType(type),
    );

    Widget toggle(String label, bool value, ValueChanged<bool> onChanged) =>
        AdaptiveOverlayItem(
          label: label,
          trailing: Icon(
            value ? Broken.tick_circle : Broken.record_circle,
            size: 16,
            color: value ? context.primaryColor : context.secondaryColor,
          ),
          onTap: () => onChanged(!value),
        );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _backHeader(l10n.display, () => _go(LibraryMenuLevel.root)),

        // Mode d'affichage
        _displaySection(l10n.display_mode),
        displayMode(DisplayType.compactGrid, l10n.compact_grid),
        displayMode(DisplayType.comfortableGrid, l10n.comfortable_grid),
        displayMode(DisplayType.coverOnlyGrid, l10n.cover_only_grid),
        displayMode(DisplayType.list, l10n.list),
        // The two "grid" entries above differ only by tile height, so spell it
        // out instead of leaving the user to guess.
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
          child: Text(
            l10n.library_display_mode_hint,
            style: TextStyle(
              fontSize: 11,
              height: 1.3,
              color: context.secondaryColor,
            ),
          ),
        ),

        // Éléments par ligne
        _displaySection(l10n.grid_size),
        AdaptiveOverlayItem(
          label: gridSize == 0
              ? l10n.library_grid_auto
              : l10n.n_per_row(gridSize.toString()),
          // A stepper instead of a slider: a slider is impossible to land on an
          // exact column count with, which is why picking "1" used to feel like
          // a random jump to a giant single tile.
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _stepperBtn(
                icon: Broken.minus,
                enabled: gridSize > 0,
                onTap: () {
                  final next = (gridSize <= 1) ? 0 : gridSize - 1;
                  gridSizeNotifier.set(next, end: true);
                },
              ),
              SizedBox(
                width: 34,
                child: Text(
                  gridSize == 0 ? l10n.library_grid_auto : '$gridSize',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: context.primaryColor,
                  ),
                ),
              ),
              _stepperBtn(
                icon: Broken.add,
                enabled: gridSize < 8,
                onTap: () {
                  // From "Auto" the first tap lands on 1 column, which is now
                  // a capped, centred card instead of a screen-wide blur.
                  final next = gridSize == 0 ? 1 : gridSize + 1;
                  gridSizeNotifier.set(next.clamp(1, 8), end: true);
                },
              ),
            ],
          ),
        ),

        const AdaptiveOverlayDivider(),

        // Badges
        _displaySection(l10n.badges),
        toggle(
          itemType != ItemType.anime
              ? l10n.downloaded_chapters
              : l10n.downloaded_episodes,
          downloadedChapter,
          (v) => ref
              .read(
                libraryDownloadedChaptersStateProvider(
                  itemType: itemType,
                  settings: settings,
                ).notifier,
              )
              .set(v),
        ),
        toggle(
          l10n.show_unread_chapters,
          showUnread,
          (v) => ref.read(libraryShowUnreadChaptersProvider.notifier).set(v),
        ),
        toggle(
          l10n.language,
          language,
          (v) => ref
              .read(
                libraryLanguageStateProvider(
                  itemType: itemType,
                  settings: settings,
                ).notifier,
              )
              .set(v),
        ),
        toggle(
          l10n.local_source,
          localSource,
          (v) => ref
              .read(
                libraryLocalSourceStateProvider(
                  itemType: itemType,
                  settings: settings,
                ).notifier,
              )
              .set(v),
        ),
        toggle(
          l10n.overlay,
          overlay,
          (v) => ref.read(libraryOverlayProvider.notifier).set(v),
        ),
        toggle(
          l10n.library_show_provider_badge,
          ref.watch(libraryShowProviderBadgeProvider),
          (v) => ref.read(libraryShowProviderBadgeProvider.notifier).set(v),
        ),

        const AdaptiveOverlayDivider(),

        // Comportement
        _displaySection(l10n.other),
        toggle(
          itemType != ItemType.anime
              ? l10n.show_continue_reading_buttons
              : l10n.show_continue_watching_buttons,
          continueReaderBtn,
          (v) => ref
              .read(
                libraryShowContinueReadingButtonStateProvider(
                  itemType: itemType,
                  settings: settings,
                ).notifier,
              )
              .set(v),
        ),
        toggle(
          l10n.show_category_tabs,
          showCategoryTabs,
          (v) => ref
              .read(
                libraryShowCategoryTabsStateProvider(
                  itemType: itemType,
                  settings: settings,
                ).notifier,
              )
              .set(v),
        ),
        toggle(
          l10n.show_numbers_of_items,
          showNumbersOfItems,
          (v) => ref
              .read(
                libraryShowNumbersOfItemsStateProvider(
                  itemType: itemType,
                  settings: settings,
                ).notifier,
              )
              .set(v),
        ),
      ],
    );
  }

  Widget _displaySection(String label) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
    child: Text(
      label,
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: context.secondaryColor,
      ),
    ),
  );

  Widget _stepperBtn({
    required IconData icon,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return TvTapRow(
      onTap: enabled ? onTap : null,
      borderRadius: 13,
      child: Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: enabled
                ? context.primaryColor.withValues(alpha: 0.55)
                : context.secondaryColor.withValues(alpha: 0.25),
          ),
        ),
        child: Icon(
          icon,
          size: 14,
          color: enabled
              ? context.primaryColor
              : context.secondaryColor.withValues(alpha: 0.35),
        ),
      ),
    );
  }

  // ── Level: sort ────────────────────────────────────────────────────────────

  Widget _buildSort(BuildContext context) {
    final l10n = l10nLocalizations(context)!;
    final notifier = ref.read(
      sortLibraryMangaStateProvider(
        itemType: widget.itemType,
        settings: widget.settings,
      ).notifier,
    );
    final sortState = ref.watch(
      sortLibraryMangaStateProvider(
        itemType: widget.itemType,
        settings: widget.settings,
      ),
    );
    final reverse = sortState.reverse ?? false;

    Widget sortItem(String label, int? index) {
      final enabled = index != null;
      final selected = enabled && sortState.index == index;
      return AdaptiveOverlayItem(
        label: label,
        selected: selected,
        enabled: enabled,
        trailing: !enabled
            ? _soonBadge(context)
            : selected
            ? Icon(
                reverse ? Broken.arrow_down : Broken.arrow_up_3,
                size: 16,
                color: context.primaryColor,
              )
            : null,
        onTap: enabled ? () => notifier.set(index) : null,
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _backHeader(l10n.sort, () => _go(LibraryMenuLevel.root)),
        sortItem(l10n.alphabetically, 0),
        sortItem(l10n.date_added, 6),
        sortItem(l10n.last_update_check, 2),
        sortItem(
          widget.itemType != ItemType.anime
              ? l10n.last_read
              : l10n.last_watched,
          1,
        ),
        sortItem(l10n.release_date, 7),
        sortItem(l10n.folder_name, 8),
        sortItem(
          widget.itemType != ItemType.anime
              ? l10n.total_chapters
              : l10n.total_episodes,
          4,
        ),
        sortItem(
          widget.itemType != ItemType.anime
              ? l10n.unread_count
              : l10n.unwatched_count,
          3,
        ),
        sortItem(
          widget.itemType != ItemType.anime
              ? l10n.latest_chapter
              : l10n.latest_episode,
          5,
        ),
        sortItem(l10n.chapter_fetch_date, 10),
        sortItem(l10n.nsfw_only, 11),
        sortItem(l10n.random, 9),
      ],
    );
  }

  // ── Level: filter ──────────────────────────────────────────────────────────

  Widget _buildFilter(BuildContext context) {
    final l10n = l10nLocalizations(context)!;
    final itemType = widget.itemType;
    final settings = widget.settings;
    final entries = widget.entries;

    int downloaded = ref.watch(
      mangaFilterDownloadedStateProvider(
        itemType: itemType,
        mangaList: entries,
        settings: settings,
      ),
    );
    int tracking = ref.watch(
      mangaFilterTrackingStateProvider(
        itemType: itemType,
        mangaList: entries,
        settings: settings,
      ),
    );
    int unread = ref.watch(
      mangaFilterUnreadStateProvider(
        itemType: itemType,
        mangaList: entries,
        settings: settings,
      ),
    );
    int started = ref.watch(
      mangaFilterStartedStateProvider(
        itemType: itemType,
        mangaList: entries,
        settings: settings,
      ),
    );
    int completed = ref.watch(
      mangaFilterCompletedStateProvider(
        itemType: itemType,
        mangaList: entries,
        settings: settings,
      ),
    );

    Widget cycleItem(String label, int type, VoidCallback onTap) {
      return AdaptiveOverlayItem(
        label: label,
        selected: type != 0,
        trailing: _tristateIcon(context, type),
        onTap: onTap,
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _backHeader(l10n.filter, () => _go(LibraryMenuLevel.root)),
        cycleItem(
          l10n.downloaded,
          downloaded,
          () => ref
              .read(
                mangaFilterDownloadedStateProvider(
                  itemType: itemType,
                  mangaList: entries,
                  settings: settings,
                ).notifier,
              )
              .update(),
        ),
        cycleItem(
          l10n.tracked,
          tracking,
          () => ref
              .read(
                mangaFilterTrackingStateProvider(
                  itemType: itemType,
                  mangaList: entries,
                  settings: settings,
                ).notifier,
              )
              .update(),
        ),
        cycleItem(
          itemType != ItemType.anime ? l10n.unread : l10n.unwatched,
          unread,
          () => ref
              .read(
                mangaFilterUnreadStateProvider(
                  itemType: itemType,
                  mangaList: entries,
                  settings: settings,
                ).notifier,
              )
              .update(),
        ),
        cycleItem(
          l10n.started,
          started,
          () => ref
              .read(
                mangaFilterStartedStateProvider(
                  itemType: itemType,
                  mangaList: entries,
                  settings: settings,
                ).notifier,
              )
              .update(),
        ),
        cycleItem(
          l10n.completed,
          completed,
          () => ref
              .read(
                mangaFilterCompletedStateProvider(
                  itemType: itemType,
                  mangaList: entries,
                  settings: settings,
                ).notifier,
              )
              .update(),
        ),
        const AdaptiveOverlayDivider(),
        AdaptiveOverlayItem(
          // Same glyph as the Filter entry that leads here: a sub-option must
          // not look like a different feature from its parent.
          icon: Broken.filter,
          label: context.l10n.common_classification,
          trailing: const Icon(Broken.arrow_right_3, size: 14),
          onTap: () => _go(LibraryMenuLevel.contentRating),
        ),
        AdaptiveOverlayItem(
          icon: Broken.discover_1,
          label: l10n.sources,
          trailing: const Icon(Broken.arrow_right_3, size: 14),
          onTap: () => _go(LibraryMenuLevel.sources),
        ),
        AdaptiveOverlayItem(
          icon: Broken.folder,
          label: l10n.categories,
          trailing: const Icon(Broken.arrow_right_3, size: 14),
          onTap: () => _go(LibraryMenuLevel.categories),
        ),
        const AdaptiveOverlayDivider(),
        AdaptiveOverlayItem(
          icon: Broken.close_circle,
          label: context.l10n.browse_clear_filters,
          onTap: () {
            ref
                .read(
                  mangaFilterDownloadedStateProvider(
                    itemType: itemType,
                    mangaList: entries,
                    settings: settings,
                  ).notifier,
                )
                .setType(0);
            ref
                .read(
                  mangaFilterTrackingStateProvider(
                    itemType: itemType,
                    mangaList: entries,
                    settings: settings,
                  ).notifier,
                )
                .setType(0);
            ref
                .read(
                  mangaFilterUnreadStateProvider(
                    itemType: itemType,
                    mangaList: entries,
                    settings: settings,
                  ).notifier,
                )
                .setType(0);
            ref
                .read(
                  mangaFilterStartedStateProvider(
                    itemType: itemType,
                    mangaList: entries,
                    settings: settings,
                  ).notifier,
                )
                .setType(0);
            ref
                .read(
                  mangaFilterCompletedStateProvider(
                    itemType: itemType,
                    mangaList: entries,
                    settings: settings,
                  ).notifier,
                )
                .setType(0);
            // Sources/Categories are separate client-side selections; clearing
            // only the tri-state filters left them applied, so the library
            // stayed narrowed after "Retirer les filtres".
            selectedLibrarySourcesFilter(itemType).value = <String>{};
            selectedLibraryCategoriesFilter(itemType).value = <int>{};
            HapticFeedback.lightImpact();
          },
        ),
      ],
    );
  }

  // ── Level: content rating ──────────────────────────────────────────────────

  Widget _buildContentRating(BuildContext context) {
    final l10n = l10nLocalizations(context)!;
    final selected = ref.watch(libraryContentRatingFilterProvider);
    final entries = widget.entries;

    // Every entry falls in exactly one bucket: an entry with no adult marker
    // is safe by default, so the three levels always partition the library and
    // the filter is usable out of the box instead of reading "bientôt".
    int countFor(String? bucket) {
      if (bucket == null) return entries.length;
      return entries.where((manga) {
        final nsfw = isNsfwGenre(manga.genre);
        final suggestive = isSuggestiveGenre(manga.genre);
        return switch (bucket) {
          'nsfw' => nsfw,
          'suggestive' => suggestive && !nsfw,
          'safe' => !nsfw && !suggestive,
          _ => false,
        };
      }).length;
    }

    final safeCount = countFor('safe');
    final suggestiveCount = countFor('suggestive');
    final nsfwCount = countFor('nsfw');

    Widget rating(String bucket, String label, int count) {
      final active = selected.contains(bucket);
      return AdaptiveOverlayItem(
        label: label,
        // Rows stay tappable even at 0: the counts reflect the *current* set of
        // entries, and a user who just imported a title expects the filter to
        // apply to it without waiting for a genre refresh.
        enabled: true,
        trailing: Text(
          '$count',
          style: TextStyle(
            fontSize: 11,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active ? context.primaryColor : context.secondaryColor,
          ),
        ),
        selected: active,
        onTap: () {
          HapticFeedback.lightImpact();
          ref.read(libraryContentRatingFilterProvider.notifier).toggle(bucket);
        },
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _backHeader(l10n.common_classification, () => _go(LibraryMenuLevel.filter)),
        // "All" clears the selection; an empty set already means "show every
        // rating", so it just needs to reset the buckets.
        AdaptiveOverlayItem(
          label: l10n.media_all,
          trailing: Text(
            '${countFor(null)}',
            style: TextStyle(
              fontSize: 11,
              fontWeight: selected.isEmpty ? FontWeight.w700 : FontWeight.w500,
              color: selected.isEmpty
                  ? context.primaryColor
                  : context.secondaryColor,
            ),
          ),
          selected: selected.isEmpty,
          onTap: () {
            HapticFeedback.lightImpact();
            ref
                .read(libraryContentRatingFilterProvider.notifier)
                .set(<String>{});
          },
        ),
        rating('safe', l10n.library_rating_safe, safeCount),
        rating('suggestive', l10n.library_rating_suggestive, suggestiveCount),
        rating('nsfw', l10n.browse_diag_nsfw, nsfwCount),
        const AdaptiveOverlayDivider(),
        AdaptiveOverlayItem(
          icon: Broken.close_circle,
          label: context.l10n.browse_clear_filters,
          onTap: () {
            ref
                .read(libraryContentRatingFilterProvider.notifier)
                .set(<String>{});
            HapticFeedback.lightImpact();
          },
        ),
      ],
    );
  }

  // ── Level: sources ─────────────────────────────────────────────────────────

  Widget _buildSources(BuildContext context) {
    final l10n = l10nLocalizations(context)!;
    final sources =
        widget.entries
            .map((m) => m.source)
            .whereType<String>()
            .where((s) => s.trim().isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    final notifier = selectedLibrarySourcesFilter(widget.itemType);

    return ValueListenableBuilder<Set<String>>(
      valueListenable: notifier,
      builder: (context, selected, _) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _backHeader(
              l10nLocalizations(context)!.sources,
              () => _go(LibraryMenuLevel.filter),
            ),
            if (sources.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Text(
                  l10n.library_no_source_detected,
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(
                      context,
                    ).colorScheme.onSurface.withValues(alpha: 0.5),
                  ),
                ),
              )
            else
              for (final source in sources)
                AdaptiveOverlayItem(
                  label: source,
                  selected: selected.contains(source),
                  onTap: () => _toggleInNotifier(notifier, source),
                ),
          ],
        );
      },
    );
  }

  // ── Level: categories ──────────────────────────────────────────────────────

  Widget _buildCategories(BuildContext context) {
    final l10n = l10nLocalizations(context)!;
    final categoriesAsync = ref.watch(
      getMangaCategorieStreamProvider(itemType: widget.itemType),
    );
    final notifier = selectedLibraryCategoriesFilter(widget.itemType);

    return ValueListenableBuilder<Set<int>>(
      valueListenable: notifier,
      builder: (context, selected, _) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _backHeader(l10n.categories, _leaveCategories),
            AdaptiveOverlayItem(
              label: l10n.media_all,
              selected: selected.isEmpty,
              onTap: () => notifier.value = <int>{},
            ),
            ...categoriesAsync.maybeWhen(
              data: (cats) => cats.isEmpty
                  ? [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                        child: Text(
                          l10n.library_no_category_created,
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurface.withValues(alpha: 0.5),
                          ),
                        ),
                      ),
                    ]
                  : cats
                        .where((c) => c.id != null)
                        .map(
                          (c) => AdaptiveOverlayItem(
                            label: c.name ?? '',
                            selected: selected.contains(c.id),
                            onTap: () => _toggleInNotifier(notifier, c.id!),
                          ),
                        )
                        .toList(),
              orElse: () => const <Widget>[],
            ),
            if (widget.onManageCategories != null) ...[
              const AdaptiveOverlayDivider(),
              AdaptiveOverlayItem(
                icon: Broken.setting_2,
                label: l10n.manage_categories,
                onTap: () {
                  widget.close();
                  widget.onManageCategories!();
                },
              ),
            ],
          ],
        );
      },
    );
  }

  void _toggleInNotifier<T>(ValueNotifier<Set<T>> notifier, T value) {
    final next = Set<T>.from(notifier.value);
    if (!next.remove(value)) next.add(value);
    notifier.value = next;
  }

  // ── Small helpers ──────────────────────────────────────────────────────────

  Widget _soonBadge(BuildContext context) => Text(
    l10nLocalizations(context)!.media_soon.toLowerCase(),
    style: TextStyle(
      fontSize: 10,
      fontStyle: FontStyle.italic,
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.35),
    ),
  );

  Widget _tristateIcon(BuildContext context, int type) {
    final cs = Theme.of(context).colorScheme;
    return switch (type) {
      1 => Icon(Broken.tick_circle, size: 16, color: cs.primary),
      2 => Icon(Broken.close_circle, size: 16, color: cs.error),
      _ => const SizedBox(width: 16),
    };
  }
}

// ── Local, hand-written selection state (no riverpod codegen) ────────────────
//
// Kept separate from the @riverpod-generated filter pipeline so this feature
// doesn't require regenerating *.g.dart files. Selecting sources/categories
// here narrows what's shown, layered client-side on top of the existing
// filtered/sorted list — see [applyLibrarySourceAndCategoryFilters]. Scoped
// per [ItemType] (manga/anime/novel each get their own selection).

final Map<ItemType, ValueNotifier<Set<String>>> _librarySourcesFilterByType =
    {};
final Map<ItemType, ValueNotifier<Set<int>>> _libraryCategoriesFilterByType =
    {};

ValueNotifier<Set<String>> selectedLibrarySourcesFilter(ItemType itemType) =>
    _librarySourcesFilterByType.putIfAbsent(
      itemType,
      () => ValueNotifier<Set<String>>(<String>{}),
    );

ValueNotifier<Set<int>> selectedLibraryCategoriesFilter(ItemType itemType) =>
    _libraryCategoriesFilterByType.putIfAbsent(
      itemType,
      () => ValueNotifier<Set<int>>(<int>{}),
    );

/// Applies the local Sources/Categories selections on top of an already
/// filtered+sorted list. No-op when nothing is selected.
List<Manga> applyLibrarySourceAndCategoryFilters(
  ItemType itemType,
  List<Manga> mangas, {
  Set<String>? selectedSources,
  Set<int>? selectedCategories,
}) {
  final sources =
      selectedSources ?? selectedLibrarySourcesFilter(itemType).value;
  final categories =
      selectedCategories ?? selectedLibraryCategoriesFilter(itemType).value;
  if (sources.isNotEmpty) {
    mangas = mangas.where((m) => sources.contains(m.source)).toList();
  }
  if (categories.isNotEmpty) {
    mangas = mangas
        .where((manga) => manga.categories?.any(categories.contains) ?? false)
        .toList();
  }
  return mangas;
}

/// Applies the Classification (content rating) selection on top of an already
/// filtered list. [selected] holds any of `safe`, `suggestive`, `nsfw`; an
/// empty set is a no-op. An entry matches `safe` when it carries no adult
/// marker, `nsfw` when it does, and `suggestive` when it has a soft marker.
List<Manga> applyLibraryContentRatingFilter(
  List<Manga> mangas,
  Set<String> selected,
) {
  if (selected.isEmpty) return mangas;
  return mangas.where((manga) {
    final nsfw = isNsfwGenre(manga.genre);
    final suggestive = isSuggestiveGenre(manga.genre);
    if (selected.contains('nsfw') && nsfw) return true;
    if (selected.contains('suggestive') && suggestive) return true;
    if (selected.contains('safe') && !nsfw && !suggestive) return true;
    return false;
  }).toList();
}

/// Whether any library filter is currently narrowing the list — drives the
/// highlighted state of the app-bar filter icon.
bool libraryFiltersActive(
  WidgetRef ref, {
  required ItemType itemType,
  required Settings settings,
  required List<Manga> entries,
}) {
  bool tri(int value) => value != 0;
  final active =
      tri(
        ref.watch(
          mangaFilterDownloadedStateProvider(
            itemType: itemType,
            mangaList: entries,
            settings: settings,
          ),
        ),
      ) ||
      tri(
        ref.watch(
          mangaFilterTrackingStateProvider(
            itemType: itemType,
            mangaList: entries,
            settings: settings,
          ),
        ),
      ) ||
      tri(
        ref.watch(
          mangaFilterUnreadStateProvider(
            itemType: itemType,
            mangaList: entries,
            settings: settings,
          ),
        ),
      ) ||
      tri(
        ref.watch(
          mangaFilterStartedStateProvider(
            itemType: itemType,
            mangaList: entries,
            settings: settings,
          ),
        ),
      ) ||
      tri(
        ref.watch(
          mangaFilterCompletedStateProvider(
            itemType: itemType,
            mangaList: entries,
            settings: settings,
          ),
        ),
      );
  if (active) return true;
  if (selectedLibrarySourcesFilter(itemType).value.isNotEmpty) return true;
  if (selectedLibraryCategoriesFilter(itemType).value.isNotEmpty) return true;
  if (ref.watch(libraryContentRatingFilterProvider).isNotEmpty) return true;
  return false;
}
