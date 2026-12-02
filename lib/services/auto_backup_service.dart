import 'dart:async';
import 'dart:convert';
import 'dart:io' if (dart.library.js_interop) 'package:watchtower/utils/io_stub.dart';

import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:watchtower/main.dart';
import 'package:watchtower/providers/storage_provider.dart';
import 'package:watchtower/services/atomic_snapshot_file.dart';
import 'package:watchtower/services/isar_open_guard.dart';
import 'package:watchtower/utils/log/logger.dart';

/// Automatic, uninstall-surviving snapshot of everything the app needs to
/// come back intact after a reinstall: the Isar database (library, settings,
/// extensions, history, downloads, categories, custom buttons), the Hive
/// preference boxes and SharedPreferences.
///
/// Layout: the snapshot lives in a hidden `.backup` folder at the root of the
/// canonical Watchtower storage folder — the same folder that already holds
/// `download/`, `logs/`, `local/`, `backup/`… On Android that root is
/// `/storage/emulated/0/watchtower/`, which is external storage and therefore
/// survives an app uninstall. Reinstalling and relaunching the app restores
/// the snapshot before the database is opened, so nothing is lost.
///
/// The folder is the single source of truth the user is told about in
/// Settings → Sauvegarde automatique.
class AutoBackupService {
  AutoBackupService._();

  /// Hidden cache folder holding the automatic snapshot, at the storage root.
  static const String backupDirName = '.backup';

  static const String _dbName = 'watchtowerDb';
  static const String _isarFileName = '$_dbName.isar';
  static const String _schemaVersionFileName = '$_dbName.schema_version';
  static final List<String> _fingerprintFileNames = [
    IsarOpenGuard.fingerprintFileName(_dbName),
    IsarOpenGuard.fingerprintV2FileName(_dbName),
    IsarOpenGuard.fingerprintV3FileName(_dbName),
  ];
  static const String _hiveSnapshotName = 'hive_boxes.json';
  static const String _prefsSnapshotName = 'shared_preferences.json';
  static const String _manifestName = 'manifest.json';
  static const String _pendingRestoreName = 'pending_restore.flag';

  static const String _enabledKey = 'watchtower_auto_backup_enabled';
  static const String _lastBackupKey = 'watchtower_auto_backup_last';

  /// Hive boxes the app opens; snapshotted by name so a restore recreates the
  /// exact preference state on a fresh install.
  static const List<String> _hiveBoxes = [
    'nav_display',
    'ui_prefs',
    'library_settings',
    'reader_prefs',
    'player_prefs',
    'advanced_settings',
    'tracker_library',
    'remote_mode',
    'anti_bot_settings',
    'discover_cache',
  ];

  static Timer? _periodicTimer;
  static bool _backupInFlight = false;

  /// Set by [restoreOnFreshInstall] when a snapshot was applied, so the Hive
  /// restore that runs later in the boot sequence only fires on a fresh
  /// install and never overwrites live preferences on a normal launch.
  static bool _freshInstallRestorePending = false;

  // ─── Public state ───────────────────────────────────────────────────────────

