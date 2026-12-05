import 'dart:io'
    if (dart.library.js_interop) 'package:watchtower/utils/io_stub.dart';
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:isar_community/isar.dart';
import 'package:path/path.dart' as p;
import 'package:watchtower/eval/model/m_manga.dart';
import 'package:watchtower/l10n/generated/app_localizations.dart';
import 'package:watchtower/local_indexer/engine/pipeline/discovery_stage.dart';
import 'package:watchtower/main.dart';
import 'package:watchtower/models/chapter.dart';
import 'package:watchtower/models/download.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/models/source.dart';
import 'package:watchtower/modules/library/services/local_provider_reassignment.dart';
import 'package:watchtower/modules/mass_migration/services/mass_migration_service.dart';
import 'package:watchtower/modules/widgets/custom_extended_image_provider.dart';
import 'package:watchtower/providers/storage_provider.dart';
import 'package:watchtower/services/cache_storage_manager.dart';
import 'package:watchtower/services/download_manager/media_file_name.dart';
import 'package:watchtower/services/download_series_metadata.dart';
import 'package:watchtower/services/get_detail.dart';
import 'package:watchtower/services/search_.dart';
import 'package:watchtower/services/video_cover_extractor.dart';
import 'package:watchtower/utils/chapter_label.dart';
import 'package:watchtower/utils/extensions/string_extensions.dart';
import 'package:watchtower/utils/ref_bridge.dart';
import 'package:watchtower/utils/intelligent_search.dart';
import 'package:watchtower/utils/log/logger.dart';
import 'package:watchtower/utils/utils.dart';

typedef MaintenanceProgress = void Function(int done, int total);

class ReindexResult {
  const ReindexResult({
    required this.fixed,
    required this.total,
    this.removed = 0,
    this.added = 0,
  });

  final int fixed;
  final int total;

  /// Downloaded rows whose file disappeared from disk.
  final int removed;

  /// Files found on disk that had no completed Download row yet.
  final int added;
}

class _FoundFile {
  const _FoundFile(this.path, this.sizeKb, this.seriesDir);
  final String path;
  final int sizeKb;
  final Directory seriesDir;
}

/// Reconciles the Download table with what is actually on disk.
///
/// A row whose file exists becomes complete; a row whose file disappeared is
/// marked incomplete so "downloaded only" stops lying; a chapter with a file
/// but no row gets one. [itemType] limits the scan to the library the user is
/// looking at (Watch stays on Watch, Manga stays on Manga).
Future<ReindexResult> reindexDownloads({
  MaintenanceProgress? onProgress,
  ItemType? itemType,
}) async {
  final storageProvider = StorageProvider();
  final allDownloads = await isar.downloads.where().findAll();
  _loadDownloadLinks(allDownloads);
  final downloads = allDownloads
      .where((download) => _matchesType(download, itemType))
      .toList();
  final total = downloads.length;
  var done = 0;
  var fixed = 0;
  var removed = 0;
  onProgress?.call(0, total);

  for (final dl in downloads) {
    done++;
    dl.chapter.loadSync();
    final chapter = dl.chapter.value;
    if (chapter == null) {
      onProgress?.call(done, total);
      continue;
    }
    chapter.manga.loadSync();
    final manga = chapter.manga.value;
    if (manga == null) {
      onProgress?.call(done, total);
      continue;
    }

    final found = await _locateChapterFile(
      chapter,
      manga,
      quality: dl.quality,
      storage: storageProvider,
    );

    if (found != null) {
      if (dl.isDownload != true) fixed++;
      await _repairSeries(manga, dl, found.seriesDir);
      await isar.writeTxn(() async {
        final record = await isar.downloads.get(dl.id!);
        if (record == null) return;
        record
          ..isDownload = true
          ..isStartDownload = false
          ..failed = 0
          ..filePath = found.path;
        if (found.sizeKb > 0) {
          record
            ..succeeded = found.sizeKb
            ..total = found.sizeKb;
        }
        await isar.downloads.put(record);
      });
    } else if (dl.isDownload == true) {
      removed++;
      await isar.writeTxn(() async {
        final record = await isar.downloads.get(dl.id!);
        if (record == null) return;
        record
          ..isDownload = false
          ..isStartDownload = false
          ..filePath = null
          ..status = 'queued';
        await isar.downloads.put(record);
      });
    }
    onProgress?.call(done, total);
  }

  final added = await _discoverFilesWithoutRows(
    itemType,
    storageProvider,
    onProgress,
  );
  return ReindexResult(
    fixed: fixed,
    total: total,
    removed: removed,
    added: added,
  );
}

class ExtensionRelinkResult {
  const ExtensionRelinkResult({
    required this.added,
    required this.linked,
    required this.reindex,
  });

  /// Local entries created from folders that had no library row.
  final int added;

  /// Local entries matched to an installed extension and converted back to a
  /// provider-backed entry.
  final int linked;

  final ReindexResult reindex;
}

