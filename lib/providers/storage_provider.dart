// ignore_for_file: depend_on_referenced_packages
import 'dart:io'
    if (dart.library.js_interop) 'package:watchtower/utils/io_stub.dart';
import 'package:flutter/foundation.dart' hide Category;
import 'package:isar_community/isar.dart';
import 'package:watchtower/eval/model/source_preference.dart';
import 'package:watchtower/main.dart';
import 'package:watchtower/models/category.dart';
import 'package:watchtower/models/changed.dart';
import 'package:watchtower/models/chapter.dart';
import 'package:watchtower/models/custom_button.dart';
import 'package:watchtower/models/download.dart';
import 'package:watchtower/models/update.dart';
import 'package:watchtower/models/history.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/models/settings.dart';
import 'package:watchtower/models/source.dart';
import 'package:watchtower/models/sync_preference.dart';
import 'package:watchtower/models/track.dart';
import 'package:watchtower/models/track_preference.dart';
import 'package:watchtower/local_indexer/models/legacy_local_indexed_item_schema.dart';
import 'package:watchtower/local_indexer/models/local_indexed_item.dart';
import 'package:watchtower/local_indexer/models/local_file_cache.dart';
import 'package:watchtower/utils/extensions/string_extensions.dart';
import 'package:watchtower/utils/chapter_link.dart';
import 'package:on_audio_query/on_audio_query.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:path/path.dart' as path;
import 'package:watchtower/utils/constant.dart';
import 'package:watchtower/services/isar_open_guard.dart';
import 'package:watchtower/utils/log/logger.dart';
import 'package:watchtower/services/watchtower_storage_layout.dart';
import 'package:watchtower/utils/chapter_label.dart';

enum _DbSchemaState {
  current,

  /// Same collections, same property names and types, but the property ids
  /// moved. The database still opens (the native offsets buffer is sized by the
  /// property *count*, which did not change), yet the rows of the collections
  /// whose ids moved are decoded against the wrong slots. Those rows are
  /// garbage, so the caller clears the rebuildable ones and adopts the new
  /// schema instead of quarantining a database it can perfectly read.
  idsChanged,
  legacy,
  unknown,
  absent,
}

class StorageProvider {
  static final StorageProvider _instance = StorageProvider._internal();
  StorageProvider._internal();
  factory StorageProvider() => _instance;

  /// Whether [path] is a directory that holds user data rather than scratch
  /// files. Cache clearing must never delete one of these, even if a future
  /// platform path change makes a cache location resolve to it.
  static bool isProtectedDataPath(String path) {
    final normalized = path.replaceAll('\\', '/').toLowerCase();
    final segments = normalized.split('/').where((s) => s.isNotEmpty).toList();
    if (segments.isEmpty) return false;
    final last = segments.last;
    if (last == 'app_flutter' ||
        last == 'databases' ||
        last == 'watchtower' ||
        last == '.backup') {
      return true;
    }
    if (last.startsWith('watchtowerdb')) return true;
    return segments.contains('databases');
  }

  /// Check (and optionally request) the storage permission on Android.
  ///
  /// [requestIfNeeded] — when true (default) the real OS dialog / Settings
  /// intent is shown if the permission is not yet granted.  Pass false to
  /// perform a silent status-only check without prompting the user.
  Future<bool> requestPermission({bool requestIfNeeded = true}) async {
    if (kIsWeb || !Platform.isAndroid) return true;
    try {
      // MANAGE_EXTERNAL_STORAGE is the permission needed for the shared
      // /storage/emulated/0/watchtower location on Android 11+.  On older
      // Android versions permission_handler exposes the legacy storage
      // permission instead.  Do not require both: either one is sufficient,
      // and the app-scoped fallback works even when neither is granted.
      if (await Permission.manageExternalStorage.isGranted ||
          await Permission.storage.isGranted) {
        return true;
      }
      if (!requestIfNeeded) return false;
      if (await Permission.manageExternalStorage.request().isGranted ||
          await Permission.storage.request().isGranted) {
        return true;
      }
    } catch (error) {
      // Some Android TV/OEM builds do not expose one of the storage
      // permission APIs. That must not block the app-scoped fallback.
      debugPrint('[StorageProvider] storage permission check failed: $error');
    }
    return false;
  }

  /// Requests the media permissions used by Smart Library's MediaStore scan.
  ///
  /// Android 13 split the old storage permission into separate media
  /// permissions.  Checking only [Permission.storage] therefore reports
  /// "not granted" even when the app is allowed to read videos and images.
  /// The shared filesystem permission is still checked separately by callers
  /// before they attempt a recursive Directory scan.
  Future<bool> requestMediaPermission({bool requestIfNeeded = true}) async {
    if (kIsWeb || !Platform.isAndroid) return true;

    if (await Permission.manageExternalStorage.isGranted ||
        await Permission.storage.isGranted) {
      return true;
    }

    final videoStatus = await Permission.videos.status;
    final imageStatus = await Permission.photos.status;
    if (videoStatus.isGranted ||
        videoStatus.isLimited ||
        imageStatus.isGranted ||
        imageStatus.isLimited) {
      return true;
    }

    if (!requestIfNeeded) return false;

    final requested = await [Permission.videos, Permission.photos].request();
    if (requested.values.any(
      (status) => status.isGranted || status.isLimited,
    )) {
      return true;
    }

    // Android 12 and earlier still use the legacy storage permission.
    final legacy = await Permission.storage.request();
    return legacy.isGranted || legacy.isLimited;
  }

  /// Requests only the Android video permission used by Smart Library.
  ///
  /// Manga archives are discovered through the explicitly consented
  /// all-files scan or user-selected folders; photo and audio access are not
  /// needed to build this library.
  Future<bool> requestVideoPermission({bool requestIfNeeded = true}) async {
    if (kIsWeb || !Platform.isAndroid) return true;

    if (await Permission.manageExternalStorage.isGranted ||
        await Permission.storage.isGranted) {
      return true;
    }

    final current = await Permission.videos.status;
    if (current.isGranted || current.isLimited) return true;
    if (!requestIfNeeded) return false;

    final requested = await Permission.videos.request();
    if (requested.isGranted || requested.isLimited) return true;

    // Android 12 and earlier use READ_EXTERNAL_STORAGE instead.
    final legacy = await Permission.storage.request();
    return legacy.isGranted || legacy.isLimited;
  }

