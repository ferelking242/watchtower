import 'dart:math';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:path/path.dart';

import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/music/collections/routes.gr.dart';
import 'package:watchtower/modules/music/components/image/universal_image.dart';
import 'package:watchtower/modules/music/extensions/context.dart';
import 'package:watchtower/modules/music/extensions/string.dart';
import 'package:watchtower/modules/music/models/metadata/metadata.dart';
import 'package:watchtower/modules/music/provider/local_tracks/local_tracks_provider.dart';
import 'package:watchtower/modules/music/provider/user_preferences/user_preferences_provider.dart';

/// Folder tile of the local library.
///
/// One card per folder: a mosaic of the first covers (or a folder glyph), the
/// folder name, and how many tracks it holds. The two managed folders are
/// labelled as such — "Téléchargements" and "Cache" are not user locations and
/// cannot be removed, which the tile has to say out loud.
class LocalFolderItem extends HookConsumerWidget {
  final String folder;
  const LocalFolderItem({super.key, required this.folder});

  @override
  Widget build(BuildContext context, ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    final downloadFolder =
        ref.watch(userPreferencesProvider.select((s) => s.downloadLocation));
    final cacheFolder = useFuture(UserPreferencesNotifier.getMusicCacheDir());

    final isDownloadFolder = folder == downloadFolder;
    final isCacheFolder = folder == cacheFolder.data;

    final trackSnapshot = ref.watch(
      localTracksProvider.select(
        (s) => s.whenData((tracks) => tracks[folder]),
      ),
    );

    final tracks = trackSnapshot.value ?? const [];
    final covers = tracks.take(4).toList();
    final title = isDownloadFolder
        ? context.l10n.downloads
        : isCacheFolder
            ? context.l10n.cache_folder.capitalize()
            : basename(folder);

    return Material(
      color: cs.surfaceContainerHigh.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          context.navigateTo(
            LocalLibraryRoute(
              location: folder,
              isCache: isCacheFolder,
              isDownloads: isDownloadFolder,
            ),
          );
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: covers.isEmpty
                  ? Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            cs.primary.withValues(alpha: 0.22),
                            cs.surfaceContainerHighest.withValues(alpha: 0.4),
                          ],
                        ),
                      ),
                      child: Icon(
                        isDownloadFolder
                            ? Broken.received
                            : isCacheFolder
                                ? Broken.folder_2
                                : Broken.folder,
                        size: 46,
                        color: cs.onSurface.withValues(alpha: 0.55),
                      ),
                    )
                  : _CoverMosaic(covers: covers),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: cs.onSurface,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          tracks.isEmpty
                              ? context.l10n.nothing_found
                              : '${tracks.length} ${context.l10n.songs.toLowerCase()}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!isDownloadFolder && !isCacheFolder)
                    SizedBox(
                      width: 34,
                      height: 34,
                      child: PopupMenuButton<void>(
                        tooltip: '',
                        padding: EdgeInsets.zero,
                        iconSize: 18,
                        icon: Icon(
                          Broken.more_2,
                          color: cs.onSurfaceVariant,
                        ),
                        itemBuilder: (context) => [
                          PopupMenuItem<void>(
                            onTap: () {
                              final libraryLocations = ref
                                  .read(userPreferencesProvider)
                                  .localLibraryLocation;
                              ref
                                  .read(userPreferencesProvider.notifier)
                                  .setLocalLibraryLocation(
                                    libraryLocations
                                        .where((e) => e != folder)
                                        .toList(),
                                  );
                            },
                            child: Row(
                              children: [
                                const Icon(Broken.trash, size: 18),
                                const SizedBox(width: 10),
                                Text(context.l10n.remove_library_location),
                              ],
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Icon(
                        Broken.lock_1,
                        size: 14,
                        color: cs.onSurfaceVariant.withValues(alpha: 0.6),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CoverMosaic extends StatelessWidget {
  final List<SpotubeLocalTrackObject> covers;
  const _CoverMosaic({required this.covers});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return GridView.builder(
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: max((covers.length / 2).ceil(), 2),
        mainAxisSpacing: 1,
        crossAxisSpacing: 1,
      ),
      itemCount: covers.length,
      itemBuilder: (context, index) {
        final track = covers[index];
        return ColoredBox(
          color: cs.surfaceContainerHighest,
          child: UniversalImage(
            path: track.album.images.asUrlString(
              placeholder: ImagePlaceholder.albumArt,
            ),
            fit: BoxFit.cover,
          ),
        );
      },
    );
  }
}