  /// Whether automatic backup is enabled (default: on).
  static Future<bool> isEnabled() async {
    if (kIsWeb) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_enabledKey) ?? true;
    } catch (_) {
      return true;
    }
  }

  static Future<void> setEnabled(bool value) async {
    if (kIsWeb) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_enabledKey, value);
      if (value) {
        // Turning the feature on is an explicit user action.
        unawaited(backupNow(force: true));
      }
    } catch (error) {
      AppLogger.log(
        'AutoBackup: could not persist enabled flag',
        logLevel: LogLevel.warning,
        tag: LogTag.maintenance,
        error: error,
      );
    }
  }

  /// Timestamp of the most recent successful snapshot, or null.
  static Future<DateTime?> lastBackupTime() async {
    if (kIsWeb) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      final millis = prefs.getInt(_lastBackupKey);
      return millis == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(millis);
    } catch (_) {
      return null;
    }
  }

  /// Absolute path of the snapshot folder, or null when unavailable.
  static Future<String?> backupDirectoryPath() async {
    final dir = await _backupDirectory(create: false);
    return dir?.path;
  }

  /// Whether a snapshot file exists on disk.
  static Future<bool> hasBackup() async {
    if (kIsWeb) return false;
    try {
      final dir = await _backupDirectory(create: false);
      if (dir == null) return false;
      final db = File(p.join(dir.path, _isarFileName));
      return db.existsSync() && db.lengthSync() > 0;
    } catch (_) {
      return false;
    }
  }

  /// Whether the snapshot can be opened safely: it needs the schema
  /// fingerprint written next to the database. A snapshot without one is kept
  /// but never restored, because guessing its schema can abort the process.
  static Future<bool> hasRestorableBackup() async {
    if (!await hasBackup()) return false;
    try {
      final dir = await _backupDirectory(create: false);
      if (dir == null) return false;
      return _hasSchemaFingerprint(dir);
    } catch (_) {
      return false;
    }
  }

  static bool _hasSchemaFingerprint(Directory dir) {
    for (final name in [
      IsarOpenGuard.fingerprintFileName(_dbName),
      IsarOpenGuard.fingerprintV2FileName(_dbName),
      IsarOpenGuard.fingerprintV3FileName(_dbName),
    ]) {
      if (File(p.join(dir.path, name)).existsSync()) return true;
    }
    return false;
  }

  // ─── Directory resolution ───────────────────────────────────────────────────

  static Future<Directory?> _backupDirectory({required bool create}) async {
    if (kIsWeb) return null;
    try {
      final root = await StorageProvider().getDefaultDirectory();
      if (root == null) return null;
      final dir = Directory(p.join(root.path, backupDirName));
      if (create && !dir.existsSync()) {
        await dir.create(recursive: true);
      }
      return dir;
    } catch (error) {
      AppLogger.log(
        'AutoBackup: could not resolve backup directory',
        logLevel: LogLevel.warning,
        tag: LogTag.maintenance,
        error: error,
      );
      return null;
    }
  }

  // ─── Fresh-install restore ──────────────────────────────────────────────────

  /// Returns true when the Isar database file does not exist yet, i.e. the app
  /// was just (re)installed and has no live data to protect.
  static Future<bool> isFreshInstall() async {
    if (kIsWeb) return false;
    try {
      final dbDir = await StorageProvider().getDatabaseDirectory();
      if (dbDir == null) return false;
      return !File(p.join(dbDir.path, _isarFileName)).existsSync();
    } catch (_) {
      return false;
    }
  }

  /// Restores the snapshot into the live locations. Must be called *before*
  /// the Isar database is opened: the database file is put back on disk so
  /// `Isar.open` reads the restored data directly. Hive boxes cannot be
  /// restored yet (Hive is not initialised), so call [restoreHiveBoxes] after
  /// `Hive.initFlutter`.
  ///
  /// [force] restores over an existing database. Startup uses it after an open
  /// failure, instead of moving the database aside. The live file is copied to
  /// `watchtowerDb.pre-restore-<timestamp>.isar` first, so the original data is
  /// never deleted.
  ///
  /// Returns true when a snapshot was found and applied.
  static Future<bool> restoreFromBackup({bool force = false}) async {
    if (kIsWeb) return false;
    final dir = await _backupDirectory(create: false);
    if (dir == null) return false;

    final isarBackup = File(p.join(dir.path, _isarFileName));
    if (!isarBackup.existsSync()) return false;
    if (await isarBackup.length() == 0) return false;
    // A snapshot without a schema fingerprint cannot be opened safely: the
    // guard would have to guess the schema, and guessing wrong is what turns a
    // restore into a native abort. Old snapshots are left in place instead.
    if (!_hasSchemaFingerprint(dir)) {
      AppLogger.log(
        'AutoBackup: snapshot has no schema fingerprint; refusing to restore',
        logLevel: LogLevel.warning,
        tag: LogTag.maintenance,
      );
      return false;
    }

    final pendingRestore = File(p.join(dir.path, _pendingRestoreName));
    final isPending = pendingRestore.existsSync();
    if (!force && !isPending && !await isFreshInstall()) return false;

    try {
      final dbDir = await StorageProvider().getDatabaseDirectory();
      if (dbDir == null) return false;
      await dbDir.create(recursive: true);
      await _installDatabaseSnapshot(isarBackup, dbDir);
      await _restoreFingerprints(dir, dbDir);

      // SharedPreferences are safe to restore before the UI starts.
      await _restorePreferences(dir);

      _freshInstallRestorePending = true;
      if (isPending) {
        try {
          await pendingRestore.delete();
        } catch (_) {}
      }

      AppLogger.log(
        'AutoBackup: restored database + preferences from ${dir.path}',
        logLevel: LogLevel.info,
        tag: LogTag.maintenance,
      );
      return true;
    } catch (error, stack) {
      AppLogger.log(
        'AutoBackup: restore failed',
        logLevel: LogLevel.error,
        tag: LogTag.maintenance,
        error: error,
        stackTrace: stack,
      );
      return false;
    }
  }

  /// Fresh-install / queued-restore entry point.
  static Future<bool> restoreOnFreshInstall() => restoreFromBackup();

  static Future<void> _installDatabaseSnapshot(
    File source,
    Directory dbDir,
  ) async {
    final target = File(p.join(dbDir.path, _isarFileName));
    if (await target.exists()) {
      final stamp = DateTime.now().millisecondsSinceEpoch;
      await target.copy(p.join(dbDir.path, '$_dbName.pre-restore-$stamp.isar'));
    }

    final temp = File(p.join(dbDir.path, '$_dbName.restore.tmp'));
    if (await temp.exists()) await temp.delete();
    await source.copy(temp.path);
    if (await target.exists()) await target.delete();
    await temp.rename(target.path);

    // A lock left by a failed open would make the restored file unusable.
    for (final suffix in ['.isar.lock', '.isar.tmp']) {
      final stale = File(p.join(dbDir.path, '$_dbName$suffix'));
      if (await stale.exists()) await stale.delete();
    }
    await _prunePreRestoreCopies(dbDir);
  }

  static Future<void> _restoreFingerprints(
    Directory source,
    Directory dbDir,
  ) async {
    final version = File(p.join(source.path, _schemaVersionFileName));
    final targetVersion = File(p.join(dbDir.path, _schemaVersionFileName));
    if (await version.exists()) {
      await version.copy(targetVersion.path);
    } else if (await targetVersion.exists()) {
      await targetVersion.delete();
    }

    // Copy the whole set, and remove stale live fingerprints that the snapshot
    // does not carry. A stale v2/v3 hash would make the restored database look
    // incompatible and send startup into another repair.
    for (final name in _fingerprintFileNames) {
      final src = File(p.join(source.path, name));
      final dst = File(p.join(dbDir.path, name));
      if (await src.exists()) {
        await src.copy(dst.path);
      } else if (await dst.exists()) {
        await dst.delete();
      }
    }
  }

  static Future<void> _prunePreRestoreCopies(Directory dbDir) async {
    try {
      final copies = await dbDir
          .list()
          .where(
            (entity) =>
                entity is File &&
                p.basename(entity.path).startsWith('$_dbName.pre-restore-'),
          )
          .toList();
      copies.sort((a, b) => b.path.compareTo(a.path));
      for (final copy in copies.skip(4)) {
        await copy.delete();
      }
    } catch (_) {}
  }

  /// Restores the Hive preference boxes. Call after `Hive.initFlutter` and
  /// after the boxes are opened. No-op unless a fresh-install restore was
  /// applied, so live preferences are never overwritten on a normal launch.
  static Future<void> restoreHiveBoxes() async {
    if (kIsWeb) return;
    if (!_freshInstallRestorePending) return;
    _freshInstallRestorePending = false;
    final dir = await _backupDirectory(create: false);
    if (dir == null) return;
    try {
      await _restoreHive(dir);
    } catch (error) {
      AppLogger.log(
        'AutoBackup: Hive restore failed',
        logLevel: LogLevel.warning,
        tag: LogTag.maintenance,
        error: error,
      );
    }
  }

  // ─── Snapshot ───────────────────────────────────────────────────────────────

  /// Copies the live Isar file, which is the expensive part of a snapshot.
  /// Automatic snapshots are skipped when the previous one is younger than
  /// this: switching apps used to copy the whole database on every single
  /// background transition, which is tens to hundreds of megabytes of I/O on
  /// the isolate that was still rendering the screen it came from.
  static const Duration _autoBackupMinInterval = Duration(minutes: 10);

  /// The launch snapshot waits for the first screen to settle instead of
  /// competing with it for disk and memory. Still "at launch": an app that is
  /// backgrounded before the delay is covered by the lifecycle snapshot.
  static const Duration _startupSnapshotDelay = Duration(seconds: 12);

  /// Writes a fresh snapshot of the database, Hive boxes and preferences.
  ///
  /// [force] bypasses the freshness guard and is used by the explicit
  /// "Sauvegarder" action, where the user asked for a snapshot now.
  static Future<void> backupNow({bool force = false}) async {
    if (kIsWeb) return;
    // Claim the slot before the first `await`. The launch snapshot and a
    // lifecycle pause can fire within the same second; when both passed the
    // guard *after* yielding, they shared one staging file (`<db>.pending`) and
    // the loser's rename failed with "No such file or directory" (errno 2),
    // which surfaced as "AutoBackup: snapshot failed" right next to a
    // successful snapshot. Setting the flag synchronously makes the guard
    // atomic so a second caller always bails out here.
    if (_backupInFlight) return;
    _backupInFlight = true;
    try {
      if (!await isEnabled()) return;
      if (!force) {
        final last = await _lastBackupMillis();
        if (last != null &&
            DateTime.now().millisecondsSinceEpoch - last <
                _autoBackupMinInterval.inMilliseconds) {
          return;
        }
      }
      final dir = await _backupDirectory(create: true);
      if (dir == null) return;

      // 1 — Isar database file. Write to a fresh sibling path first:
      // MDBX returns "File exists" when copyToFile targets the old snapshot.
      // Rename only after the new copy is complete so failures keep the last
      // good backup available for restore.
      final isarWatch = Stopwatch()..start();
      await writeSnapshotAtomically(
        destinationPath: p.join(dir.path, _isarFileName),
        writeSnapshot: (path) => isar.copyToFile(path),
      );
      _logSlowStep('isar copy', isarWatch);

      final dbDir = await StorageProvider().getDatabaseDirectory();
      if (dbDir != null) {
        final versionFile = File(p.join(dbDir.path, _schemaVersionFileName));
        if (versionFile.existsSync()) {
          await versionFile.copy(p.join(dir.path, _schemaVersionFileName));
        }
        for (final fingerprintName in _fingerprintFileNames) {
          final fingerprintFile = File(p.join(dbDir.path, fingerprintName));
          if (fingerprintFile.existsSync()) {
            await fingerprintFile.copy(p.join(dir.path, fingerprintName));
          }
        }
      }

      // 2 — Hive preference boxes.
      final hiveWatch = Stopwatch()..start();
      await _snapshotHive(dir);
      _logSlowStep('hive snapshot', hiveWatch);

      // 3 — SharedPreferences.
      await _snapshotPreferences(dir);

      // 4 — Manifest (timestamp + app version) for the settings screen.
      final manifest = File(p.join(dir.path, _manifestName));
      await manifest.writeAsString(
        jsonEncode({
          'timestamp': DateTime.now().millisecondsSinceEpoch,
          'version': 1,
        }),
      );

      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt(_lastBackupKey, DateTime.now().millisecondsSinceEpoch);
      } catch (_) {}

      AppLogger.log(
        'AutoBackup: snapshot written to ${dir.path}',
        logLevel: LogLevel.debug,
        tag: LogTag.maintenance,
      );
    } catch (error, stack) {
      AppLogger.log(
        'AutoBackup: snapshot failed',
        logLevel: LogLevel.warning,
        tag: LogTag.maintenance,
        error: error,
        stackTrace: stack,
      );
    } finally {
      _backupInFlight = false;
    }
  }

  /// Manual restore of the snapshot over the live data, used from the settings
  /// screen. The Hive boxes and preferences are restored immediately; the Isar
  /// database cannot be swapped while it is open, so a pending-restore marker
  /// is left behind and the database is replaced on the next launch, before
  /// Isar is opened. The app must be restarted for the library to reload.
  static Future<bool> restoreNow() async {
    if (kIsWeb) return false;
    final dir = await _backupDirectory(create: false);
    if (dir == null) return false;
    if (!await hasRestorableBackup()) return false;
    try {
      await _restoreHive(dir);
      await _restorePreferences(dir);
      await File(p.join(dir.path, _pendingRestoreName)).writeAsString(
        '${DateTime.now().millisecondsSinceEpoch}',
      );
      // An explicit restore is the user asking for one more attempt, even if
      // the previous restored snapshot aborted.
      final dbDir = await StorageProvider().getDatabaseDirectory();
      if (dbDir != null) {
        try {
          await File(
            p.join(dbDir.path, 'watchtowerDb.restore_inflight'),
          ).delete();
        } catch (_) {}
      }
      AppLogger.log(
        'AutoBackup: restore queued, database will be swapped on restart',
        logLevel: LogLevel.info,
        tag: LogTag.maintenance,
      );
      return true;
    } catch (error, stack) {
      AppLogger.log(
        'AutoBackup: manual restore failed',
        logLevel: LogLevel.error,
        tag: LogTag.maintenance,
        error: error,
        stackTrace: stack,
      );
      return false;
    }
  }

  /// Starts the periodic snapshot and returns the initial one.
  static Future<void> startAutoBackup() async {
    if (kIsWeb) return;
    if (!await isEnabled()) return;
    _periodicTimer?.cancel();
    _periodicTimer = Timer.periodic(
      const Duration(minutes: 30),
      (_) => unawaited(backupNow()),
    );
    unawaited(_firstSnapshotAfterStartup());
  }

  static Future<void> _firstSnapshotAfterStartup() async {
    await Future<void>.delayed(_startupSnapshotDelay);
    await backupNow();
  }

  static Future<int?> _lastBackupMillis() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getInt(_lastBackupKey);
    } catch (_) {
      return null;
    }
  }

  static void stopAutoBackup() {
    _periodicTimer?.cancel();
    _periodicTimer = null;
  }

  // ─── Hive snapshot / restore ────────────────────────────────────────────────

  static Future<void> _snapshotHive(Directory dir) async {
    final data = <String, Map<String, dynamic>>{};
    for (final name in _hiveBoxes) {
      try {
        final box = await Hive.openBox(name);
        final map = <String, dynamic>{};
        for (final key in box.keys) {
          final value = box.get(key);
          map['$key'] = _jsonSafe(value);
        }
        data[name] = map;
      } catch (error) {
        AppLogger.log(
          'AutoBackup: skipped Hive box "$name"',
          logLevel: LogLevel.debug,
          tag: LogTag.maintenance,
          error: error,
        );
      }
    }
    // Encoding the whole payload was a synchronous block on the UI isolate
    // every ten minutes: the watchdog logged freezes climbing from 2.6 s to
    // 12.5 s on an otherwise idle screen, each one right after a snapshot. The
    // values are plain JSON-safe scalars by now, so the encoding moves to a
    // helper isolate while the Hive boxes stay on this one.
    final encoded = await compute(jsonEncode, data);
    final file = File(p.join(dir.path, _hiveSnapshotName));
    await file.writeAsString(encoded);
  }

  /// Reports a backup step long enough to explain a UI freeze.
  ///
  /// The 2026-11 logs pair every multi-second stall with a snapshot line, but
  /// nothing said which part was slow — the database copy, the Hive walk or
  /// the file write.
  static void _logSlowStep(String step, Stopwatch watch) {
    if (watch.elapsedMilliseconds < 200) return;
    AppLogger.log(
      'AutoBackup: $step took ${watch.elapsedMilliseconds}ms',
      logLevel: LogLevel.warning,
      tag: LogTag.maintenance,
    );
  }

  static Future<void> _restoreHive(Directory dir) async {
    final file = File(p.join(dir.path, _hiveSnapshotName));
    if (!file.existsSync()) return;
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! Map) return;
    for (final entry in decoded.entries) {
      try {
        final box = await Hive.openBox('${entry.key}');
        final values = entry.value;
        if (values is Map) {
          await box.clear();
          for (final value in values.entries) {
            await box.put('${value.key}', value.value);
          }
        }
      } catch (error) {
        AppLogger.log(
          'AutoBackup: could not restore Hive box "${entry.key}"',
          logLevel: LogLevel.warning,
          tag: LogTag.maintenance,
          error: error,
        );
      }
    }
  }

  // ─── SharedPreferences snapshot / restore ───────────────────────────────────

  static Future<void> _snapshotPreferences(Directory dir) async {
    final prefs = await SharedPreferences.getInstance();
    final data = <String, dynamic>{};
    for (final key in prefs.getKeys()) {
      if (key == _lastBackupKey) continue;
      data[key] = _jsonSafe(prefs.get(key));
    }
    final file = File(p.join(dir.path, _prefsSnapshotName));
    await file.writeAsString(jsonEncode(data));
  }

  static Future<void> _restorePreferences(Directory dir) async {
    final file = File(p.join(dir.path, _prefsSnapshotName));
    if (!file.existsSync()) return;
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! Map) return;
    final prefs = await SharedPreferences.getInstance();
    for (final entry in decoded.entries) {
      final key = '${entry.key}';
      if (key == _lastBackupKey) continue;
      final value = entry.value;
      try {
        if (value is bool) {
          await prefs.setBool(key, value);
        } else if (value is int) {
          await prefs.setInt(key, value);
        } else if (value is double) {
          await prefs.setDouble(key, value);
        } else if (value is String) {
          await prefs.setString(key, value);
        } else if (value is List) {
          await prefs.setStringList(key, value.map((e) => '$e').toList());
        }
      } catch (error) {
        AppLogger.log(
          'AutoBackup: could not restore preference "$key"',
          logLevel: LogLevel.debug,
          tag: LogTag.maintenance,
          error: error,
        );
      }
    }
  }

  /// Coerces a stored value into something JSON can encode. Values that cannot
  /// be represented (custom objects) are dropped rather than failing the whole
  /// snapshot.
  static dynamic _jsonSafe(dynamic value) {
    if (value == null ||
        value is bool ||
        value is int ||
        value is double ||
        value is String) {
      return value;
    }
    if (value is List) {
      return value.map(_jsonSafe).toList();
    }
    if (value is Map) {
      final result = <String, dynamic>{};
      for (final entry in value.entries) {
        final safe = _jsonSafe(entry.value);
        if (safe != null) result['${entry.key}'] = safe;
      }
      return result;
    }
    return value.toString();
  }
}