  /// Requests "All files access" (MANAGE_EXTERNAL_STORAGE), the permission a
  /// media player like VLC asks for.
  ///
  /// The media permissions only expose what Android's media scanner indexed.
  /// Without this one the Smart Library scan cannot read files inside a
  /// `.nomedia` folder, on an SD card root, or in a container MediaStore does
  /// not track — which is why a library could come back empty on a device that
  /// clearly had the files. Returns false when the user declines, so callers
  /// can fall back to MediaStore rows plus a best-effort walk.
  Future<bool> requestAllFilesAccess({bool requestIfNeeded = true}) async {
    if (kIsWeb || !Platform.isAndroid) return true;
    try {
      if (await Permission.manageExternalStorage.isGranted) return true;
      if (await Permission.storage.isGranted) return true;
      if (!requestIfNeeded) return false;
      // Opens the system "All files access" settings page on Android 11+;
      // permission_handler falls back to the runtime dialog below that.
      final status = await Permission.manageExternalStorage.request();
      if (status.isGranted) return true;
      return (await Permission.storage.request()).isGranted;
    } catch (error) {
      // Some OEM/Android TV builds do not expose the settings intent.
      debugPrint('[StorageProvider] all-files request failed: $error');
      return false;
    }
  }

  /// Requests the audio permission used by the Music Smart Library.
  ///
  /// On iOS the tracks live in the iPod library behind the MediaPlayer
  /// permission, which has to be asked for through `on_audio_query`; on
  /// Android it is READ_MEDIA_AUDIO. Videos and photos are not needed to
  /// build the music library, so neither is requested here.
  Future<bool> requestAudioPermission({bool requestIfNeeded = true}) async {
    if (kIsWeb) return true;
    if (Platform.isIOS) {
      try {
        final query = OnAudioQuery();
        if (await query.permissionsStatus()) return true;
        return requestIfNeeded ? await query.permissionsRequest() : false;
      } catch (error) {
        debugPrint('[StorageProvider] audio request failed: $error');
        return false;
      }
    }
    if (!Platform.isAndroid) return true;

    if (await Permission.manageExternalStorage.isGranted ||
        await Permission.storage.isGranted) {
      return true;
    }

    final current = await Permission.audio.status;
    if (current.isGranted || current.isLimited) return true;
    if (!requestIfNeeded) return false;

    final requested = await Permission.audio.request();
    if (requested.isGranted || requested.isLimited) return true;

    // Android 12 and earlier use READ_EXTERNAL_STORAGE instead.
    final legacy = await Permission.storage.request();
    return legacy.isGranted || legacy.isLimited;
  }

  // Resolves the app's base "watchtower" folder on Android.
  //
  // Previously this always hardcoded /storage/emulated/0/watchtower/, even
  // when MANAGE_EXTERNAL_STORAGE was not granted (denied by the user, or
  // blocked entirely by OEMs/Play Protect on some devices/ROMs). In that
  // case every Directory.create() call against that path fails silently
  // (caught in createDirectorySafely, only logged) and every feature that
  // depends on the folder existing — downloads, extension install, local
  // library scan, torrent/tmp dirs — just hangs or silently no-ops, which is
  // what showed up as "the app sits there for minutes, nothing happens".
  //
  // Fix: if the permission isn't granted, fall back to the app's own
  // external-files directory, which Android always grants without any
  // permission prompt. The folder still gets created immediately instead of
  // failing forever, and once the user grants MANAGE_EXTERNAL_STORAGE (or
  // grants it during onboarding) this switches back to the shared location.
  Future<Directory> _androidBaseDirectory() async {
    final hasPermission = await requestPermission(requestIfNeeded: false);
    if (hasPermission) {
      return Directory("/storage/emulated/0/watchtower/");
    }
    final fallback = await getExternalStorageDirectory();
    if (fallback != null) {
      debugPrint(
        '[StorageProvider] MANAGE_EXTERNAL_STORAGE not granted — '
        'using app-scoped fallback: ${fallback.path}',
      );
      return fallback;
    }
    // Last resort: internal app storage always exists without any permission.
    final internal = await getApplicationDocumentsDirectory();
    return Directory(path.join(internal.path, 'Watchtower'));
  }

  /// Returns whether [directory] can be used for download output.
  ///
  /// A persisted directory can become unavailable after an uninstall,
  /// permission change, SD-card removal, or an Android document-provider
  /// change. Validate it before handing it to the download pipeline so a
  /// stale setting cannot leave every queued item stuck.
  Future<bool> _isWritableDirectory(Directory directory) async {
    try {
      await directory.create(recursive: true);
      final probe = File(
        path.join(
          directory.path,
          '.watchtower_write_probe_${DateTime.now().microsecondsSinceEpoch}',
        ),
      );
      await probe.writeAsString('');
      await probe.delete();
      return true;
    } catch (error) {
      debugPrint(
        '[StorageProvider] configured download directory is unavailable '
        '(${directory.path}): $error',
      );
      return false;
    }
  }

  /// Best-effort cleanup of the BitTorrent scratch folder.
  ///
  /// `exists()` followed by `delete()` is a TOCTOU race: a torrent worker (or
  /// the OS reclaimer) can remove the folder between the two calls, and the
  /// resulting `PathNotFoundException: Deletion failed` used to abort
  /// `_postLaunchInit`, skipping the auto-backup and the cache trim.
  Future<void> deleteBtDirectory() async {
    await _deleteDirectoryQuietly(await _btDirectoryPath());
  }

  Future<void> deleteTmpDirectory() async {
    await _deleteDirectoryQuietly(await _tempDirectoryPath());
  }

  Future<void> _deleteDirectoryQuietly(String path) async {
    if (isProtectedDataPath(path)) {
      debugPrint('[StorageProvider] refused to delete protected path: $path');
      return;
    }
    try {
      final dir = Directory(path);
      if (await dir.exists()) await dir.delete(recursive: true);
    } on FileSystemException {
      // Already gone (or not removable): the folder is in the state we wanted,
      // and a scratch folder must never abort the launch sequence.
    } catch (error) {
      debugPrint('[StorageProvider] could not delete $path: $error');
    }
  }

