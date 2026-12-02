import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/modules/watch/detail/player_tap_zones.dart';

void main() {
  group('playerTapZoneAt', () {
    test('splits the surface into rewind / pause / forward thirds', () {
      expect(playerTapZoneAt(0, 1000), PlayerTapZone.rewind);
      expect(playerTapZoneAt(299, 1000), PlayerTapZone.rewind);
      expect(playerTapZoneAt(300, 1000), PlayerTapZone.pause);
      expect(playerTapZoneAt(500, 1000), PlayerTapZone.pause);
      expect(playerTapZoneAt(700, 1000), PlayerTapZone.pause);
      expect(playerTapZoneAt(701, 1000), PlayerTapZone.forward);
      expect(playerTapZoneAt(1000, 1000), PlayerTapZone.forward);
    });

    test('boundaries follow the surface width, not a fixed pixel count', () {
      // A tap at 65 % of a 400 px-wide portrait banner is in the forward zone,
      // even though 260 px would be the middle of a 1000 px-wide screen.
      expect(playerTapZoneAt(260, 400), PlayerTapZone.pause);
      expect(playerTapZoneAt(300, 400), PlayerTapZone.forward);
      expect(playerTapZoneAt(260, 1000), PlayerTapZone.rewind);
    });

    test('ignores a degenerate surface and out-of-box positions', () {
      expect(playerTapZoneAt(10, 0), isNull);
      expect(playerTapZoneAt(10, -5), isNull);
      expect(playerTapZoneAt(-1, 500), isNull);
      expect(playerTapZoneAt(501, 500), isNull);
    });
  });
}
