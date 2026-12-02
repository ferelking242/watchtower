import 'dart:io' if (dart.library.js_interop) 'package:watchtower/utils/io_stub.dart';
import 'package:isar_community/isar.dart';
import 'package:path/path.dart' as p;
import 'package:watchtower/local_indexer/models/local_file_cache.dart';

/// Gestionnaire du cache de fichiers.
///
/// Le cache évite de rescanner un fichier dont la taille et la date de
/// modification n'ont pas changé depuis le dernier index.
///
/// Architecture :
///   - Tier 1 (RAM) : LRU map des entrées récentes (accès O(1))
///   - Tier 2 (Isar) : persistance complète sur disque
class FileCache {
  final Isar _isar;

  // Cache LRU en mémoire (capacité fixe)
  static const _ramCapacity = 50000;
  final _ramCache = <String, LocalFileCache>{};
  final _accessOrder = <String>[];
  bool _ramLoaded = false;
  bool _pathIndexAvailable = true;

  FileCache(this._isar);

  /// Loads every persisted signature into RAM once.
  ///
  /// A scan used to query Isar for each discovery chunk. Besides being slower,
  /// that query depends on the `filePath` index, so a database migrated from an
  /// older schema could fail mid-scan with `Index not found` after the first
  /// 300 files. One sequential read at startup has no index dependency and
  /// makes the per-chunk check pure memory work.
  Future<void> ensureLoaded() async {
    if (_ramLoaded) return;
    final rows = await _isar.localFileCaches.where().findAll();

    // Older builds could leave two rows whose paths differ only by case. The
    // unique index only applies to new writes, so keep the freshest row and
    // delete the rest before the writer tries to upsert one of them.
    final unique = <String, LocalFileCache>{};
    final duplicateIds = <int>[];
    for (final row in rows) {
      final key = _key(row.filePath);
      final existing = unique[key];
      if (existing == null) {
        unique[key] = row;
        continue;
      }
      if (_preferCacheRow(row, existing)) {
        duplicateIds.add(existing.id);
        unique[key] = row;
      } else {
        duplicateIds.add(row.id);
      }
    }
    if (duplicateIds.isNotEmpty) {
      await _isar.writeTxn(
        () => _isar.localFileCaches.deleteAll(duplicateIds),
      );
    }

    for (final row in unique.values) {
      final key = _key(row.filePath);
      if (_ramCache.containsKey(key)) continue;
      _ramCache[key] = row;
      _accessOrder.add(key);
    }
    while (_accessOrder.length > _ramCapacity) {
      _ramCache.remove(_accessOrder.removeAt(0));
    }
    _ramLoaded = true;
  }

  static bool _preferCacheRow(LocalFileCache candidate, LocalFileCache current) {
    if (candidate.cachedAt != current.cachedAt) {
      return candidate.cachedAt > current.cachedAt;
    }
    if (candidate.scanCount != current.scanCount) {
      return candidate.scanCount > current.scanCount;
    }
    return candidate.id > current.id;
  }

  /// Current RAM entry for [path], after [ensureLoaded].
  LocalFileCache? peek(String path) => _ramCache[_key(path)];

  /// Returns the persisted entry for [path], falling back to an indexed Isar
  /// lookup when the LRU has evicted it.
  ///
  /// The writer needs the existing row id to upsert instead of inserting a
  /// second row for the same `filePath`; a full library can exceed the RAM
  /// capacity, and `peek` alone would then return null and trigger the unique
  /// index violation.
  Future<LocalFileCache?> find(String path) async {
    final key = _key(path);
    final ram = _ramCache[key];
    if (ram != null) return ram;
    await ensureLoaded();
    final loaded = _ramCache[key];
    if (loaded != null) return loaded;
    LocalFileCache? row;
    if (_pathIndexAvailable) {
      try {
        row = await _isar.localFileCaches
            .where()
            .filePathEqualTo(path)
            .findFirst();
      } on IsarError {
        // A database migrated from an older schema may not have the index yet.
        // The scan must keep going, so switch to a filter scan for the rest of
        // the session instead of failing with `Index could not be found`.
        _pathIndexAvailable = false;
      }
    }
    if (!_pathIndexAvailable) {
      row = await _isar.localFileCaches
          .filter()
          .filePathEqualTo(path, caseSensitive: false)
          .findFirst();
    }
    if (row != null) _putRam(row.filePath, row);
    return row;
  }

  /// Mirrors entries written by the writer stage without a second Isar write.
  void rememberAll(Iterable<LocalFileCache> entries) {
    for (final entry in entries) {
      _putRam(entry.filePath, entry);
    }
  }

