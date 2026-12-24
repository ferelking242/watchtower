import 'package:flutter/material.dart';
import 'package:watchtower/utils/cached_network.dart';

/// The living background of a ten-foot page.
///
/// A store front on a television never sits on a flat colour: the featured
/// artwork bleeds into the page and a glow picks up the section accent, so the
/// surface reads as a place instead of a spreadsheet. The artwork is a single
/// image decoded at the viewport size and then covered by two gradients — no
/// [BackdropFilter], no ticker — so it costs one paint per frame of the page,
/// which is what a cheap box can afford while scrolling a catalogue.
class TvAmbientBackdrop extends StatelessWidget {
  const TvAmbientBackdrop({
    super.key,
    required this.background,
    required this.accent,
    this.artworkUrl,
    required this.child,
  });

  /// Page colour: painted under everything and faded back in at the bottom, so
  /// rows and rails always end on the same tone as the rest of the app.
  final Color background;

  /// Section accent, wrapped into the glow at the top right.
  final Color accent;

  /// Landscape artwork of the section. When null, or when the image cannot be
  /// loaded, only the gradients are painted — a look that is deliberate rather
  /// than a missing bracket.
  final String? artworkUrl;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final art = artworkUrl;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned.fill(child: ColoredBox(color: background)),
        if (art != null)
          Positioned.fill(
            child: IgnorePointer(
              child: cachedSizedNetworkImage(
                context: context,
                imageUrl: art,
                width: size.width,
                height: size.height,
                alignment: Alignment.topCenter,
                errorWidget: const SizedBox.shrink(),
                loadingWidget: const SizedBox.shrink(),
              ),
            ),
          ),
        // The scrim: the artwork is only allowed to show through the top band,
        // where nothing readable sits, and dissolves into the page colour
        // before the first shelf.
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    background.withValues(alpha: 0.35),
                    background.withValues(alpha: 0.82),
                    background,
                  ],
                  stops: const [0, 0.45, 0.85],
                ),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0.85, -0.85),
                  radius: 1.3,
                  colors: [
                    accent.withValues(alpha: 0.20),
                    accent.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}
