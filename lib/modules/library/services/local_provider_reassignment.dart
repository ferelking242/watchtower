import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:isar_community/isar.dart';
import 'package:path/path.dart' as p;
import 'package:watchtower/eval/model/m_chapter.dart';
import 'package:watchtower/eval/model/m_manga.dart';
import 'package:watchtower/main.dart';
import 'package:watchtower/models/chapter.dart';
import 'package:watchtower/models/download.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/models/source.dart';
import 'package:watchtower/modules/mass_migration/services/mass_migration_service.dart';
import 'package:watchtower/providers/storage_provider.dart';
import 'package:watchtower/services/download_series_metadata.dart';
import 'package:watchtower/utils/extensions/string_extensions.dart';

/// Outcome of linking one local series to an extension.
class LocalProviderReassignmentResult {
  const LocalProviderReassignmentResult._({
    required this.success,
    required this.moved,
    this.error,
  });

  factory LocalProviderReassignmentResult.success({required bool moved}) =>
      LocalProviderReassignmentResult._(success: true, moved: moved);

  factory LocalProviderReassignmentResult.failure(String error) =>
      LocalProviderReassignmentResult._(
        success: false,
        moved: false,
        error: error,
      );

  final bool success;
  final bool moved;
  final String? error;
}

/// Local library rows that can be linked to an extension.
///
/// A downloaded series keeps `isLocalArchive` for its files, so the sidecar
/// can restore a provider name while the row still has no usable provider
/// metadata. Those rows are exactly the ones that show the first chapter image
/// as a fake cover.
List<Manga> localLibraryItems(ItemType itemType) {
  final items = isar.mangas
      .filter()
      .favoriteEqualTo(true)
      .itemTypeEqualTo(itemType)
      .isLocalArchiveEqualTo(true)
      .findAllSync();
  items.sort(
    (left, right) => (left.name ?? '').toLowerCase().compareTo(
      (right.name ?? '').toLowerCase(),
    ),
  );
  return items;
}

/// Installed extensions that can receive a local series.
List<Source> localReassignmentSources(ItemType itemType) {
  final sources = isar.sources
      .filter()
      .isAddedEqualTo(true)
      .itemTypeEqualTo(itemType)
      .findAllSync()
      .where(
        (source) =>
            (source.sourceCode ?? '').isNotEmpty &&
            source.name != 'local' &&
            source.name != 'archive' &&
            source.name != 'autre' &&
            source.isLocal != true,
      )
      .toList();
  sources.sort((left, right) {
    final byName = (left.name ?? '').toLowerCase().compareTo(
      (right.name ?? '').toLowerCase(),
    );
    if (byName != 0) return byName;
    return (left.lang ?? '').toLowerCase().compareTo(
      (right.lang ?? '').toLowerCase(),
    );
  });
  return sources;
}

