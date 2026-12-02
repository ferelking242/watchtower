import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/media/app_ui_components.dart';
import 'package:watchtower/modules/music/collections/routes.gr.dart';
import 'package:watchtower/modules/music/components/fallbacks/error_box.dart';
import 'package:watchtower/modules/music/components/image/universal_image.dart';
import 'package:watchtower/modules/music/components/track_presentation/presentation_actions.dart';
import 'package:watchtower/modules/music/components/track_tile/track_options_button.dart';
import 'package:watchtower/modules/music/extensions/context.dart';
import 'package:watchtower/modules/music/models/metadata/metadata.dart';
import 'package:watchtower/modules/music/pages/search/search.dart';
import 'package:watchtower/modules/music/pages/search/search_suggestions.dart';
import 'package:watchtower/modules/music/provider/audio_player/audio_player.dart';
import 'package:watchtower/modules/music/provider/metadata_plugin/search/all.dart';

/// Results of a submitted search.
///
/// One flat list, in the order the eye expects it: artists, then tracks (the
/// thing people came for), then albums and playlists. Every row keeps the two
/// affordances of the reference design — the options menu and the "add" button
/// for tracks — instead of spreading the same items over four horizontal rails.
class SearchResultsList extends HookConsumerWidget {
  final String query;
  final ValueChanged<String> onSuggestionSelected;

  const SearchResultsList({
    super.key,
    required this.query,
    required this.onSuggestionSelected,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final term = ref.watch(searchTermStateProvider);
    final search = ref.watch(metadataPluginSearchAllProvider(term));
    final data = search.asData?.value;

    final artists = data?.artists ?? const <SpotubeFullArtistObject>[];
    final tracks = data?.tracks ?? const <SpotubeFullTrackObject>[];
    final albums = data?.albums ?? const <SpotubeSimpleAlbumObject>[];
    final playlists = data?.playlists ?? const <SpotubeSimplePlaylistObject>[];

    final isEmpty =
        artists.isEmpty && tracks.isEmpty && albums.isEmpty && playlists.isEmpty;

    return ListView(
      padding: const EdgeInsets.only(bottom: 150),
      children: [
        SearchSuggestionsPanel(query: query, onSelected: onSuggestionSelected),
        if (search.hasError)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: ErrorBox(
              error: search.error!,
              onRetry: () =>
                  ref.invalidate(metadataPluginSearchAllProvider(term)),
            ),
          )
        else if (data == null)
          for (var i = 0; i < 8; i++) const _ResultRowSkeleton()
        else if (isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 28),
            child: AppEmptyState(
              icon: Broken.search_status,
              title: context.l10n.nothing_found,
              message: context.l10n.search_to_get_results,
            ),
          )
        else ...[
          for (final artist in artists)
            _ArtistResultRow(
              artist: artist,
              onTap: () => context.navigateTo(
                ArtistRoute(artistId: artist.id),
              ),
            ),
          for (var i = 0; i < tracks.length; i++)
            _TrackResultRow(track: tracks[i], playlist: tracks, index: i),
          for (final album in albums)
            _AlbumResultRow(
              album: album,
              onTap: () => context.navigateTo(
                AlbumRoute(id: album.id, album: album),
              ),
            ),
          for (final playlist in playlists)
            _PlaylistResultRow(
              playlist: playlist,
              onTap: () => context.navigateTo(
                PlaylistRoute(id: playlist.id, playlist: playlist),
              ),
            ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _ArtistResultRow extends StatelessWidget {
  final SpotubeFullArtistObject artist;
  final VoidCallback onTap;

  const _ArtistResultRow({required this.artist, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return _ResultRow(
      imagePath: artist.images.asUrlString(placeholder: ImagePlaceholder.artist),
      circular: true,
      title: artist.name,
      typeLabel: context.l10n.artist,
      subtitle: null,
      onTap: onTap,
    );
  }
}

class _TrackResultRow extends HookConsumerWidget {
  final SpotubeFullTrackObject track;
  final List<SpotubeFullTrackObject> playlist;
  final int index;

  const _TrackResultRow({
    required this.track,
    required this.playlist,
    required this.index,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _ResultRow(
      imagePath: track.album.images.asUrlString(
        placeholder: ImagePlaceholder.albumArt,
      ),
      title: track.name,
      typeLabel: context.l10n.track,
      subtitle: track.artists.asString(),
      onTap: () => ref.read(audioPlayerProvider.notifier).load(
            playlist,
            initialIndex: index,
            autoPlay: true,
          ),
      trailing: [
        TrackOptionsButton(track: track, userPlaylist: false),
        IconButton(
          tooltip: context.l10n.add_to_queue,
          icon: Icon(
            Broken.add_circle,
            size: 22,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          onPressed: () async {
            await ref.read(audioPlayerProvider.notifier).addTrack(track);
            if (!context.mounted) return;
            showToastForAction(context, "add-to-queue", 1);
          },
        ),
      ],
    );
  }
}

class _AlbumResultRow extends StatelessWidget {
  final SpotubeSimpleAlbumObject album;
  final VoidCallback onTap;

  const _AlbumResultRow({required this.album, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return _ResultRow(
      imagePath: album.images.asUrlString(
        placeholder: ImagePlaceholder.albumArt,
      ),
      title: album.name,
      typeLabel: context.l10n.album,
      subtitle: album.artists.asString(),
      onTap: onTap,
    );
  }
}

class _PlaylistResultRow extends StatelessWidget {
  final SpotubeSimplePlaylistObject playlist;
  final VoidCallback onTap;

  const _PlaylistResultRow({required this.playlist, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return _ResultRow(
      imagePath: playlist.images.asUrlString(
        placeholder: ImagePlaceholder.collection,
      ),
      title: playlist.name,
      typeLabel: context.l10n.playlist,
      subtitle: playlist.owner.name,
      onTap: onTap,
    );
  }
}

class _ResultRow extends StatelessWidget {
  final String imagePath;
  final bool circular;
  final String title;
  final String typeLabel;
  final String? subtitle;
  final VoidCallback onTap;
  final List<Widget> trailing;

  const _ResultRow({
    required this.imagePath,
    required this.title,
    required this.typeLabel,
    required this.onTap,
    this.subtitle,
    this.circular = false,
    this.trailing = const [],
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(circular ? 99 : 8),
              child: SizedBox(
                height: 52,
                width: 52,
                child: UniversalImage(path: imagePath),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: typeLabel,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        if (subtitle != null && subtitle!.isNotEmpty)
                          TextSpan(
                            text: ' • $subtitle',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            ...trailing,
          ],
        ),
      ),
    );
  }
}

class _ResultRowSkeleton extends StatelessWidget {
  const _ResultRowSkeleton();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Row(
        children: [
          Container(
            height: 52,
            width: 52,
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: 11,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  height: 9,
                  width: 120,
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
