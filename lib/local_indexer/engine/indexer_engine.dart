import 'dart:async';
import 'dart:io' if (dart.library.js_interop) 'package:watchtower/utils/io_stub.dart';

import 'package:isar_community/isar.dart';
import 'package:watchtower/local_indexer/cache/file_cache.dart';
import 'package:watchtower/local_indexer/engine/isolate_pool.dart';
import 'package:watchtower/local_indexer/engine/pipeline/analysis_stage.dart';
import 'package:watchtower/local_indexer/engine/pipeline/discovery_stage.dart';
import 'package:watchtower/local_indexer/engine/pipeline/isar_writer_stage.dart';
import 'package:watchtower/local_indexer/engine/watcher/android_media_store.dart';
import 'package:watchtower/local_indexer/engine/watcher/ios_media_library.dart';
import 'package:watchtower/local_indexer/engine/watcher/fs_watcher.dart';
import 'package:watchtower/local_indexer/models/local_file_cache.dart';
import 'package:watchtower/local_indexer/models/local_indexed_item.dart';
import 'package:watchtower/local_indexer/search/search_engine.dart';

/// Résultat d'une requête MediaStore : les fichiers trouvés et si l'index
/// système peut être considéré comme complet pour ce mode.
class _MediaStoreQueryResult {
  final List<DiscoveredFile> files;

  /// True when MediaStore returned rows, i.e. it can be trusted as a source.
  /// It never means "this is everything": Android's media scanner skips
  /// `.nomedia` folders, sidecar files and formats it does not track.
  final bool complete;
  const _MediaStoreQueryResult(this.files, {required this.complete});
}

/// Moteur principal du Local Indexer.
///
/// Orchestre l'ensemble du pipeline :
///   1. Découverte des fichiers (DiscoveryStage)
///   2. Filtrage via cache (FileCache) — skip les fichiers inchangés
///   3. Analyse en parallèle (IsolatePool + AnalysisStage)
///   4. Normalisation + écriture batch (IsarWriterStage)
///   5. Surveillance en temps réel (FsWatcher) → mise à jour incrémentale
///
/// Principes :
///   - Premier scan complet → toutes les entrées en mémoire + Isar.
///   - Scans suivants → seuls les fichiers nouveaux/modifiés sont traités.
///   - Modifications en direct → FsWatcher déclenche une ré-analyse ciblée.
class IndexerEngine {
  final Isar _isar;
  final LocalSearchEngine searchEngine;
  final FileCache _cache;

  late DiscoveryStage _discovery;
  late final IsarWriterStage _writer;
  late final IsolatePool _pool;
  FsWatcher? _watcher;

  bool _initialized = false;
  bool _scanning = false;
  bool _cancelRequested = false;
  LocalScanMode _activeMode = LocalScanMode.videos;

  final _statusController = StreamController<IndexerStatus>.broadcast();
  final _changesController = StreamController<void>.broadcast();
  StreamSubscription? _watcherSub;

  // Statistiques courantes
  IndexerStatus _lastStatus = const IndexerStatus.idle();

  IndexerEngine({required Isar isar, required this.searchEngine})
      : _isar = isar,
        _cache = FileCache(isar);

  // ── Initialisation ──────────────────────────────────────────────────────────

  /// Initialise le moteur : pool d'isolates + chargement de l'index existant.
  Future<void> initialize() async {
    if (_initialized) return;

    // Construire le pool d'isolates pour l'analyse parallèle.
    //
    // Name analysis is pure CPU work on a small payload, so one worker per
    // logical core is enough; more workers only add context-switch overhead.
    // Clamped so a low-end phone still gets parallelism and a 16-core desktop
    // does not spawn dozens of isolates for nothing.
    final cores = Platform.numberOfProcessors;
    _pool = await IsolatePool.create(
      entryPoint: AnalysisStage.isolateEntryPoint,
      maxWorkers: (cores - 1).clamp(2, 8),
    );

    _discovery = DiscoveryStage(
      batchSize: 300,
      policy: ScanPolicy.videos(),
    );

    _writer = IsarWriterStage(
      isar: _isar,
      cache: _cache,
      searchEngine: searchEngine,
      batchSize: 200,
    );

    // Charger l'index existant depuis Isar dans le SearchEngine en mémoire
    await _loadExistingIndex();

    _initialized = true;
    _emit(const IndexerStatus.idle());
  }

