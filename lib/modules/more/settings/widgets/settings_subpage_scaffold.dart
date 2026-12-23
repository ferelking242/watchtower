import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:watchtower/tv/tv_search_entry.dart';
import 'package:watchtower/utils/tv.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/more/settings/settings_subpage_route.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:watchtower/modules/more/settings/widgets/settings_search_index.dart';

/// Marks the settings pages mounted inside the two-pane hub.
///
/// A page inside the hub must not draw a back chevron, a page title or a
/// search field: the dock already names the page and owns navigation. The
/// scope does the switch without every page having to know about it.
class SettingsHostScope extends InheritedWidget {
  const SettingsHostScope({super.key, required this.embedded, required super.child});

  final bool embedded;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SettingsHostScope>()?.embedded ??
      false;

  @override
  bool updateShouldNotify(SettingsHostScope oldWidget) =>
      oldWidget.embedded != embedded;
}

/// Collapsing header shared by every settings page.
///
/// Rest state (scroll offset 0) has no bar at all: the only chrome is the back
/// chevron floating top-left, the page title sits on the page, and the search
/// field sits under it. Once the user scrolls, the title slides into a pinned
/// bar and a search icon appears on its right; tapping that icon grows a search
/// field leftwards while the back chevron stays put.
///
/// This mirrors Mihon's settings sub-pages, where the header is progressive
/// rather than always-on.
class SettingsSubpageScaffold extends StatefulWidget {
  const SettingsSubpageScaffold({
    super.key,
    required this.title,
    this.slivers = const [],
    this.body,
    this.trailing,
    this.bottom,
    this.floatingActionButton,
    this.leading,
    this.showSearch = true,
    this.searchHint,
    this.onSearchChanged,
    this.expandedHeight,
    this.scrollController,
    this.headerActionIcon = Broken.search_normal,
    this.pageAction,
    this.onHeaderAction,
  }) : assert(
         slivers.length > 0 || body != null,
         'Provide either slivers or a body',
       );

  final String title;
  final List<Widget> slivers;

  /// Alternative to [slivers] for screens that bring their own scrollable
  /// (for example a `ReorderableListView`). Rendered as a filling sliver so the
  /// collapsing header still works.
  final Widget? body;
  final Widget? trailing;

  /// Pinned below the collapsed header, for pages that need tabs.
  final PreferredSizeWidget? bottom;
  final Widget? floatingActionButton;

  /// Overrides the default back chevron.
  final Widget? leading;

  /// Set to false on pages where a free-text filter makes no sense.
  final bool showSearch;
  final String? searchHint;

  /// When provided, the on-page field is a local filter instead of the global
  /// cross-page search. The page owns the filtering.
  final ValueChanged<String>? onSearchChanged;

  /// Kept for source compatibility with callers that sized the old header.
  /// Ignored: the rest-state header is sized by its content.
  final double? expandedHeight;

  /// Lets a page attach its own controller (pagination hooks listen on it).
  /// When omitted the scaffold owns one.
  final ScrollController? scrollController;

  /// Glyph of the collapsed-header action. Pages that filter their own list
  /// pass a filter icon so the affordance matches what it does.
  final IconData headerActionIcon;

  /// Sits at the right end of the on-page search bar (filter menus, sort).
  final Widget? pageAction;

  /// Overrides what the header action does; by default it opens the field.
  final VoidCallback? onHeaderAction;

  @override
  State<SettingsSubpageScaffold> createState() =>
      _SettingsSubpageScaffoldState();
}

class _SettingsSubpageScaffoldState extends State<SettingsSubpageScaffold> {
  late final ScrollController _scrollController;
  late final bool _ownsScrollController;
  final TextEditingController _pageSearch = TextEditingController();
  final TextEditingController _headerSearch = TextEditingController();
  final FocusNode _headerFocus = FocusNode();

  bool _collapsed = false;
  bool _headerSearchActive = false;

  @override
  void initState() {
    super.initState();
    _ownsScrollController = widget.scrollController == null;
    _scrollController = widget.scrollController ?? ScrollController();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    if (_ownsScrollController) _scrollController.dispose();
    _pageSearch.dispose();
    _headerSearch.dispose();
    _headerFocus.dispose();
    super.dispose();
  }

