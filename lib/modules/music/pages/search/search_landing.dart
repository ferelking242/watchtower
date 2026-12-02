import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:auto_route/auto_route.dart';

import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/music/collections/routes.gr.dart';
import 'package:watchtower/modules/music/extensions/context.dart';
import 'package:watchtower/modules/music/models/metadata/metadata.dart';
import 'package:watchtower/modules/music/modules/home/home_shelves.dart';
import 'package:watchtower/modules/music/provider/metadata_plugin/browse/sections.dart';
import 'package:watchtower/modules/music/services/kv_store/kv_store.dart';

/// What the search page shows before a term is submitted.
///
/// Recent searches first — they are what people actually reuse — then the
/// plugin's browse sections as entry points, so an empty search field is still
/// a way into the catalogue instead of a dead end.
class SearchLanding extends StatefulWidget {
  final ValueChanged<String> onTermSelected;

  const SearchLanding({super.key, required this.onTermSelected});

  @override
  State<SearchLanding> createState() => _SearchLandingState();
}

class _SearchLandingState extends State<SearchLanding> {
  List<String> _recent = KVStoreService.recentSearches;

  void _remove(String term) {
    setState(() {
      _recent = _recent.where((e) => e != term).toList();
    });
    KVStoreService.setRecentSearches(_recent);
  }

  void _clearAll() {
    setState(() => _recent = []);
    KVStoreService.setRecentSearches(const []);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(0, 4, 0, 140),
      children: [
        if (_recent.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 2),
            child: Text(
              context.l10n.recently_played,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          for (final term in _recent)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              leading: Icon(
                Broken.clock_1,
                size: 18,
                color: cs.onSurfaceVariant,
              ),
              title: Text(
                term,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w500),
              ),
              trailing: IconButton(
                icon: Icon(
                  Broken.close_circle,
                  size: 18,
                  color: cs.onSurfaceVariant.withValues(alpha: 0.7),
                ),
                onPressed: () => _remove(term),
              ),
              onTap: () => widget.onTermSelected(term),
            ),
          Center(
            child: Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 12),
              child: OutlinedButton(
                onPressed: _clearAll,
                style: OutlinedButton.styleFrom(
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 10,
                  ),
                ),
                child: Text(context.l10n.clear_all),
              ),
            ),
          ),
        ],
        const _DiscoverRails(),
      ],
    );
  }
}

/// The plugin's browse sections as the page's "discover" area: the sections
/// themselves as tinted entry cards, then their items as rails.
class _DiscoverRails extends HookConsumerWidget {
  const _DiscoverRails();

  static const _gradients = <List<Color>>[
    [Color(0xFF8E2DE2), Color(0xFF4A00E0)],
    [Color(0xFF11998E), Color(0xFF38EF7D)],
    [Color(0xFFE94057), Color(0xFFF27121)],
    [Color(0xFF1F4037), Color(0xFF99F2C8)],
    [Color(0xFF2B5876), Color(0xFF4E4376)],
    [Color(0xFFC33764), Color(0xFF1D2671)],
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sections = ref.watch(metadataPluginBrowseSectionsProvider);
    final items = sections.asData?.value.items ?? const [];
    final withItems = [
      for (final section in items)
        if (section.items.isNotEmpty) section,
    ];

    if (items.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.75,
            ),
            itemCount: items.length > 6 ? 6 : items.length,
            itemBuilder: (context, index) => _SectionCard(
              section: items[index],
              colors: _gradients[index % _gradients.length],
            ),
          ),
        ),
        if (withItems.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
            child: Text(
              context.l10n.discover_new_horizons,
              style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
            ),
          ),
          const HomePluginBrowseRails(),
        ],
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  final SpotubeBrowseSectionObject<Object> section;
  final List<Color> colors;

  const _SectionCard({required this.section, required this.colors});

  @override
  Widget build(BuildContext context) {
    return Material(
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: colors,
          ),
        ),
        child: InkWell(
          onTap: () => context.navigateTo(
            HomeBrowseSectionItemsRoute(
              sectionId: section.id,
              section: section,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  section.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    height: 1.15,
                  ),
                ),
                Row(
                  children: [
                    Text(
                      '${section.items.length}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withValues(alpha: 0.85),
                      ),
                    ),
                    const Spacer(),
                    Icon(
                      Broken.arrow_right_2,
                      size: 16,
                      color: Colors.white.withValues(alpha: 0.85),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