/// Rebuilds the library from the download folder using the extensions.
///
/// 1. Imports any series folder that has no library row yet.
/// 2. For each local entry, finds the extension that owns its folder, searches
///    the exact series name and converts the entry to that provider entry while
///    keeping the downloaded files attached.
/// 3. Reconciles the Download table with the files on disk.
Future<ExtensionRelinkResult> reindexDownloadsFromExtensions({
  required WidgetRef ref,
  MaintenanceProgress? onProgress,
  ItemType? itemType,
}) async {
  final added = await addDownloadedToLibrary(
    onProgress: onProgress,
    itemType: itemType,
  );
  final linked = await linkLocalDownloadsToExtensions(
    ref: ref,
    onProgress: onProgress,
    itemType: itemType,
  );
  final reindex = await reindexDownloads(
    onProgress: onProgress,
    itemType: itemType,
  );
  return ExtensionRelinkResult(
    added: added,
    linked: linked,
    reindex: reindex,
  );
}

/// Converts downloaded local entries to provider-backed entries when their
/// folder belongs to an installed extension and the extension has an exact
/// title match. Returns how many entries were linked.
Future<int> linkLocalDownloadsToExtensions({
  required WidgetRef ref,
  MaintenanceProgress? onProgress,
  ItemType? itemType,
}) async {
  final mangas = itemType == null
      ? await isar.mangas
            .filter()
            .favoriteEqualTo(true)
            .isLocalArchiveEqualTo(true)
            .findAll()
      : await isar.mangas
            .filter()
            .favoriteEqualTo(true)
            .isLocalArchiveEqualTo(true)
            .itemTypeEqualTo(itemType)
            .findAll();
  final total = mangas.length;
  var done = 0;
  var linked = 0;
  onProgress?.call(0, total);

  for (final manga in mangas) {
    done++;
    onProgress?.call(done, total);
    if (manga.id == null) continue;
    final folderPath = await _seriesFolderPath(manga);
    if (folderPath == null || folderPath.isEmpty) continue;
    final folder = Directory(folderPath);
    if (!await folder.exists()) continue;

    final source = _sourceForDownloadFolder(folder, manga.itemType);
    if (source == null) continue;
    final metadata = await readSeriesMetadata(folderPath);
    final title = (metadata?.name ?? '').trim().isNotEmpty
        ? metadata!.name!.trim()
        : p.basename(folderPath);
    if (title.isEmpty || title == 'download') continue;

    final candidate = await _findExactExtensionEntry(
      ref: ref,
      source: source,
      title: title,
    );
    if (candidate == null) continue;

    MManga? preview;
    try {
      preview = await ref.read(
        getDetailProvider(url: candidate.link!, source: source).future,
      );
    } catch (_) {
      preview = null;
    }

    final result = await reassignLocalItemToSource(
      ref: widgetRefBridge(ref),
      manga: manga,
      destination: source,
      selectedCandidate: candidate,
      destinationPreview: preview,
    );
    if (result.success) linked++;
  }
  return linked;
}

/// The installed source that owns [folder], based on the downloader layout
/// `download/<source> (<lang>)/<series>`. Returns null for folders outside a
/// known source directory.
Source? _sourceForDownloadFolder(Directory folder, ItemType itemType) {
  final parent = p.basename(p.dirname(folder.path)).toLowerCase();
  if (parent.isEmpty || parent == 'download') return null;
  for (final source in localReassignmentSources(itemType)) {
    final name = (source.name ?? '').trim().toLowerCase();
    if (name.isEmpty) continue;
    final lang = (source.lang ?? '').trim();
    final expected = {
      name,
      if (lang.isNotEmpty) '$name (${lang.toLowerCase()})',
      if (lang.isNotEmpty) '$name (${lang.toUpperCase()})',
    };
    if (expected.contains(parent)) return source;
  }
  return null;
}

/// Searches [source] for an entry whose normalized title equals [title].
/// Approximate matches are deliberately rejected: a wrong relink would merge
/// two different series and move the downloaded files into the wrong folder.
Future<MManga?> _findExactExtensionEntry({
  required WidgetRef ref,
  required Source source,
  required String title,
}) async {
  final target = normalizeTitle(title);
  if (target.isEmpty) return null;
  for (final query in buildMassMigrationQueriesForTitle(title)) {
    try {
      final pages = await ref.read(
        searchProvider(
          source: source,
          page: 1,
          query: query,
          filterList: const [],
        ).future,
      );
      for (final candidate in pages?.list ?? const <MManga>[]) {
        if ((candidate.link ?? '').trim().isEmpty) continue;
        if (normalizeTitle(candidate.name ?? '') == target) return candidate;
      }
    } catch (_) {
      // One failed query should not abort the whole reindex.
    }
  }
  return null;
}

