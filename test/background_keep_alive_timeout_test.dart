import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/services/download_manager/background_keep_alive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() => BackgroundKeepAlive.onForegroundTimeout = null);

  test('a native timeout reaches the queue callback', () async {
    var calls = 0;
    BackgroundKeepAlive.onForegroundTimeout = () => calls++;

    await BackgroundKeepAlive.handleNativeCall(
      const MethodCall('timeout'),
    );

    expect(calls, 1);
  });

  test('other service calls are ignored', () async {
    var calls = 0;
    BackgroundKeepAlive.onForegroundTimeout = () => calls++;

    await BackgroundKeepAlive.handleNativeCall(const MethodCall('update'));

    expect(calls, 0);
  });

  test('a throwing callback does not escape the channel handler', () async {
    BackgroundKeepAlive.onForegroundTimeout = () => throw StateError('boom');

    await expectLater(
      BackgroundKeepAlive.handleNativeCall(const MethodCall('timeout')),
      completes,
    );
  });

  test('a missing callback is not an error', () async {
    await expectLater(
      BackgroundKeepAlive.handleNativeCall(const MethodCall('timeout')),
      completes,
    );
  });

  test('the foreground service follows the queue instead of the launch', () async {
    expect(BackgroundKeepAlive.isServiceRunning, isFalse);

    await BackgroundKeepAlive.syncWithActiveDownloads(2);
    expect(BackgroundKeepAlive.isServiceRunning, isTrue);

    // Still one transfer running: the service stays up.
    await BackgroundKeepAlive.syncWithActiveDownloads(1);
    expect(BackgroundKeepAlive.isServiceRunning, isTrue);

    // Nothing left: the notification must disappear, not sit on "En attente".
    await BackgroundKeepAlive.syncWithActiveDownloads(0);
    expect(BackgroundKeepAlive.isServiceRunning, isFalse);
  });
}
