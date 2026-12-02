import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/media/app_ui_components.dart';
import 'package:watchtower/modules/music/components/scaffold/music_page_scaffold.dart';
import 'package:watchtower/modules/music/extensions/context.dart';
import 'package:watchtower/modules/music/modules/library/user_downloads/download_item.dart';
import 'package:watchtower/modules/music/provider/download_manager_provider.dart';

/// Music download queue, inside the music module.
///
/// Reached from the hub's downloads tile and the account drawer, so opening
/// downloads no longer leaves the music router (and its player) behind for
/// Watchtower's Download Manager. The queue itself is the same one that
/// manager shows in its Music tab.
class UserDownloadsPage extends HookConsumerWidget {
  static const name = 'user_downloads';
  const UserDownloadsPage({super.key});

  @override
  Widget build(BuildContext context, ref) {
    final tasks = ref.watch(downloadManagerProvider);
    final notifier = ref.watch(downloadManagerProvider.notifier);
    final active = tasks
        .where(
          (task) =>
              task.status == DownloadStatus.downloading ||
              task.status == DownloadStatus.queued,
        )
        .length;

    return MusicPageScaffold(
      title: context.l10n.downloads,
      trailing: tasks.isEmpty
          ? null
          : PopupMenuButton<void>(
              tooltip: '',
              icon: const Icon(Broken.more_2),
              itemBuilder: (context) => [
                PopupMenuItem<void>(
                  onTap: notifier.clearAll,
                  child: Row(
                    children: [
                      const Icon(Broken.trash, size: 18),
                      const SizedBox(width: 10),
                      Text(context.l10n.clear_all),
                    ],
                  ),
                ),
              ],
            ),
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
            child: Text(
              context.l10n.currently_downloading(active),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ),
        ),
        if (tasks.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: AppEmptyState(
              icon: Broken.received,
              title: context.l10n.downloads,
              message: context.l10n.nothing_found,
            ),
          )
        else
          SliverList.builder(
            itemCount: tasks.length,
            itemBuilder: (context, index) =>
                DownloadItem(task: tasks[index]),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 140)),
      ],
    );
  }
}
