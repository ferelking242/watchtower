import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:isar_community/isar.dart';

/// Outcome of [IsarOpenGuard.prepareOpen].
enum IsarOpenRecovery {
  /// The database matches the schema and the previous launch finished opening.
  none,

  /// The on-disk database was built from a different schema, so it was moved
  /// aside before opening.
  schemaChanged,

  /// The previous launch died inside `Isar.open`, so the database was moved
  /// aside before opening.
  abortedOpen,

  /// The previous launch died inside `Isar.open` again right after a repair.
  /// The database is kept so a crash that is not database-related cannot wipe
  /// it on every launch.
  repeatedAbortedOpen,
}

/// Keeps the Isar open path from bricking the app.
///
/// `isar_community` copies the native property offsets into a buffer sized by
/// the *Dart* schema (`_getOffsets` in `open.dart`). When the on-disk schema no
/// longer matches the schema handed to `Isar.open` the native side can write
/// past that buffer; Scudo then reports a corrupted chunk header and the
/// process dies with SIGABRT at the next `free`. Dart cannot catch that, so a
/// single poisoned database means a crash loop on every launch.
///
/// The guard keeps three small files next to the database:
///  * `<name>.schema_fingerprint` — hash of the schema passed to `Isar.open`;
///  * `<name>.open_inflight` — present only while an open is running;
///  * `<name>.open_failures` — launches that died inside an open.
///
/// A database built from another schema, or one that killed the previous
/// launch, is moved to `<dir>/isar-quarantine/` instead of being opened, so the
/// app always boots. Files are renamed rather than deleted so a user can still
/// recover the data manually.
class IsarOpenGuard {
  IsarOpenGuard(this.directory, {this.name = 'watchtowerDb', String salt = ''})
    : _salt = salt;

  static const List<String> _dbSuffixes = ['.isar', '.isar.lock', '.isar.tmp'];
  static const String _quarantineDirName = 'isar-quarantine';

  /// Number of quarantined database sets kept on disk.
  static const int _maxQuarantined = 2;

  /// Name of the file that records the schema a database was opened with.
  static String fingerprintFileName(String databaseName) =>
      '$databaseName.schema_fingerprint';

  /// Fingerprint format introduced when index-only schema changes stopped
  /// quarantining the database. Kept separate so an existing v1 fingerprint
  /// is adopted once instead of being mistaken for an incompatible schema.
  static String fingerprintV2FileName(String databaseName) =>
      '$databaseName.schema_fingerprint_v2';

  /// Fingerprint that also hashes property ids. Property ids follow declaration
  /// order, so reordering two fields keeps the same property set but changes
  /// the native offsets; the older fingerprints could not see that change.
  static String fingerprintV3FileName(String databaseName) =>
      '$databaseName.schema_fingerprint_v3';

  /// Directory that holds the database files.
  final Directory directory;

  /// Database name passed to `Isar.open`.
  final String name;

  /// Extra value folded into the fingerprint so a manual version bump still
  /// forces a fresh database.
  final String _salt;

  File get _fingerprintFile =>
      File('${directory.path}/${fingerprintFileName(name)}');
  File get _fingerprintFileV2 =>
      File('${directory.path}/${fingerprintV2FileName(name)}');
  File get _fingerprintFileV3 =>
      File('${directory.path}/${fingerprintV3FileName(name)}');
  File get _legacyVersionFile => File('${directory.path}/$name.schema_version');
  File get _inflightFile => File('${directory.path}/$name.open_inflight');
  File get _failuresFile => File('${directory.path}/$name.open_failures');

  /// Legacy v1 fingerprint: properties, indexes, links and embedded schemas.
  ///
  /// Kept byte-for-byte compatible with the fingerprint written by builds
  /// before index-only changes were excluded, so a database from one of those
  /// builds can still be recognised instead of being quarantined.
  static String fingerprintV1(
    List<CollectionSchema<dynamic>> schemas, {
    String salt = '',
  }) {
    final collections = <String>[];
    for (final schema in schemas) {
      final properties =
          schema.properties.values
              .map((p) => '${p.name}:${p.type.schemaName}:${p.target ?? ''}')
              .toList()
            ..sort();
      final indexes = schema.indexes.values.map((index) {
        final indexProperties =
            index.properties
                .map((p) => '${p.name}:${p.type.name}:${p.caseSensitive}')
                .toList()
              ..sort();
        return '${index.name}:${index.unique}:${index.replace}:'
            '${indexProperties.join(',')}';
      }).toList()..sort();
      final links =
          schema.links.values
              .map(
                (l) => '${l.name}:${l.target}:${l.single}:${l.linkName ?? ''}',
              )
              .toList()
            ..sort();
      final embedded =
          schema.embeddedSchemas.values.map((e) => '${e.name}:${e.id}').toList()
            ..sort();
      collections.add(
        '${schema.name}#${schema.id}'
        '{p[${properties.join(';')}]'
        'i[${indexes.join(';')}]'
        'l[${links.join(';')}]'
        'e[${embedded.join(';')}]}',
      );
    }
    collections.sort();
    final payload = '$salt|${collections.join('|')}';
    return sha256.convert(utf8.encode(payload)).toString();
  }

