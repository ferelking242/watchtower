import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/eval/model/filter.dart';
import 'package:watchtower/eval/model/m_manga.dart';
import 'package:watchtower/eval/model/m_pages.dart';
import 'package:watchtower/models/layout_component_registry.dart';
import 'package:watchtower/models/source.dart';
import 'package:watchtower/models/ui_layout.dart';
import 'package:watchtower/l10n/generated/app_localizations.dart';
import 'package:watchtower/modules/media/app_ui_components.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:watchtower/modules/media/catalog_filter_sheet.dart';
import 'package:watchtower/modules/media/content_cards.dart';
import 'package:watchtower/modules/media/media_home_widgets.dart';
import 'package:watchtower/modules/media/overlay_filter_menu.dart';
import 'package:watchtower/modules/media/widgets/catalog_bulk_download_sheet.dart';
import 'package:watchtower/modules/manga/home/widgets/manga_home_card_adapter.dart';
import 'package:watchtower/modules/search/shared_search_chrome.dart';
import 'package:watchtower/modules/search/title_suggestions.dart';
import 'package:watchtower/modules/search/tv_search_keyboard.dart';
import 'package:watchtower/tv/tv_focus_ring.dart';
import 'package:watchtower/utils/tv.dart';
import 'package:watchtower/modules/search/extension_search_preview.dart';
import 'package:watchtower/modules/watch/home/extension_home_empty_state.dart';
import 'package:watchtower/services/get_custom_list.dart';
import 'package:watchtower/services/get_filter_list.dart';
import 'package:watchtower/services/isolate_service.dart';
import 'package:watchtower/services/layout_registry.dart';
import 'package:watchtower/services/search.dart';
import 'package:watchtower/utils/adaptive_overlay_menu.dart';
import 'package:watchtower/utils/headers.dart';
import 'package:watchtower/modules/media/extension_image_headers.dart';

/// Extension search — used by watch extensions AND manga/novel home screens.
///
/// Same chrome as the TMDB search (chevron back, compact field with the mic
/// inside, filter + three-dots outside). Empty state: recent searches, popular
/// & latest of the extension as ranked hot tabs. Results use tabs declared by
/// the extension when present; otherwise the screen keeps its legacy "all"
/// tab plus result-derived tabs (genres, author/language, etc.).
/// Sentinel key of the "all results" tab. It is compared against, never shown:
/// the tab renders [AppLocalizations.discover_all] instead.
const String _kAllTab = 'all';

class ExtensionSearchScreen extends ConsumerStatefulWidget {
  final Source source;
  final VoidCallback onClose;
  final ValueChanged<MManga> onOpen;
  final String? initialQuery;

  const ExtensionSearchScreen({
    required this.source,
    required this.onClose,
    required this.onOpen,
    this.initialQuery,
    super.key,
  });

  @override
  ConsumerState<ExtensionSearchScreen> createState() =>
      _ExtensionSearchScreenState();
}

