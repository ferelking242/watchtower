import 'dart:io';
import 'dart:math';

import 'package:collection/collection.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:fuzzywuzzy/fuzzywuzzy.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/media/app_ui_components.dart';
import 'package:watchtower/modules/music/collections/music_icons.dart';
import 'package:watchtower/modules/music/components/button/filter_button.dart';
import 'package:watchtower/modules/music/components/fallbacks/error_box.dart';
import 'package:watchtower/modules/music/components/scaffold/music_page_scaffold.dart';
import 'package:watchtower/modules/music/components/shimmers/music_shimmer.dart';
import 'package:watchtower/modules/music/components/track_presentation/presentation_actions.dart';
import 'package:watchtower/modules/music/components/track_tile/track_tile.dart';
import 'package:watchtower/modules/music/extensions/context.dart';
import 'package:watchtower/modules/music/extensions/string.dart';
import 'package:watchtower/modules/music/models/metadata/metadata.dart';
import 'package:watchtower/modules/music/modules/library/local_folder/cache_export_dialog.dart';
import 'package:watchtower/modules/music/pages/library/user_local_tracks/user_local_tracks.dart';
import 'package:watchtower/modules/music/provider/audio_player/audio_player.dart';
import 'package:watchtower/modules/music/provider/local_tracks/local_tracks_provider.dart';
import 'package:watchtower/modules/music/provider/user_preferences/user_preferences_provider.dart';
import 'package:watchtower/modules/music/utils/service_utils.dart';
import 'package:watchtower/widgets/shimmer_skeleton.dart';

/// Contents of one local folder.
///
/// The header carries the folder name, the search field and a filter button;
/// play/shuffle are the only buttons left on the page, everything else (sort,
/// refresh, queue, cache actions) is one tap away in the header menus instead of
/// a row of unlabelled icons.
class LocalLibraryPage extends HookConsumerWidget {
  static const name = "local_library_page";

  final String location;
  final bool isDownloads;
  final bool isCache;
  const LocalLibraryPage(
    this.location, {
    super.key,
    this.isDownloads = false,
    this.isCache = false,
  });

  Future<void> playLocalTracks(
    WidgetRef ref,
    List<SpotubeLocalTrackObject> tracks, {
    SpotubeLocalTrackObject? currentTrack,
  }) async {
    final playlist = ref.read(audioPlayerProvider);
    final playback = ref.read(audioPlayerProvider.notifier);
    currentTrack ??= tracks.first;
    final isPlaylistPlaying = playlist.containsTracks(tracks);
    if (!isPlaylistPlaying) {
      var indexWhere = tracks.indexWhere((s) => s.id == currentTrack?.id);
      await playback.load(
        tracks,
        initialIndex: indexWhere,
        autoPlay: true,
      );
    } else if (isPlaylistPlaying &&
        currentTrack.id != playlist.activeTrack?.id) {
      await playback.jumpToTrack(currentTrack);
    }
  }

  Future<void> shufflePlayLocalTracks(
    WidgetRef ref,
    List<SpotubeLocalTrackObject> tracks,
  ) async {
    final playlist = ref.read(audioPlayerProvider);
    final playback = ref.read(audioPlayerProvider.notifier);
    final isPlaylistPlaying = playlist.containsTracks(tracks);
    final shuffledTracks = tracks.shuffled();
    if (isPlaylistPlaying) return;

    await playback.load(
      shuffledTracks,
      initialIndex: 0,
      autoPlay: true,
    );
  }

  Future<void> addToQueueLocalTracks(
    BuildContext context,
    WidgetRef ref,
    List<SpotubeLocalTrackObject> tracks,
  ) async {
    final playlist = ref.read(audioPlayerProvider);
    final playback = ref.read(audioPlayerProvider.notifier);
    final isPlaylistPlaying = playlist.containsTracks(tracks);
    if (isPlaylistPlaying) return;
    await playback.addTracks(tracks);
    if (!context.mounted) return;
    showToastForAction(context, "add-to-queue", tracks.length);
  }