  // ── Scan ────────────────────────────────────────────────────────────────────

  /// Lance un scan complet des dossiers [roots].
  ///
  /// Grâce au cache intelligent, les fichiers non modifiés sont ignorés.
  /// Seuls les nouveaux fichiers ou les fichiers modifiés sont analysés.
  ///
  /// [forceReanalyze] bypasses that cache. It is what the explicit "check all
  /// storage" action needs: a parser or grouping change must be applied to
  /// files that were indexed by an older build, and their size/mtime did not
  /// change. It costs one name analysis per file, never a file read.
  Future<IndexerStats> scan(
    List<String> roots, {
    LocalScanMode mode = LocalScanMode.videos,
    bool forceReanalyze = false,
    bool quick = false,
  }) async {
    if (!_initialized) await initialize();
    if (_scanning) return IndexerStats.empty();
    _scanning = true;
    _cancelRequested = false;
    final policy = switch (mode) {
      LocalScanMode.manga => const ScanPolicy.manga(),
      LocalScanMode.music => const ScanPolicy.music(),
      LocalScanMode.videos => ScanPolicy.videos(),
    };
    _discovery = DiscoveryStage(batchSize: 300, policy: policy);
    _activeMode = mode;

    final stopwatch = Stopwatch()..start();
    int discovered = 0, cached = 0, analyzed = 0;

    _emit(const IndexerStatus.scanning(0, 0, phase: IndexerPhase.discovering));

    try {
      _writer.startAutoFlush();
      // A database written by an older build can contain rows whose paths
      // differ only by case. Isar's unique indexes reject the next upsert, so
      // clean those rows once before the first batch reaches the writer.
      await _cache.ensureLoaded();
      if (!quick) {
        await _repairCorruptIndexedItems();
        await _repairDuplicateIndexedItems();
      }

      // ── 1. Découverte ──────────────────────────────────────────────────────
      // On Android, MediaStore est la source de vérité : le système a déjà
      // indexé chaque vidéo/audio au moment où le fichier a été créé. VLC,
      // PlayIt et consorts ne font rien d'autre — c'est ce qui leur permet de
      // lister des milliers de fichiers en quelques secondes. La marche
      // récursive du stockage partagé, elle, doit ouvrir chaque dossier et
      // stat-er chaque entrée : sur /storage/emulated/0 elle prend des
      // dizaines de minutes (Android/data, obb, caches d'applications…).
      //
      // MediaStore est donc utilisé seul quand il répond, et la marche FS ne
      // sert que de repli (permission refusée, bridge absent, desktop/iOS) ou
      // de complément pour les formats que MediaStore n'indexe pas (.cbz…).
      final mediaStore = await _queryMediaStore(mode);
      // MediaStore is the same source every fast video player reads. Walking
      // the whole device as well doubled the work and made a full scan crawl,
      // so the walk is now only the fallback for platforms/volumes where the
      // platform index returned nothing (and for manga, which it never holds).
      // A quick sync only asks the platform index for its current rows. It is
      // the "new video appeared" path: no recursive walk, no orphan probing,
      // just the handful of new/changed files.
      final walkRoots = quick
          ? const <String>[]
          : mediaStore == null || mediaStore.files.isEmpty
          ? roots
          : const <String>[];

      // Analysis and writing run *while* discovery is still walking, in
      // chunks. Collecting every path first (the previous behaviour) meant
      // nothing reached Isar until the whole device had been walked, so the
      // grid stayed empty and the progress bar looked frozen for minutes —
      // exactly the "no progressive progress" complaint.
      const chunkSize = 400;
      var pending = <DiscoveredFile>[];

      Future<void> drain({required bool force}) async {
        while (!_cancelRequested &&
            (pending.length >= chunkSize || (force && pending.isNotEmpty))) {
          final take = pending.length < chunkSize ? pending.length : chunkSize;
          final chunk = pending.sublist(0, take);
          pending = pending.sublist(take);

          // Batch cache check: one Isar query for the whole chunk instead of
          // one awaited query per file.
          final unchanged = forceReanalyze
              ? const <String>{}
              : await _cache.unchangedPaths(
                  paths: [for (final f in chunk) f.path],
                  sizes: [for (final f in chunk) f.size],
                  modifiedAts: [for (final f in chunk) f.modifiedAt],
                );

          final toAnalyze = <DiscoveredFile>[];
          for (final file in chunk) {
            if (unchanged.contains(file.path)) {
              cached++;
            } else {
              toAnalyze.add(file);
            }
          }

          if (toAnalyze.isNotEmpty) {
            final analysisResults = await _analyzeParallel(toAnalyze);
            analyzed += analysisResults.length;
            await _writer.addAll(analysisResults);
          }

          _emit(IndexerStatus.scanning(
            discovered,
            analyzed,
            processed: cached + analyzed,
            // Discovery is still running, so the total is a moving target:
            // report what is known so far rather than nothing.
            total: discovered,
            phase: IndexerPhase.analyzing,
          ));
        }
      }

      await for (final batch in _discovery.discover(
        walkRoots,
        additionalFiles: mediaStore?.files ?? const <DiscoveredFile>[],
      )) {
        if (_cancelRequested) break;
        pending.addAll(batch);
        discovered += batch.length;
        _emit(IndexerStatus.scanning(
          discovered,
          analyzed,
          processed: cached + analyzed,
          total: discovered,
          phase: IndexerPhase.discovering,
        ));
        await drain(force: false);
      }

      // ── 2 + 3 + 4. Cache, analyse parallèle, écriture batch ────────────────
      await drain(force: true);

      // Flush final
      await _writer.close();

      var orphans = 0;
      var stalePlatformRows = 0;
      var missingIndexed = 0;
      if (!_cancelRequested) {
        // A quick sync only reconciles the platform collection it queried;
        // walking the cache and stat-ing every indexed file would defeat its
        // purpose. A cancelled scan does no cleanup at all.
        if (!quick) {
          orphans = await _cache.purgeOrphans(
            extensions: policy.allowedExtensions,
          );
        }
        // content:// rows cannot be probed with File.exists(), so they are
        // reconciled against the MediaStore answer instead — scoped to the
        // collection this mode reads, otherwise a music scan would treat every
        // video as deleted.
        final collection = mode.mediaStoreCollection;
        // An empty platform answer is ambiguous: it can mean "no media" or
        // "permission denied". A quick sync has no FS walk to compensate, so
        // reconciling against an empty set would delete the whole index.
        if (mediaStore != null &&
            collection != null &&
            (mediaStore.files.isNotEmpty || !quick)) {
          stalePlatformRows = await _cache.reconcilePlatformPaths(
            mediaStore.files.map((f) => f.path).toSet(),
            collections: {collection},
          );
        }
        if (!quick) {
          missingIndexed = await _removeMissingIndexedItems(
            roots,
            extensions: policy.allowedExtensions,
            platformPaths: mediaStore?.files.map((f) => f.path).toSet(),
            platformCollections: {
              if (mode.mediaStoreCollection != null)
                mode.mediaStoreCollection!,
            },
          );
        }
      }

      stopwatch.stop();
      final stats = IndexerStats(
        discovered: discovered,
        cached: cached,
        analyzed: analyzed,
        orphansPurged: orphans + stalePlatformRows + missingIndexed,
        duration: stopwatch.elapsed,
        writerStats: _writer.stats,
      );

      _emit(IndexerStatus.done(stats));
      return stats;
    } catch (e) {
      _emit(IndexerStatus.error(e.toString()));
      rethrow;
    } finally {
      _scanning = false;
    }
  }