  /// Stable hash of the parts of `Isar.open` that change property offsets:
  /// collection names and ids, property names, types and targets, links and
  /// embedded schemas. Sorted, so a regenerated file with a different
  /// declaration order is not a schema change. Indexes are excluded because
  /// Isar migrates index-only changes without touching the data.
  static String fingerprint(
    List<CollectionSchema<dynamic>> schemas, {
    String salt = '',
  }) {
    final collections = <String>[];
    for (final schema in schemas) {
      final properties =
          schema.properties.values
              .map((p) => '${p.name}:${p.type.schemaName}:${p.target ?? ''}')
              .toList()
            ..sort();
      final links =
          schema.links.values
              .map(
                (l) => '${l.name}:${l.target}:${l.single}:${l.linkName ?? ''}',
              )
              .toList()
            ..sort();
      final embedded =
          schema.embeddedSchemas.values.map((e) => '${e.name}:${e.id}').toList()
            ..sort();
      collections.add(
        '${schema.name}#${schema.id}'
        '{p[${properties.join(';')}]'
        'l[${links.join(';')}]'
        'e[${embedded.join(';')}]}',
      );
    }
    collections.sort();
    final payload = '$salt|${collections.join('|')}';
    return sha256.convert(utf8.encode(payload)).toString();
  }

  /// Fingerprint v3: property ids are included, so reordering fields in a
  /// model is detected even when the property set is unchanged.
  static String fingerprintV3(
    List<CollectionSchema<dynamic>> schemas, {
    String salt = '',
  }) {
    final collections = <String>[];
    for (final schema in schemas) {
      final properties =
          schema.properties.values
              .map(
                (p) =>
                    '${p.id}:${p.name}:${p.type.schemaName}:${p.target ?? ''}',
              )
              .toList()
            ..sort();
      final links =
          schema.links.values
              .map(
                (l) => '${l.name}:${l.target}:${l.single}:${l.linkName ?? ''}',
              )
              .toList()
            ..sort();
      final embedded =
          schema.embeddedSchemas.values.map((e) => '${e.name}:${e.id}').toList()
            ..sort();
      collections.add(
        '${schema.name}#${schema.id}:${schema.idName}'
        '{p[${properties.join(';')}]'
        'l[${links.join(';')}]'
        'e[${embedded.join(';')}]}',
      );
    }
    collections.sort();
    final payload = '$salt|${collections.join('|')}';
    return sha256.convert(utf8.encode(payload)).toString();
  }

  /// Reads one of the stored fingerprints (1, 2 or 3).
  Future<String?> readStoredFingerprint(int version) {
    final file = switch (version) {
      1 => _fingerprintFile,
      2 => _fingerprintFileV2,
      3 => _fingerprintFileV3,
      _ => null,
    };
    if (file == null) return Future.value(null);
    return _read(file);
  }

  /// Records the schema of the database currently on disk.
  ///
  /// Called after a successful legacy migration and after a successful open so
  /// all three fingerprints stay in sync.
  Future<void> acceptCurrentSchema({
    required String v1,
    required String v2,
    required String v3,
  }) async {
    try {
      await _write(_fingerprintFile, v1);
      await _write(_fingerprintFileV2, v2);
      await _write(_fingerprintFileV3, v3);
      if (_salt.isNotEmpty) await _write(_legacyVersionFile, _salt);
    } catch (_) {}
  }