  /// Folder holding downloaded app updates (APKs waiting to be installed).
  ///
  /// Kept in the shared storage root when it is writable so the user can find
  /// the file with a file manager, and in the app-scoped fallback otherwise.
  Future<Directory> updateDirectory() async {
    final base = await getDefaultDirectory();
    final directory = Directory(
      path.join(
        base?.path ?? (await getApplicationDocumentsDirectory()).path,
        'update',
      ),
    );
    try {
      await directory.create(recursive: true);
    } catch (error) {
      debugPrint('[StorageProvider] could not create update dir: $error');
    }
    return directory;
  }

  Future<Directory?> getDefaultDirectory() async {
    Directory? directory;
    if (!kIsWeb && Platform.isAndroid) {
      directory = await _androidBaseDirectory();
    } else {
      final dir = await getApplicationDocumentsDirectory();
      // The documents dir in iOS is already named "Watchtower".
      // Appending "Watchtower" to the documents dir would create
      // unnecessarily nested Watchtower/Watchtower/ folder.
      if (!kIsWeb && Platform.isIOS) {
        directory = dir;
      } else {
        directory = Directory(path.join(dir.path, 'Watchtower'));
      }
    }
    if (directory != null && !kIsWeb) {
      await _ensureAppStorageLayout(directory);
    }
    return directory;
  }

  Future<void> _ensureAppStorageLayout(Directory directory) async {
    await WatchtowerStorageLayout.ensureManagedDirectories(directory);
    try {
      await WatchtowerStorageLayout.consolidateLegacyDownloads(directory);
    } catch (error) {
      // Keep any files that could not be moved; the next storage access retries.
      debugPrint(
        '[StorageProvider] Could not migrate legacy downloads folder: $error',
      );
    }
  }

  Future<Directory?> getMpvDirectory() async {
    final defaultDirectory = await getDefaultDirectory();
    String dbDir = path.join(defaultDirectory!.path, 'mpv');
    await createDirectorySafely(dbDir);
    return Directory(dbDir);
  }

  Future<Directory?> getBtDirectory() async {
    final dbDir = await _btDirectoryPath();
    await createDirectorySafely(dbDir);
    return Directory(dbDir);
  }

  Future<String> _btDirectoryPath() async {
    final defaultDirectory = await getDefaultDirectory();
    return path.join(defaultDirectory!.path, 'torrents');
  }

  Future<Directory?> getTmpDirectory() async {
    final tmpPath = await _tempDirectoryPath();
    await createDirectorySafely(tmpPath);
    return Directory(tmpPath);
  }

  Future<Directory> getCacheDirectory(String? imageCacheFolderName) async {
    final cacheImagesDirectory = path.join(
      (await getApplicationCacheDirectory()).path,
      imageCacheFolderName ?? 'cacheimagecover',
    );
    return Directory(cacheImagesDirectory);
  }

  Future<Directory> getPersistentCacheDirectory(
    String? imageCacheFolderName,
  ) async {
    final cacheImagesDirectory = path.join(
      (await getApplicationSupportDirectory()).path,
      imageCacheFolderName ?? 'cacheimagecover',
    );
    return Directory(cacheImagesDirectory);
  }

  Future<Directory> createCacheDirectory(String? imageCacheFolderName) async {
    final cachePath = await getCacheDirectory(imageCacheFolderName);
    await createDirectorySafely(cachePath.path);
    return cachePath;
  }

  Future<Directory> createPersistentCacheDirectory(
    String? imageCacheFolderName,
  ) async {
    final cachePath = await getPersistentCacheDirectory(imageCacheFolderName);
    await createDirectorySafely(cachePath.path);
    return cachePath;
  }

  Future<String> _tempDirectoryPath() async {
    final defaultDirectory = await getDirectory();
    return path.join(defaultDirectory!.path, 'tmp');
  }

  Future<Directory?> getIosBackupDirectory() async {
    final defaultDirectory = await getDefaultDirectory();
    String dbDir = path.join(defaultDirectory!.path, 'backup');
    await createDirectorySafely(dbDir);
    return Directory(dbDir);
  }

  Future<Directory?> getDirectory() async {
    Directory? directory;
    String dPath = "";
    try {
      final setting = isar.settings.getSync(kSettingsId);
      dPath = setting?.downloadLocation ?? "";
    } catch (e) {
      debugPrint("Could not get downloadLocation from Isar settings: $e");
    }
    if (!kIsWeb && Platform.isAndroid) {
      if (dPath.isEmpty) {
        directory = await _androidBaseDirectory();
      } else {
        final configured = Directory(dPath);
        directory = await _isWritableDirectory(configured)
            ? configured
            : await _androidBaseDirectory();
      }
    } else {
      final dir = await getApplicationDocumentsDirectory();
      final p = dPath.isEmpty ? dir.path : dPath;
      // The documents dir in iOS is already named "Watchtower".
      // Appending "Watchtower" to the documents dir would create
      // unnecessarily nested Watchtower/Watchtower/ folder.
      if (!kIsWeb && Platform.isIOS) {
        directory = Directory(p);
      } else {
        directory = Directory(path.join(p, 'Watchtower'));
      }
    }
    if (directory != null && !kIsWeb) {
      if (dPath.isEmpty) {
        await _ensureAppStorageLayout(directory);
      } else {
        await directory.create(recursive: true);
        await Directory(
          path.join(directory.path, 'download'),
        ).create(recursive: true);
      }
    }
    return directory;
  }

  Future<Directory?> getMangaMainDirectory(Chapter chapter) async {
    final manga = resolveChapterManga(chapter);
    if (manga == null) return null;
    return getMangaMainDirectoryFor(manga);
  }

  /// Same path as [getMangaMainDirectory] but resolved straight from a stored
  /// series. Maintenance scans walk the library without a chapter in hand.
  Future<Directory?> getMangaMainDirectoryFor(Manga manga) async {
    final dir = await getDirectory();
    if (dir == null) return null;
    final source = (manga.source ?? '').trim();
    final lang = (manga.lang ?? '').trim();
    final name = (manga.name ?? '').trim();
    if (name.isEmpty) return null;
    return Directory(
      path.join(
        dir.path,
        'download',
        lang.isEmpty ? source : '$source (${lang.toUpperCase()})',
        name.replaceForbiddenCharacters('_'),
      ),
    );
  }

