import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/modules/browse/sources/sources_screen.dart';

/// Installed vertical short-drama sources. Playback reuses the anime player,
/// so this screen only owns source discovery and entry points.
class ShortLibraryScreen extends StatelessWidget {
  const ShortLibraryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Broken.video_vertical, size: 20),
            SizedBox(width: 8),
            Text('Short'),
          ],
        ),
      ),
      body: SafeArea(
        top: false,
        bottom: false,
        child: SourcesScreen(
          itemType: ItemType.short,
          onShowExtensions: () =>
              context.push('/marketplace', extra: ItemType.short),
        ),
      ),
    );
  }
}
