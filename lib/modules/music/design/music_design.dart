import 'package:flutter/material.dart';
import 'package:palette_generator/palette_generator.dart';

/// Shared design tokens for the music surfaces.
///
/// The numbers come from the resource tables of Spotify 9.2.2
/// (`com.spotify.music`, versionCode 148653799) so every music screen shares
/// one rhythm instead of each widget inventing its own: an 8dp grid with a
/// 16dp page gutter and 24dp section gaps, `#1ED760` accent over a `#121212`
/// canvas, `#1F1F1F`/`#282828` for the surface ramp and `#B3B3B3` for
/// secondary text. Component sizes follow the same source: 56dp floating bar,
/// 62dp docked bar, 40dp transport buttons, 24dp icons, 4dp artwork radius in
/// the bar and 8dp on cards.
///
/// The brand typeface is proprietary, so the scale below reproduces its
/// _metrics_ on whatever family the app is themed with: tight tracking and
/// 1.15 line height on display sizes, `w700`/`w800` weights for titles and
/// tabular figures for anything that ticks.
class MusicColors {
  const MusicColors._();

  static const accent = Color(0xFF1ED760);
  static const accentDeep = Color(0xFF1DB954);
  static const canvas = Color(0xFF121212);
  static const surface = Color(0xFF1F1F1F);
  static const surfaceHigh = Color(0xFF282828);
  static const textPrimary = Color(0xFFFFFFFF);
  static const textSecondary = Color(0xFFB3B3B3);

  /// 10% white, used for hairlines and inactive slider tracks.
  static const hairline = Color(0x1AFFFFFF);

  /// 30% white, used for pressed/hover washes.
  static const pressOverlay = Color(0x4DFFFFFF);
}

class MusicSpace {
  const MusicSpace._();

  static const xxs = 2.0;
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;

  /// Horizontal page gutter shared by every music screen.
  static const gutter = 16.0;
}

class MusicRadius {
  const MusicRadius._();

  static const artworkSmall = 4.0;
  static const artwork = 8.0;
  static const card = 12.0;
  static const panel = 16.0;
  static const large = 22.0;

  /// Any value at or above half the widget height; used for pills and chips.
  static const pill = 999.0;
}

class MusicSizes {
  const MusicSizes._();

  static const miniBarHeight = 56.0;
  static const dockedBarHeight = 62.0;
  static const miniBarArtwork = 40.0;
  static const transportButton = 40.0;
  static const touchTarget = 48.0;
  static const playButton = 64.0;
  static const icon = 24.0;
  static const iconSmall = 16.0;
  static const artworkMax = 320.0;
  static const sliderTrack = 2.5;
}

/// Type scale. Sizes and weights mirror the reference app's display/title/body
/// ladder; `letterSpacing` is expressed in logical pixels because the negative
/// tracking is what makes large titles read as their design.
class MusicType {
  const MusicType._();

  static const display = TextStyle(
    fontSize: 32,
    fontWeight: FontWeight.w800,
    height: 1.1,
    letterSpacing: -0.8,
  );

  static const headline = TextStyle(
    fontSize: 24,
    fontWeight: FontWeight.w700,
    height: 1.15,
    letterSpacing: -0.4,
  );

  static const title = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w700,
    height: 1.2,
    letterSpacing: -0.2,
  );

  static const body = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w400,
    height: 1.45,
    letterSpacing: 0,
  );

  static const bodyStrong = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w700,
    height: 1.45,
    letterSpacing: 0,
  );

  static const label = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w400,
    height: 1.3,
    letterSpacing: 0.1,
  );

  static const caption = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w400,
    height: 1.3,
    letterSpacing: 0.24,
  );

  /// Tabular digits, so `1:04` → `1:05` does not shift the row.
  static const tabular = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    height: 1.2,
    letterSpacing: 0.1,
    fontFeatures: [FontFeature.tabularFigures()],
  );
}

/// Gradient washes derived from the playing artwork.
class MusicGradient {
  const MusicGradient._();

  /// Three stops: tinted top, half tint, canvas. Always ends on [base] so it
  /// sits under either light or dark surfaces.
  static List<Color> wash(
    PaletteGenerator? palette, {
    Color base = MusicColors.canvas,
    double strength = 0.55,
  }) {
    final raw = palette?.darkVibrantColor?.color ??
        palette?.vibrantColor?.color ??
        palette?.darkMutedColor?.color ??
        palette?.dominantColor?.color;
    if (raw == null) return [base, base, base];
    final seed = Color.lerp(base, raw, strength) ?? base;
    return [seed, Color.lerp(base, seed, 0.45) ?? base, base];
  }

  static LinearGradient vertical(
    PaletteGenerator? palette, {
    Color base = MusicColors.canvas,
    double strength = 0.55,
  }) {
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: wash(palette, base: base, strength: strength),
      stops: const [0, 0.45, 1],
    );
  }
}

/// Contrast helpers so text stays readable on artwork-derived colours.
extension MusicColorX on Color {
  bool get isLight => computeLuminance() > 0.5;

  Color onColor() => isLight ? Colors.black : Colors.white;

  /// Pressed/hover wash that works on both light and dark surfaces.
  Color get pressWash =>
      isLight ? Colors.black.withValues(alpha: 0.06) : MusicColors.pressOverlay;
}