  /// Repairs whatever a previous launch left behind. Call once before the first
  /// `Isar.open`.
  Future<IsarOpenRecovery> prepareOpen(
    List<CollectionSchema<dynamic>> schemas, {
    bool handleSchemaChanges = true,
  }) async {
    final current = fingerprint(schemas, salt: _salt);
    try {
      var failures = _readCount(await _read(_failuresFile));
      if (await _inflightFile.exists()) {
        // The previous process died between markOpening() and openSucceeded().
        failures += 1;
        await _delete(_inflightFile);
        await _write(_failuresFile, '$failures');
      }

      if (failures > 1) {
        // Two opens died in a row. Move the database aside so the next launch
        // is not a third crash; it stays recoverable in isar-quarantine.
        await _quarantine('repeated-aborted-open');
        return IsarOpenRecovery.repeatedAbortedOpen;
      }
      if (failures == 1) {
        // Give the caller a chance to migrate the schema before deciding this
        // database is unrecoverable. A first crash caused by a missing property
        // used to quarantine the library immediately.
        if (handleSchemaChanges && await _quarantine('aborted-open') != null) {
          await _write(_fingerprintFile, current);
          await _write(_fingerprintFileV2, current);
        }
        return IsarOpenRecovery.abortedOpen;
      }

      if (!handleSchemaChanges) return IsarOpenRecovery.none;

      // Snapshots taken before the fingerprint existed still carry the manual
      // version string; honour it so a restore cannot bring back a database
      // from another schema.
      if (_salt.isNotEmpty) {
        final storedVersion = await _read(_legacyVersionFile);
        if (storedVersion != null && storedVersion != _salt) {
          final moved = await _quarantine('schema-version');
          await _write(_legacyVersionFile, _salt);
          await _write(_fingerprintFile, current);
          await _write(_fingerprintFileV2, current);
          if (moved != null) return IsarOpenRecovery.schemaChanged;
        }
      }

      final storedV2 = await _read(_fingerprintFileV2);
      if (storedV2 == null) {
        // First launch of the v2 fingerprint (or of the guard itself): adopt
        // the database on disk. The manual version gate above already
        // quarantined snapshots whose property schema is incompatible.
        await _write(_fingerprintFileV2, current);
        await _write(_fingerprintFile, current);
      } else if (storedV2 != current) {
        final moved = await _quarantine('schema-change');
        await _write(_fingerprintFileV2, current);
        await _write(_fingerprintFile, current);
        if (moved != null) return IsarOpenRecovery.schemaChanged;
      }
      return IsarOpenRecovery.none;
    } catch (_) {
      // A guard failure must never block the app from opening its database.
      return IsarOpenRecovery.none;
    }
  }

  /// Moves the current database aside without deleting it.
  ///
  /// Used when `Isar.open` fails repeatedly: the files stay recoverable in
  /// `isar-quarantine` instead of being erased by a transient open error.
  Future<String?> quarantineCurrent(String reason) => _quarantine(reason);

  /// Records that an open is running. Left behind if the process dies.
  Future<void> markOpening() async {
    try {
      await _write(_inflightFile, DateTime.now().toUtc().toIso8601String());
    } catch (_) {}
  }

  /// Clears the in-flight marker and the crash counter after a successful open.
  Future<void> openSucceeded() async {
    try {
      await _delete(_inflightFile);
      await _delete(_failuresFile);
    } catch (_) {}
  }

  /// Clears the in-flight marker after an open that failed with a Dart error.
  /// Such a failure is handled by the caller and must not count as a crash.
  Future<void> openFailed() async {
    try {
      await _delete(_inflightFile);
    } catch (_) {}
  }

  /// Moves the database files into a timestamped quarantine directory.
  /// Returns the directory used, or null when there was nothing to move.
  Future<String?> _quarantine(String reason) async {
    final root = Directory('${directory.path}/$_quarantineDirName');
    await root.create(recursive: true);
    final stamp = DateTime.now().toUtc().toIso8601String().replaceAll(
      RegExp('[^0-9]'),
      '',
    );
    final target = Directory('${root.path}/${stamp}_$reason');
    await target.create(recursive: true);

    var moved = 0;
    for (final suffix in _dbSuffixes) {
      final file = File('${directory.path}/$name$suffix');
      if (!await file.exists()) continue;
      await file.rename('${target.path}/$name$suffix');
      moved++;
    }

    if (moved == 0) {
      await _deleteDirectory(target);
      return null;
    }
    await _pruneQuarantine(root);
    return target.path;
  }

  Future<void> _pruneQuarantine(Directory root) async {
    try {
      final entries = await root.list().where((e) => e is Directory).toList();
      entries.sort((a, b) => b.path.compareTo(a.path));
      for (final entry in entries.skip(_maxQuarantined)) {
        await _deleteDirectory(entry);
      }
    } catch (_) {}
  }

  Future<void> _deleteDirectory(FileSystemEntity entity) async {
    try {
      await entity.delete(recursive: true);
    } catch (_) {}
  }

  Future<String?> _read(File file) async {
    if (!await file.exists()) return null;
    final value = (await file.readAsString()).trim();
    return value.isEmpty ? null : value;
  }

  Future<void> _write(File file, String value) async {
    await file.writeAsString(value, flush: true);
  }

  Future<void> _delete(File file) async {
    if (await file.exists()) await file.delete();
  }

  static int _readCount(String? value) => int.tryParse(value ?? '') ?? 0;
}