  Future<Directory?> getMangaChapterDirectory(
    Chapter chapter, {
    Directory? mangaMainDirectory,
  }) async {
    final basedir = mangaMainDirectory ?? await getMangaMainDirectory(chapter);
    if (basedir == null) return null;
    String scanlator = chapter.scanlator?.isNotEmpty ?? false
        ? "${chapter.scanlator!.replaceForbiddenCharacters('_')}_"
        : "";
    // A blank title must not reach `chapter.name!` ("Null check operator used
    // on a null value") and abort the download before it starts. Derive the
    // number from the URL first, then fall back to the chapter id, so the
    // folder is named like the row the user sees and stays findable by the
    // readers that rebuild this path.
    final title = (chapterDisplayName(chapter) ?? chapter.name ?? '')
        .replaceForbiddenCharacters('_')
        .trim();
    final folderName = title.isNotEmpty
        ? title
        : 'chapter_${chapter.id ?? 'unknown'}';
    return Directory(path.join(basedir.path, scanlator + folderName));
  }

  Future<Directory?> getDatabaseDirectory() async {
    final dir = await getApplicationDocumentsDirectory();
    String dbDir;
    if (!kIsWeb && Platform.isAndroid) return dir;
    if (!kIsWeb && Platform.isIOS) {
      // Put the database files inside /databases like on Windows, Linux
      // So they are not just in the app folders root dir
      dbDir = path.join(dir.path, 'databases');
    } else {
      dbDir = path.join(dir.path, 'Watchtower', 'databases');
    }
    await createDirectorySafely(dbDir);
    return Directory(dbDir);
  }

  Future<Directory?> getGalleryDirectory() async {
    String gPath;
    if (!kIsWeb && Platform.isAndroid) {
      gPath = "/storage/emulated/0/Pictures/Watchtower/";
    } else {
      gPath = path.join((await getDirectory())!.path, 'Pictures');
    }
    await createDirectorySafely(gPath);
    return Directory(gPath);
  }

  Future<void> createDirectorySafely(String dirPath) async {
    final dir = Directory(dirPath);
    try {
      await dir.create(recursive: true);
    } catch (e) {
      // Do NOT call requestPermission() here — permissions are granted during
      // onboarding (page 3). Calling it here would open a system dialog at any
      // random point (e.g. when a download starts) which is confusing.
      debugPrint('createDirectorySafely failed for $dirPath: $e');
    }
  }

  /// The LocalFileCache schema from before the index-only change, used only to
  /// recognise an old fingerprint. Opening the database itself uses the current
  /// schema because Isar migrates a unique -> non-unique index in place.
  CollectionSchema<LocalFileCache> _uniqueFileCacheSchema() {
    final schema = LocalFileCacheSchema;
    return CollectionSchema<LocalFileCache>(
      id: schema.id,
      name: schema.name,
      properties: schema.properties,
      // ignore: invalid_use_of_protected_member
      estimateSize: schema.estimateSize,
      // ignore: invalid_use_of_protected_member
      serialize: schema.serialize,
      // ignore: invalid_use_of_protected_member
      deserialize: schema.deserialize,
      // ignore: invalid_use_of_protected_member
      deserializeProp: schema.deserializeProp,
      idName: schema.idName,
      indexes: {
        for (final entry in schema.indexes.entries)
          entry.key: IndexSchema(
            id: entry.value.id,
            name: entry.value.name,
            unique: true,
            replace: entry.value.replace,
            properties: entry.value.properties,
          ),
      },
      links: schema.links,
      embeddedSchemas: schema.embeddedSchemas,
      getId: schema.getId,
      getLinks: schema.getLinks,
      attach: schema.attach,
      version: schema.version,
    );
  }

  /// The LocalIndexedItem schema from the music build, before its filePath
  /// index lost `unique`. Used only to recognise that build's v1 fingerprint.
  CollectionSchema<LocalIndexedItem> _uniqueLocalIndexedItemSchema() {
    final schema = LocalIndexedItemSchema;
    return CollectionSchema<LocalIndexedItem>(
      id: schema.id,
      name: schema.name,
      properties: schema.properties,
      // ignore: invalid_use_of_protected_member
      estimateSize: schema.estimateSize,
      // ignore: invalid_use_of_protected_member
      serialize: schema.serialize,
      // ignore: invalid_use_of_protected_member
      deserialize: schema.deserialize,
      // ignore: invalid_use_of_protected_member
      deserializeProp: schema.deserializeProp,
      idName: schema.idName,
      indexes: {
        for (final entry in schema.indexes.entries)
          entry.key: IndexSchema(
            id: entry.value.id,
            name: entry.value.name,
            unique: entry.key == 'filePath' ? true : entry.value.unique,
            replace: entry.value.replace,
            properties: entry.value.properties,
          ),
      },
      links: schema.links,
      embeddedSchemas: schema.embeddedSchemas,
      getId: schema.getId,
      getLinks: schema.getLinks,
      attach: schema.attach,
      version: schema.version,
    );
  }

  /// Opens an old database with the pre-music `LocalIndexedItem` schema, wipes
  /// the local-indexer collections (they are a rebuildable cache), and closes
  /// it. The caller then reopens with the current schema; Isar can add the new
  /// properties because no old row is left to deserialize.
  Future<bool> _migrateLegacyLocalIndexer({
    required Directory directory,
    required List<CollectionSchema<dynamic>> schemas,
    required int maxSizeMiB,
    required IsarOpenGuard guard,
  }) async {
    await guard.markOpening();
    try {
      final existing = Isar.getInstance('watchtowerDb');
      if (existing != null && existing.isOpen) {
        await existing.close(deleteFromDisk: false);
      }
      final legacy = await Isar.open(
        schemas,
        directory: directory.path,
        name: 'watchtowerDb',
        maxSizeMiB: maxSizeMiB,
      );
      await legacy.writeTxn(() async {
        await legacy.collection<LegacyLocalIndexedItem>().clear();
        await legacy.localFileCaches.clear();
      });
      await legacy.close();
      await guard.openSucceeded();
      AppLogger.log(
        'Local indexer collections cleared for the pre-music schema; '
        'library data preserved',
        logLevel: LogLevel.info,
        tag: LogTag.maintenance,
      );
      return true;
    } catch (error, stackTrace) {
      await guard.openFailed();
      AppLogger.log(
        'Legacy local-indexer migration failed',
        logLevel: LogLevel.error,
        tag: LogTag.maintenance,
        error: error,
        stackTrace: stackTrace,
      );
      return false;
    }
  }

