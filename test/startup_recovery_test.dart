import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:watchtower/models/download.dart';
import 'package:watchtower/providers/storage_provider.dart';
import 'package:watchtower/services/isar_open_guard.dart';

/// Rebuilds the Download collection with the same properties but other ids,
/// which is what a generated `.g.dart` numbered in declaration order produced.
CollectionSchema<Download> _withIds(List<int> ids) {
  final properties = DownloadSchema.properties.values.toList();
  return CollectionSchema<Download>(
    id: DownloadSchema.id,
    name: DownloadSchema.name,
    idName: DownloadSchema.idName,
    properties: {
      for (var i = 0; i < properties.length; i++)
        properties[i].name: PropertySchema(
          id: ids[i],
          name: properties[i].name,
          type: properties[i].type,
          enumMap: properties[i].enumMap,
          target: properties[i].target,
        ),
    },
    indexes: DownloadSchema.indexes,
    links: DownloadSchema.links,
    embeddedSchemas: DownloadSchema.embeddedSchemas,
    estimateSize: DownloadSchema.estimateSize,
    serialize: DownloadSchema.serialize,
    deserialize: DownloadSchema.deserialize,
    deserializeProp: DownloadSchema.deserializeProp,
    getId: DownloadSchema.getId,
    getLinks: DownloadSchema.getLinks,
    attach: DownloadSchema.attach,
    version: DownloadSchema.version,
  );
}

void main() {
  group('schema fingerprints', () {
    test('the v2 fingerprint ignores property ids', () {
      final ids = DownloadSchema.properties.values.map((p) => p.id).toList();
      final moved = ids.reversed.toList();
      expect(moved, isNot(ids));

      expect(
        IsarOpenGuard.fingerprint([_withIds(moved)]),
        IsarOpenGuard.fingerprint([DownloadSchema]),
        reason: 'the v2 hash is what decides whether a database can still be '
            'opened: a property id permutation keeps every name and type, so it '
            'must not look like a different schema',
      );
    });

    test('the v3 fingerprint sees property ids', () {
      final ids = DownloadSchema.properties.values.map((p) => p.id).toList();
      final moved = ids.reversed.toList();

      expect(
        IsarOpenGuard.fingerprintV3([_withIds(moved)]),
        isNot(IsarOpenGuard.fingerprintV3([DownloadSchema])),
        reason: 'a moved id changes the offsets of every row, so the v3 hash '
            'has to report it; startup turns "v3 differs, v2 matches" into a '
            'recoverable id change instead of quarantining the database',
      );
    });
  });

  group('quarantineDatabase', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('watchtower_db');
      for (final name in [
        'watchtowerDb.isar',
        'watchtowerDb.isar.lock',
        'watchtowerDb.schema_fingerprint_v3',
        'watchtowerDb.restore_inflight',
      ]) {
        await File('${dir.path}/$name').writeAsString('x');
      }
      await File('${dir.path}/other.txt').writeAsString('keep me');
    });

    tearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    test('moves every database file aside and keeps the rest', () async {
      final moved = await StorageProvider().quarantineDatabase(dir.path);

      expect(moved, 4);
      final names = await dir
          .list()
          .map((entity) => entity.path.split('/').last)
          .toList();
      expect(names, contains('other.txt'));
      for (final name in [
        'watchtowerDb.isar',
        'watchtowerDb.isar.lock',
        'watchtowerDb.schema_fingerprint_v3',
        'watchtowerDb.restore_inflight',
      ]) {
        expect(
          names,
          isNot(contains(name)),
          reason: 'a leftover $name would make the next open read the broken '
              'database again',
        );
      }
      expect(
        names.where((name) => name.contains('.quarantined-')).length,
        4,
        reason: 'a fresh database can only be built when nothing named '
            'watchtowerDb* is left in the directory',
      );
    });

    test('is a no-op on a missing directory', () async {
      expect(
        await StorageProvider().quarantineDatabase('${dir.path}/nope'),
        0,
      );
    });
  });
}
