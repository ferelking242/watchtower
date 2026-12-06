import 'package:isar_community/isar.dart';
import 'package:watchtower/models/chapter.dart';
import 'package:watchtower/models/download.dart';
import 'package:watchtower/models/manga.dart';

/// Series identity helpers shared by the download queue and the scheduler.
///
/// A download can outlive its library rows: deleting a series removes its
/// `Manga` and `Chapter`, while the files stay on disk and the `Download` row
/// stays in the queue. Every label, grouping key and extension lookup therefore
/// has to work from the download itself, using the snapshot it carries and the
/// series slug in the chapter URL as a last resort.

final _chapterSegment = RegExp(
  r'^(?:chapter|chapitre|chap|ch|episode|ep|epi)[-_ ]?\d',
  caseSensitive: false,
);
final _bareNumberSegment = RegExp(r'^\d+(?:[.,]\d+)?(?:\.(?:html?|php))?$');

/// Slug of the series a chapter URL belongs to.
///
/// `/manga/i-married-the-dragon/chapter-25` → `i-married-the-dragon`. Returns
/// null when the URL does not look like a chapter page, so an opaque id is
/// never mistaken for a series name.
String? seriesSlugFromUrl(String? url) {
  final raw = url?.trim();
  if (raw == null || raw.isEmpty) return null;
  final uri = Uri.tryParse(raw);
  if (uri == null) return null;
  final segments = uri.pathSegments
      .map((segment) => segment.trim())
      .where((segment) => segment.isNotEmpty)
      .toList(growable: false);
  if (segments.length < 2) return null;
  final last = segments.last;
  if (!_chapterSegment.hasMatch(last) && !_bareNumberSegment.hasMatch(last)) {
    return null;
  }
  final slug = segments[segments.length - 2];
  return slug.isEmpty ? null : slug;
}

/// Turns a URL slug into a readable series title: `i-married-the-dragon` →
/// `I Married The Dragon`.
String humanizeSeriesSlug(String slug) {
  final words = slug
      .replaceAll(RegExp(r'[-_]+'), ' ')
      .replaceAll(RegExp(r'\.(?:html?|php)$'), '')
      .trim()
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty);
  final buffer = StringBuffer();
  for (final word in words) {
    if (buffer.isNotEmpty) buffer.write(' ');
    buffer
      ..write(word[0].toUpperCase())
      ..write(word.substring(1));
  }
  return buffer.toString();
}

/// Grouping key of [download]'s series.
///
/// The `mangaId` snapshot survives the deletion of the `Manga` row, so the
/// chapters of a deleted series still collapse under one header instead of each
/// rendering as its own card.
String? seriesKeyOf(Download download) {
  final chapter = download.chapter.value;
  final manga = chapter?.manga.value;
  final seriesId = manga?.id ?? chapter?.mangaId ?? download.seriesId;
  if (seriesId != null) return 'manga:$seriesId';
  final slug = seriesSlugFromUrl(chapter?.url);
  return slug == null ? null : 'url:$slug';
}

/// Display name of [download]'s series, never a chapter label.
String? seriesNameOf(Download download) {
  final manga = download.chapter.value?.manga.value;
  final name = manga?.name?.trim();
  if (name != null && name.isNotEmpty) return name;
  final snapshot = download.seriesName?.trim();
  if (snapshot != null && snapshot.isNotEmpty) return snapshot;
  final slug = seriesSlugFromUrl(download.chapter.value?.url);
  return slug == null ? null : humanizeSeriesSlug(slug);
}

/// Extension that owns [download]'s series.
String downloadSourceKey(Download download) {
  final manga = download.chapter.value?.manga.value;
  final source = (manga?.source ?? download.sourceName ?? '').trim();
  return source.isEmpty ? 'autre' : source;
}

/// Content type of [download], defaulting to manga for legacy rows.
ItemType downloadItemType(Download download) {
  final manga = download.chapter.value?.manga.value;
  if (manga != null) return manga.itemType;
  final index = download.itemType;
  if (index != null && index >= 0 && index < ItemType.values.length) {
    return ItemType.values[index];
  }
  return ItemType.manga;
}

/// Extension id used to resolve the headers (and therefore the hotlink
/// protection) of a cover.
int? downloadSourceId(Download download) =>
    download.chapter.value?.manga.value?.sourceId ?? download.sourceId;

/// Language of the extension, part of the source lookup key.
String downloadSourceLang(Download download) {
  final manga = download.chapter.value?.manga.value;
  final lang = (manga?.lang ?? download.sourceLang ?? '').trim();
  return lang;
}

/// Copies the series identity onto [download] so the queue keeps working after
/// the library rows are deleted.
///
/// Ids are only filled when missing (the first snapshot wins, which is the row
/// the user actually queued), while the human-readable fields are refreshed
/// from the manga when it is available so a renamed series follows its library
/// entry.
void applySeriesSnapshot(Download download, Chapter chapter) {
  final manga = chapter.manga.value;
  download.seriesId ??= manga?.id ?? chapter.mangaId;
  final name = manga?.name?.trim();
  if (name != null && name.isNotEmpty) download.seriesName = name;
  final source = manga?.source?.trim();
  if (source != null && source.isNotEmpty) download.sourceName = source;
  download.sourceId ??= manga?.sourceId;
  final lang = manga?.lang?.trim();
  if (lang != null && lang.isNotEmpty) download.sourceLang = lang;
  final itemType = manga?.itemType;
  if (itemType != null) download.itemType = itemType.index;

  final type = itemType ?? downloadItemType(download);
  final seriesCover = manga?.imageUrl?.trim();
  final chapterCover = chapter.thumbnailUrl?.trim();
  final cover = type == ItemType.manga
      ? ((seriesCover != null && seriesCover.isNotEmpty)
            ? seriesCover
            : chapterCover)
      : ((chapterCover != null && chapterCover.isNotEmpty)
            ? chapterCover
            : seriesCover);
  if (cover != null && cover.isNotEmpty) download.posterUrl = cover;
}

