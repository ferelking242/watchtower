// Host-side driver for the UI screenshot tour.
//
// `flutter drive` runs this file on the host, so the PNG bytes handed over by
// `IntegrationTestWidgetsFlutterBinding.takeScreenshot` are written straight
// into the workspace instead of staying on the emulator.
import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

Future<void> main() async {
  final dir = Directory(Platform.environment['WT_SHOT_DIR'] ?? 'screenshots');
  if (!dir.existsSync()) dir.createSync(recursive: true);

  await integrationDriver(
    onScreenshot:
        (String name, List<int> bytes, [Map<String, Object?>? args]) async {
          final file = File('${dir.path}/$name.png');
          file.writeAsBytesSync(bytes);
          stdout.writeln('SHOT ${file.path} (${bytes.length} bytes)');
          return true;
        },
  );
}
