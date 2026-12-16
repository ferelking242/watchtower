import 'package:flutter/material.dart';

/// Pill used by the Discovery hub mode switcher and by the Game hub.
///
/// Keeping one implementation makes the two surfaces read as the same app:
/// same radius, padding, icon scale and accent colour in both places.
class WatchtowerModePill extends StatelessWidget {
  const WatchtowerModePill({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: selected
              ? cs.primaryContainer
              : (isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : cs.onSurface.withValues(alpha: 0.05)),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Builder(
              builder: (ctx) {
                final w = MediaQuery.of(ctx).size.width;
                final sz = w < 375 ? 15.0 : (w < 430 ? 17.0 : 18.0);
                return Icon(
                  icon,
                  size: sz,
                  color: selected
                      ? cs.onPrimaryContainer
                      : cs.primary.withValues(alpha: 0.75),
                );
              },
            ),
            const SizedBox(width: 7),
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected
                    ? cs.onPrimaryContainer
                    : cs.onSurface.withValues(alpha: 0.65),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