/// Rebuilds the series from the snapshot when its `Manga` row was deleted.
///
/// The downloader resolves folders, headers and the manifest title from the
/// manga; a dangling link used to abort the transfer. This object is transient
/// (never persisted) and only carries what the transfer needs.
Manga? transientMangaFor(Download download) {
  final existing = download.chapter.value?.manga.value;
  if (existing != null) return existing;
  final seriesId = download.seriesId;
  final name = seriesNameOf(download);
  if (seriesId == null && name == null) return null;
  final source = download.sourceName?.trim();
  return Manga(
    id: seriesId ?? Isar.autoIncrement,
    source: (source == null || source.isEmpty) ? null : source,
    author: null,
    artist: null,
    genre: null,
    imageUrl: download.posterUrl,
    name: name,
    itemType: downloadItemType(download),
    lang: download.sourceLang,
    link: null,
    status: Status.unknown,
    description: null,
    sourceId: download.sourceId,
  );
}

/// Fills the series snapshot of rows queued by builds that did not capture it.
///
/// `findAllSync()` returns rows with unloaded links, so a repair that only
/// looked at `download.chapter.value` found no chapter and skipped every row —
/// which is why the queue kept showing old downloads under "Autre" without a
/// cover. Each row is resolved through its chapter row and that chapter's
/// manga, falling back to the `seriesId` snapshot when an earlier `put` dropped
/// the chapter's manga link.
///
/// Returns the number of rows updated. Never throws: a failed repair only
/// costs the label, never the download.
Future<int> repairDownloadSnapshots(
  Isar isar, {
  Iterable<int>? onlyIds,
}) async {
  final wanted = onlyIds?.toSet();
  final changedDownloads = <Download>[];
  final changedChapters = <Chapter>[];
  List<Download> rows;
  try {
    rows = isar.downloads.where().findAllSync();
  } catch (_) {
    return 0;
  }
  for (final row in rows) {
    if (wanted != null && !wanted.contains(row.id)) continue;
    final complete = (row.seriesName ?? '').trim().isNotEmpty &&
        (row.sourceName ?? '').trim().isNotEmpty &&
        (row.posterUrl ?? '').trim().isNotEmpty &&
        row.seriesId != null &&
        row.sourceId != null;
    if (complete) continue;

    Chapter? chapter = row.chapter.value;
    if (chapter == null) {
      try {
        await row.chapter.load();
        chapter = row.chapter.value;
      } catch (_) {
        chapter = null;
      }
    }
    chapter ??= row.id == null ? null : isar.chapters.getSync(row.id!);

    Manga? manga = chapter?.manga.value;
    if (manga == null) {
      final mangaId = chapter?.mangaId ?? row.seriesId;
      manga = mangaId == null ? null : isar.mangas.getSync(mangaId);
      if (manga != null && chapter != null) {
        chapter.manga.value = manga;
        if (!changedChapters.contains(chapter)) changedChapters.add(chapter);
      }
    }

    final before = (
      row.seriesId,
      row.seriesName,
      row.sourceName,
      row.sourceId,
      row.sourceLang,
      row.itemType,
      row.posterUrl,
    );
    if (chapter != null) {
      applySeriesSnapshot(row, chapter);
    } else if (manga != null) {
      row
        ..seriesId ??= manga.id
        ..sourceName = manga.source ?? row.sourceName
        ..sourceId ??= manga.sourceId
        ..sourceLang = manga.lang ?? row.sourceLang
        ..itemType = manga.itemType.index;
      final name = manga.name?.trim();
      if (name != null && name.isNotEmpty) row.seriesName = name;
      final cover = manga.imageUrl?.trim();
      if (cover != null && cover.isNotEmpty) row.posterUrl = cover;
    }
    final after = (
      row.seriesId,
      row.seriesName,
      row.sourceName,
      row.sourceId,
      row.sourceLang,
      row.itemType,
      row.posterUrl,
    );
    if (before != after && !changedDownloads.contains(row)) {
      // `putSync` saves links: without the chapter attached, Isar would erase
      // the Download -> Chapter link of a row it just tried to repair.
      if (chapter != null) row.chapter.value = chapter;
      changedDownloads.add(row);
    }
  }
  if (changedDownloads.isEmpty && changedChapters.isEmpty) return 0;
  try {
    isar.writeTxnSync(() {
      for (final chapter in changedChapters) {
        isar.chapters.putSync(chapter);
      }
      for (final row in changedDownloads) {
        isar.downloads.putSync(row);
      }
    });
  } catch (_) {
    return 0;
  }
  return changedDownloads.length;
}
