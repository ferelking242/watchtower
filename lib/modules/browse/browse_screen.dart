import 'dart:io' if (dart.library.js_interop) 'package:watchtower/utils/io_stub.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:isar_community/isar.dart';
import 'package:watchtower/main.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/models/source.dart';
import 'package:watchtower/modules/more/settings/reader/providers/reader_state_provider.dart';
import 'package:watchtower/l10n/generated/app_localizations.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:watchtower/providers/storage_provider.dart';
import 'package:watchtower/modules/browse/sources/sources_screen.dart';
import 'package:watchtower/modules/browse/widgets/browse_source_filter_menu.dart';
import 'package:watchtower/modules/browse/widgets/custom_sections_sheet.dart';
import 'package:watchtower/services/fetch_item_sources.dart';
import 'package:watchtower/services/fetch_sources_list.dart';
import 'package:watchtower/utils/adaptive_overlay_menu.dart';
import 'package:watchtower/utils/concurrency.dart';
import 'package:watchtower/utils/display_fonts.dart';
import 'package:watchtower/utils/item_type_icons.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';

class BrowseScreen extends ConsumerStatefulWidget {
  const BrowseScreen({super.key});

  @override
  ConsumerState<BrowseScreen> createState() => _BrowseScreenState();
}

/// Sub-section inside a single content type (Sources / Extensions / Marketplace).
enum BrowseSection { sources, extensions, marketplace }

