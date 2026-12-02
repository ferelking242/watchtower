import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/music/provider/metadata_plugin/search/all.dart';
import 'package:watchtower/modules/music/services/kv_store/kv_store.dart';

/// Suggestion rows shown above the results.
///
/// The first row is always the query itself ("search for exactly this"), then
/// matching history, then the names the metadata plugin returned — the same
/// three sources Spotify ranks, and the reason tapping a result is not the only
/// way to refine a search.
class SearchSuggestionsPanel extends HookConsumerWidget {
  final String query;
  final ValueChanged<String> onSelected;

  const SearchSuggestionsPanel({
    super.key,
    required this.query,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context, ref) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const SizedBox.shrink();

    final debounced = useState(trimmed);
    useEffect(() {
      final timer = Timer(
        const Duration(milliseconds: 260),
        () => debounced.value = trimmed,
      );
      return timer.cancel;
    }, [trimmed]);

    final results = ref.watch(metadataPluginSearchAllProvider(debounced.value));
    final data = results.asData?.value;

    final history = KVStoreService.recentSearches
        .where(
          (e) =>
              e.toLowerCase().contains(trimmed.toLowerCase()) &&
              e.toLowerCase() != trimmed.toLowerCase(),
        )
        .take(3)
        .toList();

    final refinements = <String>[
      if (data != null) ...data.artists.take(2).map((e) => e.name),
      if (data != null) ...data.tracks.take(3).map((e) => e.name),
      if (data != null) ...data.albums.take(2).map((e) => e.name),
    ]
        .where((e) => e.toLowerCase() != trimmed.toLowerCase())
        .toSet()
        .take(5)
        .toList();

    final rows = <String>[
      trimmed,
      ...history,
      ...refinements,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final row in rows)
          _SuggestionRow(
            label: row,
            isQuery: row == trimmed,
            onTap: () => onSelected(row),
          ),
        const SizedBox(height: 4),
      ],
    );
  }
}

class _SuggestionRow extends StatelessWidget {
  final String label;
  final bool isQuery;
  final VoidCallback onTap;

  const _SuggestionRow({
    required this.label,
    required this.onTap,
    this.isQuery = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
        child: Row(
          children: [
            Icon(
              Broken.search_normal_1,
              size: 19,
              color: cs.onSurface.withValues(alpha: 0.75),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: isQuery ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
            Icon(
              Broken.arrow_up_3,
              size: 16,
              color: cs.onSurface.withValues(alpha: 0.45),
            ),
          ],
        ),
      ),
    );
  }
}