/// Adds to the library every series present in `watchtower/download` but not
/// yet a favourite. [itemType] keeps a Watch run from importing manga folders.
///
/// Series are detected at folder level, not file level: a manga chapter is a
/// folder of images and a season is a folder of videos, so scanning only
/// recognised files silently found Watch and missed Manga/Novel.
Future<int> addDownloadedToLibrary({
  MaintenanceProgress? onProgress,
  ItemType? itemType,
}) async {
  AppLogger.log(
    'addDownloadedToLibrary: start itemType=$itemType',
    tag: kLogTagMaint,
  );
  var added = await _promoteDownloadedRecords(
    itemType,
    onProgress: onProgress,
  );

  final root = await _downloadRoot();
  if (root == null || !await root.exists()) {
    AppLogger.log(
      'addDownloadedToLibrary: download folder missing (root=$root)',
      logLevel: LogLevel.warning,
      tag: kLogTagMaint,
    );
    return added;
  }

  final tracked = <String>[];
  for (final dl in await isar.downloads.where().findAll()) {
    final path = dl.filePath;
    if (path != null && path.isNotEmpty) tracked.add(p.normalize(path));
  }

  // Include provider-backed rows too: a local series linked to an extension
  // now has `isLocalArchive == false` but still owns its folder on disk. It
  // must be in this map or the next import run would create a second local row
  // for the same folder.
  final existing = await isar.mangas.where().findAll();
  final existingByLink = {
    for (final m in existing)
      if ((m.link ?? '').trim().isNotEmpty) p.normalize(m.link!): m,
  };
  // A series linked to an extension stores the provider URL in `link`, so its
  // local folder is only findable through the same source/lang/name layout the
  // downloader uses. Without this, the next "add missing downloads" run would
  // import the same folder a second time as a local duplicate.
  final storage = StorageProvider();
  final existingByFolder = <String, Manga>{};
  for (final manga in existing) {
    final dir = await storage.getMangaMainDirectoryFor(manga);
    if (dir != null) existingByFolder[p.normalize(dir.path)] = manga;
  }

  final folders = await _collectSeriesFolders(
    root,
    onScan: (scanned) => onProgress?.call(scanned, 0),
  );
  final total = folders.length;
  AppLogger.log(
    'addDownloadedToLibrary: found $total series folder(s), promoted=$added',
    tag: kLogTagMaint,
  );
  onProgress?.call(0, total);

  var processed = 0;
  for (final folder in folders) {
    processed++;
    onProgress?.call(processed, total);

    final folderPath = p.normalize(folder.path);
    final alreadyImported =
        existingByLink[folderPath] ?? existingByFolder[folderPath];
    if (alreadyImported != null) {
      // The series is already in the library: repair its cover/origin instead
      // of leaving the old white card behind.
      await _repairLocalSeries(alreadyImported, folderPath);
      continue;
    }
    // A Download row already points inside this folder: the original source
    // entry exists (or was promoted above), so a local duplicate would only
    // split the series in two.
    if (tracked.any((path) => _isInside(path, folderPath))) continue;

    final files = await _seriesFiles(folder);
    final chapterDirs = await _imageChapterDirs(folder);
    final type = _classifyFolder(files, chapterDirs);
    if (type == null || (itemType != null && type != itemType)) continue;

    final metadata = await readSeriesMetadata(folderPath);
    final title = (metadata?.name ?? '').trim().isNotEmpty
        ? metadata!.name!.trim()
        : p.basename(folderPath);
    if (title.isEmpty || title == 'download') continue;

    final now = DateTime.now().millisecondsSinceEpoch;
    final manga = Manga(
      favorite: true,
      source: 'local',
      author: '',
      artist: '',
      genre: [],
      imageUrl: '',
      lang: '',
      link: folderPath,
      name: title,
      status: Status.unknown,
      description: '',
      isLocalArchive: true,
      itemType: type,
      dateAdded: now,
      lastUpdate: now,
      sourceId: null,
    );
    metadata?.applyTo(manga, keepLink: true);
    if ((manga.imageUrl ?? '').isEmpty) {
      manga.imageUrl = await _posterForFolder(folderPath);
    }
    final coverBytes = await _seriesCoverBytes(
      manga,
      folderPath: folderPath,
      metadata: metadata,
    );
    if (coverBytes != null) manga.customCoverImage = coverBytes;

    try {
      final chapters = <Chapter>[];
      for (final dir in chapterDirs) {
        chapters.add(
          Chapter(
            mangaId: 0,
            name: p.basename(dir.path),
            url: '',
            archivePath: dir.path,
            downloadSize: '${await _countImages(dir)}',
          ),
        );
      }
      for (final file in files) {
        chapters.add(
          Chapter(
            mangaId: 0,
            name: p.basenameWithoutExtension(file.path),
            url: '',
            archivePath: file.path,
            downloadSize: '${await _fileSizeKb(file)}',
          ),
        );
      }
      if (chapters.isEmpty) continue;

      await isar.writeTxn(() async {
        final id = await isar.mangas.put(manga);
        for (final chapter in chapters) {
          chapter.mangaId = id;
          chapter.manga.value = manga;
        }
        await isar.chapters.putAll(chapters);
      });
      added++;
      // Always rewrite: an older sidecar only had the remote URL, and this
      // pass adds the embedded cover bytes plus the full origin metadata.
      await writeSeriesMetadata(
        manga,
        folderPath: folderPath,
        coverBytes: coverBytes,
      );
    } catch (e, stackTrace) {
      AppLogger.log(
        'addDownloadedToLibrary: failed folder $folderPath',
        logLevel: LogLevel.warning,
        tag: kLogTagMaint,
        error: e,
        stackTrace: stackTrace,
      );
    }
  }
  AppLogger.log(
    'addDownloadedToLibrary: done added=$added processed=$processed/$total',
    tag: kLogTagMaint,
  );
  return added;
}