  /// Moves every file of the on-disk database aside so the next [initDB] builds
  /// a fresh one.
  ///
  /// Last resort, called only after [initDB] failed and no snapshot helped.
  /// Starting with an uninitialized `isar` is worse than losing the library:
  /// every provider throws, the app opens on the dark error page, and the clean
  /// restart gesture re-enters the same state because nothing on disk changed.
  /// The files are renamed, never deleted, so a later build can still inspect
  /// them.
  Future<int> quarantineDatabase([String? databasePath]) async {
    final dir = databasePath == null
        ? await getDatabaseDirectory()
        : Directory(databasePath);
    if (dir == null || !await dir.exists()) return 0;
    final stamp = DateTime.now().millisecondsSinceEpoch;
    var moved = 0;
    try {
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        final name = path.basename(entity.path);
        if (!name.startsWith('watchtowerDb')) continue;
        try {
          await entity.rename('${entity.path}.quarantined-$stamp');
          moved++;
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('[initDB] quarantine failed: $e');
    }
    return moved;
  }

  Future<Isar> initDB(
    String? path, {
    bool inspector = false,
    Future<bool> Function()? restoreBackup,
  }) async {
    Directory? dir;
    if (path == null) {
      dir = await getDatabaseDirectory();
    } else {
      dir = Directory(path);
    }

    // If the DB is already open (e.g. called concurrently from an isolate),
    // return the existing instance immediately.
    final existing = Isar.getInstance('watchtowerDb');
    if (existing != null && existing.isOpen) return existing;

    final schemas = [
      MangaSchema,
      ChangedPartSchema,
      ChapterSchema,
      CategorySchema,
      CustomButtonSchema,
      UpdateSchema,
      HistorySchema,
      DownloadSchema,
      SourceSchema,
      SettingsSchema,
      TrackPreferenceSchema,
      TrackSchema,
      SyncPreferenceSchema,
      SourcePreferenceSchema,
      SourcePreferenceStringValueSchema,
      // ── Local Indexer ──────────────────────────────────────────────────
      LocalIndexedItemSchema,
      LocalFileCacheSchema,
    ];

    // The local indexer gained four properties after v8.1.433 and its filePath
    // index lost `unique` later. Isar cannot open a database whose
    // LocalIndexedItem rows were written with the old layout: the native side
    // reads them with the new offsets and aborts inside libisar. These two
    // schema variants let the startup migration open the old database, clear
    // the rebuildable local-indexer collections, and reopen with the current
    // schema while the library itself is preserved.
    final legacyOpenSchemas = [
      for (final schema in schemas)
        if (schema.name == LocalIndexedItemSchema.name)
          legacyLocalIndexedItemSchema
        else
          schema,
    ];
    final uniqueFileCache = _uniqueFileCacheSchema();
    final legacyFingerprintSchemas = [
      for (final schema in schemas)
        if (schema.name == LocalIndexedItemSchema.name)
          legacyLocalIndexedItemSchema
        else if (schema.name == LocalFileCacheSchema.name)
          uniqueFileCache
        else
          schema,
    ];
    final uniqueLocalIndexedItem = _uniqueLocalIndexedItemSchema();
    final preV2FingerprintSchemas = [
      for (final schema in schemas)
        if (schema.name == LocalIndexedItemSchema.name)
          uniqueLocalIndexedItem
        else if (schema.name == LocalFileCacheSchema.name)
          uniqueFileCache
        else
          schema,
    ];

    // Helper: purge any broken/partial Isar instance stuck in the global
    // registry.  When Isar.open() throws, isar_community may still have
    // registered an empty Isar object (with _collections uninitialised)
    // under the name 'watchtowerDb'.  Returning that object via
    // Isar.getInstance() and assigning it to `isar` causes every
    // subsequent isar.settings access to throw:
    //   LateInitializationError: Field '_collections@...' has not been
    //   initialized.
    // We must close (evict) that zombie before any retry.
    Future<void> evictBrokenInstance() async {
      try {
        final zombie = Isar.getInstance('watchtowerDb');
        if (zombie != null) await zombie.close(deleteFromDisk: false);
      } catch (_) {}
    }

    // On iPhone 7 and other RAM-constrained iOS devices, Isar's default
    // 1 GB mmap window causes iOS to evict memory-mapped pages under
    // pressure.  When Dart then calls isar_get_offsets on an evicted page
    // the Rust code receives a KERN_PROTECTION_FAILURE → SIGBUS, which
    // is uncatchable in Dart and kills the process (crash log frame 0:
    // isar_get_offsets + 112, kernel triage: VM - Fault hit memory
    // shortage × 5).  Limiting maxSizeMiB to 256 on iOS keeps the mmap
    // footprint small enough that pages stay resident.  Desktop/Android
    // keep the default 1024 MB (plenty of RAM, no mmap eviction issue).
    final maxSizeMiB = Platform.isIOS ? 256 : 1024;

    // ── Guarded DB open ─────────────────────────────────────────────────
    // `isar_get_offsets` copies the native property offsets into a buffer
    // sized by the Dart schema, and an abort there kills the process before
    // Dart can catch it (see the note on `IsarOpenGuard`). The guard reports a
    // database built from another schema, and one that killed the previous
    // launch, so startup can migrate or restore a snapshot instead of opening
    // it blindly. Bump only for property/enum changes that change native
    // offsets. Index changes are migrated in place and must not wipe the
    // library. Do NOT bump for a `.g.dart` property-id permutation (a model
    // whose fields were appended out of alphabetical order and then
    // renumbered): the salt feeds every fingerprint, so the v2 hash would move
    // too and startup would see a database it cannot recognise at all. Leaving
    // it alone is what turns that case into `_DbSchemaState.idsChanged`.
    const kCurrentDbVersion =
        '14'; // +LocalIndexer music kind/tags (schema enum change)
    final guard = IsarOpenGuard(dir!, salt: kCurrentDbVersion);
    final currentV1 = IsarOpenGuard.fingerprintV1(
      schemas,
      salt: kCurrentDbVersion,
    );
    final currentV2 = IsarOpenGuard.fingerprint(
      schemas,
      salt: kCurrentDbVersion,
    );
    final currentV3 = IsarOpenGuard.fingerprintV3(
      schemas,
      salt: kCurrentDbVersion,
    );
    final legacyV1 = IsarOpenGuard.fingerprintV1(
      legacyFingerprintSchemas,
      salt: kCurrentDbVersion,
    );
    // v8.1.433 and earlier hashed the same old layout with salt '13'.
    final legacyV1Salt13 = IsarOpenGuard.fingerprintV1(
      legacyFingerprintSchemas,
      salt: '13',
    );
    final legacyV2 = IsarOpenGuard.fingerprint(
      legacyFingerprintSchemas,
      salt: kCurrentDbVersion,
    );
    final legacyV3 = IsarOpenGuard.fingerprintV3(
      legacyFingerprintSchemas,
      salt: kCurrentDbVersion,
    );
    final preV2V1 = IsarOpenGuard.fingerprintV1(
      preV2FingerprintSchemas,
      salt: kCurrentDbVersion,
    );

    Future<_DbSchemaState> detectSchemaState() async {
      final dbFile = File('${dir!.path}/watchtowerDb.isar');
      if (!await dbFile.exists()) return _DbSchemaState.absent;

      final v3 = await guard.readStoredFingerprint(3);
      if (v3 != null) {
        if (v3 == currentV3) return _DbSchemaState.current;
        if (v3 == legacyV3) return _DbSchemaState.legacy;
        // The v3 hash also folds in the property ids. A database written by a
        // build whose generated `.g.dart` numbered its properties differently
        // has the same property set (same v2 hash) and is still openable, but
        // its rows for those collections decode to a permutation of
        // themselves. Treating that as `unknown` quarantined the whole
        // database: `restoreSnapshotAndPrepare` could not help (the snapshot
        // carries the old v3 too), `initDB` threw, and the app started with an
        // uninitialized `isar`, so every screen threw and the launch ended on a
        // dark error page that the clean-restart gesture re-entered forever.
        final v2 = await guard.readStoredFingerprint(2);
        if (v2 == currentV2) return _DbSchemaState.idsChanged;
        if (v2 == legacyV2) return _DbSchemaState.legacy;
        return _DbSchemaState.unknown;
      }

      final v2 = await guard.readStoredFingerprint(2);
      if (v2 != null) {
        if (v2 == currentV2) return _DbSchemaState.current;
        if (v2 == legacyV2) return _DbSchemaState.legacy;
        return _DbSchemaState.unknown;
      }

      final v1 = await guard.readStoredFingerprint(1);
      if (v1 != null) {
        if (v1 == currentV1) return _DbSchemaState.current;
        // Builds before v3 overwrote the v1 file with the v2 hash. Recognise
        // both formats when reading an older snapshot.
        if (v1 == currentV2) return _DbSchemaState.current;
        if (v1 == legacyV2) return _DbSchemaState.legacy;
        // Music build before the index-only change: same properties, unique
        // filePath index. Isar migrates that index in place.
        if (v1 == preV2V1) return _DbSchemaState.current;
        if (v1 == legacyV1 || v1 == legacyV1Salt13) {
          return _DbSchemaState.legacy;
        }
        return _DbSchemaState.unknown;
      }

      // No fingerprint at all: the database predates the guard. Try the
      // permissive local-indexer migration rather than opening it blindly.
      return _DbSchemaState.legacy;
    }

    Future<bool> restoreSnapshotAndPrepare() async {
      if (restoreBackup == null) return false;
      final restoreMarker = File(
        '${dir!.path}/watchtowerDb.restore_inflight',
      );
      // A snapshot that was already restored once and still aborted must not
      // be put back a third time: that is the crash loop the user cannot leave
      // without clearing app data. The original files stay on disk.
      if (await restoreMarker.exists()) {
        debugPrint(
          '[initDB] a restored snapshot already aborted; refusing to restore '
          'it again',
        );
        return false;
      }
      await evictBrokenInstance();
      final restored = await restoreBackup();
      if (!restored) return false;
      try {
        await restoreMarker.writeAsString(
          '${DateTime.now().millisecondsSinceEpoch}',
        );
      } catch (_) {}
      // Keep the abort marker until `openGuarded` actually succeeds. Clearing
      // it here hid a snapshot that aborts from the crash counter, so the next
      // launch restored the same broken snapshot again.
      var state = await detectSchemaState();
      if (state == _DbSchemaState.legacy) {
        final migrated = await _migrateLegacyLocalIndexer(
          directory: dir!,
          schemas: legacyOpenSchemas,
          maxSizeMiB: maxSizeMiB,
          guard: guard,
        );
        if (!migrated) return false;
        state = _DbSchemaState.current;
      }
      if (state != _DbSchemaState.current) return false;
      await guard.acceptCurrentSchema(
        v1: currentV1,
        v2: currentV2,
        v3: currentV3,
      );
      return true;
    }

    final recovery = await guard.prepareOpen(
      schemas,
      handleSchemaChanges: false,
    );
    if (recovery != IsarOpenRecovery.none) {
      debugPrint('[initDB] Isar open guard: ${recovery.name}');
      AppLogger.log(
        'Isar open guard reported ${recovery.name}',
        logLevel: LogLevel.warning,
        tag: LogTag.maintenance,
      );
    }

    var schemaState = await detectSchemaState();
    if (recovery == IsarOpenRecovery.repeatedAbortedOpen) {
      // Two native aborts in a row: put the automatic snapshot back instead of
      // opening the same files a third time. The original file stays on disk.
      if (!await restoreSnapshotAndPrepare()) {
        throw StateError(
          'Database aborted the last two opens and no snapshot is available',
        );
      }
      schemaState = _DbSchemaState.current;
    }

    if (schemaState == _DbSchemaState.legacy) {
      final migrated = await _migrateLegacyLocalIndexer(
        directory: dir,
        schemas: legacyOpenSchemas,
        maxSizeMiB: maxSizeMiB,
        guard: guard,
      );
      if (migrated) {
        schemaState = _DbSchemaState.current;
      } else if (await restoreSnapshotAndPrepare()) {
        schemaState = _DbSchemaState.current;
      } else {
        throw StateError(
          'Legacy local indexer migration failed and no snapshot is available',
        );
      }
    } else if (schemaState == _DbSchemaState.unknown) {
      if (!await restoreSnapshotAndPrepare()) {
        throw StateError(
          'Database schema is not compatible and no snapshot is available',
        );
      }
      schemaState = _DbSchemaState.current;
    } else if (schemaState == _DbSchemaState.absent) {
      if (await restoreSnapshotAndPrepare()) {
        schemaState = _DbSchemaState.current;
      }
    }

    if (schemaState == _DbSchemaState.current ||
        schemaState == _DbSchemaState.absent) {
      await guard.acceptCurrentSchema(
        v1: currentV1,
        v2: currentV2,
        v3: currentV3,
      );
    }
    // ─────────────────────────────────────────────────────────────────────

    Future<Isar> openGuarded() async {
      await guard.markOpening();
      try {
        final opened = await Isar.open(
          schemas,
          directory: dir!.path,
          name: "watchtowerDb",
          inspector: inspector,
          maxSizeMiB: maxSizeMiB,
        );
        await guard.openSucceeded();
        try {
          final marker = File(
            '${dir!.path}/watchtowerDb.restore_inflight',
          );
          if (await marker.exists()) await marker.delete();
        } catch (_) {}
        return opened;
      } catch (_) {
        await guard.openFailed();
        rethrow;
      }
    }

    Isar isar;
    try {
      isar = await openGuarded();
    } catch (e) {
      final eMsg = e.toString();
      debugPrint(
        '[initDB] Isar.open failed ($eMsg) — evicting zombie and retrying '
        'the same database',
      );

      // A failed open must never erase the library. Retry the existing files
      // once (the usual cause is a zombie instance or a transient lock). If it
      // still fails, put the automatic snapshot back and open that instead.
      await evictBrokenInstance();
      await Future.delayed(const Duration(milliseconds: 250));

      try {
        isar = await openGuarded();
      } catch (e2) {
        debugPrint(
          '[initDB] retry-1 failed ($e2) — restoring the automatic snapshot',
        );
        await evictBrokenInstance();
        final restored = await restoreSnapshotAndPrepare();
        if (!restored) rethrow;
        AppLogger.log(
          'Isar.open failed; automatic snapshot restored',
          logLevel: LogLevel.error,
          tag: LogTag.maintenance,
          error: e2,
          stackTrace: StackTrace.current,
        );
        await Future.delayed(const Duration(milliseconds: 500));
        isar = await openGuarded();
      }
    }

    if (schemaState == _DbSchemaState.idsChanged) {
      // Every download row was written through the old property ids, so none of
      // them can be trusted: what comes back is a permutation of the stored
      // fields (a `queued` row can read as `downloadedBytes`). The queue is
      // rebuilt from the chapters the user still has; the files on disk are
      // untouched. `clear` never deserializes, so a torn row cannot block it.
      try {
        await isar.downloads.clear();
        AppLogger.log(
          'Download property ids changed — cleared the queue rows written '
          'with the old layout',
          logLevel: LogLevel.warning,
          tag: LogTag.maintenance,
        );
      } catch (e, st) {
        AppLogger.log(
          'Could not clear the download rows written with the old property ids',
          logLevel: LogLevel.error,
          tag: LogTag.maintenance,
          error: e,
          stackTrace: st,
        );
      }
      // Adopt the new ids only once the open succeeded, so an aborted launch
      // cannot skip the clear on the next one.
      await guard.acceptCurrentSchema(
        v1: currentV1,
        v2: currentV2,
        v3: currentV3,
      );
    }

    // raw.githubusercontent — always up-to-date, no CDN staleness issues.
    const _wtBase =
        'https://raw.githubusercontent.com/ferelking242/watchtower-extensions/main';
    const _cdnBase =
        'https://cdn.jsdelivr.net/gh/ferelking242/watchtower-extensions@main';

    final mangaRepo = Repo(
      jsonUrl: '$_wtBase/index/manga.json',
      name: 'Watchtower – Manga',
      website: 'https://github.com/ferelking242/watchtower-extensions',
    );
    final watchRepo = Repo(
      jsonUrl: '$_wtBase/index/watch.json',
      name: 'Watchtower – Watch',
      website: 'https://github.com/ferelking242/watchtower-extensions',
    );
    final novelRepo = Repo(
      jsonUrl: '$_wtBase/index/novel.json',
      name: 'Watchtower – Novels',
      website: 'https://github.com/ferelking242/watchtower-extensions',
    );

    bool _isWatchtowerRepo(Repo r) =>
        r.jsonUrl?.contains('ferelking242/watchtower-extensions') == true;

    // Migrate repo URLs for existing users.
    bool _migrateRepoUrls(List<Repo>? repos) {
      if (repos == null) return false;
      var changed = false;
      for (final r in repos) {
        // A — Watchtower: jsDelivr → raw.githubusercontent (jsDelivr @main is unreliable)
        if (r.jsonUrl?.startsWith(_cdnBase) == true) {
          r.jsonUrl = r.jsonUrl!.replaceFirst(_cdnBase, _wtBase);
          changed = true;
        }
        // D — Watchtower: old manga|watch|novel/index.json → index/manga|watch|novel.json
        if (r.jsonUrl?.contains('ferelking242/watchtower-extensions') == true) {
          if (r.jsonUrl!.contains('/manga/index.json')) {
            r.jsonUrl = r.jsonUrl!.replaceFirst(
              '/manga/index.json',
              '/index/manga.json',
            );
            changed = true;
          } else if (r.jsonUrl!.contains('/watch/index.json')) {
            r.jsonUrl = r.jsonUrl!.replaceFirst(
              '/watch/index.json',
              '/index/watch.json',
            );
            changed = true;
          } else if (r.jsonUrl!.contains('/novel/index.json')) {
            r.jsonUrl = r.jsonUrl!.replaceFirst(
              '/novel/index.json',
              '/index/novel.json',
            );
            changed = true;
          }
        }
        // C — dead URL guard (reserved)
        if (r.jsonUrl?.contains('LNReader/lnreader-sources') == true) {
          r.jsonUrl = null; // will be filtered below
          changed = true;
        }
      }
      return changed;
    }

    // Remove repos with null or dead URLs left by migration C.
    List<Repo> _cleanRepos(List<Repo>? repos) =>
        repos
            ?.where((r) => r.jsonUrl != null && r.jsonUrl!.isNotEmpty)
            .toList() ??
        [];

    bool _hasRepo(List<Repo>? repos, String urlFragment) =>
        repos?.any((r) => r.jsonUrl?.contains(urlFragment) == true) == true;

    bool _hasRepoUrl(Repo r, String urlFragment) =>
        r.jsonUrl?.contains(urlFragment) == true;

    try {
      final settings = await isar.settings.where().idEqualTo(227).findFirst();
      if (settings == null) {
        await isar.writeTxn(
          () async => isar.settings.put(
            Settings(
              mangaExtensionsRepo: [mangaRepo],
              animeExtensionsRepo: [watchRepo],
              novelExtensionsRepo: [novelRepo],
            ),
          ),
        );
      } else {
        bool needsUpdate = false;

        // 1 — Migrate broken / outdated URLs
        if (_migrateRepoUrls(settings.mangaExtensionsRepo)) needsUpdate = true;
        if (_migrateRepoUrls(settings.animeExtensionsRepo)) needsUpdate = true;
        if (_migrateRepoUrls(settings.novelExtensionsRepo)) needsUpdate = true;
        settings.mangaExtensionsRepo = _cleanRepos(
          settings.mangaExtensionsRepo,
        );
        settings.animeExtensionsRepo = _cleanRepos(
          settings.animeExtensionsRepo,
        );
        settings.novelExtensionsRepo = _cleanRepos(
          settings.novelExtensionsRepo,
        );

        // 2 — Ensure Watchtower base repositories are present.
        if (!_hasRepo(settings.mangaExtensionsRepo, 'index/manga.json')) {
          settings.mangaExtensionsRepo = [
            ...settings.mangaExtensionsRepo!,
            mangaRepo,
          ];
          needsUpdate = true;
        }
        if (!_hasRepo(settings.animeExtensionsRepo, 'index/watch.json')) {
          settings.animeExtensionsRepo = [
            ...settings.animeExtensionsRepo!,
            watchRepo,
          ];
          needsUpdate = true;
        }
        if (!_hasRepo(settings.novelExtensionsRepo, 'index/novel.json')) {
          settings.novelExtensionsRepo = [
            ...settings.novelExtensionsRepo!,
            novelRepo,
          ];
          needsUpdate = true;
        }

        // 3 — Remove legacy APK-extension repositories from older versions.
        final prevMangaLen = settings.mangaExtensionsRepo?.length ?? 0;
        final prevAnimeLen = settings.animeExtensionsRepo?.length ?? 0;
        settings.mangaExtensionsRepo = settings.mangaExtensionsRepo
            ?.where((r) => !_hasRepoUrl(r, 'keiyoushi/extensions'))
            .toList();
        settings.animeExtensionsRepo = settings.animeExtensionsRepo
            ?.where((r) => !_hasRepoUrl(r, 'aniyomiorg/aniyomi-extensions'))
            .toList();
        if ((settings.mangaExtensionsRepo?.length ?? 0) != prevMangaLen)
          needsUpdate = true;
        if ((settings.animeExtensionsRepo?.length ?? 0) != prevAnimeLen)
          needsUpdate = true;

        if (needsUpdate) {
          await isar.writeTxn(() async => isar.settings.put(settings));
        }
      }
    } catch (e) {
      // DB is already open at this point — the catch covers the settings
      // initialisation block above, NOT the Isar.open() call.  Requesting OS
      // storage permission here makes no sense (Isar uses internal app
      // storage on Android) and could trigger a Settings intent in the middle
      // of startup.  Just retry the write directly.
      debugPrint(
        '[initDB] Settings init failed ($e) — retrying without permission gate',
      );
      try {
        final settings = await isar.settings
            .filter()
            .idEqualTo(227)
            .findFirst();
        if (settings == null) {
          await isar.writeTxn(
            () async => isar.settings.put(
              Settings(
                mangaExtensionsRepo: [mangaRepo],
                animeExtensionsRepo: [watchRepo],
                novelExtensionsRepo: [novelRepo],
              ),
            ),
          );
        }
      } catch (e2) {
        debugPrint('[initDB] Settings retry also failed: $e2');
      }
    }

    final prefs = await isar.trackPreferences
        .filter()
        .syncIdIsNotNull()
        .findAll();
    await isar.writeTxn(() async {
      for (final pref in prefs) {
        await isar.trackPreferences.put(pref..refreshing = true);
      }
    });

    final customButton = await isar.customButtons.where().findFirst();
    if (customButton == null) {
      await isar.writeTxn(() async {
        await isar.customButtons.put(
          CustomButton(
            title: "+85 s",
            codePress:
                """local intro_length = mp.get_property_native("user-data/current-anime/intro-length")
aniyomi.right_seek_by(intro_length)""",
            codeLongPress:
                """aniyomi.int_picker("Change intro length", "%ds", 0, 255, 1, "user-data/current-anime/intro-length")""",
            codeStartup: """function update_button(_, length)
  if length ~= nil then
    if length == 0 then
          aniyomi.hide_button()
          return
        else
          aniyomi.show_button()
        end
    aniyomi.set_button_title("+" .. length .. " s")
  end
end

if \$isPrimary then
  mp.observe_property("user-data/current-anime/intro-length", "number", update_button)
end""",
            isFavourite: true,
            pos: 0,
            updatedAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );
      });
    }

    return isar;
  }
}
