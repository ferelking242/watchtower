/// Playback speeds offered by the short-drama player, in the order a tap
/// walks them: normal, faster, fastest, slow, back to normal.
const shortSpeedCycle = <double>[1.0, 1.5, 2.0, 0.5];

/// Next speed in [shortSpeedCycle]. An off-cycle value (a speed restored from
/// somewhere else) falls back to the first step.
double nextShortSpeed(double current) {
  final index = shortSpeedCycle.indexOf(current);
  return shortSpeedCycle[(index + 1) % shortSpeedCycle.length];
}

String shortSpeedLabel(double speed) =>
    speed == speed.roundToDouble() ? '${speed.toInt()}x' : '${speed}x';