/// A series folder contains either media files directly (episodes, archives,
/// novels) or chapter folders full of images. Walking stops at the first
/// folder that matches, so a chapter folder is never imported as a series.
Future<List<Directory>> _collectSeriesFolders(
  Directory root, {
  void Function(int scanned)? onScan,
}) async {
  final result = <Directory>[];
  var scanned = 0;

  Future<void> walk(Directory dir, int depth) async {
    if (depth > 4) return;
    scanned++;
    onScan?.call(scanned);
    final List<FileSystemEntity> children;
    try {
      children = await dir.list(followLinks: false).toList();
    } catch (_) {
      return;
    }
    final dirs = children
        .whereType<Directory>()
        .where((d) => !p.basename(d.path).startsWith('.'))
        .toList();
    final files = children.whereType<File>().toList();
    final hasMedia = files.any(
      (f) => _kImportExtensions.contains(p.extension(f.path).toLowerCase()),
    );
    var hasImageChapter = false;
    for (final child in dirs) {
      if (await _directoryHasImages(child)) {
        hasImageChapter = true;
        break;
      }
    }
    if ((hasMedia || hasImageChapter) && dir.path != root.path) {
      result.add(dir);
      return;
    }
    for (final child in dirs) {
      await walk(child, depth + 1);
    }
  }

  await walk(root, 0);
  AppLogger.log(
    'collectSeriesFolders: scanned=$scanned found=${result.length}',
    tag: kLogTagMaint,
  );
  return result;
}

Future<bool> _directoryHasImages(Directory dir) async {
  try {
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is File && _isImagePath(entity.path)) return true;
    }
  } catch (_) {}
  return false;
}

Future<int> _countImages(Directory dir) async {
  var count = 0;
  try {
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is File && _isImagePath(entity.path)) count++;
    }
  } catch (_) {}
  return count;
}

Future<List<Directory>> _imageChapterDirs(Directory folder) async {
  final result = <Directory>[];
  try {
    await for (final entity in folder.list(followLinks: false)) {
      if (entity is Directory &&
          !p.basename(entity.path).startsWith('.') &&
          await _directoryHasImages(entity)) {
        result.add(entity);
      }
    }
  } catch (_) {}
  result.sort((a, b) => a.path.compareTo(b.path));
  return result;
}

Future<List<File>> _seriesFiles(Directory folder) async {
  final result = <File>[];
  try {
    await for (final entity in folder.list(followLinks: false)) {
      if (entity is File &&
          _kImportExtensions.contains(p.extension(entity.path).toLowerCase())) {
        result.add(entity);
      }
    }
  } catch (_) {}
  result.sort((a, b) => a.path.compareTo(b.path));
  return result;
}

ItemType? _classifyFolder(List<File> files, List<Directory> imageChapters) {
  if (files.any(
    (f) => DiscoveryStage.videoExtensions.contains(
      p.extension(f.path).toLowerCase(),
    ),
  )) {
    return ItemType.anime;
  }
  if (files.any(
    (f) => DiscoveryStage.novelExtensions.contains(
      p.extension(f.path).toLowerCase(),
    ),
  )) {
    return ItemType.novel;
  }
  if (files.any(
    (f) => DiscoveryStage.mangaArchiveExtensions.contains(
      p.extension(f.path).toLowerCase(),
    ),
  )) {
    return ItemType.manga;
  }
  return imageChapters.isEmpty ? null : ItemType.manga;
}

final _kImportExtensions = {
  ...DiscoveryStage.mangaArchiveExtensions,
  ...DiscoveryStage.novelExtensions,
  ...DiscoveryStage.videoExtensions,
};

bool _isImagePath(String path) => const {
  '.jpg',
  '.jpeg',
  '.png',
  '.webp',
  '.avif',
  '.gif',
}.contains(p.extension(path).toLowerCase());

bool _isInside(String path, String folder) =>
    path == folder || path.startsWith('$folder${p.separator}');

Future<int> _fileSizeKb(File file) async {
  try {
    return (await file.length() / 1024).ceil();
  } catch (_) {
    return 0;
  }
}

class CoverRefreshResult {
  const CoverRefreshResult({required this.total, required this.restored});

  final int total;

  /// Entries whose empty cover was filled from a download poster or sidecar.
  final int restored;
}

