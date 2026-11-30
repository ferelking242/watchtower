import 'dart:async';
import 'package:isar_community/isar.dart';
import 'package:watchtower/local_indexer/cache/file_cache.dart';
import 'package:watchtower/local_indexer/engine/pipeline/analysis_stage.dart';
import 'package:watchtower/local_indexer/models/local_file_cache.dart';
import 'package:watchtower/local_indexer/models/local_indexed_item.dart';
import 'package:watchtower/local_indexer/search/search_engine.dart';

/// Étape 3 du pipeline : Écriture batch dans Isar + mise à jour du cache.
///
/// Principes :
///   - Accumule les résultats jusqu'à [batchSize] ou [flushInterval].
///   - Écrit tout en une seule transaction Isar (coût de write divisé par N).
///   - Met à jour le [LocalSearchEngine] en mémoire après chaque flush.
///   - Gère la déduplication : si deux fichiers ont la même episodeKey,
///     l'entrée existante est enrichie d'un `duplicateId`.
class IsarWriterStage {
  final Isar _isar;
  final FileCache _cache;
  final LocalSearchEngine _searchEngine;

  final int batchSize;
  final Duration flushInterval;

  final List<AnalysisResult> _buffer = [];
  Timer? _flushTimer;
  Future<void> _flushChain = Future<void>.value();

  // Statistiques de session
  int _written = 0;
  final int _skipped = 0;
  int _duplicates = 0;

  IsarWriterStage({
    required Isar isar,
    required FileCache cache,
    required LocalSearchEngine searchEngine,
    this.batchSize = 200,
    this.flushInterval = const Duration(seconds: 3),
  })  : _isar = isar,
        _cache = cache,
        _searchEngine = searchEngine;

  // ── API publique ───────────────────────────────────────────────────────────

  /// Ajoute un résultat d'analyse au buffer.
  /// Flush automatique si le buffer atteint [batchSize].
  Future<void> add(AnalysisResult result) async {
    _buffer.add(result);
    if (_buffer.length >= batchSize) await flush();
  }

  /// Ajoute un lot de résultats et flush si nécessaire.
  Future<void> addAll(List<AnalysisResult> results) async {
    _buffer.addAll(results);
    if (_buffer.length >= batchSize) await flush();
  }

  /// Démarre le timer de flush automatique.
  void startAutoFlush() {
    _flushTimer?.cancel();
    _flushTimer = Timer.periodic(flushInterval, (_) => flush());
  }

  /// Arrête le timer et flush le buffer restant.
  Future<void> close() async {
    _flushTimer?.cancel();
    _flushTimer = null;
    await flush();
  }