  Future<void> _clearCache(BuildContext context, WidgetRef ref) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.clear_cache_confirmation),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(context.l10n.decline),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(context.l10n.accept),
          ),
        ],
      ),
    );

    if (accepted != true) return;

    final cacheDir = Directory(
      await UserPreferencesNotifier.getMusicCacheDir(),
    );

    if (cacheDir.existsSync()) {
      await cacheDir.delete(recursive: true);
    }

    ref.invalidate(localTracksProvider);
  }

  Future<void> _exportCache(BuildContext context) async {
    final exportPath = await FilePicker.getDirectoryPath();
    if (exportPath == null) return;

    final exportDirectory = Directory(exportPath);
    if (!exportDirectory.existsSync()) {
      await exportDirectory.create(recursive: true);
    }

    final cacheDir = Directory(
      await UserPreferencesNotifier.getMusicCacheDir(),
    );

    if (!context.mounted) return;
    await showDialog(
      context: context,
      builder: (context) => LocalFolderCacheExportDialog(
        cacheDir: cacheDir,
        exportDir: exportDirectory,
      ),
    );
  }

  Future<void> _showSortSheet(
    BuildContext context,
    ValueNotifier<SortBy> sortBy,
  ) {
    final labels = {
      SortBy.none: context.l10n.defaults,
      SortBy.ascending: context.l10n.sort_a_z,
      SortBy.descending: context.l10n.sort_z_a,
      SortBy.newest: context.l10n.sort_newest,
      SortBy.oldest: context.l10n.sort_oldest,
      SortBy.duration: context.l10n.sort_duration,
      SortBy.artist: context.l10n.sort_artist,
      SortBy.album: context.l10n.sort_album,
    };

    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        final cs = Theme.of(sheetContext).colorScheme;
        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Text(
                    context.l10n.sort_tracks,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                for (final entry in labels.entries)
                  ListTile(
                    dense: true,
                    leading: Icon(
                      Broken.sort,
                      size: 20,
                      color: entry.key == sortBy.value
                          ? cs.primary
                          : cs.onSurfaceVariant,
                    ),
                    title: Text(
                      entry.value,
                      style: TextStyle(
                        fontWeight: entry.key == sortBy.value
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color:
                            entry.key == sortBy.value ? cs.primary : null,
                      ),
                    ),
                    onTap: () {
                      sortBy.value = entry.key;
                      Navigator.of(sheetContext).pop();
                    },
                  ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, ref) {
    final sortBy = useState<SortBy>(SortBy.none);
    final query = useState('');
    final playlist = ref.watch(audioPlayerProvider);
    final trackSnapshot = ref.watch(localTracksProvider);

    final allTracks = trackSnapshot.asData?.value[location] ?? const [];
    final isPlaylistPlaying = useMemoized(
      () => playlist.containsTracks(allTracks),
      [playlist, trackSnapshot, location],
    );

    final controller = useScrollController();

    final directorySize = useMemoized(() async {
      final dir = Directory(location);
      final files = await dir.list(recursive: true).toList();
      final filesLength =
          await Future.wait(files.whereType<File>().map((e) => e.length()));
      return (filesLength.sum.toInt() / pow(10, 9)).toStringAsFixed(2);
    }, [location]);

    final title = isDownloads
        ? context.l10n.downloads
        : isCache
            ? context.l10n.cache_folder.capitalize()
            : location;

    final sortedTracks = useMemoized(() {
      return ServiceUtils.sortTracks(allTracks, sortBy.value);
    }, [sortBy.value, allTracks]);

    final filteredTracks = useMemoized(() {
      if (query.value.trim().isEmpty) return sortedTracks;
      return sortedTracks
          .map((e) => (
                weightedRatio("${e.name} - ${e.artists.asString()}", query.value),
                e,
              ))
          .toList()
          .sorted((a, b) => b.$1.compareTo(a.$1))
          .where((e) => e.$1 > 50)
          .map((e) => e.$2)
          .toList();
    }, [query.value, sortedTracks]);

    return MusicPageScaffold(
      title: title,
      scrollController: controller,
      showSearch: true,
      searchHint: context.l10n.search_tracks,
      onSearchChanged: (value) => query.value = value,
      headerActionIcon: Broken.filter,
      pageAction: MusicFilterButton(
        active: sortBy.value != SortBy.none,
        onTap: () => _showSortSheet(context, sortBy),
      ),
      trailing: PopupMenuButton<void>(
        tooltip: '',
        icon: const Icon(Broken.more_2),
        itemBuilder: (context) => [
          PopupMenuItem<void>(
            onTap: () => ref.invalidate(localTracksProvider),
            child: Row(
              children: [
                const Icon(Broken.refresh, size: 18),
                const SizedBox(width: 10),
                Text(context.l10n.refresh),
              ],
            ),
          ),
          PopupMenuItem<void>(
            onTap: () => addToQueueLocalTracks(context, ref, allTracks),
            child: Row(
              children: [
                const Icon(MusicIcons.queueAdd, size: 18),
                const SizedBox(width: 10),
                Text(context.l10n.add_to_queue),
              ],
            ),
          ),
          if (isCache) ...[
            PopupMenuItem<void>(
              onTap: () => _exportCache(context),
              child: Row(
                children: [
                  const Icon(MusicIcons.export, size: 18),
                  const SizedBox(width: 10),
                  Text(context.l10n.export),
                ],
              ),
            ),
            PopupMenuItem<void>(
              onTap: () => _clearCache(context, ref),
              child: Row(
                children: [
                  const Icon(MusicIcons.delete, size: 18),
                  const SizedBox(width: 10),
                  Text(context.l10n.clear_cache),
                ],
              ),
            ),
          ],
        ],
      ),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
            child: Row(
              children: [
                FutureBuilder<String>(
                  future: directorySize,
                  builder: (context, snapshot) => Text(
                    "${snapshot.data ?? '—'} GB · ${allTracks.length}",
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                ),
                const Spacer(),
                FilledButton.icon(
                  onPressed: allTracks.isEmpty
                      ? null
                      : () async {
                          if (isPlaylistPlaying) {
                            await ref
                                .read(audioPlayerProvider.notifier)
                                .stop();
                          } else {
                            await playLocalTracks(ref, allTracks);
                          }
                        },
                  icon: Icon(
                    isPlaylistPlaying ? MusicIcons.stop : MusicIcons.play,
                    size: 20,
                  ),
                  label: const SizedBox.shrink(),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(52, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: allTracks.isEmpty || isPlaylistPlaying
                      ? null
                      : () => shufflePlayLocalTracks(ref, allTracks),
                  icon: const Icon(MusicIcons.shuffle, size: 20),
                  label: const SizedBox.shrink(),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(52, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                ),
              ],
            ),
          ),
        ),
        ...switch (trackSnapshot) {
          AsyncData() => [
              if (filteredTracks.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: AppEmptyState(
                    icon: Broken.folder_open,
                    title: context.l10n.nothing_found,
                    message: context.l10n.search_to_get_results,
                  ),
                )
              else
                SliverList.builder(
                  itemCount: filteredTracks.length,
                  itemBuilder: (context, index) {
                    final track = filteredTracks[index];
                    return TrackTile(
                      index: index,
                      playlist: playlist,
                      track: track,
                      userPlaylist: false,
                      onTap: () => playLocalTracks(
                        ref,
                        sortedTracks,
                        currentTrack: track,
                      ),
                    );
                  },
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 200)),
            ],
          AsyncError(:final error) => [
              SliverFillRemaining(
                hasScrollBody: false,
                child: ErrorBox(error: error),
              ),
            ],
          _ => [
              ShimmerSkeleton.sliver(
                enabled: true,
                child: SliverList.builder(
                  itemCount: 6,
                  itemBuilder: (context, index) =>
                      const MusicTrackTileShimmer(),
                ),
              ),
            ],
        },
      ],
    );
  }
}