/// Re-fetches library covers after clearing both the memory and disk caches.
///
/// The cover URL is unchanged, so the image pipeline would otherwise keep
/// serving the cached bytes forever; bumping `updatedAt` makes the Isar stream
/// rebuild the cards once the caches are empty.
Future<CoverRefreshResult> refreshLibraryCovers({
  MaintenanceProgress? onProgress,
  ItemType? itemType,
  WidgetRef? ref,
}) async {
  final mangas = itemType == null
      ? await isar.mangas.where().findAll()
      : await isar.mangas.filter().itemTypeEqualTo(itemType).findAll();
  final total = mangas.length;
  var done = 0;
  var restored = 0;
  final changed = <Manga>[];
  onProgress?.call(0, total);

  for (final manga in mangas) {
    done++;
    if (manga.id == null) {
      onProgress?.call(done, total);
      continue;
    }
    final folder = manga.isLocalArchive == true
        ? await _seriesFolderPath(manga)
        : null;
    if (folder != null && folder.isNotEmpty) {
      final hadCover =
          manga.hasCustomCover;
      final metadata = await readSeriesMetadata(folder);
      if (metadata != null) metadata.applyTo(manga, keepLink: true);
      if ((manga.imageUrl ?? '').trim().isEmpty) {
        final poster = (metadata?.imageUrl ?? '').trim().isNotEmpty
            ? metadata!.imageUrl!.trim()
            : await _posterForFolder(folder);
        if (poster.isNotEmpty) {
          manga.imageUrl = poster;
          restored++;
        }
      }
      final bytes = await _seriesCoverBytes(
        manga,
        folderPath: folder,
        metadata: metadata,
      );
      if (bytes != null) {
        manga.customCoverImage = bytes;
        if (!hadCover) restored++;
      }
      await writeSeriesMetadata(manga, folderPath: folder, coverBytes: bytes);
    } else {
      var poster = '';
      if ((manga.imageUrl ?? '').trim().isEmpty) {
        // A Mihon backup does not always carry a thumbnail. Ask the extension
        // for the detail page once instead of leaving the card blank forever.
        if (ref != null && (manga.link ?? '').isNotEmpty) {
          final source = getSource(
            manga.lang ?? '',
            manga.source ?? '',
            manga.sourceId,
            installedOnly: true,
          );
          if (source != null) {
            try {
              final detail = await ref.read(
                getDetailProvider(url: manga.link!, source: source).future,
              );
              final remoteCover = (detail.imageUrl ?? '').trim();
              if (remoteCover.isNotEmpty) {
                poster = remoteCover.startsWith('http')
                    ? remoteCover
                    : '${source.baseUrl ?? ''}/${remoteCover.getUrlWithoutDomain}';
                manga.imageUrl = poster;
                restored++;
              }
            } catch (_) {}
          }
        }
        if (poster.isEmpty) {
          poster = await _posterFromDownloads(manga.id!);
          if (poster.isNotEmpty) {
            manga.imageUrl = poster;
            restored++;
          }
        }
      }
      // Only fill from a download row when the entry had no cover at all;
      // fetching bytes for every remote entry would turn a refresh into a
      // full-library download.
      if (poster.isNotEmpty && (manga.customCoverImage ?? const []).isEmpty) {
        final bytes = await _seriesCoverBytes(manga, fallbackUrl: poster);
        if (bytes != null) {
          manga.customCoverImage = bytes;
          restored++;
        }
      }
    }
    manga.updatedAt = DateTime.now().millisecondsSinceEpoch;
    changed.add(manga);
    onProgress?.call(done, total);
  }
  if (changed.isNotEmpty) {
    await isar.writeTxn(() => isar.mangas.putAll(changed));
  }

  await CacheStorageManager.instance.clearLocations(const [
    CacheStorageManager.libraryCoverLabel,
    CacheStorageManager.coverLabel,
    CacheStorageManager.legacyCoverLabel,
  ]);
  clearImageMemoryCache();
  PaintingBinding.instance.imageCache
    ..clear()
    ..clearLiveImages();
  return CoverRefreshResult(total: total, restored: restored);
}

/// Cover bytes for a series: stored cover, sidecar cover, then cache/network.
/// Resolves the on-disk folder even after a local series was linked to an
/// extension: `link` then holds the provider URL, while the downloader keeps
/// using `download/<source> (<lang>)/<name>`.
Future<String?> _seriesFolderPath(Manga manga) async {
  final link = (manga.link ?? '').trim();
  if (link.isNotEmpty && await Directory(link).exists()) return link;
  final dir = await StorageProvider().getMangaMainDirectoryFor(manga);
  return dir?.path;
}

Future<Uint8List?> _seriesCoverBytes(
  Manga manga, {
  String? folderPath,
  String? fallbackUrl,
  SeriesMetadata? metadata,
}) async {
  final local = manga.customCoverImage;
  if (local != null && local.isNotEmpty) {
    return local is Uint8List ? local : Uint8List.fromList(local);
  }
  final meta =
      metadata ??
      (folderPath != null && folderPath.isNotEmpty
          ? await readSeriesMetadata(folderPath)
          : null);
  final sidecarCover = meta?.coverBytes;
  if (sidecarCover != null && sidecarCover.isNotEmpty) return sidecarCover;

  final urls = <String>{
    if ((manga.imageUrl ?? '').trim().isNotEmpty) manga.imageUrl!.trim(),
    if ((meta?.imageUrl ?? '').trim().isNotEmpty) meta!.imageUrl!.trim(),
    if ((fallbackUrl ?? '').trim().isNotEmpty) fallbackUrl!.trim(),
  };
  for (final url in urls) {
    final bytes = await loadSeriesCoverBytes(
      url,
      source: meta?.hasOrigin == true ? meta!.source : manga.source,
      lang: meta?.lang ?? manga.lang,
      sourceId: meta?.sourceId ?? manga.sourceId,
    );
    if (bytes != null) return bytes;
  }
  if (folderPath != null && folderPath.isNotEmpty) {
    final video = await _firstVideoFile(folderPath);
    if (video != null) {
      final frame = await extractVideoCover(video.path);
      if (frame != null) return frame;
    }
    // A manga folder has no poster of its own; use its first page so the card
    // is never blank. A root-level `cover.jpg` wins because it is listed first.
    final image = await _firstImageFile(folderPath);
    if (image != null) return _readCoverImage(image);
  }
  return null;
}

Future<Uint8List?> _readCoverImage(File file) async {
  try {
    final length = await file.length();
    if (length < 32 || length > 5 * 1024 * 1024) return null;
    return await file.readAsBytes();
  } catch (_) {
    return null;
  }
}

Future<File?> _firstImageFile(String folderPath) async {
  final folder = Directory(folderPath);
  try {
    final direct =
        (await folder.list(followLinks: false).toList())
            .whereType<File>()
            .where((f) => _isImagePath(f.path))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    if (direct.isNotEmpty) return direct.first;
  } catch (_) {}
  for (final chapter in await _imageChapterDirs(folder)) {
    try {
      final images =
          (await chapter.list(followLinks: false).toList())
              .whereType<File>()
              .where((f) => _isImagePath(f.path))
              .toList()
            ..sort((a, b) => a.path.compareTo(b.path));
      if (images.isNotEmpty) return images.first;
    } catch (_) {}
  }
  return null;
}

