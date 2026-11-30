import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:watchtower/modules/music/collections/music_icons.dart';
import 'package:watchtower/modules/music/extensions/context.dart';
import 'package:watchtower/modules/music/modules/library/user_downloads/download_item.dart';
import 'package:watchtower/modules/music/provider/download_manager_provider.dart';

/// The hub's own download queue: tracks pulled from the metadata plugin, with
/// live byte counters. It renders inside Watchtower's Download Manager (Music
/// tab) so the app keeps a single place to look for downloads, and disappears
/// when nothing is queued.
class MusicDownloadsPanel extends ConsumerWidget {
  const MusicDownloadsPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasks = ref.watch(downloadManagerProvider);
    if (tasks.isEmpty) return const SizedBox.shrink();

    final notifier = ref.watch(downloadManagerProvider.notifier);
    final cs = Theme.of(context).colorScheme;
    final active = tasks
        .where((task) =>
            task.status == DownloadStatus.downloading ||
            task.status == DownloadStatus.queued)
        .length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 2, 10, 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(MusicIcons.music, size: 15, color: cs.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  context.l10n.currently_downloading(active),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: cs.onSurface,
                  ),
                ),
              ),
              if (active > 0)
                TextButton(
                  onPressed: notifier.clearAll,
                  child: Text(context.l10n.cancel_all),
                ),
            ],
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220),
            child: ListView.builder(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: tasks.length,
              itemBuilder: (context, index) =>
                  DownloadItem(task: tasks[index]),
            ),
          ),
          const Divider(height: 14),
        ],
      ),
    );
  }
}