  // ── Surveillance temps réel ─────────────────────────────────────────────────

  /// True when the filesystem watcher is currently active.
  bool get isWatching => _watcher != null;

  /// Asks the running scan to stop at the next batch boundary. The scan still
  /// closes its writer so the rows already indexed are durable.
  void cancelScan() {
    _cancelRequested = true;
  }

  /// Emits after a live watcher event has been written to Isar.
  Stream<void> get changes => _changesController.stream;

  /// Démarre la surveillance FS sur [roots].
  ///
  /// Chaque événement (create/modify/delete) déclenche une mise à jour
  /// ciblée de l'index — sans rescanner tout le disque.
  Future<void> startWatching(
    List<String> roots, {
    LocalScanMode mode = LocalScanMode.videos,
  }) async {
    if (!_initialized) await initialize();
    await stopWatching();

    final watcher = FsWatcher(
      roots,
      mode: mode,
    );
    _watcher = watcher;
    await watcher.start();

    _watcherSub = watcher.events.listen(
      _handleFsEvent,
      onError: (e) => _emit(IndexerStatus.error('Watcher error: $e')),
    );
  }

  /// Arrête la surveillance FS.
  Future<void> stopWatching() async {
    await _watcherSub?.cancel();
    _watcherSub = null;
    await _watcher?.dispose();
    _watcher = null;
  }

