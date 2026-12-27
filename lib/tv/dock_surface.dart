import 'package:flutter/material.dart';

/// How far the page keeps clear of the floating dock.
///
/// The dock overlays the content, so this is a breath, not the dock's height:
/// `Scaffold.extendBody` otherwise hands the body the whole pill height as
/// bottom padding and the home carousel jumps up by ~66 px.
const double kDockContentGap = 18;

/// The floating dock's surface, shared by the main pill and the Hub sub-pill.
///
/// The dock is an overlay, not a bar: the carousel runs the full width behind
/// it and only the icons sit on top. In dark mode that means no border, no
/// shadow and an almost invisible scrim — a 1 px hairline or a raised slab is
/// exactly what made it read as a separate band above the artwork.
BoxDecoration dockPillDecoration(
  BuildContext context, {
  required bool isGlass,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final cs = Theme.of(context).colorScheme;
  if (isDark) {
    return BoxDecoration(
      color: Colors.black.withValues(alpha: isGlass ? .06 : .10),
      borderRadius: BorderRadius.circular(26),
    );
  }
  // Light content under a transparent bar is unreadable, so light mode keeps a
  // solid surface and a hairline.
  return BoxDecoration(
    color: cs.surface.withValues(alpha: .92),
    borderRadius: BorderRadius.circular(26),
    border: Border.all(color: Colors.black.withValues(alpha: .14)),
    boxShadow: [
      BoxShadow(
        color: Colors.black.withValues(alpha: .16),
        blurRadius: 30,
        spreadRadius: -6,
        offset: const Offset(0, 8),
      ),
      BoxShadow(
        color: Colors.black.withValues(alpha: .06),
        blurRadius: 6,
        offset: const Offset(0, 2),
      ),
    ],
  );
}
