import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/music/extensions/context.dart';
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

/// The plugin's browse sections as the page's "discover" area.
class _DiscoverRails extends HookConsumerWidget {
  const _DiscoverRails();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sections = ref.watch(metadataPluginBrowseSectionsProvider);
    final hasItems =
        sections.asData?.value.items.any((e) => e.items.isNotEmpty) ?? false;

    if (!hasItems) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Text(
            context.l10n.discover_new_horizons,
            style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
          ),
        ),
        const HomePluginBrowseRails(),
      ],
    );
  }
}
