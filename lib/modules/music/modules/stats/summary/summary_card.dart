import 'package:auto_size_text/auto_size_text.dart';
import 'package:flutter/material.dart';
import 'package:watchtower/modules/music/collections/formatters.dart';

/// Compact metric tile of the stats page.
///
/// Tinted with the metric colour but blended into the surface, so a row of them
/// reads as one block instead of six competing blocks. The glyph sits in a
/// translucent disc to keep the accent readable in both themes.
class SummaryCard extends StatelessWidget {
  final String title;
  final String unit;
  final String description;
  final IconData icon;
  final VoidCallback? onTap;
  final Color color;

  SummaryCard({
    super.key,
    required double title,
    required this.unit,
    required this.description,
    required this.color,
    required this.icon,
    this.onTap,
  }) : title = compactNumberFormatter.format(title);

  const SummaryCard.unformatted({
    super.key,
    required this.title,
    required this.unit,
    required this.description,
    required this.color,
    required this.icon,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final hsl = HSLColor.fromColor(color);
    // Keep the accent hue but clamp lightness so the label stays readable on
    // both the tinted card and the theme surface (a raw container colour is
    // near-white in the light theme and would vanish).
    final readable = hsl
        .withLightness(
          brightness == Brightness.dark
              ? hsl.lightness.clamp(0.72, 0.86)
              : hsl.lightness.clamp(0.24, 0.42),
        )
        .withSaturation(hsl.saturation.clamp(0.35, 0.85))
        .toColor();
    final cardColor = Color.alphaBlend(
      color.withValues(alpha: brightness == Brightness.dark ? 0.13 : 0.07),
      theme.colorScheme.surface,
    );

    return Material(
      color: cardColor,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color.withValues(alpha: 0.22),
                ),
                child: Icon(icon, size: 16, color: readable),
              ),
              const SizedBox(height: 8),
              AutoSizeText.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: title,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: readable,
                        fontWeight: FontWeight.w700,
                        height: 1.1,
                      ),
                    ),
                    TextSpan(
                      text: " $unit",
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: readable,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                maxLines: 1,
                minFontSize: 11,
              ),
              const SizedBox(height: 3),
              Text(
                description.replaceAll("\n", " "),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 10.5,
                  color: readable.withValues(alpha: 0.85),
                  height: 1.15,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