Future<File?> _firstVideoFile(String folderPath) async {
  final files = await _seriesFiles(Directory(folderPath));
  for (final file in files) {
    if (DiscoveryStage.videoExtensions.contains(
      p.extension(file.path).toLowerCase(),
    )) {
      return file;
    }
  }
  return null;
}

/// Repairs an already-imported local series from its sidecar, including the
/// real extension origin and the embedded cover bytes.
Future<void> _repairLocalSeries(Manga manga, String folderPath) async {
  final metadata = await readSeriesMetadata(folderPath);
  if (metadata != null) metadata.applyTo(manga, keepLink: true);
  if ((manga.imageUrl ?? '').trim().isEmpty) {
    final poster = await _posterForFolder(folderPath);
    if (poster.isNotEmpty) manga.imageUrl = poster;
  }
  final bytes = await _seriesCoverBytes(
    manga,
    folderPath: folderPath,
    metadata: metadata,
  );
  if (bytes != null) manga.customCoverImage = bytes;
  manga.updatedAt = DateTime.now().millisecondsSinceEpoch;
  await isar.writeTxn(() => isar.mangas.put(manga));
  await writeSeriesMetadata(manga, folderPath: folderPath, coverBytes: bytes);
}

Future<String> _posterFromDownloads(int mangaId) async {
  final chapters = await isar.chapters
      .where()
      .mangaIdEqualTo(mangaId)
      .findAll();
  for (final chapter in chapters) {
    if (chapter.id == null) continue;
    final dl = isar.downloads.getSync(chapter.id!);
    if ((dl?.posterUrl ?? '').isNotEmpty) return dl!.posterUrl!;
  }
  return '';
}

/// Promotes every downloaded chapter whose parent series is not yet a
/// favourite. Metadata is repaired on the way, so a local rebuild recovers the
/// original extension and cover instead of showing "Local" on a white card.
Future<int> _promoteDownloadedRecords(
  ItemType? itemType, {
  MaintenanceProgress? onProgress,
}) async {
  final allDownloads = await isar.downloads.where().findAll();
  _loadDownloadLinks(allDownloads);
  final downloads = allDownloads
      .where((download) => download.isDownload == true)
      .where((download) => _matchesType(download, itemType))
      .toList();
  final total = downloads.length;
  var done = 0;
  onProgress?.call(0, total);
  AppLogger.log(
    'promoteDownloadedRecords: inspecting $total download row(s)',
    tag: kLogTagMaint,
  );

  var added = 0;
  for (final dl in downloads) {
    done++;
    onProgress?.call(done, total);
    dl.chapter.loadSync();
    final chapter = dl.chapter.value;
    if (chapter == null) continue;
    chapter.manga.loadSync();
    final manga = chapter.manga.value;
    if (manga == null || manga.id == null) continue;
    // Already in the library: the folder pass repairs its cover/origin.
    // Locating every chapter of every favourite made this "missing" action
    // walk the whole download table before it reported the first folder.
    if (manga.favorite == true) continue;

    final found = await _locateChapterFile(chapter, manga, quality: dl.quality);
    if (found != null) {
      await _repairSeries(manga, dl, found.seriesDir);
    } else if ((manga.imageUrl ?? '').isEmpty &&
        (dl.posterUrl ?? '').isNotEmpty) {
      final folder = manga.isLocalArchive == true
          ? await _seriesFolderPath(manga)
          : null;
      await _setCoverAndMetadata(
        manga,
        dl.posterUrl!,
        folderPath: folder,
      );
    }

    if (manga.dateAdded == null) {
      manga.dateAdded =
          chapter.updatedAt ?? DateTime.now().millisecondsSinceEpoch;
      await isar.writeTxn(() => isar.mangas.put(manga));
    }
    await isar.writeTxn(() async {
      final m = await isar.mangas.get(manga.id!);
      if (m != null && m.favorite != true) {
        m.favorite = true;
        await isar.mangas.put(m);
        added++;
      }
    });
  }
  return added;
}

