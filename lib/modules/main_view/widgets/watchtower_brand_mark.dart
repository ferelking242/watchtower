import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// The Watchtower mark used in the library header: app icon followed by the
/// hand-drawn wordmark. Shared so every hub opens with the exact same lockup.
class WatchtowerBrandMark extends StatelessWidget {
  const WatchtowerBrandMark({
    super.key,
    this.iconSize = 48,
    this.wordmarkWidth = 64,
    this.wordmarkHeight = 40,
    this.color,
  });

  final double iconSize;
  final double wordmarkWidth;
  final double wordmarkHeight;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset(
          'assets/app_icons/icon.png',
          width: iconSize,
          height: iconSize,
          fit: BoxFit.contain,
        ),
        const SizedBox(width: 8),
        SvgPicture.asset(
          'assets/app_icons/watchtower_wordmark.svg',
          width: wordmarkWidth,
          height: wordmarkHeight,
          colorFilter: ColorFilter.mode(
            color ?? Theme.of(context).colorScheme.onSurface,
            BlendMode.srcIn,
          ),
          semanticsLabel: 'Watchtower',
        ),
      ],
    );
  }
}
