import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:watchtower/modules/music/collections/routes.gr.dart';

/// Shell of the library tab.
///
/// It is deliberately chrome-free: every section (playlists, artists, albums,
/// local files, downloads) paints its own collapsing header with its title and
/// filter action, so a chip row here would only repeat them. Sections are
/// switched from the account drawer.
class LibraryPage extends HookConsumerWidget {
  const LibraryPage({super.key});

  @override
  Widget build(BuildContext context, ref) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        context.navigateTo(const HomeRoute());
      },
      child: const Scaffold(body: AutoRouter()),
    );
  }
}