/// Links [manga] to [destination].
///
/// The row becomes a normal provider-backed library entry: `isLocalArchive`
/// is cleared so the grid, detail screen and updater treat it as the extension
/// entry. Chapters and `Download` rows keep their `archivePath`/`filePath`, so
/// the downloaded files stay readable locally. The series folder is moved
/// under the destination extension's directory and every local path is
/// rewritten.
Future<LocalProviderReassignmentResult> reassignLocalItemToSource({
  required WidgetRef ref,
  required Manga manga,
  required Source destination,
  MManga? selectedCandidate,
  MManga? destinationPreview,
}) async {
  if (manga.id == null) {
    return LocalProviderReassignmentResult.failure('Manga has no id');
  }

  try {
    final MManga selected;
    final MManga preview;
    if (selectedCandidate != null) {
      selected = selectedCandidate;
      // A failed detail call still leaves a usable search result: keep the
      // provider link and cover, and preserve the local description instead of
      // aborting the whole repair.
      preview = destinationPreview ?? selectedCandidate;
    } else {
      final resolved = await resolveMassMigrationItem(
        ref: ref,
        manga: manga,
        destinationSource: destination,
      );
      final candidate = resolved.selectedCandidate;
      if (candidate == null) {
        return LocalProviderReassignmentResult.failure(
          resolved.errorMessage ?? 'No match found',
        );
      }
      selected = candidate;
      preview = resolved.destinationPreview ?? candidate;
    }

    final storage = StorageProvider();
    final oldFolder = manga.isLocalArchive == true
        ? await _existingSeriesFolder(manga, storage)
        : null;
    final hasOldFolder = oldFolder != null;

    final now = DateTime.now().millisecondsSinceEpoch;
    final imageUrl = _absoluteImage(
      _firstNonEmpty([preview.imageUrl, selected.imageUrl, manga.imageUrl]),
      destination,
    );

    manga
      ..name = _firstNonEmpty([preview.name, selected.name, manga.name])
      ..imageUrl = imageUrl
      ..author =
          _firstNonEmpty([preview.author, selected.author, manga.author]) ?? ''
      ..artist =
          _firstNonEmpty([preview.artist, selected.artist, manga.artist]) ?? ''
      ..status = _destinationStatus(preview, selected, manga)
      ..description =
          _firstNonEmpty([
            preview.description,
            selected.description,
            manga.description,
          ]) ??
          ''
      ..genre = _cleanGenres(preview.genre ?? selected.genre) ?? manga.genre
      ..link = _firstNonEmpty([selected.link, preview.link, manga.link])
      ..source = destination.name
      ..sourceId = destination.id
      ..lang = destination.lang
      ..itemType = destination.itemType
      ..isLocalArchive = false
      ..customCoverFromTracker = null
      ..lastUpdate = now
      ..updatedAt = now
      ..dateAdded ??= now;

    final newFolder = await storage.getMangaMainDirectoryFor(manga);
    var moved = false;
    if (hasOldFolder) {
      if (newFolder == null) {
        return LocalProviderReassignmentResult.failure(
          'Could not resolve the destination folder',
        );
      }
      if (p.normalize(oldFolder.path) != p.normalize(newFolder.path)) {
        await moveSeriesFolder(oldFolder, newFolder);
        moved = true;
      }
    }

    if ((imageUrl ?? '').isNotEmpty) {
      Uint8List? cover;
      try {
        cover = await loadSeriesCoverBytes(
          imageUrl!,
          source: destination.name,
          lang: destination.lang,
          sourceId: destination.id,
        );
      } catch (_) {
        cover = null;
      }
      // Drop the old "first chapter image" cover even when the provider cover
      // cannot be downloaded: a fake cover is worse than a neutral placeholder.
      manga.customCoverImage = cover;
    }

    final oldPrefix = hasOldFolder ? _withSeparator(oldFolder.path) : null;
    final newPrefix = newFolder == null ? null : _withSeparator(newFolder.path);
    final chapters = await isar.chapters
        .where()
        .mangaIdEqualTo(manga.id!)
        .findAll();

    // Keep the provider chapter list, but reuse the local rows when they map to
    // the same chapter number. That preserves `archivePath`, reading progress,
    // bookmarks and the Download row while the entry becomes provider-backed.
    final previewChapters = (preview.chapters?.isNotEmpty ?? false)
        ? preview.chapters!
        : (selected.chapters ?? const <MChapter>[]);
    final providerByKey = <String, MChapter>{};
    for (final previewChapter in previewChapters) {
      final key = _chapterMatchKey(previewChapter.name, previewChapter.url);
      if (key != null) providerByKey.putIfAbsent(key, () => previewChapter);
    }

    await isar.writeTxn(() async {
      await isar.mangas.put(manga);
      final matchedKeys = <String>{};
      for (final chapter in chapters) {
        final key = _chapterMatchKey(chapter.name, chapter.url);
        final providerChapter = key == null ? null : providerByKey[key];
        if (providerChapter != null) {
          matchedKeys.add(key!);
          chapter
            ..name =
                _firstNonEmpty([providerChapter.name, chapter.name]) ??
                chapter.name
            ..url =
                _firstNonEmpty([providerChapter.url, chapter.url]) ??
                chapter.url
            ..dateUpload =
                _firstNonEmpty([
                  providerChapter.dateUpload,
                  chapter.dateUpload,
                ]) ??
                chapter.dateUpload
            ..scanlator =
                _firstNonEmpty([
                  providerChapter.scanlator,
                  chapter.scanlator,
                ]) ??
                chapter.scanlator
            ..isFiller = providerChapter.isFiller ?? chapter.isFiller
            ..thumbnailUrl = _firstNonEmpty([
              providerChapter.thumbnailUrl,
              chapter.thumbnailUrl,
            ])
            ..description = _firstNonEmpty([
              providerChapter.description,
              chapter.description,
            ])
            ..downloadSize = _firstNonEmpty([
              providerChapter.downloadSize,
              chapter.downloadSize,
            ])
            ..duration = _firstNonEmpty([
              providerChapter.duration,
              chapter.duration,
            ])
            ..updatedAt = now;
        }
        if (moved && oldPrefix != null && newPrefix != null) {
          chapter.archivePath = _rewritePath(
            chapter.archivePath,
            oldPrefix,
            newPrefix,
          );
          chapter.url = _rewritePath(chapter.url, oldPrefix, newPrefix);
        }
        await isar.chapters.put(chapter);

        final download = chapter.id == null
            ? null
            : await isar.downloads.get(chapter.id!);
        if (download == null) continue;
        if (moved && oldPrefix != null && newPrefix != null) {
          download.filePath = _rewritePath(
            download.filePath,
            oldPrefix,
            newPrefix,
          );
        }
        if ((imageUrl ?? '').isNotEmpty) download.posterUrl = imageUrl;
        await isar.downloads.put(download);
      }

      for (final entry in providerByKey.entries) {
        if (matchedKeys.contains(entry.key)) continue;
        final providerChapter = entry.value;
        final chapter = Chapter(
          name: providerChapter.name ?? '',
          url: providerChapter.url ?? '',
          dateUpload: providerChapter.dateUpload ?? now.toString(),
          scanlator: providerChapter.scanlator ?? '',
          mangaId: manga.id!,
          updatedAt: now,
          isFiller: providerChapter.isFiller,
          thumbnailUrl: providerChapter.thumbnailUrl,
          description: providerChapter.description,
          downloadSize: providerChapter.downloadSize,
          duration: providerChapter.duration,
        )..manga.value = manga;
        await isar.chapters.put(chapter);
        await chapter.manga.save();
      }
    });

    if (newFolder != null) {
      try {
        await writeSeriesMetadata(
          manga,
          folderPath: newFolder.path,
          // An explicit empty payload prevents the writer from reviving the
          // old first-chapter cover that is still inside the moved sidecar.
          coverBytes: manga.customCoverImage == null
              ? Uint8List(0)
              : Uint8List.fromList(manga.customCoverImage!),
        );
      } catch (_) {
        // The database and files are already repaired; a sidecar failure must
        // not turn a successful link into an error.
      }
    }

    return LocalProviderReassignmentResult.success(moved: moved);
  } catch (error) {
    return LocalProviderReassignmentResult.failure(error.toString());
  }
}

