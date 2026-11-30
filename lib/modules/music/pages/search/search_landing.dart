import 'package:flutter/material.dart';

import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/music/extensions/context.dart';
import 'package:watchtower/modules/music/services/kv_store/kv_store.dart';

/// What the search page shows before a term is typed: the searches the user
/// already ran, one tap away, plus the hint when there is no history yet.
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

    if (_recent.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Broken.search_normal_1,
                size: 42,
                color: cs.onSurface.withValues(alpha: 0.25),
              ),
              const SizedBox(height: 12),
              Text(
                context.l10n.search_to_get_results,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: cs.onSurfaceVariant.withValues(alpha: 0.8),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Row(
          children: [
            Icon(Broken.clock_1, size: 15, color: cs.onSurfaceVariant),
            const SizedBox(width: 8),
            const Spacer(),
            TextButton(
              onPressed: _clearAll,
              child: Text(context.l10n.clear_all),
            ),
          ],
        ),
        for (final term in _recent)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Broken.clock_1, size: 18, color: cs.onSurfaceVariant),
            title: Text(term, maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: IconButton(
              icon: Icon(
                Broken.close_circle,
                size: 17,
                color: cs.onSurfaceVariant.withValues(alpha: 0.7),
              ),
              onPressed: () => _remove(term),
            ),
            onTap: () => widget.onTermSelected(term),
          ),
      ],
    );
  }
}