class _ExtensionSearchScreenState extends ConsumerState<ExtensionSearchScreen>
    with TickerProviderStateMixin {
  late final TextEditingController _controller;
  final FocusNode _focus = FocusNode(debugLabel: 'extension-search');

  /// TV on-screen T9 keypad, same docked widget as global search.
  bool _tvKeyboardOpen = false;
  int _tvKeyboardEpoch = 0;

  List<String> _recent = [];
  String _query = '';
  bool _submitted = false;
  Timer? _filterSearchDebounce;
  Timer? _previewDebounce;
  Future<void>? _layoutFuture;
  bool _searchPreviewEnabled = false;
  bool _previewLoading = false;
  List<MManga> _previewResults = const [];
  Object? _previewError;
  int _previewRequestVersion = 0;

  List<MManga>? _results;
  bool _loading = false;
  Object? _error;
  int _page = 1;
  bool _hasNext = true;
  bool _loadingMore = false;
  final _seen = <String>{};

  late TabController _tabs;
  List<String> _tabLabels = const [_kAllTab];
  List<SearchTabLayout> _searchTabs = const [];
  String? _activeSearchTabId;
  final Map<String, List<MManga>> _searchTabResults = {};
  final Map<String, int> _searchTabPages = {};
  final Map<String, bool> _searchTabHasNext = {};
  final Set<String> _loadedSearchTabs = {};
  int _searchRequestVersion = 0;

  List<dynamic> _filterList = [];
  List<dynamic> _activeFilters = [];
  final ValueNotifier<List<dynamic>> _filterNotifier =
      ValueNotifier<List<dynamic>>(const []);

  // Densité d'affichage des résultats, alignée sur la bibliothèque/studios.
  CatalogLayout _layout = CatalogLayout.grid;
  int _columns = 0;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialQuery?.trim() ?? '';
    _controller = TextEditingController(text: initial);
    _query = initial;
    _loadRecent();
    _loadFilterList();
    _tabs = TabController(length: 1, vsync: this);
    if (widget.source.id != null) _layoutFuture = _loadLayout();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Open on the keypad on a television: the platform IME never appears
      // for a read-only field, and waiting for Enter left the page dead.
      if (isTvUi(context)) _openTvKeyboard();
      if (initial.isNotEmpty) _runSearch(initial);
    });
  }

  bool get _isTv => isTvUi(context);

  void _openTvKeyboard() {
    if (!mounted) return;
    setState(() {
      _tvKeyboardOpen = true;
      _tvKeyboardEpoch++;
    });
  }

  void _closeTvKeyboard() {
    if (!mounted) return;
    setState(() => _tvKeyboardOpen = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  void _toggleTvKeyboard() {
    if (_tvKeyboardOpen) {
      _closeTvKeyboard();
    } else {
      _openTvKeyboard();
    }
  }

  void _handleSearchBack() {
    if (_isTv && _tvKeyboardOpen) {
      _closeTvKeyboard();
      return;
    }
    _onBack();
  }

  void _submitTvSearch(String value) {
    setState(() => _tvKeyboardOpen = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
    unawaited(_runSearch(value));
  }

  Widget _buildTvKeyboard({bool sidePanel = false}) {
    return TvSearchKeyboard(
      key: ValueKey(_tvKeyboardEpoch),
      controller: _controller,
      sidePanel: sidePanel,
      autocorrect: true,
      completion: TitleSuggestions.completion,
      onSubmit: () => _submitTvSearch(_controller.text),
      onClose: _closeTvKeyboard,
    );
  }

  void _loadFilterList() {
    try {
      _filterList = getFilterList(source: widget.source);
    } catch (_) {
      _filterList = [];
    }
    _activeFilters = List.from(_filterList);
    _filterNotifier.value = _activeFilters;
  }

  int get _activeFilterCount {
    var count = 0;
    for (final f in _activeFilters) {
      if (f is CheckBoxFilter && f.state) {
        count++;
      } else if (f is TriStateFilter && f.state != 0) {
        count++;
      } else if (f is SelectFilter && f.state != 0) {
        count++;
      } else if (f is GroupFilter) {
        count += _countGroup(f.state);
      }
    }
    return count;
  }

  int _countGroup(List<dynamic> filters) {
    var count = 0;
    for (final f in filters) {
      if (f is CheckBoxFilter && f.state) {
        count++;
      } else if (f is TriStateFilter && f.state != 0) {
        count++;
      } else if (f is SelectFilter && f.state != 0) {
        count++;
      } else if (f is GroupFilter) {
        count += _countGroup(f.state);
      }
    }
    return count;
  }

  void _onFiltersChanged(List<dynamic> filters) {
    _activeFilters = filters;
    _filterNotifier.value = filters;
    if (_submitted) _runSearch(_query);
  }

  void _onFilterSearchChanged(String value) {
    _controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    _onTextChanged(value);
    _filterSearchDebounce?.cancel();
    if (value.trim().isNotEmpty) {
      _filterSearchDebounce = Timer(const Duration(milliseconds: 350), () {
        if (mounted) unawaited(_runSearch(value));
      });
    }
  }

  Future<void> _loadLayout() async {
    await LayoutRegistry.instance.load(widget.source);
    if (!mounted) return;
    final searchLayout = LayoutRegistry.instance
        .get(widget.source)
        .browse
        ?.search;
    final searchPreview = searchLayout?.searchPreview ?? false;
    setState(() {
      _searchPreviewEnabled = searchPreview;
      _searchTabs = searchLayout?.tabs ?? const [];
    });
    if (searchPreview && _controller.text.trim().length >= 2) {
      _scheduleSearchPreview(_controller.text);
    }
  }

  @override
  void dispose() {
    _filterSearchDebounce?.cancel();
    _previewDebounce?.cancel();
    _controller.dispose();
    _focus.dispose();
    _tabs.dispose();
    _filterNotifier.dispose();
    super.dispose();
  }

  String get _recentKey => 'extension_recent_searches_${widget.source.id}';

  Future<void> _loadRecent() async {
    final values = await loadRecentSearches(_recentKey);
    if (!mounted) return;
    setState(() => _recent = values);
  }

  void _onTextChanged(String value) {
    _filterSearchDebounce?.cancel();
    final query = value.trim();
    if (_searchPreviewEnabled && (query != _query || _submitted)) {
      setState(() {
        _searchRequestVersion++;
        _query = query;
        _submitted = false;
        _results = null;
        _error = null;
        _loading = false;
        _previewError = null;
        _loadingMore = false;
        _page = 1;
        _hasNext = true;
        _seen.clear();
        _searchTabResults.clear();
        _searchTabPages.clear();
        _searchTabHasNext.clear();
        _loadedSearchTabs.clear();
        _setTabLabels(const [_kAllTab]);
      });
    } else if (!_searchPreviewEnabled && query.isEmpty && _query.isNotEmpty) {
      setState(() {
        _searchRequestVersion++;
        _query = '';
        _submitted = false;
        _results = null;
        _error = null;
        _loading = false;
        _loadingMore = false;
        _page = 1;
        _hasNext = true;
        _seen.clear();
        _searchTabResults.clear();
        _searchTabPages.clear();
        _searchTabHasNext.clear();
        _loadedSearchTabs.clear();
        _setTabLabels(const [_kAllTab]);
      });
    } else {
      setState(() {});
    }
    _scheduleSearchPreview(value);
  }

  void _scheduleSearchPreview(String raw) {
    _previewDebounce?.cancel();
    final requestVersion = ++_previewRequestVersion;
    final query = raw.trim();
    if (!_searchPreviewEnabled || query.length < 2 || _submitted) {
      if (_previewLoading ||
          _previewResults.isNotEmpty ||
          _previewError != null) {
        setState(() {
          _previewLoading = false;
          _previewResults = const [];
          _previewError = null;
        });
      }
      return;
    }
    _previewDebounce = Timer(const Duration(milliseconds: 280), () {
      unawaited(_loadSearchPreview(query, requestVersion));
    });
  }

  Future<void> _loadSearchPreview(String query, int requestVersion) async {
    if (!mounted || requestVersion != _previewRequestVersion) return;
    setState(() {
      _previewLoading = true;
      _previewResults = const [];
      _previewError = null;
    });
    try {
      final page = await ref.read(
        getCustomListProvider(
          source: widget.source,
          listId: 'search_preview:${Uri.encodeComponent(query)}',
          page: 1,
        ).future,
      );
      if (!mounted || requestVersion != _previewRequestVersion) return;
      setState(() {
        _previewLoading = false;
        _previewResults = page?.list ?? const <MManga>[];
        _previewError = null;
      });
    } catch (error) {
      if (!mounted || requestVersion != _previewRequestVersion) return;
      setState(() {
        _previewLoading = false;
        _previewResults = const [];
        _previewError = error;
      });
    }
  }

  void _retrySearchPreview() {
    final query = _controller.text.trim();
    if (query.length < 2 || _submitted) return;
    _previewDebounce?.cancel();
    ref.invalidate(
      getCustomListProvider(
        source: widget.source,
        listId: 'search_preview:${Uri.encodeComponent(query)}',
        page: 1,
      ),
    );
    final requestVersion = ++_previewRequestVersion;
    unawaited(_loadSearchPreview(query, requestVersion));
  }

  void _setTabLabels(List<String> labels) {
    final nextLabels = labels.isEmpty ? const [_kAllTab] : labels;
    if (_tabs.length != nextLabels.length) {
      final previous = _tabs;
      _tabs = TabController(length: nextLabels.length, vsync: this);
      previous.dispose();
    } else if (_tabs.index != 0) {
      _tabs.index = 0;
    }
    _tabLabels = nextLabels;
    _activeSearchTabId = null;
  }

  Future<void> _runSearch(String raw) async {
    final query = raw.trim();
    if (query.isEmpty) return;
    final requestVersion = ++_searchRequestVersion;
    _previewDebounce?.cancel();
    _previewRequestVersion++;
    setState(() {
      _previewLoading = false;
      _previewResults = const [];
      _previewError = null;
    });
    await (_layoutFuture ?? Future<void>.value());
    if (!mounted || requestVersion != _searchRequestVersion) return;
    _previewDebounce?.cancel();
    _previewRequestVersion++;
    _controller
      ..text = query
      ..selection = TextSelection.collapsed(offset: query.length);
    if (!isTvUi(context)) _focus.unfocus();
    await saveRecentSearch(_recentKey, query);
    final recent = await loadRecentSearches(_recentKey);
    if (!mounted || requestVersion != _searchRequestVersion) return;
    setState(() {
      _recent = recent;
      _query = query;
      _submitted = true;
      _results = null;
      _error = null;
      _page = 1;
      _hasNext = true;
      _loadingMore = false;
      _seen.clear();
      _loading = true;
      _searchTabResults.clear();
      _searchTabPages.clear();
      _searchTabHasNext.clear();
      _loadedSearchTabs.clear();
      _setTabLabels(
        _searchTabs.isEmpty
            ? const [_kAllTab]
            : _searchTabs.map((tab) => tab.title).toList(growable: false),
      );
    });
    if (_searchTabs.isNotEmpty) {
      final firstTab = _searchTabs.first;
      _activeSearchTabId = firstTab.id;
      await _loadDeclaredSearchTab(firstTab, 1, requestVersion);
      return;
    }
    try {
      final page = await ref.read(
        searchProvider(
          source: widget.source,
          query: query,
          page: 1,
          filterList: _activeFilters,
        ).future,
      );
      if (!mounted || requestVersion != _searchRequestVersion) return;
      final items = page?.list ?? const <MManga>[];
      for (final item in items) {
        _seen.add(item.link ?? item.name ?? '${item.hashCode}');
      }
      setState(() {
        _results = items;
        _loading = false;
        _hasNext = page?.hasNextPage ?? false;
        _setTabLabels(_deriveTabs(items));
      });
    } catch (error) {
      if (!mounted || requestVersion != _searchRequestVersion) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  bool _matchesDeclaredResult(MManga item, SearchTabLayout tab) {
    final kind = tab.resultType?.toLowerCase();
    if (kind == null || kind.isEmpty) return true;
    final path = Uri.tryParse(item.link ?? '')?.path.toLowerCase() ?? '';
    return switch (kind) {
      'video' => path.contains('/video.') || path.contains('/video/'),
      'actress' || 'actresses' =>
        path.contains('/pornstars/') || path.contains('/actresses/'),
      'channel' || 'channels' => path.contains('/channels/'),
      _ => true,
    };
  }

  Future<void> _loadDeclaredSearchTab(
    SearchTabLayout tab,
    int page,
    int requestVersion, {
    bool append = false,
  }) async {
    try {
      final result = tab.source == 'search'
          ? await ref.read(
              searchProvider(
                source: widget.source,
                query: _query,
                page: page,
                filterList: _activeFilters,
              ).future,
            )
          : await ref.read(
              getCustomListProvider(
                source: widget.source,
                listId: 'search_tab:${tab.id}:${Uri.encodeComponent(_query)}',
                page: page,
              ).future,
            );
      if (!mounted || requestVersion != _searchRequestVersion) return;

      final matches = (result?.list ?? const <MManga>[]).where(
        (item) => _matchesDeclaredResult(item, tab),
      );
      final fresh = matches
          .where(
            (item) => _seen.add(item.link ?? item.name ?? '${item.hashCode}'),
          )
          .toList(growable: false);
      final items = append ? [...?_results, ...fresh] : fresh;
      final hasNext = fresh.isNotEmpty && (result?.hasNextPage ?? false);
      _searchTabResults[tab.id] = items;
      _searchTabPages[tab.id] = page;
      _searchTabHasNext[tab.id] = hasNext;
      _loadedSearchTabs.add(tab.id);
      setState(() {
        _results = items;
        _page = page;
        _hasNext = hasNext;
        _loading = false;
        _loadingMore = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted || requestVersion != _searchRequestVersion) return;
      setState(() {
        if (!append) {
          _error = error;
          _loading = false;
        }
        _loadingMore = false;
      });
    }
  }

  Future<void> _selectSearchTab(int index) async {
    if (index < 0 || index >= _searchTabs.length) return;
    final tab = _searchTabs[index];
    if (tab.id == _activeSearchTabId) return;
    _activeSearchTabId = tab.id;
    final requestVersion = ++_searchRequestVersion;
    _seen.clear();
    final cached = _searchTabResults[tab.id];
    if (_loadedSearchTabs.contains(tab.id) && cached != null) {
      _seen.addAll(
        cached.map((item) => item.link ?? item.name ?? '${item.hashCode}'),
      );
      setState(() {
        _results = cached;
        _page = _searchTabPages[tab.id] ?? 1;
        _hasNext = _searchTabHasNext[tab.id] ?? false;
        _loading = false;
        _loadingMore = false;
        _error = null;
      });
      return;
    }
    setState(() {
      _results = null;
      _error = null;
      _loading = true;
      _loadingMore = false;
      _page = 1;
      _hasNext = true;
    });
    await _loadDeclaredSearchTab(tab, 1, requestVersion);
  }

  void _retrySearch() {
    if (_query.isEmpty) return;
    if (_searchTabs.isNotEmpty) {
      final index = _searchTabs.indexWhere(
        (tab) => tab.id == _activeSearchTabId,
      );
      final tab = _searchTabs[index < 0 ? 0 : index];
      if (tab.source == 'custom') {
        ref.invalidate(
          getCustomListProvider(
            source: widget.source,
            listId: 'search_tab:${tab.id}:${Uri.encodeComponent(_query)}',
            page: 1,
          ),
        );
      } else {
        ref.invalidate(
          searchProvider(
            source: widget.source,
            query: _query,
            page: 1,
            filterList: _activeFilters,
          ),
        );
      }
      _searchTabResults.remove(tab.id);
      _searchTabPages.remove(tab.id);
      _searchTabHasNext.remove(tab.id);
      _loadedSearchTabs.remove(tab.id);
      _seen.clear();
      final requestVersion = ++_searchRequestVersion;
      setState(() {
        _results = null;
        _error = null;
        _loading = true;
        _loadingMore = false;
        _page = 1;
        _hasNext = true;
      });
      unawaited(_loadDeclaredSearchTab(tab, 1, requestVersion));
      return;
    }
    ref.invalidate(
      searchProvider(
        source: widget.source,
        query: _query,
        page: 1,
        filterList: _activeFilters,
      ),
    );
    _runSearch(_query);
  }

  /// Tabs derived from what the extension actually returned. MangaDex-style
  /// sources expose genres → one tab per top genre; others get
  /// "En cours" (latest) vs "Populaires" style groupings only when data
  /// supports it.
  List<String> _deriveTabs(List<MManga> items) {
    final tabs = <String>[_kAllTab];
    final genres = <String>{};
    for (final item in items) {
      for (final g in item.genre ?? const <String>[]) {
        if (g.trim().isNotEmpty && genres.length < 4) genres.add(g.trim());
      }
    }
    tabs.addAll(genres);
    return tabs;
  }

  String _tabDisplayLabel(String label) =>
      label == _kAllTab ? context.l10n.discover_all : label;

  bool _matchesTab(MManga item, String tab) {
    if (tab == _kAllTab) return true;
    return (item.genre ?? const <String>[]).any(
      (g) => g.trim().toLowerCase() == tab.toLowerCase(),
    );
  }

  String? get _searchCardComponent {
    final component = LayoutRegistry.instance
        .get(widget.source)
        .browse
        ?.search
        ?.results
        ?.cardComponent;
    return component != null &&
            LayoutComponentRegistry.supports(
              component,
              LayoutComponentContext.search,
            )
        ? component
        : null;
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasNext || _results == null) return;
    final requestVersion = _searchRequestVersion;
    final query = _query;
    if (_searchTabs.isNotEmpty) {
      final index = _searchTabs.indexWhere(
        (tab) => tab.id == _activeSearchTabId,
      );
      if (index < 0) return;
      setState(() => _loadingMore = true);
      await _loadDeclaredSearchTab(
        _searchTabs[index],
        _page + 1,
        requestVersion,
        append: true,
      );
      return;
    }
    setState(() => _loadingMore = true);
    try {
      final next = await ref.read(
        searchProvider(
          source: widget.source,
          query: query,
          page: _page + 1,
          filterList: _activeFilters,
        ).future,
      );
      if (!mounted || requestVersion != _searchRequestVersion) return;
      final fresh = (next?.list ?? const <MManga>[])
          .where(
            (item) => _seen.add(item.link ?? item.name ?? '${item.hashCode}'),
          )
          .toList(growable: false);
      setState(() {
        _results = [...?_results, ...fresh];
        _page += 1;
        _hasNext = fresh.isNotEmpty && (next?.hasNextPage ?? false);
        _loadingMore = false;
      });
    } catch (_) {
      if (mounted && requestVersion == _searchRequestVersion) {
        setState(() => _loadingMore = false);
      }
    }
  }

  /// Bulk downloads act on the whole result set, not only the pages already
  /// loaded. The remaining pages are fetched by the download sheet once it is
  /// open, so the box shows up on the tap instead of after the pagination.
  Future<void> _onDownloadMenuAction(CatalogBulkDownloadAction action) async {
    if (!mounted || _results == null) return;
    CatalogBulkDownload.handleMenu(
      context,
      ref,
      widget.source,
      _results ?? const [],
      action,
      loadMore: _isBulkDownload(action) ? _loadNextResultPage : null,
    );
  }

  static bool _isBulkDownload(CatalogBulkDownloadAction action) => switch (action) {
    CatalogBulkDownloadAction.download ||
    CatalogBulkDownloadAction.downloadAll ||
    CatalogBulkDownloadAction.download5 ||
    CatalogBulkDownloadAction.download10 ||
    CatalogBulkDownloadAction.download25 ||
    CatalogBulkDownloadAction.download50 ||
    CatalogBulkDownloadAction.download100 ||
    CatalogBulkDownloadAction.download250 ||
    CatalogBulkDownloadAction.downloadCustom => true,
    CatalogBulkDownloadAction.downloadsSubMenuHeader => false,
  };

  /// Next result pages for the download sheet. A page that adds nothing is not
  /// proof of the end (some listings repeat a card across a boundary), so the
  /// sheet only stops after several consecutive empty pages.
  ///
  /// Several pages are fetched per call, one per worker isolate: a page costs
  /// two round-trips and a listing can declare hundreds of pages, so walking
  /// them one at a time is what made the drain look frozen. Pages land in
  /// order and anything fetched past the real end is dropped.
  Future<({List<MManga> items, bool hasMore})> _loadNextResultPage() async {
    final version = _searchRequestVersion;
    if (!mounted || _results == null || !_hasNext) {
      return (items: _results ?? const <MManga>[], hasMore: false);
    }
    final lanes = catalogueDrainLanes();
    // Declared tabs page through their own channel; the plain search path is
    // the one that can fan out.
    if (lanes <= 1 || _searchTabs.isNotEmpty) {
      await _loadMore();
      // _loadMore is a no-op while another page is in flight; waiting for it
      // keeps the drain from reading a half-loaded list as a stalled page.
      while (mounted && _loadingMore && version == _searchRequestVersion) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      final stillValid = mounted && version == _searchRequestVersion;
      return (
        items: _results ?? const <MManga>[],
        hasMore: stillValid && _hasNext,
      );
    }

    while (mounted && _loadingMore && version == _searchRequestVersion) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    if (!mounted || version != _searchRequestVersion || _results == null) {
      return (items: _results ?? const <MManga>[], hasMore: false);
    }
    final pages = [for (var i = 0; i < lanes; i++) _page + i];
    final workers = getIsolateService.workerCount;
    final results = await Future.wait([
      for (var i = 0; i < pages.length; i++)
        getIsolateService
            .runOnWorkerSlot(i % workers, () => _fetchResultsPage(pages[i]))
            .catchError((Object _) => null),
    ]);
    if (!mounted || version != _searchRequestVersion) {
      return (items: _results ?? const <MManga>[], hasMore: false);
    }

    final fresh = <MManga>[];
    var consumed = 0;
    var hasNext = true;
    for (var i = 0; i < results.length; i++) {
      final result = results[i];
      final items = result?.list ?? const <MManga>[];
      if (items.isEmpty) break;
      consumed = i + 1;
      for (final item in items) {
        if (_seen.add(item.link ?? item.name ?? '${item.hashCode}')) {
          fresh.add(item);
        }
      }
      hasNext = result?.hasNextPage ?? false;
      if (!hasNext) break;
    }
    if (consumed > 0) {
      setState(() {
        _results = [...?_results, ...fresh];
        _page += consumed;
        _hasNext = hasNext;
      });
    }
    return (
      items: _results ?? const <MManga>[],
      hasMore: mounted && consumed > 0 && _hasNext,
    );
  }

  Future<MPages?> _fetchResultsPage(int page) => ref.read(
    searchProvider(
      source: widget.source,
      query: _query,
      page: page,
      filterList: List<dynamic>.of(_activeFilters),
    ).future,
  );

  /// Clears the field and keeps the keyboard open. Used as the first step of
  /// the back gesture (see [handleSearchBack]).
  void _clearAll() {
    _controller.clear();
    setState(() {
      _searchRequestVersion++;
      _query = '';
      _submitted = false;
      _results = null;
      _error = null;
      _loading = false;
      _loadingMore = false;
      _page = 1;
      _hasNext = true;
      _seen.clear();
      _searchTabResults.clear();
      _searchTabPages.clear();
      _searchTabHasNext.clear();
      _loadedSearchTabs.clear();
      _setTabLabels(const [_kAllTab]);
    });
    _focus.requestFocus();
  }

  void _onBack() {
    handleSearchBack(
      controller: _controller,
      onClearQuery: _clearAll,
      onExit: widget.onClose,
      exitImmediately: isTvUi(context),
    );
  }

  void _startVoiceSearch() {
    unawaited(
      startVoiceSearch(
        onResult: (words) {
          if (!mounted) return;
          _controller.text = words;
          _controller.selection = TextSelection.collapsed(offset: words.length);
          _runSearch(words);
        },
      ),
    );
  }

  Widget _buildFilterButton() {
    final accent = Theme.of(context).colorScheme.primary;
    final activeCount = _activeFilterCount;
    return ValueListenableBuilder<List<dynamic>>(
      valueListenable: _filterNotifier,
      builder: (context, _, _) => AdaptiveOverlayMenuButton(
        menuWidth: 300,
        trigger: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Badge(
            isLabelVisible: activeCount > 0,
            label: Text('$activeCount'),
            backgroundColor: accent,
            child: Icon(
              Broken.filter,
              size: 20,
              color: activeCount > 0 ? accent : Colors.white70,
            ),
          ),
        ),
        contentBuilder: (close) => ExtensionFilterOverlay(
          filterList: _activeFilters,
          onChanged: _onFiltersChanged,
          close: close,
          searchValue: _query,
          onSearchChanged: _onFilterSearchChanged,
          layout: _layout,
          columns: _columns,
          onLayoutChanged: (value) => setState(() => _layout = value),
          onColumnsChanged: (value) => setState(() => _columns = value),
        ),
      ),
    );
  }

  bool get _showFilterButton {
    if (_searchTabs.isEmpty) return true;
    final index = _searchTabs.indexWhere((tab) => tab.id == _activeSearchTabId);
    return _searchTabs[index < 0 ? 0 : index].source == 'search';
  }

  @override
  Widget build(BuildContext context) {
    final headers = ref.watch(
      headersProvider(
        source: widget.source.name ?? '',
        lang: widget.source.lang ?? '',
        sourceId: widget.source.id,
      ),
    );
    return ExtensionImageHeaders(
      headers: headers,
      sourceId: widget.source.id,
      child: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _handleSearchBack();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF0B0B11),
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: SharedSearchHeader(
                      controller: _controller,
                      hint: context.l10n.discover_search_in(
                        widget.source.name ?? '',
                      ),
                      focusNode: _focus,
                      autofocus: !_isTv,
                      readOnly: _isTv,
                      onBack: _handleSearchBack,
                      onMic: _startVoiceSearch,
                      onSubmit: _isTv ? _submitTvSearch : _runSearch,
                      onChanged: _onTextChanged,
                      onTvActivate: _isTv ? _openTvKeyboard : null,
                    ),
                  ),
                  if (_isTv)
                    IconButton(
                      tooltip: _tvKeyboardOpen ? 'Résultats' : 'Clavier',
                      onPressed: _toggleTvKeyboard,
                      style: IconButton.styleFrom(
                        focusColor: Colors.transparent,
                        hoverColor: Colors.transparent,
                      ),
                      icon: Icon(
                        _tvKeyboardOpen
                            ? Broken.search_normal_1
                            : Broken.keyboard,
                        size: 20,
                      ),
                    ),
                  // Filtre d'extension : hors de la box, à côté des 3 points,
                  // via le composant partagé de la Librairie. Présent pour
                  // toutes les extensions, même sans filtre déclaré.
                  if (_showFilterButton) _buildFilterButton(),
                  // Menu 3 points, même composant glass que la Librairie.
                  if (_results != null && _results!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: CatalogDownloadMenuButton(
                        itemType: widget.source.itemType,
                        onSelected: _onDownloadMenuAction,
                      ),
                    ),
                ],
              ),
              // Séparateur léger sous la barre de recherche.
              Container(height: 1, color: Colors.white.withValues(alpha: 0.06)),
              Expanded(
                child: _isTv
                    ? LayoutBuilder(
                        builder: (context, constraints) {
                          final sidePanel = constraints.maxWidth >= 900;
                          final content = _submitted
                              ? _resultsArea()
                              : Column(
                                  children: [
                                    ExtensionSearchPreview(
                                      enabled: _searchPreviewEnabled,
                                      query: _controller.text,
                                      loading: _previewLoading,
                                      items: _previewResults,
                                      errorMessage: _previewError == null
                                          ? null
                                          : extensionRequestFailureMessage(
                                                  _previewError,
                                                  context.l10n,
                                                ) ??
                                                context.l10n
                                                    .watch_home_preview_search_unavailable,
                                      onRetry: _retrySearchPreview,
                                      onOpen: widget.onOpen,
                                    ),
                                    Expanded(child: _emptyArea()),
                                  ],
                                );
                          if (!_tvKeyboardOpen) return content;
                          if (sidePanel) {
                            final keyboardWidth =
                                (constraints.maxWidth * 0.52)
                                    .clamp(500.0, 620.0)
                                    .toDouble();
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(child: content),
                                SizedBox(
                                  width: keyboardWidth,
                                  child: TvFocusTextEntry(
                                    child: _buildTvKeyboard(sidePanel: true),
                                  ),
                                ),
                              ],
                            );
                          }
                          return Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: TvFocusTextEntry(
                                child: _buildTvKeyboard(),
                              ),
                            ),
                          );
                        },
                      )
                    : _submitted
                    ? _resultsArea()
                    : Column(
                        children: [
                          ExtensionSearchPreview(
                            enabled: _searchPreviewEnabled,
                            query: _controller.text,
                            loading: _previewLoading,
                            items: _previewResults,
                            errorMessage: _previewError == null
                                ? null
                                : extensionRequestFailureMessage(
                                        _previewError,
                                        context.l10n,
                                      ) ??
                                      context.l10n.watch_home_preview_search_unavailable,
                            onRetry: _retrySearchPreview,
                            onOpen: widget.onOpen,
                          ),
                          Expanded(child: _emptyArea()),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Empty state ────────────────────────────────────────────────────────────

  Widget _emptyArea() {
    return SharedSearchEmptyState(
      recentSearches: _recent,
      hotSearches: const [],
      hotTabs: const [],
      onSearch: _runSearch,
      onClearRecents: () async {
        await clearRecentSearches(_recentKey);
        if (mounted) setState(() => _recent = []);
      },
      hintText: context.l10n.discover_what_to_read,
    );
  }

  // ── Results ────────────────────────────────────────────────────────────────

  Widget _resultsArea() {
    if (_searchTabs.isNotEmpty) return _declaredResultsArea();
    if (_loading) return const SharedSearchShimmerList();
    if (_error != null) {
      final statusCode = extensionHttpStatusCode(_error);
      return _ExtensionSearchMessage(
        title: statusCode == null
            ? context.l10n.watch_home_search_unavailable
            : context.l10n.source_err_http(statusCode),
        message:
            extensionRequestFailureMessage(_error, context.l10n) ??
            context.l10n.watch_home_search_source_unavailable,
        onRetry: _retrySearch,
      );
    }
    if (_results == null || _results!.isEmpty) {
      return SharedSearchEmptyAnimation(
        title: context.l10n.no_result,
        message: context.l10n.watch_home_nothing_matches_query(_query),
      );
    }
    return Column(
      children: [
        if (_tabLabels.length > 1)
          TabBar(
            controller: _tabs,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            dividerColor: Colors.white10,
            indicatorColor: Theme.of(context).colorScheme.primary,
            labelColor: Theme.of(context).colorScheme.primary,
            unselectedLabelColor: Colors.white54,
            labelStyle: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            tabs: [
              for (final label in _tabLabels)
                Tab(text: _tabDisplayLabel(label)),
            ],
          ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              for (final label in _tabLabels)
                _ExtensionResultsGrid(
                  items: _results!.where((i) => _matchesTab(i, label)).toList(),
                  onLoadMore: _loadMore,
                  loadingMore: _loadingMore,
                  onOpen: widget.onOpen,
                  cardComponent: _searchCardComponent,
                  layout: _layout,
                  columns: _columns,
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _declaredResultsArea() {
    Widget content;
    if (_loading) {
      content = const SharedSearchShimmerList();
    } else if (_error != null) {
      final statusCode = extensionHttpStatusCode(_error);
      content = _ExtensionSearchMessage(
        title: statusCode == null
            ? context.l10n.watch_home_search_unavailable
            : context.l10n.source_err_http(statusCode),
        message:
            extensionRequestFailureMessage(_error, context.l10n) ??
            context.l10n.watch_home_search_source_unavailable,
        onRetry: _retrySearch,
      );
    } else if (_results == null || _results!.isEmpty) {
      content = SharedSearchEmptyAnimation(
        title: context.l10n.discover_no_result,
        message: context.l10n.watch_home_nothing_matches_query(_query),
      );
    } else {
      content = _ExtensionResultsGrid(
        items: _results!,
        onLoadMore: _loadMore,
        loadingMore: _loadingMore,
        onOpen: widget.onOpen,
        cardComponent: _searchCardComponent,
        layout: _layout,
        columns: _columns,
      );
    }

    return Column(
      children: [
        TabBar(
          controller: _tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          dividerColor: Colors.white10,
          indicatorColor: Theme.of(context).colorScheme.primary,
          labelColor: Theme.of(context).colorScheme.primary,
          unselectedLabelColor: Colors.white54,
          labelStyle: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          onTap: (index) => unawaited(_selectSearchTab(index)),
          tabs: [
            for (final label in _tabLabels) Tab(text: _tabDisplayLabel(label)),
          ],
        ),
        Expanded(child: content),
      ],
    );
  }
}

class _ExtensionResultsGrid extends StatelessWidget {
  final List<MManga> items;
  final VoidCallback onLoadMore;
  final bool loadingMore;
  final ValueChanged<MManga> onOpen;
  final String? cardComponent;
  final CatalogLayout layout;
  final int columns;

  const _ExtensionResultsGrid({
    required this.items,
    required this.onLoadMore,
    required this.loadingMore,
    required this.onOpen,
    required this.cardComponent,
    this.layout = CatalogLayout.grid,
    this.columns = 0,
  });

  /// Width of one grid cell, used to derive the cell's aspect ratio.
  double _cellWidth(BuildContext context, int count, EdgeInsets padding) {
    final usable =
        MediaQuery.sizeOf(context).width -
        padding.horizontal -
        AppUI.mediaGridCrossAxisSpacing * (count - 1);
    return usable <= 0 ? 1.0 : usable / count;
  }

  @override
  Widget build(BuildContext context) {
    bool onScroll(ScrollNotification n) {
      if (n.metrics.extentAfter < 420) onLoadMore();
      return false;
    }

    final padding = EdgeInsets.fromLTRB(
      AppUI.pagePadding(context),
      14,
      AppUI.pagePadding(context),
      120,
    );

    final effectiveColumns = catalogDisplayColumns(
      deviceColumns: AppUI.mediaGridColumns(context),
      layout: layout,
      columns: columns,
    );
    // One column makes the cell as wide as the screen: the cover must be a
    // landscape rectangle there, otherwise a portrait box is taller than the
    // viewport and the image is cropped to a strip.
    final wideCells = effectiveColumns <= 1;

    Widget card(MManga item, {required bool list}) {
      final contentItem = ContentItem.fromManga(item);
      void onTap() => onOpen(item);
      if (list) return _SearchListRow(item: contentItem, onTap: onTap);
      final configuredCard = cardComponent == null
          ? null
          : MangaHomeCardAdapter.build(
              component: cardComponent!,
              componentContext: LayoutComponentContext.search,
              item: contentItem,
              width: double.infinity,
              onTap: onTap,
            );
      if (configuredCard != null) return configuredCard;
      return PosterCard(
        item: contentItem,
        width: double.infinity,
        compact: layout == CatalogLayout.compact,
        titleOnCover: catalogLayoutTitleOnCover(layout),
        showTitle: catalogLayoutShowTitle(layout),
        landscapeCover: wideCells,
        onTap: onTap,
      );
    }

    if (layout == CatalogLayout.list) {
      return NotificationListener<ScrollNotification>(
        onNotification: onScroll,
        child: ListView.builder(
          padding: padding,
          itemCount: items.length + (loadingMore ? 1 : 0),
          itemBuilder: (context, index) {
            if (index >= items.length) {
              return const AppShimmerBlock(radius: AppUI.cardRadius);
            }
            return card(items[index], list: true);
          },
        ),
      );
    }

    return NotificationListener<ScrollNotification>(
      onNotification: onScroll,
      child: GridView.builder(
        padding: padding,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: effectiveColumns,
          childAspectRatio: wideCells
              ? catalogSingleColumnAspectRatio(
                  cellWidth: _cellWidth(context, effectiveColumns, padding),
                  titleBelow: catalogTitleBelow(layout),
                )
              : AppUI.mediaGridChildAspectRatio(context),
          crossAxisSpacing: AppUI.mediaGridCrossAxisSpacing,
          mainAxisSpacing: 16,
        ),
        itemCount: items.length + (loadingMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index >= items.length) {
            return const AppShimmerBlock(radius: AppUI.cardRadius);
          }
          return card(items[index], list: false);
        },
      ),
    );
  }
}

/// Compact "Liste" row for extension search results, reusing the shared cover
/// placeholder so the layout matches the catalogue list rows.
class _SearchListRow extends StatelessWidget {
  const _SearchListRow({required this.item, required this.onTap});

  final ContentItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                width: 62,
                height: 92,
                child: ContentImage(url: item.posterUrl, radius: 10),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: cs.onSurface,
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                  if (item.description?.trim().isNotEmpty == true) ...[
                    const SizedBox(height: 4),
                    Text(
                      item.description!.trim(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: cs.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 6),
            Icon(Broken.arrow_right_2, size: 18, color: cs.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}

class _ExtensionSearchMessage extends StatelessWidget {
  final String title;
  final String message;
  final VoidCallback? onRetry;

  const _ExtensionSearchMessage({
    required this.title,
    required this.message,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Broken.search_status,
              size: 54,
              color: accent.withValues(alpha: .8),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white54, fontSize: 13),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              FilledButton(
                onPressed: onRetry,
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: Colors.white,
                ),
                child: Text(context.l10n.discover_retry),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
