import 'package:flutter/material.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/local_indexer/models/local_indexed_item.dart';
import 'package:watchtower/local_indexer/models/local_work.dart';
import 'package:watchtower/modules/more/settings/downloads/local_work_detail_sheet.dart';
import 'package:watchtower/modules/more/settings/downloads/video_cover_thumb.dart';
import 'package:watchtower/providers/l10n_providers.dart';

/// Full-screen clip browser for one social app.
///
/// Tapping a social card used to open the generic bottom sheet, which hid the
/// covers behind a list. A social work is a folder of clips, so it opens like
/// a folder: every clip is a cover in a grid, and tapping one starts playback.
class SocialFolderScreen extends StatelessWidget {
  final LocalWork work;
  final void Function(LocalWork work, LocalIndexedItem item) onPlay;

  const SocialFolderScreen({
    required this.work,
    required this.onPlay,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    return Scaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        title: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              work.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              '${work.fileCount} ${l10n.media_unit_videos}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w400,
                color: cs.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: l10n.more,
            icon: const Icon(Broken.more_2),
            onPressed: () => _openDetails(context),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: GridView.builder(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 280,
            childAspectRatio: 16 / 9,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
          ),
          itemCount: work.files.length,
          itemBuilder: (context, index) => _ClipTile(
            item: work.files[index],
            onTap: () => onPlay(work, work.files[index]),
            onLongPress: () => _openDetails(context),
          ),
        ),
      ),
    );
  }

  void _openDetails(BuildContext context) {
    LocalWorkDetailSheet.show(context, work, onPlay: onPlay);
  }
}

class _ClipTile extends StatelessWidget {
  final LocalIndexedItem item;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const _ClipTile({
    required this.item,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      onLongPress: onLongPress,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Container(
              color: cs.surfaceContainerHighest,
              child: VideoCoverThumb(
                videoPath: item.filePath,
                fallback: Center(
                  child: Icon(
                    Broken.video_play,
                    size: 32,
                    color: cs.onSurface.withValues(alpha: 0.35),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(8, 18, 8, 7),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Colors.black87],
                  ),
                ),
                child: Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    height: 1.15,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