  // ── Nettoyage ───────────────────────────────────────────────────────────────

  Future<void> dispose() async {
    await stopWatching();
    if (_initialized) await _pool.dispose();
    await _statusController.close();
    await _changesController.close();
  }

  // ── Stream d'état ───────────────────────────────────────────────────────────

  /// Stream des mises à jour de statut (scanning, done, error, idle).
  Stream<IndexerStatus> get status => _statusController.stream;

  IndexerStatus get currentStatus => _lastStatus;

  // ── Internals ───────────────────────────────────────────────────────────────

  /// Removes rows whose native offsets came from an older layout.
  ///
  /// Isar does not throw when a property moved: it reads the neighbouring
  /// bytes, so seasons become huge negatives and timestamps become pointers.
  /// Those rows are unusable; deleting them (and the cache entries that made
  /// the next scan skip the files) forces a clean re-analysis.
  Future<void> _repairCorruptIndexedItems() async {
    final items = await _isar.localIndexedItems.where().findAll();
    final corruptIds = [
      for (final item in items)
        if (_isCorruptIndexedItem(item)) item.id,
    ];
    if (corruptIds.isEmpty) return;
    await _isar.writeTxn(() async {
      await _isar.localIndexedItems.deleteAll(corruptIds);
      await _isar.localFileCaches.clear();
    });
    _cache.clear();
    for (final id in corruptIds) {
      searchEngine.remove(id);
    }
  }

  static bool _isCorruptIndexedItem(LocalIndexedItem item) {
    final now = DateTime.now().millisecondsSinceEpoch;
    bool badTimestamp(int value) {
      if (value == 0) return false; // unknown, not necessarily corrupt
      final millis = value.abs() < 100000000000 ? value * 1000 : value;
      return millis < 946684800000 || millis > now + 86400000;
    }

    bool badOptional(int? value, int max) =>
        value != null && (value < 0 || value > max);

    return item.fileSize < 0 ||
        badTimestamp(item.modifiedAt) ||
        badTimestamp(item.indexedAt) ||
        (item.updatedAt != null && badTimestamp(item.updatedAt!)) ||
        RegExp(r'\d{10,}').hasMatch(item.episodeKey) ||
        badOptional(item.season, 1000) ||
        badOptional(item.episode, 100000) ||
        badOptional(item.chapter, 1000000) ||
        badOptional(item.volume, 10000) ||
        badOptional(item.part, 10000) ||
        (item.durationSeconds != null &&
            (item.durationSeconds! < 0 || item.durationSeconds! > 604800));
  }