/// Moves [source] to [target], merging into an existing target folder.
///
/// `Directory.rename` is attempted first because it is instant on the same
/// volume. A cross-volume move falls back to copying every child, and the
/// source is only deleted once all children were handled.
Future<void> moveSeriesFolder(Directory source, Directory target) async {
  final sourcePath = p.normalize(source.path);
  final targetPath = p.normalize(target.path);
  if (sourcePath == targetPath) return;
  if (p.isWithin(sourcePath, targetPath) ||
      p.isWithin(targetPath, sourcePath)) {
    throw FileSystemException('Cannot move a folder inside itself', sourcePath);
  }
  if (!await source.exists()) return;

  if (!await target.exists()) {
    await Directory(p.dirname(targetPath)).create(recursive: true);
    try {
      await source.rename(targetPath);
      return;
    } on FileSystemException {
      // Cross-volume move: fall through to the copy/merge path.
    }
  }

  await _mergeInto(source, target);
  await source.delete(recursive: true);
}

Future<void> _mergeInto(Directory source, Directory target) async {
  await target.create(recursive: true);
  await for (final entity in source.list(followLinks: false)) {
    final name = p.basename(entity.path);
    final destinationPath = p.join(target.path, name);
    if (entity is Directory) {
      await _mergeInto(entity, Directory(destinationPath));
    } else if (entity is File) {
      final destination = File(destinationPath);
      if (await destination.exists()) await destination.delete();
      try {
        await entity.rename(destinationPath);
      } on FileSystemException {
        await entity.copy(destinationPath);
        await entity.delete();
      }
    }
  }
}

