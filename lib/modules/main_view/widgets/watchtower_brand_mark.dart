import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'package:watchtower/utils/tv.dart';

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
    // The sofa is far: the phone lockup reads as a speck on a television.
    final tv = isTvUi(context);
    final icon = tv ? iconSize * 1.35 : iconSize;
    final markWidth = tv ? wordmarkWidth * 1.6 : wordmarkWidth;
    final markHeight = tv ? wordmarkHeight * 1.6 : wordmarkHeight;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset(
          'assets/app_icons/icon.png',
          width: icon,
          height: icon,
          fit: BoxFit.contain,
        ),
        SizedBox(width: tv ? 12 : 8),
        SvgPicture.asset(
          'assets/app_icons/watchtower_wordmark.svg',
          width: markWidth,
          height: markHeight,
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
