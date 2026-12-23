import 'package:flutter/material.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/models/catalog_entry.dart';
import 'package:watchtower/models/catalog_shelf.dart';
import 'package:watchtower/modules/browse/catalog_widgets.dart';
import 'package:watchtower/modules/browse/marketplace_palette.dart';
import 'package:watchtower/modules/more/settings/widgets/settings_subpage_scaffold.dart';
import 'package:watchtower/providers/l10n_providers.dart';

/// How a section page orders its grid.
enum CatalogCategorySort { curated, alphabetical, newest }

/// Full grid of everything a shelf matched.
///
/// Opened by tapping a shelf's title. It takes the already-resolved entries
/// instead of re-deriving them, so the list the user tapped is exactly the list
/// they get — no second filtering pass that could disagree with the shelf it
/// came from.
///
/// The chrome is the settings sub-page chrome on purpose: the title sits on the
/// page, scrolls up into the bar, and the bar only takes the page colour once
/// something is scrolling under it. The search field and the filter menu live
/// inside that same chrome, so a section page behaves like every other deep
/// page in the app.
class CatalogCategoryPage extends StatefulWidget {
  final CatalogShelfSpec spec;
  final List<CatalogEntryView> entries;
  final Widget Function(BuildContext context, CatalogEntryView entry)
  cardBuilder;

  /// Whether an entry is installed, for the "installed only" filter. When null
  /// the filter is not offered.
  final bool Function(CatalogEntryView entry)? isInstalled;

  const CatalogCategoryPage({
    super.key,
    required this.spec,
    required this.entries,
    required this.cardBuilder,
    this.isInstalled,
  });

  @override
  State<CatalogCategoryPage> createState() => _CatalogCategoryPageState();
}

class _CatalogCategoryPageState extends State<CatalogCategoryPage> {
  String _query = '';
  CatalogCategorySort _sort = CatalogCategorySort.curated;
  bool _installedOnly = false;

  List<CatalogEntryView> get _filtered {
    final query = _query.trim().toLowerCase();
    final entries = widget.entries.where((entry) {
      if (_installedOnly && !(widget.isInstalled?.call(entry) ?? false)) {
        return false;
      }
      return query.isEmpty || entry.name.toLowerCase().contains(query);
    }).toList();

    switch (_sort) {
      case CatalogCategorySort.alphabetical:
        entries.sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
      case CatalogCategorySort.newest:
        entries.sort((a, b) {
          final aDate = a.addedAt;
          final bDate = b.addedAt;
          if (aDate == null && bDate == null) return 0;
          if (aDate == null) return 1;
          if (bDate == null) return -1;
          return bDate.compareTo(aDate);
        });
      case CatalogCategorySort.curated:
        break;
    }
    return entries;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = MarketplacePalette.of(context);
    final entries = _filtered;
    final hasFilter =
        _sort != CatalogCategorySort.curated ||
        _installedOnly ||
        _query.trim().isNotEmpty;

    return SettingsSubpageScaffold(
      title: widget.spec.title(l10n),
      // The scaffold's own back chevron falls back to `context.go('/settings')`
      // when the page cannot pop; this page is a plain Navigator push, so it
      // brings its own.
      leading: IconButton(
        icon: const Icon(Broken.arrow_left_2),
        tooltip: MaterialLocalizations.of(context).backButtonTooltip,
        onPressed: () => Navigator.of(context).maybePop(),
      ),
      searchHint: l10n.marketplace_search_hint,
      onSearchChanged: (value) => setState(() => _query = value),
      trailing: _CategoryFilterButton(
        active: hasFilter,
        onTap: _showFilterMenu,
      ),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
            child: Text(
              l10n.catalog_shelf_count(entries.length),
              style: TextStyle(color: palette.muted, fontSize: 12),
            ),
          ),
        ),
        if (entries.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  l10n.catalog_shelf_empty,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: palette.muted,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            // The grid keeps the card width rule of the shelves, so a card does
            // not change size when the user drills into the full list.
            sliver: SliverLayoutBuilder(
              builder: (context, constraints) {
                final columns = CatalogCardMetrics.columnsFor(
                  context,
                  constraints.crossAxisExtent,
                );
                return SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    mainAxisSpacing: CatalogCardMetrics.gapOf(context),
                    crossAxisSpacing: CatalogCardMetrics.gapOf(context),
                    mainAxisExtent: CatalogCardMetrics.cardHeightOf(context),
                  ),
                  itemCount: entries.length,
                  itemBuilder: (context, index) =>
                      widget.cardBuilder(context, entries[index]),
                );
              },
            ),
          ),
      ],
    );
  }

  void _showFilterMenu() {
    final cs = Theme.of(context).colorScheme;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: cs.surfaceContainerLow,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Row(
                children: [
                  Icon(Broken.filter, size: 18, color: cs.primary),
                  const SizedBox(width: 8),
                  Text(
                    context.l10n.marketplace_filter_extensions,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: cs.onSurface,
                    ),
                  ),
                ],
              ),
            ),
            for (final option in CatalogCategorySort.values)
              RadioListTile<CatalogCategorySort>(
                value: option,
                groupValue: _sort,
                onChanged: (value) {
                  if (value == null) return;
                  setState(() => _sort = value);
                  Navigator.pop(ctx);
                },
                title: Text(switch (option) {
                  CatalogCategorySort.curated =>
                    context.l10n.catalog_shelf_order_curated,
                  CatalogCategorySort.alphabetical =>
                    context.l10n.marketplace_sort_alpha,
                  CatalogCategorySort.newest =>
                    context.l10n.marketplace_sort_recent,
                }),
              ),
            if (widget.isInstalled != null)
              SwitchListTile(
                value: _installedOnly,
                onChanged: (value) {
                  setState(() => _installedOnly = value);
                  Navigator.pop(ctx);
                },
                title: Text(context.l10n.marketplace_installed_only),
                secondary: Icon(Broken.bookmark, color: cs.onSurfaceVariant),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

/// Filter trigger for a section page, styled like the library's filter box.
class _CategoryFilterButton extends StatelessWidget {
  final bool active;
  final VoidCallback onTap;

  const _CategoryFilterButton({required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return IconButton(
      onPressed: onTap,
      tooltip: context.l10n.marketplace_filter_extensions,
      icon: Icon(
        Broken.filter,
        size: 21,
        color: active ? cs.primary : cs.onSurface.withValues(alpha: 0.6),
      ),
    );
  }
}
