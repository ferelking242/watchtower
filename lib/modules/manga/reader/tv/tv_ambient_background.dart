import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:watchtower/models/settings.dart';
import 'package:watchtower/modules/manga/reader/u_chap_data_preload.dart';
import 'package:watchtower/modules/more/settings/reader/reader_screen.dart';
import 'package:watchtower/utils/extensions/others.dart';

/// Fills the side bars of a 16:9 screen with a blurred copy of the current
/// page. It uses no extra network request: the page provider is already in
/// Flutter's image cache.
class TvAmbientBackground extends ConsumerWidget {
  final UChapDataPreload? page;
  final BackgroundColor backgroundColor;

  const TvAmbientBackground({
    super.key,
    required this.page,
    required this.backgroundColor,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = page;
    if (current == null || current.isTransitionPage) {
      return ColoredBox(color: resolvedReaderBackground(backgroundColor, context));
    }

    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 34, sigmaY: 34),
            child: Image(
              image: current.getImageProvider(ref, true),
              fit: BoxFit.cover,
              gaplessPlayback: true,
              filterQuality: FilterQuality.low,
            ),
          ),
          const ColoredBox(color: Color.fromRGBO(0, 0, 0, 0.58)),
        ],
      ),
    );
  }
}