  Future<void> _repairDuplicateIndexedItems() async {
    final items = await _isar.localIndexedItems.where().findAll();
    final unique = <String, LocalIndexedItem>{};
    final duplicateIds = <int>[];
    for (final item in items) {
      final key = item.filePath.toLowerCase();
      final existing = unique[key];
      if (existing == null) {
        unique[key] = item;
        continue;
      }
      final itemTime = item.updatedAt ?? item.indexedAt;
      final existingTime = existing.updatedAt ?? existing.indexedAt;
      if (itemTime > existingTime ||
          (itemTime == existingTime && item.id > existing.id)) {
        duplicateIds.add(existing.id);
        unique[key] = item;
      } else {
        duplicateIds.add(item.id);
      }
    }
    if (duplicateIds.isEmpty) return;
    await _isar.writeTxn(
      () => _isar.localIndexedItems.deleteAll(duplicateIds),
    );
    for (final id in duplicateIds) {
      searchEngine.remove(id);
    }
  }

  Future<void> _loadExistingIndex() async {
    // Charger par pages pour éviter de tout charger en RAM d'un coup
    const pageSize = 1000;
    int offset = 0;

    while (true) {
      final page = await _isar.localIndexedItems
          .where()
          .offset(offset)
          .limit(pageSize)
          .findAll();

      if (page.isEmpty) break;
      searchEngine.upsertAll(page);
      offset += page.length;
      if (page.length < pageSize) break;
    }
  }

  Future<List<AnalysisResult>> _analyzeParallel(
      List<DiscoveredFile> files) async {
    // Pour les petits lots, rester en process (évite la sérialisation)
    if (files.length <= 20 || _pool.workerCount == 0) {
      return files.map(AnalysisStage.analyzeSync).toList();
    }

    // Distribuer sur le pool d'isolates
    final futures = files.map((file) => _pool.submit<Map<String, dynamic>>({
          'path': file.path,
          'size': file.size,
          'modifiedAt': file.modifiedAt,
          'extension': file.extension,
          'analysisName': file.analysisName,
          'tagTitle': file.tagTitle,
          'tagArtist': file.tagArtist,
          'tagAlbum': file.tagAlbum,
        }));

    final maps = await Future.wait(futures);
    return [
      for (var i = 0; i < files.length; i++)
        AnalysisStage.fromMap(maps[i], files[i]),
    ];
  }

  Future<void> _handleFsEvent(FsEvent event) async {
    switch (event.type) {
      case FsEventType.created:
      case FsEventType.modified:
        await _reindexFile(event.path);

      case FsEventType.deleted:
        await _removeFile(event.path);

      case FsEventType.moved:
        await _removeFile(event.path);
        if (event.destPath != null) await _reindexFile(event.destPath!);
    }
  }

  Future<void> _reindexFile(String path) async {
    final file = File(path);
    if (!file.existsSync()) return;

    late final FileStat stat;
    try {
      stat = file.statSync();
    } catch (_) {
      return;
    }
    final discovered = DiscoveredFile(
      path: path,
      size: stat.size,
      modifiedAt: stat.modified.millisecondsSinceEpoch,
      extension: _ext(path),
      analysisName: _activeMode == LocalScanMode.manga &&
              (DiscoveryStage.mangaPageExtensions.contains(_ext(path)) ||
                  DiscoveryStage.mangaArchiveExtensions.contains(_ext(path)))
          ? DiscoveryStage.mangaAnalysisName(path)
          : null,
    );
    if (_activeMode == LocalScanMode.manga &&
        DiscoveryStage.mangaPageExtensions.contains(_ext(path)) &&
        !DiscoveryStage.isLikelyMangaPath(path)) {
      return;
    }
    // The same quality gate the full scan applies, so a file dropped by the
    // scan is not silently re-added by the live watcher.
    final activePolicy = switch (_activeMode) {
      LocalScanMode.manga => const ScanPolicy.manga(),
      LocalScanMode.music => const ScanPolicy.music(),
      LocalScanMode.videos => ScanPolicy.videos(),
    };
    if (stat.size < activePolicy.minimumFileSize ||
        activePolicy.rejectsName(discovered.basename)) {
      return;
    }

    final result = AnalysisStage.analyzeSync(discovered);
    await _writer.add(result);
    await _writer.flush();
    _emitChange();
  }