/// Finds the folder that currently holds [manga].
///
/// Imported rows store the folder path in `link`; rows already linked to an
/// extension store the provider URL there, so fall back to the downloader's
/// source/lang/name layout.
Future<Directory?> _existingSeriesFolder(
  Manga manga,
  StorageProvider storage,
) async {
  final link = (manga.link ?? '').trim();
  if (link.isNotEmpty) {
    final direct = Directory(link);
    if (await direct.exists()) return direct;
  }
  final computed = await storage.getMangaMainDirectoryFor(manga);
  if (computed != null && await computed.exists()) return computed;
  return null;
}

String? _rewritePath(String? path, String oldPrefix, String newPrefix) {
  if (path == null || !path.startsWith(oldPrefix)) return path;
  return '$newPrefix${path.substring(oldPrefix.length)}';
}

String _withSeparator(String path) => path.endsWith(Platform.pathSeparator)
    ? path
    : '$path${Platform.pathSeparator}';

String? _chapterMatchKey(String? name, String? url) {
  final text = (name ?? '').trim();
  final number = _chapterNumber(text);
  if (number != null) return 'n:$number';
  final normalized = text
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim();
  if (normalized.isNotEmpty) return 's:$normalized';
  final urlText = (url ?? '').trim();
  if (urlText.isNotEmpty) {
    final base = p
        .basename(urlText)
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .trim();
    if (base.isNotEmpty) return 'u:$base';
  }
  return null;
}

String? _chapterNumber(String text) {
  final seasonEpisode = RegExp(
    r's\d+\s*e(\d+(?:\.\d+)?)',
    caseSensitive: false,
  ).firstMatch(text);
  if (seasonEpisode != null) return seasonEpisode.group(1);
  final named = RegExp(
    r'(?:chapter|chapitre|episode|ep|ch)\s*\.?\s*(\d+(?:\.\d+)?)',
    caseSensitive: false,
  ).firstMatch(text);
  if (named != null) return named.group(1);
  final decimal = RegExp(r'(\d+\.\d+)').firstMatch(text);
  if (decimal != null) return decimal.group(1);
  return RegExp(r'(\d+)').firstMatch(text)?.group(1);
}

String? _firstNonEmpty(List<String?> values) {
  for (final value in values) {
    final trimmed = value?.trim();
    if (trimmed != null && trimmed.isNotEmpty) return trimmed;
  }
  return null;
}

String? _absoluteImage(String? url, Source source) {
  final trimmed = url?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
    return trimmed;
  }
  final baseUrl = (source.baseUrl ?? '').trim();
  if (baseUrl.isEmpty) return trimmed;
  return '$baseUrl/${trimmed.getUrlWithoutDomain}';
}

Status _destinationStatus(MManga preview, MManga selected, Manga manga) {
  if (preview.status != null && preview.status != Status.unknown) {
    return preview.status!;
  }
  if (selected.status != null && selected.status != Status.unknown) {
    return selected.status!;
  }
  return manga.status;
}

List<String>? _cleanGenres(Iterable<dynamic>? values) {
  if (values == null) return null;
  final cleaned = values
      .map((value) => value.toString().trim())
      .where((value) => value.isNotEmpty)
      .toSet()
      .toList();
  return cleaned.isEmpty ? null : cleaned;
}