  /// Force l'écriture immédiate du buffer dans Isar.
  ///
  /// Flushes are serialized: the periodic timer, the batch threshold and the
  /// live watcher can all request one at the same time, and two overlapping
  /// transactions would both read the same pre-write state and then collide on
  /// the unique `filePath` indexes.
  Future<int> flush() {
    final result = _flushChain.then((_) => _flush());
    _flushChain = result.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {},
    );
    return result;
  }

  Future<int> _flush() async {
    if (_buffer.isEmpty) return 0;

    final toWrite = List<AnalysisResult>.from(_buffer);
    _buffer.clear();

    final now = DateTime.now().millisecondsSinceEpoch;

    // ── Construire les LocalIndexedItem ────────────────────────────────────
    final newItems = <LocalIndexedItem>[];
    final cacheEntries = <LocalFileCache>[];

    // The unique filePath index is case-insensitive, so two paths that only
    // differ by case are the same row for Isar. Collapse them before building
    // auto-increment objects: two inserts with the same path abort the whole
    // scan with `Unique index violated`.
    final uniqueResults = <String, AnalysisResult>{};
    for (final result in toWrite) {
      uniqueResults[_pathKey(result.discoveredFile.path)] = result;
    }
    _duplicates += toWrite.length - uniqueResults.length;

    // Map canonique+episode → item pour la déduplication dans ce batch
    final episodeMap = <String, LocalIndexedItem>{};

    for (final r in uniqueResults.values) {
      final file = r.discoveredFile;

      final item = LocalIndexedItem()
        ..canonicalKey = r.canonicalKey
        ..title = r.title
        ..kind = r.kind
        ..season = r.season
        ..episode = r.episode
        ..chapter = r.chapter
        ..volume = r.volume
        ..part = r.part
        ..quality = r.quality
        ..codec = r.codec
        ..audioCodec = r.audioCodec
        ..language = r.language
        ..releaseGroup = r.releaseGroup
        ..artist = r.artist
        ..album = r.album
        ..durationSeconds = r.durationSeconds
        ..filePath = file.path
        ..fileSize = file.size
        ..modifiedAt = file.modifiedAt
        ..mimeType = r.mimeType
        ..rawFilename = file.basename
        ..confidence = r.confidence
        ..indexedAt = now
        ..updatedAt = now;

      // Clé de déduplication : canonique + épisode précis
      final epKey = _episodeKey(r);
      if (episodeMap.containsKey(epKey)) {
        // Doublon dans ce batch → marquer
        _duplicates++;
        // On conserve quand même toutes les versions (VF vs VOSTFR, etc.)
      } else {
        episodeMap[epKey] = item;
      }

      newItems.add(item);

      // Entrée de cache
      cacheEntries.add(
        LocalFileCache()
          ..filePath = file.path
          ..fileSize = file.size
          ..modifiedAt = file.modifiedAt
          ..cachedAt = now
          ..scanCount = 1,
      );
    }

    if (newItems.isEmpty) return 0;

    // One sequential read instead of two indexed lookups per file. Besides
    // being faster on a big batch, it keeps a database migrated from an older
    // schema from failing mid-scan with `Index not found`.
    await _cache.ensureLoaded();
    var persistedItems = await _isar.localIndexedItems.where().findAll();
    final uniquePersisted = <String, LocalIndexedItem>{};
    final duplicateItemIds = <int>[];
    for (final item in persistedItems) {
      final key = _pathKey(item.filePath);
      final existing = uniquePersisted[key];
      if (existing == null) {
        uniquePersisted[key] = item;
        continue;
      }
      if (_preferItem(item, existing)) {
        duplicateItemIds.add(existing.id);
        uniquePersisted[key] = item;
      } else {
        duplicateItemIds.add(item.id);
      }
    }
    if (duplicateItemIds.isNotEmpty) {
      await _isar.writeTxn(
        () => _isar.localIndexedItems.deleteAll(duplicateItemIds),
      );
      for (final id in duplicateItemIds) {
        _searchEngine.remove(id);
      }
      persistedItems = uniquePersisted.values.toList();
    }
    final existingByPath = {
      for (final item in uniquePersisted.values)
        _pathKey(item.filePath): item,
    };
    final existingCache = <int, LocalFileCache?>{};
    for (var i = 0; i < cacheEntries.length; i++) {
      existingCache[i] = await _cache.find(cacheEntries[i].filePath);
    }

    // ── Écriture Isar en une seule transaction ─────────────────────────────
    Future<void> writeBatch({required bool reuseExistingIds}) {
      return _isar.writeTxn(() async {
        // Preserve the stable local identity when a file is modified.  An
        // auto-increment object with a unique filePath would otherwise create a
        // second logical entry or fail on the unique index.
        for (var i = 0; i < newItems.length; i++) {
          if (reuseExistingIds) {
            final existing = existingByPath[_pathKey(newItems[i].filePath)];
            if (existing != null) {
              newItems[i].id = existing.id;
              newItems[i].duplicateIds = List<int>.from(existing.duplicateIds);
              if (existing.userLocked) {
                // The user corrected this entry by hand; keep their title, kind
                // and music tags instead of overwriting them with the raw
                // analysis.
                newItems[i]
                  ..title = existing.title
                  ..canonicalKey = existing.canonicalKey
                  ..kind = existing.kind
                  ..season = existing.season
                  ..episode = existing.episode
                  ..chapter = existing.chapter
                  ..volume = existing.volume
                  ..part = existing.part
                  ..artist = existing.artist
                  ..album = existing.album
                  ..userLocked = true;
              }
            }
            final cacheRow = existingCache[i];
            if (cacheRow != null) {
              cacheEntries[i].id = cacheRow.id;
              cacheEntries[i].scanCount = cacheRow.scanCount + 1;
            }
          }
        }

        // Upsert des items (put = insert or replace par filePath unique)
        await _isar.localIndexedItems.putAll(newItems);

        // Mettre à jour les IDs dans le cache
        for (var i = 0; i < cacheEntries.length; i++) {
          final itemId = newItems[i].id;
          cacheEntries[i].indexedItemId = itemId;
        }

        // Upsert du cache
        await _isar.localFileCaches.putAll(cacheEntries);
      });
    }

    var recovered = false;
    try {
      await writeBatch(reuseExistingIds: true);
    } on IsarError catch (error) {
      if (!_isUniqueViolation(error)) rethrow;
      // The database still contains a duplicate path that the index rejects.
      // Drop every row for this batch and insert fresh rows, then retry once.
      await _recoverUniqueViolation(newItems, cacheEntries);
      await writeBatch(reuseExistingIds: false);
      recovered = true;
    }
    _cache.rememberAll(cacheEntries);

    // ── Post-déduplication : relier les doublons ───────────────────────────
    if (recovered) {
      // The recovery deleted the old rows; linking against the stale snapshot
      // would put those deleted ids back and recreate the duplicate path.
      persistedItems = await _isar.localIndexedItems.where().findAll();
    }
    await _linkDuplicates(newItems, persistedItems);

    // ── Mettre à jour l'index de recherche en mémoire ─────────────────────
    _searchEngine.upsertAll(newItems);

    _written += newItems.length;
    return newItems.length;
  }

  /// Statistiques de la session d'écriture courante.
  WriterStats get stats => WriterStats(
        written: _written,
        skipped: _skipped,
        duplicates: _duplicates,
      );

  // ── Privé ──────────────────────────────────────────────────────────────────

  /// Mirrors Isar's case-insensitive `filePath` unique index.
  static String _pathKey(String path) => path.toLowerCase();

  static bool _preferItem(LocalIndexedItem candidate, LocalIndexedItem current) {
    final candidateTime = candidate.updatedAt ?? candidate.indexedAt;
    final currentTime = current.updatedAt ?? current.indexedAt;
    if (candidateTime != currentTime) return candidateTime > currentTime;
    return candidate.id > current.id;
  }

  static bool _isUniqueViolation(Object error) =>
      error is IsarError &&
      error.toString().toLowerCase().contains('unique');

  Future<void> _recoverUniqueViolation(
    List<LocalIndexedItem> items,
    List<LocalFileCache> cacheEntries,
  ) async {
    final paths = items.map((item) => _pathKey(item.filePath)).toSet();
    final removedItemIds = <int>[];
    await _isar.writeTxn(() async {
      final persistedItems = await _isar.localIndexedItems.where().findAll();
      final itemIds = persistedItems
          .where((item) => paths.contains(_pathKey(item.filePath)))
          .map((item) => item.id)
          .toList();
      if (itemIds.isNotEmpty) {
        removedItemIds.addAll(itemIds);
        await _isar.localIndexedItems.deleteAll(itemIds);
      }

      final persistedCache = await _isar.localFileCaches.where().findAll();
      final cacheIds = persistedCache
          .where((entry) => paths.contains(_pathKey(entry.filePath)))
          .map((entry) => entry.id)
          .toList();
      if (cacheIds.isNotEmpty) {
        await _isar.localFileCaches.deleteAll(cacheIds);
      }
    });

    for (final id in removedItemIds) {
      _searchEngine.remove(id);
    }
    _cache.forgetPaths(cacheEntries.map((entry) => entry.filePath));
    for (final item in items) {
      item.id = Isar.autoIncrement;
    }
    for (final entry in cacheEntries) {
      entry.id = Isar.autoIncrement;
    }
  }

  String _episodeKey(AnalysisResult r) {
    final parts = [r.canonicalKey];
    if (r.season != null) parts.add('s${r.season}');
    if (r.episode != null) parts.add('e${r.episode}');
    if (r.chapter != null) parts.add('c${r.chapter}');
    return parts.join('_');
  }

  /// Relie les entrées doublons entre elles via [LocalIndexedItem.duplicateIds].
  Future<void> _linkDuplicates(
    List<LocalIndexedItem> items,
    Iterable<LocalIndexedItem> persisted,
  ) async {
    // Include items already persisted in previous scans.  Linking only the
    // current batch would make duplicate/version detection order-dependent.
    final keys = items.map(_itemEpisodeKey).toSet();
    final allById = <int, LocalIndexedItem>{};
    for (final item in persisted) {
      allById[item.id] = item;
    }
    for (final item in items) {
      allById[item.id] = item;
    }
    final groups = <String, List<LocalIndexedItem>>{};
    for (final item in allById.values) {
      final key = _itemEpisodeKey(item);
      if (keys.contains(key)) (groups[key] ??= []).add(item);
    }

    // Pour les groupes avec plusieurs éléments, relier les IDs
    final toUpdate = <LocalIndexedItem>[];
    for (final group in groups.values) {
      if (group.length < 2) continue;
      final allIds = group.map((i) => i.id).toList();
      for (final item in group) {
        item.duplicateIds = allIds.where((id) => id != item.id).toList();
        toUpdate.add(item);
      }
    }

    if (toUpdate.isNotEmpty) {
      await _isar.writeTxn(() => _isar.localIndexedItems.putAll(toUpdate));
    }
  }

  String _itemEpisodeKey(LocalIndexedItem item) {
    final parts = [item.canonicalKey];
    if (item.season != null) parts.add('s${item.season}');
    if (item.episode != null) parts.add('e${item.episode}');
    if (item.chapter != null) parts.add('c${item.chapter}');
    return parts.join('_');
  }
}

class WriterStats {
  final int written;
  final int skipped;
  final int duplicates;

  const WriterStats({
    required this.written,
    required this.skipped,
    required this.duplicates,
  });

  @override
  String toString() =>
      'WriterStats(written=$written, skipped=$skipped, duplicates=$duplicates)';
}