  Future<void> _removeFile(String path) async {
    // Supprimer de l'index Isar
    await _isar.writeTxn(() async {
      // A filter scan has no index dependency; delete events are rare, and a
      // database migrated from an older schema used to throw `Index not found`
      // here and abort the live update.
      final item = await _isar.localIndexedItems
          .filter()
          .filePathEqualTo(path, caseSensitive: false)
          .findFirst();
      if (item != null) {
        await _isar.localIndexedItems.delete(item.id);
        searchEngine.remove(item.id);
      }
    });
    await _cache.evict(path);
    _emitChange();
  }

  /// Drops index rows whose file no longer exists.
  ///
  /// [platformPaths] is the set of `content://` paths the latest MediaStore
  /// query returned. Those rows cannot be probed with `File.exists()`, so
  /// without it a video deleted from the phone stayed in the library forever
  /// as a ghost card. `null` means MediaStore was not consulted this run, so
  /// platform rows are left untouched.
  Future<int> _removeMissingIndexedItems(
    List<String> roots, {
    required Set<String> extensions,
    Set<String>? platformPaths,
    Set<String> platformCollections = const {},
  }) async {
    final items = await _isar.localIndexedItems.where().findAll();
    final normalizedRoots = roots.map(_normalizeRoot).toList();
    final candidates = <LocalIndexedItem>[];
    for (final item in items) {
      // MediaStore entries can be content:// URIs (Android 10+); File() can
      // never resolve those, so reconcile them against the query result
      // instead of the filesystem.
      if (item.filePath.startsWith('content://')) {
        if (platformPaths != null &&
            FileCache.isStalePlatformPath(
              item.filePath,
              platformPaths,
              collections: platformCollections,
            )) {
          candidates.add(item);
        }
        continue;
      }
      final path = _normalizeRoot(item.filePath);
      final belongsToScan = normalizedRoots.any(
        (root) => path == root || path.startsWith('$root/'),
      );
      if (belongsToScan && extensions.contains(_ext(item.filePath))) {
        candidates.add(item);
      }
    }
    if (candidates.isEmpty) return 0;

    // Probe the filesystem in small concurrent batches: a sequential
    // `await exists()` per indexed item made the tail of every scan wait on
    // one stat syscall at a time, while a synchronous `existsSync` blocked the
    // UI isolate for the whole library.
    final missing = <LocalIndexedItem>[];
    const probeBatch = 32;
    for (var start = 0; start < candidates.length; start += probeBatch) {
      final next = start + probeBatch;
      final end = next < candidates.length ? next : candidates.length;
      final slice = candidates.sublist(start, end);
      // Each future resolves to "this row must be removed": a stale platform
      // row always goes, a real file only when the stat says it is gone.
      final results = await Future.wait([
        for (final item in slice) isMissingPath(item.filePath),
      ]);
      for (var i = 0; i < slice.length; i++) {
        if (results[i]) missing.add(slice[i]);
      }
    }
    if (missing.isEmpty) return 0;

    await _isar.writeTxn(() async {
      await _isar.localIndexedItems.deleteAll(missing.map((item) => item.id).toList());
    });
    for (final item in missing) {
      searchEngine.remove(item.id);
    }
    return missing.length;
  }

