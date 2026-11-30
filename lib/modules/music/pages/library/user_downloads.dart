import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:watchtower/modules/music/components/scaffold/music_page_scaffold.dart';
import 'package:watchtower/modules/music/extensions/context.dart';
import 'package:watchtower/modules/music/modules/library/user_downloads/music_downloads_panel.dart';

/// Kept for the deep link that still points here; the queue itself is rendered
/// by [MusicDownloadsPanel], which is also embedded in the Download Manager.
class UserDownloadsPage extends HookConsumerWidget {
  static const name = 'user_downloads';
  const UserDownloadsPage({super.key});

  @override
  Widget build(BuildContext context, ref) {
    return MusicPageScaffold(
      title: context.l10n.downloads,
      body: const SingleChildScrollView(
        child: MusicDownloadsPanel(),
      ),
    );
  }
}