  /// Drops in-memory rows after the writer had to delete them from Isar.
  void forgetPaths(Iterable<String> paths) {
    for (final path in paths) {
      final key = _key(path);
      _ramCache.remove(key);
      _accessOrder.remove(key);
    }
  }

  /// Empties the RAM tier after the persisted cache was cleared.
  void clear() {
    _ramCache.clear();
    _accessOrder.clear();
  }

  // ── API publique ───────────────────────────────────────────────────────────

  /// Returns the subset of [paths] whose persisted signature still matches
  /// ([sizes] / [modifiedAts] are the freshly stat-ed values, in the same
  /// order).
  ///
  /// The scan used to call [checkSignature] once per file, i.e. one Isar
  /// round-trip per discovered file — thousands of awaited queries that made a
  /// full scan crawl. This resolves a whole discovery batch from the RAM map
  /// loaded once by [ensureLoaded].
  Future<Set<String>> unchangedPaths({
    required List<String> paths,
    required List<int> sizes,
    required List<int> modifiedAts,
  }) async {
    assert(paths.length == sizes.length && paths.length == modifiedAts.length);
    final unchanged = <String>{};
    final toQuery = <String>[];
    final sizeByPath = <String, int>{};
    final mtimeByPath = <String, int>{};

    for (var i = 0; i < paths.length; i++) {
      final path = paths[i];
      sizeByPath[path] = sizes[i];
      mtimeByPath[path] = modifiedAts[i];
      final ram = _ramCache[_key(path)];
      if (ram != null && ram.isUnchanged(sizes[i], modifiedAts[i])) {
        _touch(_key(path));
        unchanged.add(path);
      } else {
        toQuery.add(path);
      }
    }
    if (toQuery.isEmpty) return unchanged;

    await ensureLoaded();
    for (final path in toQuery) {
      final row = _ramCache[_key(path)];
      if (row == null) continue;
      final size = sizeByPath[path];
      final mtime = mtimeByPath[path];
      if (size == null || mtime == null) continue;
      if (row.isUnchanged(size, mtime)) {
        _touch(_key(path));
        unchanged.add(path);
      }
    }
    return unchanged;
  }

  /// Vérifie si un fichier est déjà dans le cache et non modifié.
  ///
  /// Retourne l'entrée de cache si le fichier n'a pas changé, `null` sinon.
  Future<LocalFileCache?> check(File file) async {
    final path = file.path;
    final stat = await file.stat();
    return checkSignature(
      path: path,
      size: stat.size,
      modifiedAt: stat.modified.millisecondsSinceEpoch,
    );
  }

  /// Checks a discovery signature without opening the file again.
  ///
  /// MediaStore entries may be represented by a content URI, so the indexer
  /// must be able to use the native size/mtime values directly.
  Future<LocalFileCache?> checkSignature({
    required String path,
    required int size,
    required int modifiedAt,
  }) async {
    final currentSize = size;
    final currentMtime = modifiedAt;

    // Tier 1 : RAM
    final ram = _ramCache[_key(path)];
    if (ram != null && ram.isUnchanged(currentSize, currentMtime)) {
      _touch(_key(path));
      return ram;
    }

    await ensureLoaded();
    final db = _ramCache[_key(path)];
    if (db != null && db.isUnchanged(currentSize, currentMtime)) {
      _touch(_key(path));
      return db;
    }

    return null; // fichier nouveau ou modifié
  }

  /// Enregistre ou met à jour une entrée de cache.
  Future<void> put(LocalFileCache entry) async {
    await ensureLoaded();
    await _isar.writeTxn(() => _isar.localFileCaches.put(entry));
    _putRam(entry.filePath, entry);
  }

  /// Enregistre un lot d'entrées en une seule transaction.
  Future<void> putBatch(List<LocalFileCache> entries) async {
    await ensureLoaded();
    await _isar.writeTxn(() => _isar.localFileCaches.putAll(entries));
    for (final e in entries) {
      _putRam(e.filePath, e);
    }
  }

  /// Supprime une entrée du cache (fichier supprimé du disque).
  Future<void> evict(String path) async {
    await ensureLoaded();
    final key = _key(path);
    final entry = _ramCache.remove(key);
    _accessOrder.remove(key);
    if (entry?.id != null) {
      await _isar.writeTxn(() => _isar.localFileCaches.delete(entry!.id));
    }
  }