  /// Whether [path] no longer points to an indexed file.
  ///
  /// A `content://` row comes from a MediaStore query that no longer contains
  /// it, so it is stale by definition; a real path is missing only when the
  /// stat fails.
  static Future<bool> isMissingPath(String path) async {
    if (path.startsWith('content://')) return true;
    return !await File(path).exists();
  }

  String _normalizeRoot(String value) =>
      value.replaceAll('\\', '/').replaceFirst(RegExp(r'/$'), '');

  String _ext(String path) {
    final i = path.lastIndexOf('.');
    return i >= 0 ? path.substring(i).toLowerCase() : '';
  }

  /// Extension of a MediaStore entry.
  ///
  /// Android 10+ hides the absolute path, so [MediaStoreEntry.path] is a
  /// `content://` URI ending in the numeric row id and [_ext] returns `''`.
  /// The discovery stage drops every file whose extension is not in the
  /// allow-list, so such entries were silently discarded and the scan found
  /// nothing. [AndroidMediaStore.extensionOf] resolves the real extension from
  /// the display name or MIME type instead.
  String _mediaStoreExtension(MediaStoreEntry entry) =>
      AndroidMediaStore.extensionOf(entry);

  /// Interroge MediaStore pour [mode].
  ///
  /// Retourne `null` quand MediaStore n'est pas exploitable (plateforme non
  /// Android, bridge absent, permission refusée) : l'appelant retombe alors
  /// sur la marche FS. [complete] indique si l'index système couvre tout ce que
  /// le mode recherche ; sinon la marche FS vient en complément.
  ///
  /// Les filtres (taille, durée, nom, extension) sont appliqués par
  /// [DiscoveryStage], pas ici : une seule règle pour les deux sources.
  Future<_MediaStoreQueryResult?> _queryMediaStore(LocalScanMode mode) async {
    // Both platforms expose their media through a system index rather than a
    // walkable tree: MediaStore on Android, Photos + the iPod library on iOS.
    final entries = await _platformMediaRows(mode);
    if (entries == null) return null;
    try {
      final files = entries
          .map((entry) => DiscoveredFile(
                path: entry.path,
                size: entry.size,
                modifiedAt: entry.modifiedAt,
                extension: _mediaStoreExtension(entry),
                // Android 10+ may expose the file as a content:// URI whose
                // last path segment is the numeric MediaStore id. Analysing
                // that would title every entry "1234", so the real filename
                // stands in for the path — but only there: for a real path the
                // full path still drives the /Anime/ folder classification.
                analysisName: entry.path.startsWith('content://')
                    ? entry.displayName
                    : null,
                durationMs: entry.duration,
                tagTitle: entry.title,
                tagArtist: entry.artist,
                tagAlbum: entry.album,
              ))
          .toList();
      return _MediaStoreQueryResult(
        files,
        // An empty answer is ambiguous: it can mean "no media on the device"
        // or "the media permission was denied and MediaStore silently
        // returned nothing". Treating it as complete would show an empty
        // library with no fallback, so the FS walk still runs in that case.
        complete: mode != LocalScanMode.manga && files.isNotEmpty,
      );
    } on MediaStoreException {
      // Permission refusée ou bridge indisponible : repli sur la marche FS.
      return null;
    }
  }

  /// Media rows from the platform index, or `null` when there is none to ask.
  ///
  /// Returns an empty list when the platform is supported but holds no media,
  /// which the caller treats as "fall back to the filesystem walk".
  Future<List<MediaStoreEntry>?> _platformMediaRows(LocalScanMode mode) async {
    if (AndroidMediaStore.isAvailable) {
      // MediaStore n'indexe ni les archives manga ni les pages d'un dossier :
      // la marche FS reste la seule source pour ce mode.
      if (mode == LocalScanMode.manga) return const <MediaStoreEntry>[];
      return mode == LocalScanMode.music
          ? AndroidMediaStore.queryAudio()
          : AndroidMediaStore.queryVideos();
    }
    if (IosMediaLibrary.isAvailable) {
      if (mode == LocalScanMode.manga) return const <MediaStoreEntry>[];
      return mode == LocalScanMode.music
          ? IosMediaLibrary.queryAudio()
          : IosMediaLibrary.queryVideos();
    }
    return null;
  }