/// Finds the file backing [chapter] and the series folder that holds it.
Future<_FoundFile?> _locateChapterFile(
  Chapter chapter,
  Manga manga, {
  String? quality,
  StorageProvider? storage,
}) async {
  final provider = storage ?? StorageProvider();
  // A linked provider row can still point at the exact file/folder it kept on
  // disk. Trust that first: the folder was moved and its path rewritten, so it
  // is more reliable than rebuilding the name/source directory.
  final archivedPath = (chapter.archivePath ?? '').trim();
  if (archivedPath.isNotEmpty) {
    final type = FileSystemEntity.typeSync(archivedPath);
    if (type == FileSystemEntityType.file) {
      final size = (await File(archivedPath).length() / 1024).ceil();
      return _FoundFile(archivedPath, size, Directory(p.dirname(archivedPath)));
    }
    if (type == FileSystemEntityType.directory) {
      final count = await _countImages(Directory(archivedPath));
      if (count > 0) {
        return _FoundFile(
          archivedPath,
          count,
          Directory(p.dirname(archivedPath)),
        );
      }
    }
  }

  Directory? mangaDir;
  final localPath = (manga.link ?? '').trim();
  if (manga.isLocalArchive == true && localPath.isNotEmpty) {
    final localDir = Directory(localPath);
    if (await localDir.exists()) mangaDir = localDir;
  }
  mangaDir ??= await provider.getMangaMainDirectoryFor(manga);
  if (mangaDir == null || !await mangaDir.exists()) return null;
  final chapterName = (chapter.name ?? '')
      .replaceForbiddenCharacters(' ')
      .truncateToBytes(kMaxDownloadNameBytes);

  if (manga.itemType == ItemType.anime) {
    final candidates = {
      animeMp4BaseName(
        chapterName: chapterDisplayName(chapter) ?? chapter.name,
        chapterId: chapter.id,
        quality: quality,
      ),
      chapterName,
    }.where((name) => name.trim().isNotEmpty);
    for (final base in candidates) {
      for (final ext in const ['.mp4', '.mkv', '.webm']) {
        final file = File(p.join(mangaDir.path, '$base$ext'));
        if (await file.exists()) {
          return _FoundFile(
            file.path,
            (await file.length() / 1024).ceil(),
            mangaDir,
          );
        }
      }
    }
    // Fallback: a renamed file that still starts with the episode title.
    try {
      await for (final entity in mangaDir.list(followLinks: false)) {
        if (entity is! File) continue;
        final ext = p.extension(entity.path).toLowerCase();
        if (!const ['.mp4', '.mkv', '.webm'].contains(ext)) continue;
        final base = p.basenameWithoutExtension(entity.path);
        if (base == chapterName || base.startsWith('$chapterName [')) {
          return _FoundFile(
            entity.path,
            (await entity.length() / 1024).ceil(),
            mangaDir,
          );
        }
      }
    } catch (_) {}
    return null;
  }

  if (manga.itemType == ItemType.manga) {
    final chapterDir = await provider.getMangaChapterDirectory(
      chapter,
      mangaMainDirectory: mangaDir,
    );
    if (chapterDir != null && await chapterDir.exists()) {
      final images = await chapterDir.list(followLinks: false).where((f) {
        if (f is! File) return false;
        final ext = p.extension(f.path).toLowerCase();
        return const [
          '.jpg',
          '.jpeg',
          '.png',
          '.webp',
          '.avif',
          '.gif',
        ].contains(ext);
      }).toList();
      if (images.isNotEmpty) {
        return _FoundFile(chapterDir.path, images.length, mangaDir);
      }
    }
    for (final name in {chapter.name ?? '', chapterName}) {
      if (name.trim().isEmpty) continue;
      final cbz = File(p.join(mangaDir.path, '$name.cbz'));
      if (await cbz.exists()) {
        return _FoundFile(
          cbz.path,
          (await cbz.length() / 1024).ceil(),
          mangaDir,
        );
      }
    }
    return null;
  }

  for (final ext in const ['.html', '.epub', '.txt']) {
    for (final base in {chapter.name ?? '', chapterName}) {
      if (base.trim().isEmpty) continue;
      final file = File(p.join(mangaDir.path, '$base$ext'));
      if (await file.exists()) {
        return _FoundFile(
          file.path,
          (await file.length() / 1024).ceil(),
          mangaDir,
        );
      }
    }
  }
  return null;
}

/// Repairs a series from its sidecar and the download poster.
Future<void> _repairSeries(
  Manga manga,
  Download download,
  Directory seriesDir,
) async {
  final metadata = await readSeriesMetadata(seriesDir.path);
  if (metadata != null) {
    metadata.applyTo(manga, keepLink: manga.isLocalArchive == true);
    if ((manga.imageUrl ?? '').isEmpty &&
        (download.posterUrl ?? '').isNotEmpty) {
      manga.imageUrl = download.posterUrl;
    }
    final bytes = await _seriesCoverBytes(
      manga,
      folderPath: seriesDir.path,
      fallbackUrl: download.posterUrl,
      metadata: metadata,
    );
    if (bytes != null) manga.customCoverImage = bytes;
    await isar.writeTxn(() => isar.mangas.put(manga));
    await writeSeriesMetadata(
      manga,
      folderPath: seriesDir.path,
      coverBytes: bytes,
    );
    return;
  }
  if ((manga.imageUrl ?? '').isEmpty && (download.posterUrl ?? '').isNotEmpty) {
    await _setCoverAndMetadata(
      manga,
      download.posterUrl!,
      folderPath: seriesDir.path,
    );
  } else if (await seriesDir.exists()) {
    await writeSeriesMetadata(manga, folderPath: seriesDir.path);
  }
}

Future<void> _setCoverAndMetadata(
  Manga manga,
  String cover, {
  String? folderPath,
}) async {
  manga.imageUrl = cover;
  final bytes = await _seriesCoverBytes(
    manga,
    folderPath: folderPath,
    fallbackUrl: cover,
  );
  if (bytes != null) manga.customCoverImage = bytes;
  await isar.writeTxn(() => isar.mangas.put(manga));
  await writeSeriesMetadata(manga, folderPath: folderPath, coverBytes: bytes);
}

