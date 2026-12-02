// ignore_for_file: use_build_context_synchronously

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:isar_community/isar.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/eval/model/m_bridge.dart' show botToast;
import 'package:watchtower/main.dart';
import 'package:watchtower/models/category.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/models/settings.dart';
import 'package:watchtower/models/update.dart';
import 'package:watchtower/modules/library/library_screen.dart';
import 'package:watchtower/modules/library/local_source_reassignment_screen.dart';
import 'package:watchtower/modules/library/providers/isar_providers.dart';
import 'package:watchtower/modules/library/providers/library_state_provider.dart';
import 'package:watchtower/modules/library/services/library_maintenance.dart';
import 'package:watchtower/modules/library/services/maintenance_notification_service.dart';
import 'package:watchtower/modules/library/widgets/library_dialogs.dart';
import 'package:watchtower/modules/library/widgets/library_filter_sort_menu.dart';
import 'package:watchtower/modules/home/widgets/home_header.dart'
    show Account3DButton, showAccountSheet;
import 'package:watchtower/modules/main_view/widgets/reotaku_menu_sheet.dart';
import 'package:watchtower/modules/updates/notifications_sheet.dart';
import 'package:watchtower/modules/manga/detail/providers/state_providers.dart';
import 'package:watchtower/modules/widgets/manga_image_card_widget.dart';
import 'package:watchtower/modules/more/categories/providers/isar_providers.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:watchtower/services/library_updater.dart';
import 'package:watchtower/utils/adaptive_overlay_menu.dart';

// ─── Type tabs ───────────────────────────────────────────────────────────────
// Two pages of three tabs, including vertical short dramas.
const _kLibTypes = <ItemType?>[
  ItemType.anime,
  ItemType.manga,
  ItemType.novel,
  ItemType.music,
  ItemType.game,
  ItemType.short,
];

// ─── App-bar action button size ──────────────────────────────────────────────
const _kActionBtnSize = 44.0;
const _kActionBtnIconSize = 23.0;

// ─── Main screen ──────────────────────────────────────────────────────────────
class MainLibraryScreen extends ConsumerStatefulWidget {
  final String? presetInput;
  const MainLibraryScreen({super.key, this.presetInput});

  @override
  ConsumerState<MainLibraryScreen> createState() => _MainLibraryScreenState();
}

