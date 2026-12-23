import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:watchtower/models/settings.dart';
import 'package:watchtower/services/settings_store.dart';
import 'package:watchtower/utils/constant.dart';
import 'package:watchtower/utils/mock_isar.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('migrates stored continuous reader settings to paged defaults', () async {
    SharedPreferences.setMockInitialValues({});
    final isar = MockIsar();
    final settings = Settings()
      ..id = kSettingsId
      ..defaultReaderMode = ReaderMode.verticalContinuous
      ..showPageGaps = true
      ..cropBorders = true
      ..personalReaderModeList = [
        PersonalReaderMode()
          ..mangaId = 7
          ..readerMode = ReaderMode.verticalContinuous,
      ];
    isar.seed<Settings>(kSettingsId, settings);

    await migrateReaderDefaults(isar: isar);

    final stored = isar.settings.getSync(kSettingsId)!;
    expect(stored.defaultReaderMode, ReaderMode.vertical);
    expect(stored.showPageGaps, isFalse);
    expect(stored.cropBorders, isFalse);
    expect(
      stored.personalReaderModeList!.single.readerMode,
      ReaderMode.vertical,
    );
  });

  test('runs after the previous V3 migration flag', () async {
    SharedPreferences.setMockInitialValues({'readerPagedDefaultsV3': true});
    final isar = MockIsar();
    isar.seed<Settings>(
      kSettingsId,
      Settings()
        ..id = kSettingsId
        ..defaultReaderMode = ReaderMode.verticalContinuous,
    );

    await migrateReaderDefaults(isar: isar);

    expect(
      isar.settings.getSync(kSettingsId)!.defaultReaderMode,
      ReaderMode.vertical,
    );
  });

  test('runs once and keeps a later choice', () async {
    SharedPreferences.setMockInitialValues({});
    final isar = MockIsar();
    isar.seed<Settings>(
      kSettingsId,
      Settings()..id = kSettingsId,
    );
    await migrateReaderDefaults(isar: isar);

    final stored = isar.settings.getSync(kSettingsId)!
      ..defaultReaderMode = ReaderMode.verticalContinuous;
    isar.settings.putAllSync([stored]);

    await migrateReaderDefaults(isar: isar);

    expect(
      isar.settings.getSync(kSettingsId)!.defaultReaderMode,
      ReaderMode.verticalContinuous,
    );
  });
}
