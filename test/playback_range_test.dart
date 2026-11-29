import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/modules/music/provider/server/routes/playback.dart';

void main() {
  group('boundedRange', () {
    test('turns an open-ended range into one chunk', () {
      expect(boundedRange('bytes=0-'), 'bytes=0-1048575');
      expect(boundedRange('bytes=1048576-'), 'bytes=1048576-2097151');
    });

    test('keeps an explicit range unchanged', () {
      expect(boundedRange('bytes=0-1023'), 'bytes=0-1023');
      expect(boundedRange('bytes=2048-4095'), 'bytes=2048-4095');
    });

    test('starts at zero when the client sends no range', () {
      expect(boundedRange(null), 'bytes=0-1048575');
      expect(boundedRange(''), 'bytes=0-1048575');
    });
  });
}
