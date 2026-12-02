import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:watchtower/services/auto_backup_service.dart';

const _pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory documents;

  setUp(() async {
    documents = await Directory.systemTemp.createTemp(
      'watchtower-backup-restore-test-',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_pathProviderChannel, (call) async {
          if (call.method == 'getApplicationDocumentsDirectory') {
            return documents.path;
          }
          throw MissingPluginException(
            'Unexpected path_provider call: ${call.method}',
          );
        });
    SharedPreferences.setMockInitialValues({});
    Hive.init(documents.path);
  });

  tearDown(() async {
    await Hive.close();
    if (await documents.exists()) await documents.delete(recursive: true);
  });

  test(
    'restores the database and every fingerprint over a live database',
    () async {
      final backupDir = Directory(
        p.join(documents.path, 'Watchtower', '.backup'),
      );
      await backupDir.create(recursive: true);
      final dbDir = Directory(
        p.join(documents.path, 'Watchtower', 'databases'),
      );
      await dbDir.create(recursive: true);

      Future<void> write(Directory dir, String name, String value) =>
          File(p.join(dir.path, name)).writeAsString(value);

      await write(backupDir, 'watchtowerDb.isar', 'snapshot-db');
      await write(backupDir, 'watchtowerDb.schema_version', '14');
      await write(backupDir, 'watchtowerDb.schema_fingerprint', 'v1');
      await write(backupDir, 'watchtowerDb.schema_fingerprint_v2', 'v2');
      await write(backupDir, 'watchtowerDb.schema_fingerprint_v3', 'v3');
      await write(
        backupDir,
        'hive_boxes.json',
        jsonEncode({
          'ui_prefs': {'theme': 'dark'},
        }),
      );
      await write(
        backupDir,
        'shared_preferences.json',
        jsonEncode({'watchtower_test_pref': 'restored'}),
      );

      await write(dbDir, 'watchtowerDb.isar', 'broken-db');
      await write(dbDir, 'watchtowerDb.schema_fingerprint_v3', 'stale');

      expect(await AutoBackupService.restoreFromBackup(force: true), isTrue);

      expect(
        await File(p.join(dbDir.path, 'watchtowerDb.isar')).readAsString(),
        'snapshot-db',
      );
      expect(
        await File(
          p.join(dbDir.path, 'watchtowerDb.schema_fingerprint_v3'),
        ).readAsString(),
        'v3',
      );
      expect(
        await File(
          p.join(dbDir.path, 'watchtowerDb.schema_fingerprint_v2'),
        ).readAsString(),
        'v2',
      );
      expect(
        await File(
          p.join(dbDir.path, 'watchtowerDb.schema_fingerprint'),
        ).readAsString(),
        'v1',
      );

      final preRestore = await dbDir
          .list()
          .where(
            (entity) =>
                entity is File &&
                p.basename(entity.path).startsWith('watchtowerDb.pre-restore-'),
          )
          .toList();
      expect(preRestore, isNotEmpty);
      expect(await (preRestore.single as File).readAsString(), 'broken-db');
    },
  );
}
