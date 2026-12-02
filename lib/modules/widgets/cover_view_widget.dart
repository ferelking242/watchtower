import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';
import 'package:watchtower/utils/extensions/build_context_extensions.dart';

class CoverViewWidget extends StatelessWidget {
  final List<Widget> children;
  final bool? isLongPressed;
  final ImageProvider? image;
  final bool isComfortableGrid;
  final bool posterStyle;
  final bool showSelectionBadge;
  final bool isSelected;
  final Widget? bottomTextWidget;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onSecondaryTap;
  const CoverViewWidget({
    super.key,
    required this.children,
    this.isComfortableGrid = false,
    this.posterStyle = false,
    this.showSelectionBadge = false,
    this.isSelected = false,
    this.bottomTextWidget,
    required this.onTap,
    this.image,
    this.onLongPress,
    this.isLongPressed,
    this.onSecondaryTap,
  });

  @override
  Widget build(BuildContext context) {
    final radius = posterStyle ? 18.0 : 5.0;
    final selectionBadge = showSelectionBadge
        ? Positioned(
            top: 8,
            right: 8,
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSelected
                    ? context.primaryColor
                    : Colors.black.withValues(alpha: 0.35),
                border: Border.all(color: Colors.white, width: 2),
              ),
              child: isSelected
                  ? const Icon(
                      Icons.check_rounded,
                      size: 18,
                      color: Colors.white,
                    )
                  : null,
            ),
          )
        : null;
    return AnimatedScale(
      scale: isSelected ? 0.94 : 1,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      child: Padding(
        padding: EdgeInsets.all(posterStyle ? 0 : 5),
        child: Column(
          children: [
            Expanded(
              child: Material(
                borderRadius: BorderRadius.circular(radius),
                color: Colors.transparent,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onTap,
                  onLongPress: onLongPress,
                  onSecondaryTap: onSecondaryTap,
                  splashColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                  child: Container(
                    foregroundDecoration: isLongPressed == true
                        ? BoxDecoration(
                            borderRadius: BorderRadius.circular(radius),
                            border: Border.all(
                              color: context.primaryColor,
                              width: 2.5,
                            ),
                          )
                        : posterStyle
                        ? BoxDecoration(
                            borderRadius: BorderRadius.circular(radius),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.14),
                              width: 0.5,
                            ),
                          )
                        : null,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(radius),
                      color: isLongPressed == true
                          ? context.primaryColor.withValues(alpha: 0.18)
                          : Colors.transparent,
                    ),
                    child: image == null
                        ? isComfortableGrid
                              ? Column(children: [...children, bottomTextWidget!])
                              : Stack(children: children)
                        : kIsWeb
                        ? Stack(
                            fit: StackFit.expand,
                            children: [
                              const CoverShimmer(),
                              Positioned.fill(
                                child: Image(
                                  image: image!,
                                  fit: BoxFit.cover,
                                  frameBuilder: (context, child, frame, sync) =>
                                      sync || frame != null
                                      ? child
                                      : const SizedBox.shrink(),
                                  errorBuilder: (_, _, _) => const ColoredBox(
                                    color: Color(0xFF1C1C1E),
                                  ),
                                ),
                              ),
                              Stack(children: children),
                              ?selectionBadge,
                            ],
                          )
                        : Stack(
                            fit: StackFit.expand,
                            children: [
                              const CoverShimmer(),
                              Image(
                                image: image!,
                                fit: BoxFit.cover,
                                frameBuilder: (context, child, frame, sync) =>
                                    sync || frame != null
                                    ? child
                                    : const SizedBox.shrink(),
                                errorBuilder: (_, _, _) => const ColoredBox(
                                  color: Color(0xFF1C1C1E),
                                ),
                              ),
                              Stack(children: children),
                              ?selectionBadge,
                            ],
                          ),
                  ),
                ),
              ),
            ),
            if (isComfortableGrid) bottomTextWidget!,
          ],
        ),
      ),
    );
  }
}

/// Shimmer painted under every library cover until its first frame lands.
class CoverShimmer extends StatelessWidget {
  const CoverShimmer({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Shimmer.fromColors(
      baseColor: isDark ? const Color(0xFF24282C) : const Color(0xFFE9EBEE),
      highlightColor: isDark
          ? const Color(0xFF30353A)
          : const Color(0xFFF4F6F8),
      child: const ColoredBox(color: Colors.white),
    );
  }
}