class _MainLibraryScreenState extends ConsumerState<MainLibraryScreen> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final ScrollController _tabScrollController = ScrollController();
  final Map<int, GlobalKey> _tabKeys = {};
  int _selectedTab = 0;
  Settings? _cachedSettings;

  @override
  void initState() {
    super.initState();
    if (widget.presetInput != null && widget.presetInput!.isNotEmpty) {
      _searchController.text = widget.presetInput!;
    }
    _searchFocus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _tabScrollController.dispose();
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  ItemType? get _selectedType => _kLibTypes[_selectedTab];
  ItemType get _currentType => _selectedType ?? ItemType.anime;

  String _tabLabel(dynamic l10n, ItemType? type) => switch (type) {
    ItemType.anime => l10n.library_tab_watch,
    ItemType.manga => l10n.manga,
    ItemType.novel => l10n.novel,
    ItemType.music => l10n.catalog_tab_music,
    ItemType.game => l10n.catalog_tab_games,
    _ => l10n.library_tab_shorts,
  };

  void _selectTab(int index) {
    if (_selectedTab == index) return;
    setState(() => _selectedTab = index);
    ref.read(mangasListStateProvider.notifier).clear();
    ref.read(isLongPressedStateProvider.notifier).update(false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final tabContext = _tabKeys[index]?.currentContext;
      if (tabContext != null) {
        Scrollable.ensureVisible(
          tabContext,
          alignment: 0.5,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  void _enterSelection() {
    ref.read(isLongPressedStateProvider.notifier).update(true);
  }

  /// One watch per type drives both the tab counts and the entries handed to
  /// the long-press category box.
  Map<ItemType, List<Manga>> _tabEntries() {
    final result = <ItemType, List<Manga>>{};
    for (final type in _kLibTypes.whereType<ItemType>()) {
      result[type] =
          ref
              .watch(
                getAllMangaStreamProvider(categoryId: null, itemType: type),
              )
              .asData
              ?.value ??
          const <Manga>[];
    }
    return result;
  }

  Widget _buildTopBar(BuildContext context, ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => context.go('/Library'),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Image.asset(
                      'assets/app_icons/icon.png',
                      width: 48,
                      height: 48,
                      fit: BoxFit.contain,
                    ),
                    const SizedBox(width: 8),
                    Transform(
                      alignment: Alignment.centerLeft,
                      transform: Matrix4.skewX(-0.04),
                      child: Text(
                        'WATCH\nTOWER',
                        style: TextStyle(
                          fontFamily: 'Bangers',
                          fontSize: 24,
                          height: 0.84,
                          letterSpacing: 0.6,
                          color: cs.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _TopBarIcon(
            icon: Broken.menu_1,
            iconSize: 24,
            onTap: () => showReOtakuMenuSheet(context),
          ),
          const SizedBox(width: 6),
          _buildNotificationBell(context, cs),
          const SizedBox(width: 6),
          Account3DButton(
            size: 42,
            onTap: () => showAccountSheet(context),
          ),
        ],
      ),
    );
  }

  Widget _buildNotificationBell(BuildContext context, ColorScheme cs) {
    return StreamBuilder(
      stream: isar.updates.where().watch(fireImmediately: true),
      builder: (context, snapshot) {
        final count = (snapshot.data as List?)?.length ?? 0;
        return _TopBarIcon(
          icon: Broken.notification_1,
          iconSize: 24,
          badgeCount: count,
          onTap: () => showNotificationsSheet(context),
        );
      },
    );
  }

  Widget _buildHeader(dynamic l10n, ColorScheme cs, List<Manga> mangaList) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
      child: Row(
        children: [
          Expanded(
            child: Text(
              l10n.library_title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 34,
                height: 1.1,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.85,
                color: cs.onSurface,
              ),
            ),
          ),
          const SizedBox(width: 12),
          _buildThreeDotsBtn(
            context,
            l10n,
            mangaList,
            size: 40,
            iconSize: 22,
          ),
        ],
      ),
    );
  }

  Widget _buildTabs(
    dynamic l10n,
    ColorScheme cs,
    Map<ItemType, List<Manga>> entries,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        height: 46,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: const Color.fromRGBO(120, 120, 128, 0.24),
          borderRadius: BorderRadius.circular(22),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final tabWidth = constraints.maxWidth / 3;
            return SingleChildScrollView(
              controller: _tabScrollController,
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                children: [
                  for (var i = 0; i < _kLibTypes.length; i++)
                    SizedBox(
                      width: tabWidth,
                      child: _buildTabButton(i, l10n, cs, entries),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildTabButton(
    int index,
    dynamic l10n,
    ColorScheme cs,
    Map<ItemType, List<Manga>> entries,
  ) {
    final type = _kLibTypes[index];
    final active = _selectedTab == index;
    final key = _tabKeys.putIfAbsent(index, () => GlobalKey());

    final button = AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: active ? cs.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(19),
        boxShadow: active
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.22),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ]
            : null,
      ),
      child: Center(
        child: Text(
          _tabLabel(l10n, type),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            letterSpacing: -0.1,
            color: active ? cs.onPrimary : cs.onSurface,
          ),
        ),
      ),
    );

    final trigger = KeyedSubtree(key: key, child: button);
    final settings = _cachedSettings;
    if (type == null || settings == null) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _selectTab(index),
        child: trigger,
      );
    }

    return AdaptiveOverlayMenuButton(
      openMenuOnLongPress: true,
      onTap: () => _selectTab(index),
      menuWidth: 268,
      trigger: trigger,
      contentBuilder: (close) => LibraryFilterSortMenu(
        itemType: type,
        settings: settings,
        entries: entries[type] ?? const <Manga>[],
        close: close,
        onSelect: _enterSelection,
        initialLevel: LibraryMenuLevel.categories,
        onManageCategories: () => _showManageCategories(context, type),
      ),
    );
  }

  Widget _buildTools(
    dynamic l10n,
    ColorScheme cs,
    Map<ItemType, List<Manga>> entries,
  ) {
    final settings = _cachedSettings;
    final type = _selectedType;
    final entriesForType = type == null
        ? const <Manga>[]
        : (entries[type] ?? const <Manga>[]);

    final sortTrigger = Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: cs.surfaceContainerHighest,
      ),
      child: Icon(
        Broken.sort,
        size: 22,
        color: cs.onSurface.withValues(alpha: 0.75),
      ),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: Row(
        children: [
          Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              height: 46,
              padding: const EdgeInsets.symmetric(horizontal: 15),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(23),
              ),
              child: Row(
                children: [
                  Icon(
                    Broken.search_normal_1,
                    size: 19,
                    color: cs.onSurface.withValues(alpha: 0.5),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      focusNode: _searchFocus,
                      textInputAction: TextInputAction.search,
                      onChanged: (_) => setState(() {}),
                      style: TextStyle(fontSize: 16, color: cs.onSurface),
                      cursorColor: cs.primary,
                      decoration: InputDecoration(
                        isCollapsed: true,
                        border: InputBorder.none,
                        hintText: l10n.library_search_hint,
                        hintStyle: TextStyle(
                          fontSize: 16,
                          color: cs.onSurface.withValues(alpha: 0.5),
                        ),
                      ),
                    ),
                  ),
                  if (_searchController.text.isNotEmpty)
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        _searchController.clear();
                        setState(() {});
                      },
                      child: Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Icon(
                          Broken.close_circle,
                          size: 19,
                          color: cs.onSurface.withValues(alpha: 0.5),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          if (type == null || settings == null)
            sortTrigger
          else
            SizedBox(
              width: 46,
              height: 46,
              child: AdaptiveOverlayMenuButton(
                menuWidth: 280,
                trigger: sortTrigger,
                contentBuilder: (close) => LibraryFilterSortMenu(
                  itemType: type,
                  settings: settings,
                  entries: entriesForType,
                  close: close,
                  onSelect: _enterSelection,
                  initialLevel: LibraryMenuLevel.sort,
                  onManageCategories: () => _showManageCategories(context, type),
                ),
              ),
            ),
        ],
      ),
    );
  }
  // ── Open random manga ──────────────────────────────────────────────────────
  void _openRandom(List<Manga> mangaList) {
    if (mangaList.isEmpty) return;
    final randomManga = (List.of(mangaList)..shuffle()).first;
    pushToMangaReaderDetail(
      ref: ref,
      archiveId: randomManga.isLocalArchive ?? false ? randomManga.id : null,
      knownMangaId: randomManga.id,
      context: context,
      lang: randomManga.lang!,
      mangaM: randomManga,
      source: randomManga.source!,
      sourceId: randomManga.sourceId,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = l10nLocalizations(context)!;
    final cs = Theme.of(context).colorScheme;

    final settingsAsync = ref.watch(getSettingsStreamProvider);
    final settingsList = settingsAsync.asData?.value ?? <Settings>[];
    final settings = settingsList.isNotEmpty ? settingsList.first : null;
    if (settings != null) _cachedSettings = settings;

    final entries = _tabEntries();
    final mangaList = entries[_currentType] ?? const <Manga>[];

    final isSelecting =
        ref.watch(isLongPressedStateProvider) ||
        ref.watch(mangasListStateProvider).isNotEmpty;
    final type = _selectedType;

    return SafeArea(
      bottom: false,
      child: PopScope(
        canPop: !isSelecting && _searchController.text.isEmpty,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (_searchController.text.isNotEmpty) {
            _searchController.clear();
            _searchFocus.unfocus();
            setState(() {});
            return;
          }
          if (isSelecting) {
            ref.read(mangasListStateProvider.notifier).clear();
            ref.read(isLongPressedStateProvider.notifier).update(false);
          }
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildTopBar(context, cs),
            _buildHeader(l10n, cs, mangaList),
            _buildTabs(l10n, cs, entries),
            const SizedBox(height: 12),
            _buildTools(l10n, cs, entries),
            Expanded(
              child: type == null
                  ? const _ShortsPlaceholder()
                  : LibraryScreen(
                      key: ValueKey('lib_${type.name}'),
                      itemType: type,
                      presetInput: null,
                      hideOwnAppBar: true,
                      externalSearchQuery: _searchController.text,
                      externalCategoryId: -1,
                      reotakuLayout: true,
                    ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Three-dots popup ───────────────────────────────────────────────────────
  Widget _buildThreeDotsBtn(
    BuildContext context,
    dynamic l10n,
    List<Manga> mangaList, {
    double size = _kActionBtnSize,
    double iconSize = _kActionBtnIconSize,
  }) {
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: cs.surfaceContainerHighest,
        ),
        child: ClipOval(
          child: AdaptiveOverlayMenuButton(
            menuWidth: 288,
            trigger: Icon(
              Broken.more,
              color: cs.onSurface.withValues(alpha: 0.75),
              size: iconSize,
            ),
            contentBuilder: (close) {
              if (_selectedType == null) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AdaptiveOverlayItem(
                      icon: Broken.clock,
                      label: l10n.media_soon,
                      onTap: close,
                    ),
                  ],
                );
              }
              return _LibraryOverflowPanel(
                l10n: l10n,
                showTorrent: _currentType == ItemType.anime,
                onUpdateLibrary: () => updateLibrary(
                  ref: ref,
                  context: context,
                  mangaList: mangaList,
                  itemType: _currentType,
                ),
                onReindexDownloads: () => _runMaintenance(
                  context,
                  notifTitle: l10n.settings_reindex_downloads,
                  busyMessage: l10n.settings_reindexing,
                  run: (onProgress) => reindexDownloadsFromExtensions(
                    ref: ref,
                    onProgress: onProgress,
                    itemType: _currentType,
                  ),
                  message: (result) =>
                      extensionRelinkToastMessage(l10n, result),
                ),
                onRandom: () => _openRandom(mangaList),
                onImport: () => showImportLocalDialog(context, _currentType),
                onTorrent: () => addTorrent(context),
                onSettings: () => context.push('/librarySettings'),
                onSelect: _enterSelection,
                activityItems: [
                  _LibraryMenuItem(
                    icon: Broken.clock,
                    label: l10n.history,
                    onTap: () => context.push('/history'),
                  ),
                  _LibraryMenuItem(
                    icon: Broken.notification_1,
                    label: l10n.updates,
                    onTap: () => context.push('/updates'),
                  ),
                  _LibraryMenuItem(
                    icon: Broken.calendar,
                    label: l10n.schedule,
                    onTap: () => context.push('/schedule'),
                  ),
                  _LibraryMenuItem(
                    icon: Broken.document_download,
                    label: l10n.downloads,
                    onTap: () => context.push('/downloads'),
                  ),
                ],
                maintenanceItems: [
                  _LibraryMenuItem(
                    icon: Broken.folder_favorite,
                    label: l10n.settings_downloads_not_in_library,
                    subtitle: l10n.settings_downloads_not_in_library_desc,
                    onTap: () => _runMaintenance(
                      context,
                      notifTitle: l10n.settings_downloads_not_in_library,
                      busyMessage: l10n.settings_checking,
                      run: (onProgress) => addDownloadedToLibrary(
                        onProgress: onProgress,
                        itemType: _currentType,
                      ),
                      message: (added) => addDownloadedToastMessage(l10n, added),
                    ),
                  ),
                  _LibraryMenuItem(
                    icon: Broken.link_2,
                    label: l10n.local_link_action,
                    subtitle: l10n.local_link_action_desc,
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => LocalSourceReassignmentScreen(
                            itemType: _currentType,
                          ),
                        ),
                      );
                    },
                  ),
                  _LibraryMenuItem(
                    icon: Broken.trash,
                    label: l10n.settings_purge_missing_downloads,
                    subtitle: l10n.settings_purge_missing_downloads_desc,
                    onTap: () => _runMaintenance(
                      context,
                      notifTitle: l10n.settings_purge_missing_downloads,
                      busyMessage: l10n.settings_checking,
                      run: (onProgress) => purgeMissingDownloads(
                        onProgress: onProgress,
                        itemType: _currentType,
                      ),
                      message: (purged) => purgeMissingToastMessage(l10n, purged),
                    ),
                  ),
                  _LibraryMenuItem(
                    icon: Broken.image,
                    label: l10n.settings_refresh_library_covers,
                    subtitle: l10n.settings_refreshing_covers,
                    onTap: () => _runMaintenance(
                      context,
                      notifTitle: l10n.settings_refresh_library_covers,
                      busyMessage: l10n.settings_refreshing_covers,
                      run: (onProgress) => refreshLibraryCovers(
                        onProgress: onProgress,
                        itemType: _currentType,
                        ref: ref,
                      ),
                      message: (_) => l10n.cover_updated,
                    ),
                  ),
                  _LibraryMenuItem(
                    icon: Broken.gallery_slash,
                    label: l10n.library_clear_image_cache,
                    subtitle: l10n.library_clear_image_cache_desc,
                    onTap: () {
                      PaintingBinding.instance.imageCache
                        ..clear()
                        ..clearLiveImages();
                      botToast(l10n.cache_cleared);
                    },
                  ),
                ],
                onClose: close,
              );
            },
          ),
        ),
      ),
    );
  }

  /// Runs one maintenance action behind a blocking progress dialog and a system
  /// progress notification.
  ///
  /// These scans walk every download record and hit the filesystem, so they can
  /// take a few seconds on a large library. The old code fired a toast and
  /// returned immediately, which is why the action looked like it did nothing
  /// and the final toast often never appeared (the toast was posted, then the
  /// screen moved on). A modal barrier keeps the UI honest, a real progress bar
  /// in the notification keeps the user informed when they background the app,
  /// and the final toast lands on the screen the user is still looking at.
  Future<void> _runMaintenance<T>(
    BuildContext context, {
    required String notifTitle,
    required String busyMessage,
    required Future<T> Function(MaintenanceProgress onProgress) run,
    required String Function(T) message,
  }) async {
    final l10n = l10nLocalizations(context)!;
    final locale = Localizations.localeOf(context);
    final notif = MaintenanceNotificationService.instance;
    await notif.start(notifTitle, locale);
    if (!context.mounted) return;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _MaintenanceProgressDialog(message: busyMessage),
    );
    try {
      final result = await run(
        (done, total) => notif.update(notifTitle, done, total),
      );
      await notif.finish(notifTitle, message(result));
      if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
      if (context.mounted) botToast(message(result));
    } catch (_) {
      await notif.cancel();
      if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
      if (context.mounted) botToast(l10n.settings_error);
    }
  }

  void _showManageCategories(BuildContext context, ItemType itemType) {
    showDialog<void>(
      context: context,
      builder: (_) => _ManageCategoriesSheet(itemType: itemType),
    );
  }
}

