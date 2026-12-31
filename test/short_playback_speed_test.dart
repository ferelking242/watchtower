import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/modules/short/short_playback_speed.dart';

void main() {
  test('one tap walks 1 → 1.5 → 2 → 0.5 → 1', () {
    var speed = 1.0;
    final walked = <double>[];
    for (var i = 0; i < 4; i++) {
      speed = nextShortSpeed(speed);
      walked.add(speed);
    }
    expect(walked, <double>[1.5, 2.0, 0.5, 1.0]);
  });

  test('an off-cycle speed falls back to 1x', () {
    expect(nextShortSpeed(1.25), 1.0);
    expect(nextShortSpeed(0.75), 1.0);
  });

  test('labels drop the trailing zero', () {
    expect(shortSpeedLabel(1), '1x');
    expect(shortSpeedLabel(1.5), '1.5x');
    expect(shortSpeedLabel(2), '2x');
    expect(shortSpeedLabel(0.5), '0.5x');
  });
}