  void _onScroll() {
    final collapsed =
        _scrollController.hasClients && _scrollController.offset > 16;
    if (collapsed != _collapsed && mounted) {
      setState(() => _collapsed = collapsed);
    }
  }

  void _openHeaderSearch() {
    if (_usesLocalFilter) _headerSearch.text = _pageSearch.text;
    setState(() => _headerSearchActive = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _headerFocus.requestFocus();
    });
  }

  void _closeHeaderSearch() {
    _headerSearch.clear();
    setState(() => _headerSearchActive = false);
  }

  /// On a page that filters itself the header field is the same filter as the
  /// on-page one, so typing there narrows the list instead of running the
  /// cross-page settings search.
  void _onHeaderQuery(String value) {
    if (_usesLocalFilter) {
      _pageSearch.text = value;
      widget.onSearchChanged?.call(value);
    }
    setState(() {});
  }

  bool get _usesLocalFilter => widget.onSearchChanged != null;

  void _onPageQuery(String value) {
    widget.onSearchChanged?.call(value);
    setState(() {});
  }

  /// The rows of the page, shared by the standalone layout and the embedded
  /// one. An embedded page never filters itself through the cross-page search:
  /// the hub has no search bar to type in.
  List<Widget> _contentSlivers(String globalQuery) {
    if (_headerSearchActive && !_usesLocalFilter) {
      return [
        SliverToBoxAdapter(
          child: _GlobalSearchResults(
            query: _headerSearch.text,
            onDismiss: _closeHeaderSearch,
          ),
        ),
      ];
    }
    if (globalQuery.isNotEmpty) {
      return [
        SliverToBoxAdapter(
          child: _GlobalSearchResults(
            query: globalQuery,
            onDismiss: () {
              _pageSearch.clear();
              setState(() {});
            },
          ),
        ),
      ];
    }
    if (widget.body != null) {
      return [SliverFillRemaining(hasScrollBody: true, child: widget.body!)];
    }
    return widget.slivers;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final globalQuery = _usesLocalFilter ? '' : _pageSearch.text.trim();

    final scrollView = CustomScrollView(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        _buildAppBar(context, cs),
        SliverToBoxAdapter(child: _pageHeader(context, cs)),
        ..._contentSlivers(globalQuery),
      ],
    );

    if (SettingsHostScope.of(context)) {
      return CustomScrollView(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 32),
            sliver: SliverMainAxisGroup(slivers: _contentSlivers('')),
          ),
        ],
      );
    }

    // On a wide window a settings list stretched edge to edge is hard to read:
    // a full-width row of text at 2000px forces the eye to travel. Constrain
    // the column to a comfortable measure and centre it, the way desktop
    // preferences panes do. Phones and tablets keep the full width.
    final isWide = MediaQuery.sizeOf(context).width >= 900;
    final body = isWide
        ? Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 980),
              child: scrollView,
            ),
          )
        : scrollView;

    return Scaffold(
      floatingActionButton: widget.floatingActionButton,
      body: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n is ScrollUpdateNotification || n is ScrollEndNotification) {
            _onScroll();
          }
          return false;
        },
        child: body,
      ),
    );
  }

  // ── Rest-state page header: title + search field ───────────────────────────

  Widget _pageHeader(BuildContext context, ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 48, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.title,
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w700,
              height: 1.15,
            ),
          ),
          if (widget.showSearch) ...[
            const SizedBox(height: 14),
            BareSearchBarTransition(
              child: Row(
                children: [
                  Expanded(
                    child: _searchField(
                      controller: _pageSearch,
                      hint: widget.searchHint ?? context.l10n.settings_search_hint,
                      onChanged: _onPageQuery,
                      onClear: () {
                        _pageSearch.clear();
                        _onPageQuery('');
                      },
                    ),
                  ),
                  if (widget.pageAction != null) ...[
                    const SizedBox(width: 10),
                    widget.pageAction!,
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 6),
        ],
      ),
    );
  }

  Widget _searchField({
    required TextEditingController controller,
    required String hint,
    required ValueChanged<String> onChanged,
    required VoidCallback onClear,
    bool autofocus = false,
  }) {
    final cs = Theme.of(context).colorScheme;
    if (isTvUi(context)) {
      return TvSearchEntry(
        controller: controller,
        autofocus: autofocus,
        hint: hint,
        foregroundColor: cs.onSurface,
        accentColor: cs.primary,
        onChanged: onChanged,
      );
    }
    return TextField(
      controller: controller,
      autofocus: autofocus,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        isDense: true,
        hintText: hint,
        prefixIcon: Icon(widget.headerActionIcon, size: 20),
        suffixIcon: controller.text.isEmpty
            ? null
            : IconButton(
                icon: const Icon(Broken.close_circle, size: 20),
                onPressed: onClear,
              ),
        filled: true,
        fillColor: cs.surfaceContainerHigh,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  // ── Progressive app bar ────────────────────────────────────────────────────

  Widget _buildAppBar(BuildContext context, ColorScheme cs) {
    final showBar = _collapsed || _headerSearchActive;

    return SliverAppBar(
      pinned: true,
      floating: false,
      elevation: 0,
      scrolledUnderElevation: 0,
      toolbarHeight: kToolbarHeight,
      // The page paints `scaffoldBackgroundColor`, which the dark theme sets to
      // the cinematic near-black (0xFF080A14) while `cs.surface` stays a
      // different, greyer tone. Using `cs.surface` here made the pinned bar read
      // as a black band over the page background.
      backgroundColor: showBar
          ? Theme.of(context).scaffoldBackgroundColor
          : Colors.transparent,
      surfaceTintColor: Colors.transparent,
      bottom: widget.bottom,
      automaticallyImplyLeading: false,
      leading:
          widget.leading ??
          IconButton(
            icon: const Icon(Broken.arrow_left_2),
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            onPressed: () {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go('/settings');
              }
            },
          ),
      titleSpacing: 0,
      title: _headerSearchActive
          ? _searchField(
              controller: _headerSearch,
              hint: _usesLocalFilter
                  ? (widget.searchHint ?? widget.title)
                  : context.l10n.settings_search_in_settings,
              onChanged: _onHeaderQuery,
              onClear: () {
                _headerSearch.clear();
                _onHeaderQuery('');
              },
              autofocus: true,
            )
          : AnimatedOpacity(
              opacity: _collapsed ? 1 : 0,
              duration: const Duration(milliseconds: 180),
              child: Text(
                widget.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
      actions: [
        if (!_headerSearchActive && widget.showSearch)
          AnimatedOpacity(
            opacity: _collapsed ? 1 : 0,
            duration: const Duration(milliseconds: 180),
            child: IgnorePointer(
              ignoring: !_collapsed,
              child: IconButton(
                icon: Icon(widget.headerActionIcon),
                tooltip: _usesLocalFilter
                    ? context.l10n.filter
                    : context.l10n.settings_search_tooltip,
                onPressed: widget.onHeaderAction ?? _openHeaderSearch,
              ),
            ),
          ),
        if (_headerSearchActive)
          IconButton(
            icon: const Icon(Broken.close_circle),
            tooltip: context.l10n.settings_close_search,
            onPressed: _closeHeaderSearch,
          ),
        ?widget.trailing,
        const SizedBox(width: 4),
      ],
    );
  }
}

/// Global results shown while the settings search is active. Spans every
/// settings page, so "général" finds entries in Général and "don't kill" finds
/// the Advanced entry even from another page.
class _GlobalSearchResults extends StatelessWidget {
  const _GlobalSearchResults({required this.query, required this.onDismiss});

  final String query;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    final q = query.trim();
    if (q.isEmpty) return const SizedBox.shrink();
    final entries = searchSettings(q, l10n);

    if (entries.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(24, 40, 24, 40),
        child: Column(
          children: [
            Icon(
              Broken.search_normal,
              size: 42,
              color: cs.onSurface.withValues(alpha: 0.3),
            ),
            const SizedBox(height: 12),
            Text(
              l10n.settings_search_no_results(q),
              textAlign: TextAlign.center,
              style: TextStyle(color: cs.onSurface.withValues(alpha: 0.6)),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text(
            l10n.settings_search_results,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: cs.primary,
            ),
          ),
        ),
        ...entries.map(
          (e) => ListTile(
            dense: true,
            leading: Icon(Broken.setting_5, color: cs.primary, size: 20),
            title: Text(e.title(l10n)),
            subtitle: Text(
              e.page(l10n),
              style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
            ),
            onTap: () {
              onDismiss();
              context.push(e.route);
            },
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}
