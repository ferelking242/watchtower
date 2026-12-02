import 'package:file_picker/file_picker.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:path/path.dart';

import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/music/components/button/filter_button.dart';
import 'package:watchtower/modules/music/components/scaffold/music_page_scaffold.dart';
import 'package:watchtower/modules/music/extensions/constrains.dart';
import 'package:watchtower/modules/music/extensions/context.dart';
import 'package:watchtower/modules/music/extensions/string.dart';
import 'package:watchtower/modules/music/modules/library/local_folder/local_folder_item.dart';
import 'package:watchtower/modules/music/provider/local_tracks/local_tracks_provider.dart';
import 'package:watchtower/modules/music/provider/user_preferences/user_preferences_provider.dart';
import 'package:watchtower/modules/music/utils/platform.dart';

enum FolderSort { nameAsc, nameDesc, mostTracks }

enum SortBy {
  none,
  ascending,
  descending,
  newest,
  oldest,
  duration,
  artist,
  album,
}

/// Local files tab: one card per folder the app can read.
///
/// Two of them are managed (the download folder and the music cache) and cannot
/// be removed; the others were added by the user. Adding and refreshing live in
/// the header menu instead of a full-width button, which used to eat the top of
/// the page for a rarely used action.
class UserLocalLibraryPage extends HookConsumerWidget {
  static const name = 'user_local_library';
  const UserLocalLibraryPage({super.key});

  String _label(
    BuildContext context,
    String folder, {
    required String downloadFolder,
    required String? cacheFolder,
  }) {
    if (folder == downloadFolder) return context.l10n.downloads;
    if (folder == cacheFolder) return context.l10n.cache_folder.capitalize();
    return basename(folder);
  }

  Future<void> _showFolderSort(
    BuildContext context,
    ValueNotifier<FolderSort> sort,
  ) async {
    final labels = {
      FolderSort.nameAsc: context.l10n.sort_a_z,
      FolderSort.nameDesc: context.l10n.sort_z_a,
      FolderSort.mostTracks: context.l10n.sort_tracks,
    };
    final picked = await showModalBottomSheet<FolderSort>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final entry in labels.entries)
              ListTile(
                title: Text(entry.value),
                trailing: sort.value == entry.key
                    ? const Icon(Broken.tick_circle)
                    : null,
                onTap: () => Navigator.of(context).pop(entry.key),
              ),
          ],
        ),
      ),
    );
    if (picked != null) sort.value = picked;
  }

  @override
  Widget build(BuildContext context, ref) {
    final cacheDir = useFuture(UserPreferencesNotifier.getMusicCacheDir());
    final searchText = useState('');
    final sort = useState(FolderSort.nameAsc);
    final preferencesNotifier = ref.watch(userPreferencesProvider.notifier);
    final preferences = ref.watch(userPreferencesProvider);

    final addLocalLibraryLocation = useCallback(() async {
      if (kIsMobile || kIsMacOS) {
        final dirStr = await FilePicker.getDirectoryPath(
          initialDirectory: preferences.downloadLocation,
        );
        if (dirStr == null) return;
        if (preferences.localLibraryLocation.contains(dirStr)) return;
        preferencesNotifier.setLocalLibraryLocation(
            [...preferences.localLibraryLocation, dirStr]);
      } else {
        String? dirStr = await getDirectoryPath(
          initialDirectory: preferences.downloadLocation,
        );
        if (dirStr == null) return;
        if (preferences.localLibraryLocation.contains(dirStr)) return;
        preferencesNotifier.setLocalLibraryLocation(
            [...preferences.localLibraryLocation, dirStr]);
      }
    }, [preferences.localLibraryLocation]);

    ref.watch(localTracksProvider);

    final trackCounts = ref.watch(
      localTracksProvider.select(
        (s) => s.whenData((tracks) => tracks.map(
              (key, value) => MapEntry(key, value.length),
            )),
      ),
    );

    final all = [
      preferences.downloadLocation,
      if (cacheDir.hasData) cacheDir.data!,
      ...preferences.localLibraryLocation,
    ];

    final query = searchText.value.trim().toLowerCase();
    final locations = all.where((folder) {
      if (query.isEmpty) return true;
      final label = _label(
        context,
        folder,
        downloadFolder: preferences.downloadLocation,
        cacheFolder: cacheDir.data,
      );
      return label.toLowerCase().contains(query) ||
          folder.toLowerCase().contains(query);
    }).toList()
      ..sort(
        switch (sort.value) {
          FolderSort.nameAsc => (a, b) => _label(
                context,
                a,
                downloadFolder: preferences.downloadLocation,
                cacheFolder: cacheDir.data,
              ).toLowerCase().compareTo(_label(
                context,
                b,
                downloadFolder: preferences.downloadLocation,
                cacheFolder: cacheDir.data,
              ).toLowerCase()),
          FolderSort.nameDesc => (a, b) => _label(
                context,
                b,
                downloadFolder: preferences.downloadLocation,
                cacheFolder: cacheDir.data,
              ).toLowerCase().compareTo(_label(
                context,
                a,
                downloadFolder: preferences.downloadLocation,
                cacheFolder: cacheDir.data,
              ).toLowerCase()),
          FolderSort.mostTracks => (a, b) =>
              (trackCounts.value?[b] ?? 0).compareTo(trackCounts.value?[a] ?? 0),
        },
      );

    return MusicPageScaffold(
      title: context.l10n.local_library,
      showSearch: true,
      searchHint: context.l10n.search,
      onSearchChanged: (value) => searchText.value = value,
      pageAction: MusicFilterButton(
        active: sort.value != FolderSort.nameAsc,
        onTap: () => _showFolderSort(context, sort),
      ),
      trailing: PopupMenuButton<void>(
        tooltip: '',
        icon: const Icon(Broken.more_2),
        itemBuilder: (context) => [
          PopupMenuItem<void>(
            onTap: addLocalLibraryLocation,
            child: Row(
              children: [
                const Icon(Broken.folder_add, size: 18),
                const SizedBox(width: 10),
                Text(context.l10n.add_library_location),
              ],
            ),
          ),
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
        ],
      ),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 120),
          sliver: SliverLayoutBuilder(
            builder: (context, constrains) {
              return SliverGrid(
                gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 210,
                  mainAxisExtent: constrains.isXs
                      ? 200
                      : constrains.mdAndDown
                          ? 240
                          : 220,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) => LocalFolderItem(
                    folder: locations[index],
                  ),
                  childCount: locations.length,
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
