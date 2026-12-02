import 'package:flutter/material.dart';
import 'package:watchtower/utils/extensions/build_context_extensions.dart';

class BottomTextWidget extends StatelessWidget {
  final bool isLoading;
  final String text;
  final String? subtitle;
  final bool isComfortableGrid;
  final double? fontSize;
  final int? maxLines;
  final Color? textColor;
  final bool? isTorrent;
  final double titlePadding;
  final double titleTopPadding;
  const BottomTextWidget({
    super.key,
    required this.text,
    this.subtitle,
    this.isLoading = false,
    this.isComfortableGrid = false,
    this.fontSize = 12.0,
    this.maxLines = 2,
    this.textColor,
    this.isTorrent = false,
    this.titlePadding = 5,
    this.titleTopPadding = 0,
  });

  @override
  Widget build(BuildContext context) {
    return isComfortableGrid
        ? Padding(
            padding: EdgeInsets.only(
              left: titlePadding,
              top: titleTopPadding,
              bottom: titlePadding,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        text,
                        style: TextStyle(
                          fontSize: fontSize,
                          height: 1.25,
                          fontWeight: FontWeight.w600,
                          color: textColor ?? context.textColor,
                        ),
                        maxLines: isTorrent! ? 8 : maxLines,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.start,
                      ),
                      if (subtitle != null)
                        Text(
                          subtitle!,
                          style: TextStyle(
                            fontSize: (fontSize ?? 12) - 2,
                            height: 1.3,
                            fontWeight: FontWeight.w500,
                            color: (textColor ?? context.textColor).withValues(
                              alpha: 0.55,
                            ),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.start,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          )
        : Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: isLoading
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(left: 5, bottom: 5),
                        child: Text(
                          text,
                          style: TextStyle(
                            fontSize: 13.0,
                            color: textColor ?? Colors.white,
                            shadows: const <Shadow>[
                              Shadow(offset: Offset(0.5, 0.9), blurRadius: 3.0),
                            ],
                          ),
                          maxLines: isTorrent! ? 8 : maxLines,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.start,
                        ),
                      ),
                    ],
                  )
                : Container(
                    height: isTorrent! ? 200 : 70,
                    decoration: BoxDecoration(
                      color: Theme.of(context).scaffoldBackgroundColor,
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.6),
                        ],
                        stops: const [0, 1],
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(left: 5, bottom: 5),
                          child: Text(
                            text,
                            style: TextStyle(
                              fontSize: 13.0,
                              color: textColor ?? Colors.white,
                              shadows: const <Shadow>[
                                Shadow(
                                  offset: Offset(0.5, 0.9),
                                  blurRadius: 3.0,
                                ),
                              ],
                            ),
                            maxLines: isTorrent! ? 8 : maxLines,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.start,
                          ),
                        ),
                      ],
                    ),
                  ),
          );
  }
}