/// Creates rows for chapters whose file exists but that have no completed row,
/// so "which chapter was added" is visible after the scan.
Future<int> _discoverFilesWithoutRows(
  ItemType? itemType,
  StorageProvider storage,
  MaintenanceProgress? onProgress,
) async {
  final mangas = itemType == null
      ? await isar.mangas.where().findAll()
      : await isar.mangas.filter().itemTypeEqualTo(itemType).findAll();
  var added = 0;
  var done = 0;
  final total = mangas.length;
  for (final manga in mangas) {
    done++;
    onProgress?.call(done, total);
    if (manga.id == null) continue;
    final chapters = await isar.chapters
        .where()
        .mangaIdEqualTo(manga.id!)
        .findAll();
    if (chapters.isEmpty) continue;
    for (final chapter in chapters) {
      if (chapter.id == null) continue;
      final existing = isar.downloads.getSync(chapter.id!);
      if (existing?.isDownload == true) continue;
      final found = await _locateChapterFile(
        chapter,
        manga,
        quality: existing?.quality,
        storage: storage,
      );
      if (found == null) continue;
      final record =
          existing ??
          Download(
            id: chapter.id,
            succeeded: 0,
            failed: 0,
            total: found.sizeKb,
            isDownload: true,
            isStartDownload: false,
          );
      record
        ..isDownload = true
        ..isStartDownload = false
        ..failed = 0
        ..filePath = found.path
        ..status = 'completed'
        ..title = chapter.name
        ..quality = existing?.quality
        ..posterUrl =
            existing?.posterUrl ?? chapter.thumbnailUrl ?? manga.imageUrl;
      if (found.sizeKb > 0) {
        record
          ..succeeded = found.sizeKb
          ..total = found.sizeKb;
      }
      await isar.writeTxn(() => isar.downloads.put(record));
      added++;
    }
  }
  return added;
}

/// Fetches the chapter/manga chain once. Isar queries return bare rows, so
/// filtering by type without this loads every relation lazily inside a loop.
void _loadDownloadLinks(Iterable<Download> downloads) {
  for (final download in downloads) {
    try {
      download.chapter.loadSync();
      download.chapter.value?.manga.loadSync();
    } catch (_) {}
  }
}

bool _matchesType(Download download, ItemType? itemType) {
  if (itemType == null) return true;
  final manga = download.chapter.value?.manga.value;
  return manga?.itemType == itemType;
}

Future<Directory?> _downloadRoot() async {
  final base = await StorageProvider().getDefaultDirectory();
  if (base == null) return null;
  return Directory(p.join(base.path, 'download'));
}

/// Finds a poster for a folder that has no sidecar by borrowing the poster of
/// one of its Download rows.
Future<String> _posterForFolder(String folderPath) async {
  final normalized = p.normalize(folderPath);
  for (final dl in await isar.downloads.where().findAll()) {
    final path = dl.filePath;
    if (path == null || path.isEmpty) continue;
    if (!_isInside(p.normalize(path), normalized)) continue;
    if ((dl.posterUrl ?? '').isNotEmpty) return dl.posterUrl!;
  }
  return '';
}

/// Removes Download rows whose backing file is gone, limited to [itemType].
Future<int> purgeMissingDownloads({
  MaintenanceProgress? onProgress,
  ItemType? itemType,
}) async {
  final storageProvider = StorageProvider();
  var purged = 0;
  final allDownloads = await isar.downloads.where().findAll();
  _loadDownloadLinks(allDownloads);
  final downloads = allDownloads
      .where((dl) => dl.isDownload == true)
      .where((dl) => _matchesType(dl, itemType))
      .toList();
  final total = downloads.length;
  var done = 0;
  onProgress?.call(0, total);

  for (final dl in downloads) {
    done++;
    dl.chapter.loadSync();
    final chapter = dl.chapter.value;
    if (chapter == null) {
      onProgress?.call(done, total);
      continue;
    }
    chapter.manga.loadSync();
    final manga = chapter.manga.value;
    if (manga == null) {
      onProgress?.call(done, total);
      continue;
    }
    final found = await _locateChapterFile(
      chapter,
      manga,
      quality: dl.quality,
      storage: storageProvider,
    );
    if (found == null) {
      await isar.writeTxn(() => isar.downloads.delete(dl.id!));
      purged++;
    } else if ((dl.filePath ?? '') != found.path) {
      await isar.writeTxn(() async {
        final record = await isar.downloads.get(dl.id!);
        if (record != null) {
          record.filePath = found.path;
          await isar.downloads.put(record);
        }
      });
    }
    onProgress?.call(done, total);
  }
  return purged;
}

String reindexToastMessage(AppLocalizations l10n, ReindexResult result) {
  final base = l10n.settings_reindex_done('${result.fixed}', '${result.total}');
  final extras = [
    if (result.removed > 0) '-${result.removed}',
    if (result.added > 0) '+${result.added}',
  ];
  return extras.isEmpty ? base : '$base · ${extras.join(' ')}';
}

String addDownloadedToastMessage(AppLocalizations l10n, int added) =>
    l10n.settings_added_to_library('$added');

String purgeMissingToastMessage(AppLocalizations l10n, int purged) =>
    l10n.settings_purged_downloads('$purged');

String extensionRelinkToastMessage(
  AppLocalizations l10n,
  ExtensionRelinkResult result,
) {
  final parts = <String>[
    if (result.added > 0) l10n.settings_added_to_library('${result.added}'),
    if (result.linked > 0) l10n.settings_added_to_library('${result.linked}'),
    l10n.settings_reindex_done(
      '${result.reindex.fixed}',
      '${result.reindex.total}',
    ),
  ];
  return parts.join(' · ');
}