// ─── Manage Categories Sheet ──────────────────────────────────────────────────
class _ManageCategoriesSheet extends ConsumerStatefulWidget {
  final ItemType itemType;
  const _ManageCategoriesSheet({required this.itemType});

  @override
  ConsumerState<_ManageCategoriesSheet> createState() =>
      _ManageCategoriesSheetState();
}

class _ManageCategoriesSheetState
    extends ConsumerState<_ManageCategoriesSheet> {
  final TextEditingController _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _delete(Category cat) async {
    if (cat.id == null) return;
    await isar.writeTxn(() => isar.categorys.delete(cat.id!));
  }

  Future<void> _add(List<Category> existing) async {
    final name = _ctrl.text.trim();
    if (name.isEmpty) return;
    final cat = Category(
      name: name,
      forItemType: widget.itemType,
      pos: existing.length,
    );
    await isar.writeTxn(() => isar.categorys.put(cat));
    _ctrl.clear();
    setState(() {});
  }

  void _showEditCategory(BuildContext context, Category cat) {
    final cs = Theme.of(context).colorScheme;
    final nameCtrl = TextEditingController(text: cat.name ?? '');

    showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 48),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440, maxHeight: 560),
          child: Container(
          decoration: BoxDecoration(
            color: cs.surface,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            children: [
              // Handle
              Container(
                margin: const EdgeInsets.only(top: 10),
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: cs.onSurface.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Row(
                  children: [
                    Icon(Broken.edit, color: cs.primary, size: 22),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Edit Category',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurface,
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: cs.onSurface.withValues(alpha: 0.08),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Broken.close_circle,
                          color: cs.onSurface.withValues(alpha: 0.60),
                          size: 18,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Divider(color: cs.outline.withValues(alpha: 0.15), height: 1),
              // Content
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    // Name field
                    Text(
                      'Name',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface.withValues(alpha: 0.60),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      height: 48,
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: cs.outline.withValues(alpha: 0.12),
                        ),
                      ),
                      child: TextField(
                        controller: nameCtrl,
                        style: TextStyle(color: cs.onSurface, fontSize: 14.5),
                        decoration: InputDecoration(
                          hintText: 'Category name',
                          hintStyle: TextStyle(
                            color: cs.onSurface.withValues(alpha: 0.35),
                          ),
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    // Quick icon picker
                    Text(
                      'Icon',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: cs.onSurface.withValues(alpha: 0.60),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children:
                          [
                            Broken.tag,
                            Broken.book,
                            Broken.video,
                            Broken.music,
                            Broken.game,
                            Broken.star_1,
                            Broken.heart,
                            Broken.flash_1,
                            Broken.crown_1,
                            Broken.cpu,
                            Broken.danger,
                            Broken.document_text,
                          ].map((icon) {
                            return GestureDetector(
                              onTap: () {
                                // Store selected icon for saving
                              },
                              child: Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: cs.surfaceContainerHigh,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: icon == Broken.tag
                                        ? cs.primary.withValues(alpha: 0.50)
                                        : cs.outline.withValues(alpha: 0.08),
                                  ),
                                ),
                                child: Icon(
                                  icon,
                                  size: 18,
                                  color: icon == Broken.tag
                                      ? cs.primary
                                      : cs.onSurface.withValues(alpha: 0.45),
                                ),
                              ),
                            );
                          }).toList(),
                    ),
                    const SizedBox(height: 24),
                    // Save button
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: TextButton(
                        onPressed: () async {
                          final newName = nameCtrl.text.trim();
                          if (newName.isNotEmpty && cat.id != null) {
                            cat.name = newName;
                            await isar.writeTxn(() => isar.categorys.put(cat));
                          }
                          Navigator.pop(context);
                        },
                        style: TextButton.styleFrom(
                          backgroundColor: cs.primary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          'Save',
                          style: TextStyle(
                            color: cs.onSurface,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ],
          ),
        ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final catsAsync = ref.watch(
      getMangaCategorieStreamProvider(itemType: widget.itemType),
    );
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 640),
        child: Container(
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          children: [
            // Handle
            Container(
              margin: const EdgeInsets.only(top: 10),
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: cs.onSurface.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: cs.primary.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Broken.tag, color: cs.primary, size: 22),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.l10n.manage_categories,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          context.l10n.manage_categories_subtitle,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ),
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: cs.onSurface.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Icon(
                        Broken.close_circle,
                        color: cs.onSurface.withValues(alpha: 0.60),
                        size: 18,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Divider(color: cs.outline.withValues(alpha: 0.15), height: 20),
            // Category list + add field
            Expanded(
              child: catsAsync.when(
                data: (cats) => ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    for (int ci = 0; ci < cats.length; ci++)
                      _CatRow(
                        cat: cats[ci],
                        itemType: widget.itemType,
                        onDelete: () => _delete(cats[ci]),
                        onEdit: () => _showEditCategory(context, cats[ci]),
                      ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            height: 46,
                            decoration: BoxDecoration(
                              color: cs.surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: cs.outline.withValues(alpha: 0.15),
                              ),
                            ),
                            child: TextField(
                              controller: _ctrl,
                              style: TextStyle(
                                color: cs.onSurface,
                                fontSize: 14,
                              ),
                              decoration: InputDecoration(
                                hintText: 'New category name',
                                hintStyle: TextStyle(
                                  color: cs.onSurface.withValues(alpha: 0.38),
                                ),
                                border: InputBorder.none,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        GestureDetector(
                          onTap: () => _add(cats),
                          child: Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(
                              color: cs.primary,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              Broken.element_plus,
                              color: cs.onSurface,
                              size: 20,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: TextButton(
                        onPressed: () => Navigator.pop(context),
                        style: TextButton.styleFrom(
                          backgroundColor: cs.surfaceContainerHigh,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          'Done',
                          style: TextStyle(
                            color: cs.onSurface,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 32),
                  ],
                ),
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(
                  child: Text(
                    'Error: $e',
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

// ─── Category row (in manage sheet) ──────────────────────────────────────────
class _CatRow extends ConsumerWidget {
  final Category cat;
  final ItemType itemType;
  final VoidCallback onDelete;
  final VoidCallback? onEdit;

  const _CatRow({
    required this.cat,
    required this.itemType,
    required this.onDelete,
    this.onEdit,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = l10nLocalizations(context)!;
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final count = ref
        .watch(
          getAllMangaStreamProvider(categoryId: cat.id, itemType: itemType),
        )
        .maybeWhen(data: (l) => l.length, orElse: () => 0);
    final totalCountAsync = ref.watch(
      getAllMangaStreamProvider(categoryId: null, itemType: itemType),
    );
    final totalCount = totalCountAsync.maybeWhen(
      data: (l) => l.length,
      orElse: () => 1,
    );
    final percent = totalCount > 0 ? ((count / totalCount) * 100).round() : 0;

    // Reading count: items in category where isRead == false
    final readingCount = ref
        .watch(
          getAllMangaStreamProvider(categoryId: cat.id, itemType: itemType),
        )
        .maybeWhen(
          data: (l) =>
              l.where((m) => m.lastRead == null || m.lastRead == 0).length,
          orElse: () => 0,
        );

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: isDark
            ? cs.onSurface.withValues(alpha: 0.04)
            : cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark
              ? cs.onSurface.withValues(alpha: 0.06)
              : cs.outline.withValues(alpha: 0.08),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onEdit,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    // Icon badge
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            cs.primary.withValues(alpha: 0.20),
                            cs.primary.withValues(alpha: 0.10),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(Broken.tag, size: 17, color: cs.primary),
                    ),
                    const SizedBox(width: 12),
                    // Name + description
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            cat.name ?? '',
                            style: TextStyle(
                              color: cs.onSurface,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (cat.name != null && cat.name!.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                context.l10n.library_items_percent(
                                  count,
                                  percent,
                                ),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: cs.onSurface.withValues(alpha: 0.40),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    // Delete button
                    GestureDetector(
                      onTap: onDelete,
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: cs.error.withValues(alpha: 0.08),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Broken.trash,
                          color: cs.error.withValues(alpha: 0.65),
                          size: 16,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // Stats row
                Row(
                  children: [
                    _statChip(
                      icon: Broken.book,
                      label: l10n.library_entries_count(count),
                      cs: cs,
                    ),
                    const SizedBox(width: 8),
                    _statChip(
                      icon: Broken.eye,
                      label: l10n.library_reading_count(readingCount),
                      cs: cs,
                    ),
                    const SizedBox(width: 8),
                    _statChip(icon: Broken.chart_2, label: '$percent%', cs: cs),
                  ],
                ),
                const SizedBox(height: 8),
                // Progress bar
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: percent / 100.0,
                    minHeight: 4,
                    backgroundColor: cs.surfaceContainerHighest,
                    valueColor: AlwaysStoppedAnimation(cs.primary),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _statChip({
    required IconData icon,
    required String label,
    required ColorScheme cs,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: cs.onSurface.withValues(alpha: 0.45)),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: cs.onSurface.withValues(alpha: 0.50),
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Library sub-menu sheet (Activity / Maintenance) ─────────────────────────

/// A single row inside the library three-dots overlay.
class _LibraryMenuItem {
  const _LibraryMenuItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.subtitle,
  });

  final IconData icon;
  final String label;
  final String? subtitle;
  final VoidCallback onTap;
}

/// Three-dots panel shared with the filter overlay: Activity and Maintenance
/// open their options *inside* the same glass box instead of spawning a
/// bottom sheet.
class _LibraryOverflowPanel extends StatefulWidget {
  const _LibraryOverflowPanel({
    required this.l10n,
    required this.showTorrent,
    required this.activityItems,
    required this.maintenanceItems,
    required this.onUpdateLibrary,
    required this.onReindexDownloads,
    required this.onRandom,
    required this.onImport,
    required this.onTorrent,
    required this.onSettings,
    required this.onSelect,
    required this.onClose,
  });

  final dynamic l10n;
  final bool showTorrent;
  final List<_LibraryMenuItem> activityItems;
  final List<_LibraryMenuItem> maintenanceItems;
  final VoidCallback onUpdateLibrary;
  final VoidCallback onReindexDownloads;
  final VoidCallback onRandom;
  final VoidCallback onImport;
  final VoidCallback onTorrent;
  final VoidCallback onSettings;
  final VoidCallback onSelect;
  final VoidCallback onClose;

  @override
  State<_LibraryOverflowPanel> createState() => _LibraryOverflowPanelState();
}

enum _LibraryOverflowPage { root, activity, maintenance }

class _LibraryOverflowPanelState extends State<_LibraryOverflowPanel> {
  _LibraryOverflowPage _page = _LibraryOverflowPage.root;

  void _run(VoidCallback action) {
    widget.onClose();
    action();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = widget.l10n;
    final children = <Widget>[];
    if (_page == _LibraryOverflowPage.root) {
      children.addAll([
        AdaptiveOverlayItem(
          icon: Broken.refresh_left_square,
          label: l10n.update_library,
          onTap: () => _run(widget.onUpdateLibrary),
        ),
        AdaptiveOverlayItem(
          icon: Broken.shuffle,
          label: l10n.open_random_entry,
          onTap: () => _run(widget.onRandom),
        ),
        AdaptiveOverlayItem(
          icon: Broken.folder_add,
          label: l10n.import,
          onTap: () => _run(widget.onImport),
        ),
        AdaptiveOverlayItem(
          icon: Broken.tick_square,
          label: l10n.common_select,
          onTap: () => _run(widget.onSelect),
        ),
        AdaptiveOverlayItem(
          icon: Broken.refresh_left_square,
          label: l10n.settings_reindex_downloads,
          subtitle: l10n.settings_reindex_downloads_desc,
          onTap: () => _run(widget.onReindexDownloads),
        ),
        if (widget.showTorrent)
          AdaptiveOverlayItem(
            icon: Broken.video,
            label: l10n.torrent_stream,
            onTap: () => _run(widget.onTorrent),
          ),
        const AdaptiveOverlayDivider(),
        AdaptiveOverlayItem(
          icon: Broken.clock,
          label: l10n.library_menu_activity,
          trailing: const Icon(Broken.arrow_right_3, size: 14),
          onTap: () => setState(() => _page = _LibraryOverflowPage.activity),
        ),
        AdaptiveOverlayItem(
          icon: Broken.setting,
          label: l10n.library_menu_maintenance,
          trailing: const Icon(Broken.arrow_right_3, size: 14),
          onTap: () => setState(() => _page = _LibraryOverflowPage.maintenance),
        ),
        const AdaptiveOverlayDivider(),
        AdaptiveOverlayItem(
          icon: Broken.setting_2,
          label: l10n.library_settings_title,
          onTap: () => _run(widget.onSettings),
        ),
      ]);
    } else {
      final isActivity = _page == _LibraryOverflowPage.activity;
      final items = isActivity ? widget.activityItems : widget.maintenanceItems;
      children.addAll([
        AdaptiveOverlayItem(
          icon: Broken.arrow_left_2,
          label: isActivity
              ? l10n.library_menu_activity
              : l10n.library_menu_maintenance,
          onTap: () => setState(() => _page = _LibraryOverflowPage.root),
        ),
        const AdaptiveOverlayDivider(),
        for (final item in items)
          AdaptiveOverlayItem(
            icon: item.icon,
            label: item.label,
            subtitle: item.subtitle,
            onTap: () => _run(item.onTap),
          ),
      ]);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }
}

/// Blocking progress dialog shown while a maintenance scan runs.
class _MaintenanceProgressDialog extends StatelessWidget {
  const _MaintenanceProgressDialog({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2.2),
            ),
            const SizedBox(width: 16),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );
  }
}

/// Placeholder tab for the third media type the user is still designing.
class _ShortsPlaceholder extends StatelessWidget {
  const _ShortsPlaceholder();

  @override
  Widget build(BuildContext context) {
    final l10n = l10nLocalizations(context)!;
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Broken.video,
              size: 44,
              color: cs.onSurfaceVariant.withValues(alpha: 0.45),
            ),
            const SizedBox(height: 14),
            Text(
              l10n.library_tab_shorts,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              l10n.media_soon,
              style: TextStyle(
                fontSize: 15,
                color: cs.onSurfaceVariant.withValues(alpha: 0.7),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Icon button used by the re:otaku-style top bar. The optional badge shows
/// the number of pending library updates without adding a second row.
class _TopBarIcon extends StatelessWidget {
  const _TopBarIcon({
    required this.icon,
    required this.onTap,
    this.iconSize = 22,
    this.badgeCount = 0,
  });

  final IconData icon;
  final VoidCallback onTap;
  final double iconSize;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final iconWidget = Icon(icon, size: iconSize, color: cs.onSurface);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: 40,
        height: 40,
        child: Center(
          child: badgeCount > 0
              ? Badge(
                  backgroundColor: cs.error,
                  textColor: cs.onError,
                  label: Text(
                    badgeCount > 99 ? '99+' : '$badgeCount',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: iconWidget,
                )
              : iconWidget,
        ),
      ),
    );
  }
}

