import 'package:flutter/material.dart';

import 'package:watchtower/models/gallery_component_palette.dart';
import 'package:watchtower/models/source.dart';
import 'package:watchtower/modules/watch/home/watch_extension_home_screen.dart';

/// Short-drama home for one installed source.
///
/// It owns its section stack and its hero: the spotlight is
/// `short-spotlight` (three portrait cards, the active one centred), never the
/// Watch home carousel or the manga listing. The header, paging and scrolling
/// stay shared with the other extension homes.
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
      spotlightComponent: 'short-spotlight',
      defaultSections: GalleryComponentPalette.buildSections(
        GalleryComponentPalette.shortHomeStack,
      ),
    );
  }
}
