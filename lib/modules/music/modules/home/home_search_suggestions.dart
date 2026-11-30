import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/music/collections/routes.gr.dart';
import 'package:watchtower/modules/music/components/image/universal_image.dart';
import 'package:watchtower/modules/music/extensions/context.dart';
import 'package:watchtower/modules/music/models/metadata/metadata.dart';
import 'package:watchtower/modules/music/pages/search/search.dart';
import 'package:watchtower/modules/music/provider/metadata_plugin/search/all.dart';
import 'package:watchtower/modules/music/services/kv_store/kv_store.dart';

/// Opens the shared music search page on [query].
///
/// The page reads its term from [searchTermStateProvider], so every entry point
/// (hub header, discovery pill, library action) lands on the same results with
/// the same history.
void openMusicSearch(BuildContext context, WidgetRef ref, String query) {
  final trimmed = query.trim();
  ref.read(searchTermStateProvider.notifier).set(trimmed);
  if (trimmed.isNotEmpty) {
    final recent = KVStoreService.recentSearches.where((e) => e != trimmed);
    KVStoreService.setRecentSearches(
      [trimmed, ...recent].take(12).toList(),
    );
  }
  FocusScope.of(context).unfocus();
  context.navigateTo(const SearchRoute());
}

/// Suggestions shown under the hub search field: recent searches while the
/// field is empty, then — as the user types — matching history plus live
/// tracks, artists and albums from the metadata plugin.
class MusicSearchSuggestions extends HookConsumerWidget {
  final String query;
  final ValueChanged<String> onQuerySelected;

  const MusicSearchSuggestions({
    super.key,
    required this.query,
    required this.onQuerySelected,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trimmed = query.trim();
    final debounced = useState(trimmed);

    useEffect(() {
      final timer = Timer(
        const Duration(milliseconds: 260),
        () => debounced.value = trimmed,
      );
      return timer.cancel;
    }, [trimmed]);

    final results = debounced.value.isEmpty
        ? null
        : ref.watch(metadataPluginSearchAllProvider(debounced.value));

    final recent = KVStoreService.recentSearches;
    final matchingRecent = trimmed.isEmpty
        ? recent.take(6).toList()
        : recent
            .where(
              (e) => e.toLowerCase().contains(trimmed.toLowerCase()),
            )
            .take(4)
            .toList();

    final data = results?.asData?.value;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (trimmed.isNotEmpty)
            _SuggestionRow(
              icon: Broken.search_normal_1,
              title: trimmed,
              onTap: () => onQuerySelected(trimmed),
            ),
          if (matchingRecent.isNotEmpty) ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final term in matchingRecent)
                  _HistoryChip(
                    label: term,
                    onTap: () => onQuerySelected(term),
                  ),
              ],
            ),
            const SizedBox(height: 12),
          ] else if (trimmed.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(
                context.l10n.search_tracks,
                style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurfaceVariant
                      .withValues(alpha: 0.7),
                ),
              ),
            ),
          if (trimmed.isNotEmpty) ...[
            if (results != null && results.isLoading && data == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: LinearProgressIndicator(minHeight: 2),
              ),
            if (data != null) ...[
              for (final track in data.tracks.take(3))
                _SuggestionRow(
                  image: track.album.images.asUrlString(
                    index: 1,
                    placeholder: ImagePlaceholder.albumArt,
                  ),
                  icon: Broken.musicnote,
                  title: track.name,
                  subtitle: track.artists.map((e) => e.name).join(', '),
                  onTap: () => onQuerySelected(track.name),
                ),
              for (final artist in data.artists.take(2))
                _SuggestionRow(
                  image: artist.images.asUrlString(
                    index: 1,
                    placeholder: ImagePlaceholder.artist,
                  ),
                  icon: Broken.user,
                  title: artist.name,
                  subtitle: context.l10n.artist,
                  onTap: () => onQuerySelected(artist.name),
                ),
              for (final album in data.albums.take(2))
                _SuggestionRow(
                  image: album.images.asUrlString(
                    index: 1,
                    placeholder: ImagePlaceholder.albumArt,
                  ),
                  icon: Broken.music_library_2,
                  title: album.name,
                  subtitle: album.artists.map((e) => e.name).join(', '),
                  onTap: () => onQuerySelected(album.name),
                ),
            ],
          ],
        ],
      ),
    );
  }
}

class _HistoryChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _HistoryChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(99),
      child: InkWell(
        borderRadius: BorderRadius.circular(99),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Broken.clock_1, size: 13, color: cs.onSurfaceVariant),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SuggestionRow extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String? image;
  final IconData icon;
  final VoidCallback onTap;

  const _SuggestionRow({
    required this.title,
    required this.icon,
    required this.onTap,
    this.subtitle,
    this.image,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: 38,
                height: 38,
                child: image != null
                    ? UniversalImage(path: image!, fit: BoxFit.cover)
                    : ColoredBox(
                        color: cs.surfaceContainerHighest,
                        child: Icon(icon, size: 18, color: cs.onSurfaceVariant),
                      ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            Icon(
              Broken.arrow_right_3,
              size: 15,
              color: cs.onSurfaceVariant.withValues(alpha: 0.6),
            ),
          ],
        ),
      ),
    );
  }
}
