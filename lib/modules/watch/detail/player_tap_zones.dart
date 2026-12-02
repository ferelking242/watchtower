/// Which gesture a horizontal position on the player surface belongs to.
enum PlayerTapZone {
  /// Left third: double-tap seeks back, a vertical swipe sets the brightness.
  rewind,

  /// Middle third: double-tap toggles pause.
  pause,

  /// Right third: double-tap seeks forward, a press-and-hold boosts the speed,
  /// a vertical swipe sets the volume.
  forward,
}

/// Fractions of the surface width that separate the three tap zones.
///
/// Both player overlays (portrait banner and fullscreen) use this split, so a
/// double-tap means the same thing wherever the video is playing.
const double leftZoneEdge = 0.3;
const double rightZoneEdge = 0.7;

/// Zone of a tap at [x] on a surface [width] px wide.
///
/// [x] is expected in surface coordinates — the raw pointer position relative
/// to the player box, not to the screen. Reading the screen width instead
/// shifted every boundary as soon as the surface was not full-bleed, which is
/// how a tap on the right third of the portrait banner could land in the
/// "pause" band.
///
/// Returns `null` for a degenerate surface (zero or negative width) and for a
/// position outside the box, so callers can ignore the gesture instead of
/// guessing a zone.
PlayerTapZone? playerTapZoneAt(double x, double width) {
  if (width <= 0) return null;
  if (x < 0 || x > width) return null;
  if (x < width * leftZoneEdge) return PlayerTapZone.rewind;
  if (x > width * rightZoneEdge) return PlayerTapZone.forward;
  return PlayerTapZone.pause;
}
