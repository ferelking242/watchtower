import 'dart:async';

import 'package:flutter/material.dart';

/// A short, non-blocking message shown in the middle of the screen.
///
/// The settings pages used `ScaffoldMessenger.showSnackBar`, which slides a
/// black bar up from the bottom edge — right over the button the user just
/// pressed, and easy to miss while scrolling. This overlay card is centered,
/// self-dismissing and does not shift the page.
void showCenteredToast(
  BuildContext context,
  String message, {
  IconData? icon,
  Duration duration = const Duration(milliseconds: 2200),
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;

  final theme = Theme.of(context);
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (overlayContext) => _CenteredToastOverlay(
      message: message,
      icon: icon,
      theme: theme,
      onDismissed: () {
        if (entry.mounted) entry.remove();
      },
    ),
  );
  overlay.insert(entry);
  Timer(duration, () {
    if (entry.mounted) entry.remove();
  });
}

class _CenteredToastOverlay extends StatefulWidget {
  const _CenteredToastOverlay({
    required this.message,
    required this.icon,
    required this.theme,
    required this.onDismissed,
  });

  final String message;
  final IconData? icon;
  final ThemeData theme;
  final VoidCallback onDismissed;

  @override
  State<_CenteredToastOverlay> createState() => _CenteredToastOverlayState();
}

class _CenteredToastOverlayState extends State<_CenteredToastOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  )..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = widget.theme.colorScheme;
    return Positioned.fill(
      child: IgnorePointer(
        child: Center(
          child: FadeTransition(
            opacity: _controller,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.94, end: 1).animate(
                CurvedAnimation(parent: _controller, curve: Curves.easeOut),
              ),
              child: Material(
                color: cs.surfaceContainerHighest,
                elevation: 8,
                borderRadius: BorderRadius.circular(20),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 16,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        widget.icon ?? Icons.check_circle_rounded,
                        size: 20,
                        color: cs.primary,
                      ),
                      const SizedBox(width: 12),
                      Flexible(
                        child: Text(
                          widget.message,
                          textAlign: TextAlign.center,
                          style: widget.theme.textTheme.bodyMedium?.copyWith(
                            color: cs.onSurface,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