class _BrowseScreenState extends ConsumerState<BrowseScreen>
      with TickerProviderStateMixin {
    late TabController _tabBarController;
    final _searchController = TextEditingController();
    BrowseSourceFilters _sourceFilters = const BrowseSourceFilters();

    List<ItemType> _types = [];

  ItemType get _activeType => _types[_tabBarController.index];

    bool _diagnosing = false;
    bool _bulkWorking = false;

    static List<ItemType> _computeTypes(List<String> hideItems) => [
          if (!hideItems.contains("/AnimeLibrary")) ItemType.anime,
          if (!hideItems.contains("/MangaLibrary")) ItemType.manga,
          if (!hideItems.contains("/NovelLibrary")) ItemType.novel,
          if (!hideItems.contains("/MusicLibrary")) ItemType.music,
          if (!hideItems.contains("/GameLibrary")) ItemType.game,
          if (!hideItems.contains("/ShortLibrary")) ItemType.short,
          // L'onglet Plugins dédié a été supprimé : toutes les extensions
          // (manga/anime/novel/music) se gèrent depuis le Marketplace.
        ];

    static bool _typesEqual(List<ItemType> a, List<ItemType> b) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (a[i] != b[i]) return false;
      }
      return true;
    }

    void _initTabController(List<ItemType> types, {int initialIndex = 0}) {
      _tabBarController = TabController(
        length: types.length,
        initialIndex: initialIndex.clamp(0, types.length.clamp(0, 9999)),
        vsync: this,
      );
      _tabBarController.addListener(() {
        _checkPermission();
        if (mounted) setState(() {});
      });
    }

    void _applyNewTypes(List<ItemType> newTypes) {
      final prevIndex = _tabBarController.index;
      // Clamp to the valid range for the new type list so animateTo never
      // throws "Invalid argument: index out of range".
      final newIndex = prevIndex.clamp(0, (newTypes.length - 1).clamp(0, 9999));

      _types = newTypes;
      // Create the new controller BEFORE disposing the old one so that the
      // current frame's TabBar/TabBarView never reads a disposed controller.
      final oldController = _tabBarController;
      _initTabController(newTypes, initialIndex: newIndex);
      // Defer disposal to after the current frame so the widget tree has
      // already been rebuilt with the new controller.
      WidgetsBinding.instance.addPostFrameCallback((_) => oldController.dispose());
    }

    @override
    void initState() {
      super.initState();
      _types = _computeTypes(ref.read(hideItemsStateProvider));
      _initTabController(_types);
    }

  Future<void> _checkPermission() async {
    await StorageProvider().requestPermission(requestIfNeeded: false);
  }

  @override
  void dispose() {
    _tabBarController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _runDiagnostics(BuildContext context, ItemType type) async {
    context.push('/extensionDiagnostic', extra: type);
  }

  // ── Bulk operations ────────────────────────────────────────────────────────

  Future<void> _installAllExtensions(BuildContext context, ItemType type) async {
    if (_bulkWorking) return;
    final l10n = l10nLocalizations(context)!;
    setState(() => _bulkWorking = true);
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 999),
        content: Row(children: [
          SizedBox(width: 16, height: 16,
              child: CircularProgressIndicator(strokeWidth: 2)),
          SizedBox(width: 12),
          Expanded(child: Text(l10n.browse_installing_all)),
        ]),
      ),
    );
    try {
      final sources = isar.sources
          .filter()
          .itemTypeEqualTo(type)
          .isAddedEqualTo(false)
          .findAllSync();
      int done = 0;
      for (final src in sources) {
        try {
          final provider = fetchItemSourcesListProvider(
            id: src.id, reFresh: true, itemType: src.itemType);
          ref.invalidate(provider);
          await ref.read(provider.future);
          done++;
        } catch (_) {}
      }
      if (context.mounted) {
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(l10n.browse_installed_count(done)),
          duration: const Duration(seconds: 3),
        ));
      }
    } finally {
      if (mounted) setState(() => _bulkWorking = false);
    }
  }

  void _uninstallAllExtensions(BuildContext context, ItemType type) {
    final l10n = l10nLocalizations(context)!;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.browse_uninstall_all_title),
        content: Text(l10n.browse_uninstall_all_body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              final sources = isar.sources
                  .filter()
                  .itemTypeEqualTo(type)
                  .isAddedEqualTo(true)
                  .findAllSync();
              isar.writeTxnSync(() {
                final now = DateTime.now().millisecondsSinceEpoch;
                for (final s in sources) {
                  if (!(s.isObsolete ?? false)) {
                    isar.sources.putSync(s
                      ..sourceCode = ''
                      ..isAdded = false
                      ..isPinned = false
                      ..updatedAt = now);
                  } else {
                    isar.sources.deleteSync(s.id!);
                  }
                }
              });
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                behavior: SnackBarBehavior.floating,
                content: Text(l10n.browse_uninstalled_count(sources.length)),
                duration: const Duration(seconds: 3),
              ));
            },
            child: Text(l10n.uninstall),
          ),
        ],
      ),
    );
  }

  Future<void> _updateAllExtensions(BuildContext context, ItemType type) async {
    if (_bulkWorking) return;
    final l10n = l10nLocalizations(context)!;
    setState(() => _bulkWorking = true);
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 999),
        content: Row(children: [
          SizedBox(width: 16, height: 16,
              child: CircularProgressIndicator(strokeWidth: 2)),
          SizedBox(width: 12),
          Expanded(child: Text(l10n.browse_updating_all)),
        ]),
      ),
    );
    try {
      final sources = isar.sources
          .filter()
          .itemTypeEqualTo(type)
          .isAddedEqualTo(true)
          .findAllSync()
              .where(hasPendingExtensionUpdate)
          .toList();
      int done = 0;
      // Each extension is an independent download from its own repo; running
      // them one at a time made "update all" wait for the sum of every fetch.
      await forEachParallel<Source>(sources, kNetworkConcurrency, (src) async {
        try {
          await ref.read(
            fetchItemSourcesListProvider(
              id: src.id,
              reFresh: true,
              itemType: src.itemType,
            ).future,
          );
          done++;
        } catch (_) {}
      }, propagateErrors: false);
      if (context.mounted) {
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(l10n.browse_updated_count(done)),
          duration: const Duration(seconds: 3),
        ));
      }
    } finally {
      if (mounted) setState(() => _bulkWorking = false);
    }
  }

  // ── Random source opener ───────────────────────────────────────────────────

  void _openRandomSource(BuildContext context, ItemType type) {
    final l10n = l10nLocalizations(context)!;
    final sources = isar.sources
        .filter()
        .itemTypeEqualTo(type)
        .isAddedEqualTo(true)
        .isActiveEqualTo(true)
        .findAllSync()
        .where((s) => !(s.name == 'local' && (s.lang?.isEmpty ?? true)))
        .where((s) => s.sourceCode != null && s.sourceCode!.isNotEmpty)
        .toList();
    if (sources.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(l10n.browse_no_active_source),
        duration: const Duration(seconds: 2),
      ));
      return;
    }
    final src = sources[math.Random().nextInt(sources.length)];
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      content: Text(l10n.browse_opening_source(src.name ?? '')),
      duration: const Duration(seconds: 2),
    ));
    switch (src.itemType) {
      case ItemType.short:
        context.push('/shortHome', extra: src);
      case ItemType.anime:
        context.push('/watchExtensionHome', extra: src);
      case ItemType.novel:
        context.push('/novelHome', extra: (src, false));
      default:
        context.push('/mangaHome', extra: (src, false));
    }
  }

  // ── How To ─────────────────────────────────────────────────────────────────

  void _openHowTo(BuildContext context, ItemType type) {
    context.push('/localHowTo', extra: type);
  }

  // ── AppBar actions ─────────────────────────────────────────────────────────

  List<Source> _installedSources(ItemType type) {
    try {
      return isar.sources.where().findAllSync().where(
        (source) => source.itemType == type && source.isAdded == true,
      ).toList();
    } catch (_) {
      return const [];
    }
  }

  Widget _buildSourceFilterButton(BuildContext context, ItemType type) {
    final theme = Theme.of(context);
    final active = _sourceFilters.hasAny || _searchController.text.isNotEmpty;
    return AdaptiveOverlayMenuButton(
      menuWidth: 300,
      trigger: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Icon(
          // Same filter glyph as the Library, so filtering reads the same on
          // every surface; only the colour marks an active filter.
          Broken.filter,
          size: 20,
          color: active
              ? theme.colorScheme.primary
              : theme.hintColor.withValues(alpha: 0.8),
        ),
      ),
      contentBuilder: (_) => BrowseSourceFilterMenu(
        filters: _sourceFilters,
        availableSources: _installedSources(type),
        searchQuery: _searchController.text,
        onSearchChanged: _setSearchQuery,
        onChanged: (filters) => setState(() => _sourceFilters = filters),
      ),
    );
  }

  void _setSearchQuery(String value) {
    if (_searchController.text != value) {
      _searchController.value = TextEditingValue(
        text: value,
        selection: TextSelection.collapsed(offset: value.length),
      );
    }
    if (mounted) setState(() {});
  }

  List<Widget> _appBarActions(BuildContext context) {
    final l10n = l10nLocalizations(context)!;
    final theme = Theme.of(context);
    if (_types.isEmpty) return const [];
    final type = _activeType;
    final filterButton = _buildSourceFilterButton(context, type);
    return [
      GestureDetector(
        onLongPress: () => context.push('/extensionDiagnostic', extra: type),
        child: IconButton(
          tooltip: l10n.browse_global_search_tooltip,
          splashRadius: 20,
          onPressed: () => context.push('/globalSearch', extra: (null, type)),
          icon: Icon(Icons.travel_explore_rounded, color: theme.hintColor),
        ),
      ),
      filterButton,
      AdaptiveOverlayMenu<_SrcMenuAction>(
        tooltip: l10n.browse_more_options,
        icon: Icon(Broken.more_2, color: theme.hintColor),
        menuWidth: 240,
        onSelected: (action) => _handleSrcMenuAction(context, type, action),
        itemBuilder: (ctx) => [
          PopupMenuItem(
            value: _SrcMenuAction.market,
            child: _MenuRow(
              icon: Icons.storefront_rounded,
              label: l10n.browse_marketplace,
            ),
          ),
          const PopupMenuDivider(),
          PopupMenuItem(
            value: _SrcMenuAction.customSections,
            child: _MenuRow(
              icon: Broken.folder_2,
              label: l10n.browse_custom_sections,
            ),
          ),
          const PopupMenuDivider(),
          PopupMenuItem(
            value: _SrcMenuAction.howTo,
            child: _MenuRow(
              icon: Icons.help_outline_rounded,
              label: l10n.browse_how_to_local_source,
            ),
          ),
          PopupMenuItem(
            value: _SrcMenuAction.openRandomSource,
            child: _MenuRow(
              icon: Icons.shuffle_rounded,
              label: l10n.browse_random_source,
            ),
          ),
          const PopupMenuDivider(),
          PopupMenuItem(
            value: _SrcMenuAction.diagnostic,
            child: _MenuRow(
              icon: Icons.bug_report_rounded,
              label: l10n.browse_diagnostic,
            ),
          ),
        ],
      ),
      const SizedBox(width: 4),
    ];
  }

  void _handleSrcMenuAction(
      BuildContext context, ItemType type, _SrcMenuAction action) {
    switch (action) {
      case _SrcMenuAction.market:
        context.push('/marketplace', extra: type);
      case _SrcMenuAction.howTo:
        _openHowTo(context, type);
      case _SrcMenuAction.openRandomSource:
        _openRandomSource(context, type);
      case _SrcMenuAction.diagnostic:
        _runDiagnostics(context, type);
      case _SrcMenuAction.customSections:
        showCustomSectionsManager(context, type);
    }
  }

  PreferredSizeWidget _buildTabBar(BuildContext context, ThemeData theme, AppLocalizations l10n) {
    final screenWidth = MediaQuery.of(context).size.width;
    final tabW = screenWidth / 3;

    Widget makeTab(IconData icon, String label, {Widget? badge}) => SizedBox(
      width: tabW,
      child: Tab(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16),
            const SizedBox(width: 6),
            Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
            if (badge != null) ...[const SizedBox(width: 4), badge],
          ],
        ),
      ),
    );

    return TabBar(
      controller: _tabBarController,
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      padding: EdgeInsets.zero,
      labelPadding: EdgeInsets.zero,
      dividerColor: theme.dividerColor.withValues(alpha: 0.35),
      labelColor: theme.colorScheme.primary,
      unselectedLabelColor: theme.hintColor,
      labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
      unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
      indicator: UnderlineTabIndicator(
        borderSide: BorderSide(
          width: 2.5,
          color: theme.colorScheme.primary,
        ),
        insets: const EdgeInsets.symmetric(horizontal: 20),
      ),
      indicatorSize: TabBarIndicatorSize.tab,
      tabs: [
        ..._types.map((t) => makeTab(
          _typeIcon(t),
          _typeLabel(t, l10n),
          badge: t.isExtensionUpdateRelevant
              ? SizedBox(width: 24, height: 18, child: _extensionUpdateBadge(ref, t))
              : null,
        )),
      ],
    );
  }

  String _typeLabel(ItemType t, AppLocalizations l10n) {
    switch (t) {
      case ItemType.anime:
        return l10n.watch;
      case ItemType.manga:
        return l10n.manga;
      case ItemType.novel:
        return l10n.novel;
      case ItemType.music:
        return l10n.catalog_tab_music;
      case ItemType.game:
        return l10n.catalog_tab_games;
      case ItemType.short:
        return 'Short';
      case ItemType.plugin:
        return l10n.browse_plugins;
    }
  }

  // Same Broken icon set as the History page tabs (via `itemTypeIcon`), so a
  // content type never renders a different glyph from one screen to the next.
  IconData _typeIcon(ItemType t) => itemTypeIcon(t);

  @override
    Widget build(BuildContext context) {
      ref.listen<List<String>>(hideItemsStateProvider, (_, next) {
        final newTypes = _computeTypes(next);
        if (!_typesEqual(newTypes, _types) && mounted) {
          setState(() => _applyNewTypes(newTypes));
        }
      });
      if (_types.isEmpty) return const SizedBox.shrink();
      final l10n = l10nLocalizations(context)!;
      final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        backgroundColor: theme.scaffoldBackgroundColor,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Broken.global_search, size: 22, color: theme.colorScheme.primary),
            const SizedBox(width: 10),
            Text(
              l10n.browse,
              style: TextStyle(
                color: theme.colorScheme.onSurface,
                fontFamily: kMangaDisplayFont,
                fontSize: 27,
                letterSpacing: 1.0,
              ),
            ),
          ],
        ),
        actions: _appBarActions(context),
        bottom: _buildTabBar(context, theme, l10n),
      ),
      body: TabBarView(
        controller: _tabBarController,
        physics: const ClampingScrollPhysics(),
        children: [
          ..._types.map(
            (t) => _BrowseTypeView(
              itemType: t,
              searchQuery: _searchController.text,
              filters: _sourceFilters,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Menu action enum
// ─────────────────────────────────────────────────────────────────────────────

enum _SrcMenuAction {
  market,
  howTo,
  openRandomSource,
  diagnostic,
  customSections,
}

// ─────────────────────────────────────────────────────────────────────────────
// Menu row widget
// ─────────────────────────────────────────────────────────────────────────────

class _MenuRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool danger;
  final bool enabled;

  const _MenuRow({
    required this.icon,
    required this.label,
    this.danger = false,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final color = danger
        ? Colors.red.shade400
        : enabled
            ? null
            : Theme.of(context).disabledColor;
    return Row(
      children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 12),
        Text(label,
            style: TextStyle(
              color: color,
              fontWeight: danger ? FontWeight.w600 : null,
            )),
      ],
    );
  }
}

extension _ItemTypeExt on ItemType {
  bool get isExtensionUpdateRelevant => true;
}

class _BrowseTypeView extends ConsumerStatefulWidget {
  final ItemType itemType;
  final String searchQuery;
  final BrowseSourceFilters filters;
  const _BrowseTypeView({
    required this.itemType,
    required this.searchQuery,
    required this.filters,
  });

  @override
  ConsumerState<_BrowseTypeView> createState() => _BrowseTypeViewState();
}

class _BrowseTypeViewState extends ConsumerState<_BrowseTypeView> {
    @override
    Widget build(BuildContext context) {
      if (widget.itemType == ItemType.music) {
        return SourcesScreen(
          itemType: ItemType.music,
          searchQuery: widget.searchQuery,
          filters: widget.filters,
          onShowExtensions: () => context.push('/marketplace', extra: widget.itemType),
        );
      }
      if (widget.itemType == ItemType.game) {
        return SourcesScreen(
          itemType: ItemType.game,
          searchQuery: widget.searchQuery,
          filters: widget.filters,
          onShowExtensions: () => context.push('/marketplace', extra: widget.itemType),
        );
      }
      // (ItemType.plugin n'est plus listé dans Browse : les extensions et
      // outils natifs vivent dans le Marketplace.)
      return SourcesScreen(
        itemType: widget.itemType,
        searchQuery: widget.searchQuery,
        filters: widget.filters,
        onShowExtensions: () => context.push('/marketplace', extra: widget.itemType),
      );
    }
  }

/// Long-press shortcut on the translate icon: keeps only the device's
/// language active (and English as a fallback). Long-press again to restore.
void _isolateDeviceLanguage(BuildContext context, ItemType itemType) {
  final l10n = l10nLocalizations(context)!;
  String deviceLang;
  try {
    deviceLang = Platform.localeName.split(RegExp('[_-]')).first.toLowerCase();
  } catch (_) {
    deviceLang = 'en';
  }
  final entries = isar.sources
      .filter()
      .itemTypeEqualTo(itemType)
      .findAllSync();

  final isolated = entries.any((s) =>
      (s.isActive ?? false) &&
      s.lang!.toLowerCase() != deviceLang &&
      s.lang!.toLowerCase() != 'en' &&
      s.lang!.toLowerCase() != 'all');

  isar.writeTxnSync(() {
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final s in entries) {
      final lang = s.lang!.toLowerCase();
      final keep = lang == deviceLang || lang == 'en' || lang == 'all';
      isar.sources.putSync(
        s
          ..isActive = isolated ? keep : true
          ..updatedAt = now,
      );
    }
  });

  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 2),
      content: Text(
        isolated
            ? l10n.browse_sources_limited(deviceLang.toUpperCase())
            : l10n.browse_all_languages_restored,
      ),
    ),
  );
}

Widget _extensionUpdateBadge(WidgetRef ref, ItemType itemType) {
  return StreamBuilder(
    stream: isar.sources
        .filter()
        .isActiveEqualTo(true)
        .itemTypeEqualTo(itemType)
        .watch(fireImmediately: true),
    builder: (context, snapshot) {
      if (snapshot.hasData && snapshot.data!.isNotEmpty) {
        final entries = snapshot.data!
            .where((e) => compareVersions(e.version!, e.versionLast!) < 0)
            .toList();
        return entries.isEmpty
            ? const SizedBox.shrink()
            : Badge(
                backgroundColor: Theme.of(context).focusColor,
                label: Text(
                  entries.length.toString(),
                  style: TextStyle(
                    color: Theme.of(context).textTheme.bodySmall!.color,
                  ),
                ),
              );
      }
      return const SizedBox.shrink();
    },
  );
}