  /// Supprime toutes les entrées dont le fichier n'existe plus sur le disque.
  /// Retourne le nombre d'entrées supprimées.
  Future<int> purgeOrphans({Set<String>? extensions}) async {
    final all = await _isar.localFileCaches.where().findAll();
    final toDelete = <int>[];

    for (final e in all) {
      // content:// MediaStore rows cannot be checked with File.existsSync();
      // evicting them here would drop a valid file's cache entry each scan.
      if (e.filePath.startsWith('content://')) continue;
      final extension = p.extension(e.filePath).toLowerCase();
      if (extensions != null && !extensions.contains(extension)) continue;
      // Async stat, not existsSync: a full library is tens of thousands of
      // rows, and blocking the UI isolate for each one froze the app long
      // enough for Android to kill it mid-scan.
      if (!await File(e.filePath).exists()) {
        toDelete.add(e.id);
        final key = _key(e.filePath);
        _ramCache.remove(key);
        _accessOrder.remove(key);
      }
    }

    if (toDelete.isNotEmpty) {
      await _isar.writeTxn(() => _isar.localFileCaches.deleteAll(toDelete));
    }

    return toDelete.length;
  }

  /// True when [path] is a platform (`content://`) path in one of
  /// [collections] that the latest MediaStore query did not return — the file
  /// was deleted or its volume was unmounted.
  ///
  /// A MediaStore URI looks like `content://media/external/video/media/123`, so
  /// it carries no file extension; [collections] (`video`, `audio`) is what
  /// scopes the purge to the mode being scanned. Without that scope a music
  /// scan, whose query never returns videos, would drop every video row and
  /// force a full re-analysis on the next Watch scan.
  ///
  /// Kept as a pure function so the rule is testable without opening Isar and
  /// so the engine and the cache cannot disagree about what "stale" means.
  static bool isStalePlatformPath(
    String path,
    Set<String> seen, {
    required Set<String> collections,
  }) {
    if (!path.startsWith('content://')) return false;
    if (seen.contains(path)) return false;
    return collections.any((collection) => path.contains('/$collection/'));
  }

  /// Removes cache rows for `content://` paths that the platform no longer
  /// reports.
  ///
  /// Those rows cannot be validated with `File.exists()`, so [purgeOrphans]
  /// leaves them alone — but without this a video deleted from the phone kept
  /// its cache entry, and since the cache signature never changed, the stale
  /// item was never re-analysed either. [seen] is the exact set of MediaStore
  /// paths the latest query returned: anything else is gone.
  ///
  /// [collections] scopes the purge to the mode being scanned; see
  /// [isStalePlatformPath].
  Future<int> reconcilePlatformPaths(
    Set<String> seen, {
    required Set<String> collections,
  }) async {
    final all = await _isar.localFileCaches.where().findAll();
    final toDelete = <int>[];
    for (final entry in all) {
      final stale = isStalePlatformPath(
        entry.filePath,
        seen,
        collections: collections,
      );
      if (!stale) continue;
      toDelete.add(entry.id);
      final key = _key(entry.filePath);
      _ramCache.remove(key);
      _accessOrder.remove(key);
    }
    if (toDelete.isEmpty) return 0;
    await _isar.writeTxn(() => _isar.localFileCaches.deleteAll(toDelete));
    return toDelete.length;
  }

  /// Statistiques du cache.
  Future<CacheStats> stats() async {
    final total = await _isar.localFileCaches.count();
    return CacheStats(
      diskEntries: total,
      ramEntries: _ramCache.length,
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  /// Isar's `filePath` indexes are case-insensitive; the RAM map must use the
  /// same identity or an update can miss the persisted row and insert a
  /// duplicate that the unique index then rejects.
  static String _key(String path) => path.toLowerCase();

  void _putRam(String path, LocalFileCache entry) {
    final key = _key(path);
    if (!_ramCache.containsKey(key)) {
      if (_ramCache.length >= _ramCapacity) _evictLru();
      _accessOrder.add(key);
    }
    _ramCache[key] = entry;
    _touch(key);
  }

  void _touch(String key) {
    _accessOrder.remove(key);
    _accessOrder.add(key);
  }

  void _evictLru() {
    if (_accessOrder.isEmpty) return;
    final oldest = _accessOrder.removeAt(0);
    _ramCache.remove(oldest);
  }
}

class CacheStats {
  final int diskEntries;
  final int ramEntries;

  const CacheStats({
    required this.diskEntries,
    required this.ramEntries,
  });

  @override
  String toString() =>
      'CacheStats(disk=$diskEntries, ram=$ramEntries)';
}
