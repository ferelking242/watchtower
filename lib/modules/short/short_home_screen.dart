import 'package:flutter/material.dart';

import 'package:watchtower/models/gallery_component_palette.dart';
import 'package:watchtower/models/source.dart';
import 'package:watchtower/modules/watch/home/watch_extension_home_screen.dart';

/// Short-drama home for one installed source.
///
/// It delegates to [WatchExtensionHomeScreen] so the header, spotlight hero,
/// paging and scrolling are identical to the Watch home. Only the default
/// section stack differs.
class ShortHomeScreen extends StatelessWidget {
  final Source source;
  final String? initialSearchQuery;

  const ShortHomeScreen({
    required this.source,
    this.initialSearchQuery,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return WatchExtensionHomeScreen(
      source: source,
      initialSearchQuery: initialSearchQuery,
      defaultSections: GalleryComponentPalette.buildSections(
        GalleryComponentPalette.shortHomeStack,
      ),
    );
  }
}
