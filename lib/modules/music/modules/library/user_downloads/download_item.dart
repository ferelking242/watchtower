import 'package:flutter/material.dart';
import 'package:auto_route/auto_route.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:watchtower/modules/music/collections/routes.gr.dart';
import 'package:watchtower/modules/music/collections/music_icons.dart';
import 'package:watchtower/modules/music/components/image/universal_image.dart';
import 'package:watchtower/modules/music/models/metadata/metadata.dart';
import 'package:watchtower/modules/music/provider/download_manager_provider.dart';

class DownloadItem extends ConsumerWidget {
  final DownloadTask task;
  const DownloadItem({
    super.key,
    required this.task,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final downloadManager = ref.watch(downloadManagerProvider.notifier);
    final theme = Theme.of(context);

    return InkWell(
      onTap: () => context.navigateTo(TrackRoute(trackId: task.track.id)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: UniversalImage(
                height: 44,
                width: 44,
                path: task.track.album.images.asUrlString(
                  placeholder: ImagePlaceholder.albumArt,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    task.track.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  _Subtitle(task: task),
                ],
              ),
            ),
            const SizedBox(width: 8),
            _TrailingAction(task: task, downloadManager: downloadManager),
          ],
        ),
      ),
    );
  }
}

/// Artist line, replaced by the live byte counter while the file is coming in.
class _Subtitle extends StatelessWidget {
  final DownloadTask task;

  const _Subtitle({required this.task});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final artists = task.track.artists.map((e) => e.name).join(', ');
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: cs.onSurfaceVariant.withValues(alpha: 0.8),
    );

    if (task.status != DownloadStatus.downloading) {
      return Text(
        artists,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: muted,
      );
    }

    return StreamBuilder<int>(
      stream: task.downloadedBytesStream,
      builder: (context, snapshot) {
        final total = task.totalSizeBytes;
        final received = snapshot.data ?? 0;
        final progress = (total == null || total <= 0)
            ? null
            : (received / total).clamp(0.0, 1.0);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 3,
                      backgroundColor: cs.onSurface.withValues(alpha: 0.12),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  progress == null
                      ? _formatBytes(received)
                      : '${(progress * 100).round()} %',
                  style: muted,
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              total == null || total <= 0
                  ? artists
                  : '${_formatBytes(received)} / ${_formatBytes(total)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: muted,
            ),
          ],
        );
      },
    );
  }
}

class _TrailingAction extends StatelessWidget {
  final DownloadTask task;
  final DownloadManagerNotifier downloadManager;

  const _TrailingAction({required this.task, required this.downloadManager});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return switch (task.status) {
      DownloadStatus.downloading || DownloadStatus.queued => IconButton(
          visualDensity: VisualDensity.compact,
          icon: const Icon(MusicIcons.close, size: 20),
          onPressed: () => downloadManager.cancel(task.track),
        ),
      DownloadStatus.failed || DownloadStatus.canceled => IconButton(
          visualDensity: VisualDensity.compact,
          color: cs.error,
          icon: const Icon(MusicIcons.refresh, size: 20),
          onPressed: () => downloadManager.retry(task.track),
        ),
      DownloadStatus.completed => Icon(
          MusicIcons.done,
          size: 20,
          color: cs.primary,
        ),
    };
  }
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes o';
  const units = ['Ko', 'Mo', 'Go'];
  var value = bytes / 1024;
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return '${value.toStringAsFixed(value >= 10 ? 0 : 1)} ${units[unit]}';
}
