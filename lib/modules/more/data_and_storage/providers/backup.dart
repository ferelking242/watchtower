import 'dart:convert';
import 'dart:io'
    if (dart.library.js_interop) 'package:watchtower/utils/io_stub.dart';
import 'package:archive/archive_io.dart';
import 'package:watchtower/eval/model/m_bridge.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart' hide Category;
import 'package:isar_community/isar.dart';
import 'package:watchtower/eval/model/source_preference.dart';
import 'package:watchtower/main.dart';
import 'package:watchtower/models/category.dart';
import 'package:watchtower/models/chapter.dart';
import 'package:watchtower/models/custom_button.dart';
import 'package:watchtower/models/download.dart';
import 'package:watchtower/models/history.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/models/settings.dart';
import 'package:watchtower/models/source.dart';
import 'package:watchtower/models/track.dart';
import 'package:watchtower/models/track_preference.dart';
import 'package:watchtower/models/update.dart';
import 'package:watchtower/modules/more/data_and_storage/providers/backup_compression.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:path/path.dart' as p;
part 'backup.g.dart';

/// A second full backup (two library reads, two JSON builds, two deflates)
/// doubles the peak heap on the device that is already short of memory. The
/// periodic check and the manual button can collide.
bool _backupRunning = false;

@riverpod
Future<void> doBackUp(
  Ref ref, {
  required List<int> list,
  required String path,
  required BuildContext? context,
}) async {
  if (_backupRunning) return;
  _backupRunning = true;
  try {
    final compression = ref.read(backupCompressionLevelProvider);
    final compressionLevel = compression.clamp(0, 9).toInt();
    final datas = <String, dynamic>{"version": "2"};
    // Every section is read with an async query: the synchronous variants
    // deserialised the whole library in one go on the UI isolate, which the
    // device logs showed as multi-second "UI isolate stalled" entries on the
    // library tab. Awaiting yields between sections so frames keep flowing.
    if (list.contains(0)) {
      final res = await isar.mangas
          .filter()
          .favoriteEqualTo(true)
          .isLocalArchiveEqualTo(false)
          .findAll();
      datas["manga"] = res.map((e) => e.toJson()).toList();
    }
    if (list.contains(1)) {
      final res = await isar.categorys.where().findAll();
      datas["categories"] = res.map((e) => e.toJson()).toList();
    }
    if (list.contains(2)) {
      final chapters = await isar.chapters.where().findAll();
      datas["chapters"] = chapters.map((e) => e.toJson()).toList();
      final downloads = await isar.downloads.where().findAll();
      datas["downloads"] = downloads.map((e) => e.toJson()).toList();
    }
    if (list.contains(3)) {
      final res = await isar.tracks.where().findAll();
      datas["tracks"] = res.map((e) => e.toJson()).toList();
    }
    if (list.contains(4)) {
      final res = await isar.historys.where().findAll();
      datas["history"] = res.map((e) => e.toJson()).toList();
    }
    if (list.contains(5)) {
      final res = await isar.updates.where().findAll();
      datas["updates"] = res.map((e) => e.toJson()).toList();
    }
    if (list.contains(6)) {
      final res = await isar.settings.where().findAll();
      datas["settings"] = res.map((e) => e.toJson()).toList();
    }
    if (list.contains(7)) {
      final res = await isar.sourcePreferences.where().findAll();
      datas["extensions_preferences"] = res.map((e) => e.toJson()).toList();
    }
    if (list.contains(8)) {
      final res = await isar.trackPreferences
          .filter()
          .syncIdIsNotNull()
          .findAll();
      datas["trackPreferences"] = res.map((e) => e.toJson()).toList();
    }
    if (list.contains(9)) {
      final res = await isar.sources.where().findAll();
      datas["extensions"] = res.map((e) => e.toJson()).toList();
    }
    if (list.contains(10)) {
      final res = await isar.customButtons.where().findAll();
      datas["customButtons"] = res.map((e) => e.toJson()).toList();
    }
    final regExp = RegExp(r'[^a-zA-Z0-9 .()\-\s]');
    final name =
        'watchtower_${DateTime.now().toString().replaceAll(regExp, '_').replaceAll(' ', '_')}';
    final backupFilePath = p.join(path, "$name.backup.db");
    final zipPath = p.join(path, "$name.backup");

    // Serialising and deflating a large library are long, pure-CPU Dart steps.
    // Encoding used to go through `compute` while the zip encoder still ground
    // through the archive on the UI isolate, which is what the "UI isolate
    // stalled" watchdog caught. Both now run in one throwaway isolate.
    await _encodeAndZip(
      datas: datas,
      plainPath: backupFilePath,
      zipPath: zipPath,
      compressionLevel: compressionLevel,
    );
    if (context != null && context.mounted) {
      Navigator.pop(context);
      botToast("Backup created!", second: 5);
    }
  } catch (e) {
    if (context?.mounted ?? false) {
      botToast("Backup failed: $e", second: 7);
    }
  } finally {
    _backupRunning = false;
  }
}

/// Writes the JSON snapshot and deflates it, off the UI isolate.
///
/// [compute] runs it in a throwaway isolate on device and inline on the web,
/// where no automatic backup is scheduled anyway.
Future<void> _encodeAndZip({
  required Map<String, dynamic> datas,
  required String plainPath,
  required String zipPath,
  required int compressionLevel,
}) {
  return compute(_writeBackupArchive, <String, Object?>{
    'datas': datas,
    'plainPath': plainPath,
    'zipPath': zipPath,
    'level': compressionLevel,
  });
}

Future<void> _writeBackupArchive(Map<String, Object?> job) async {
  final file = File(job['plainPath'] as String);
  await file.writeAsString(jsonEncode(job['datas']));
  final zipEncoder = ZipFileEncoder();
  zipEncoder.create(job['zipPath'] as String, level: job['level'] as int);
  await zipEncoder.addFile(file);
  await zipEncoder.close();
  await file.delete();
}