  void _emit(IndexerStatus status) {
    _lastStatus = status;
    if (!_statusController.isClosed) _statusController.add(status);
  }

  void _emitChange() {
    if (!_changesController.isClosed) _changesController.add(null);
  }
}

// ── Statuts ────────────────────────────────────────────────────────────────────

enum IndexerStatusType { idle, scanning, done, error }

/// Which half of the scan is currently running.
///
/// The pipeline is two-phase now: it first walks the storage to collect every
/// candidate file, then analyses them. Discovery has no reliable denominator
/// (it is still counting), while analysis does — hence the distinction, so the
/// UI can show a spinner then a real percentage.
enum IndexerPhase { idle, discovering, analyzing }

class IndexerStatus {
  final IndexerStatusType type;
  final int? discovered;
  final int? analyzed;
  final String? errorMessage;
  final IndexerStats? stats;
  final IndexerPhase phase;

  /// Files already handled in the analysis phase (indexed + served from cache).
  final int processed;

  /// Total files the analysis phase must process. 0 while discovering.
  final int total;

  const IndexerStatus._({
    required this.type,
    this.discovered,
    this.analyzed,
    this.errorMessage,
    this.stats,
    this.phase = IndexerPhase.idle,
    this.processed = 0,
    this.total = 0,
  });

  const IndexerStatus.idle() : this._(type: IndexerStatusType.idle);

  const IndexerStatus.scanning(
    int discovered,
    int analyzed, {
    int processed = 0,
    int total = 0,
    IndexerPhase phase = IndexerPhase.analyzing,
  }) : this._(
          type: IndexerStatusType.scanning,
          discovered: discovered,
          analyzed: analyzed,
          processed: processed,
          total: total,
          phase: phase,
        );

  const IndexerStatus.done(IndexerStats stats)
      : this._(type: IndexerStatusType.done, stats: stats);

  const IndexerStatus.error(String message)
      : this._(type: IndexerStatusType.error, errorMessage: message);

  bool get isScanning => type == IndexerStatusType.scanning;
  bool get isDone => type == IndexerStatusType.done;
  bool get isError => type == IndexerStatusType.error;
  bool get isIdle => type == IndexerStatusType.idle;

  bool get isDiscovering => isScanning && phase == IndexerPhase.discovering;
  bool get isAnalyzing => isScanning && phase == IndexerPhase.analyzing;

  /// Analysis progress in the range 0..1, or null while it is still unknown
  /// (discovery, or a total of zero).
  double? get progress {
    if (!isAnalyzing || total <= 0) return null;
    return (processed / total).clamp(0.0, 1.0).toDouble();
  }
}

// ── Statistiques ──────────────────────────────────────────────────────────────

class IndexerStats {
  final int discovered;
  final int cached;
  final int analyzed;
  final int orphansPurged;
  final Duration duration;
  final WriterStats writerStats;

  const IndexerStats({
    required this.discovered,
    required this.cached,
    required this.analyzed,
    required this.orphansPurged,
    required this.duration,
    required this.writerStats,
  });

  factory IndexerStats.empty() => IndexerStats(
        discovered: 0,
        cached: 0,
        analyzed: 0,
        orphansPurged: 0,
        duration: Duration.zero,
        writerStats: const WriterStats(written: 0, skipped: 0, duplicates: 0),
      );

  @override
  String toString() =>
      'IndexerStats('
      'discovered=$discovered, '
      'cached=$cached, '
      'analyzed=$analyzed, '
      'orphans=$orphansPurged, '
      'duration=${duration.inMilliseconds}ms, '
      'writer=$writerStats'
      ')';
}
