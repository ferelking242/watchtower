import 'package:isar_community/isar.dart';
import 'package:watchtower/eval/model/m_manga.dart';
import 'package:watchtower/main.dart' show isar;
import 'package:watchtower/models/chapter.dart';
import 'package:watchtower/models/download.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/models/source.dart';

/// Status of a queue row that only announces a batch entry.
///
/// It is neither pending nor terminal: the scheduler never dispatches it, the
/// download manager lists it as waiting, and `enqueueBulkItem` replaces it with
/// the entry's real chapters as soon as the analysis reaches them.
const String kBulkReservationStatus = 'analysing';

/// Puts a whole batch in the download manager at once.
///
/// Queuing a batch used to add rows one entry at a time, because every entry
/// costs a `getDetail` call before its chapters exist. Reserving one row per
/// entry is what makes the manager list the run the user asked for immediately;
/// each reservation turns into that entry's chapters as it is analysed.
Future<void> reserveBulkRows(Source source, Iterable<MManga> entries) async {
  final reserved = <Manga, Chapter>{};
  final links = <String>{};
  for (final entry in entries) {
    final url = entry.link?.trim();
    if (url == null || url.isEmpty || !links.add(url)) continue;
    final stored = findBulkManga(source, url) ?? mangaRowFor(source, entry, entry);
    final chapter = Chapter(
      mangaId: stored.id,
      name: entry.name?.trim().isNotEmpty == true ? entry.name!.trim() : url,
      url: '',
      thumbnailUrl: entry.imageUrl ?? entry.previewUrl,
    );
    chapter.manga.value = stored;
    reserved[stored] = chapter;
  }
  if (reserved.isEmpty) return;
  isar.writeTxnSync(() {
    for (final MapEntry(key: manga, value: chapter) in reserved.entries) {
      manga.id = isar.mangas.putSync(manga);
      // An entry the library already knows keeps its chapters: a reserved row
      // only appears when nothing of that entry is stored yet.
      if (isar.chapters.where().mangaIdEqualTo(manga.id).isNotEmptySync()) {
        continue;
      }
      chapter.mangaId = manga.id;
      chapter.manga.value = manga;
      chapter.id = isar.chapters.putSync(chapter);
      final download = Download(
        id: chapter.id,
        succeeded: 0,
        failed: 0,
        total: 1,
        isDownload: false,
        isStartDownload: false,
        title: chapter.name,
        posterUrl: chapter.thumbnailUrl,
        status: kBulkReservationStatus,
      )..chapter.value = chapter;
      isar.downloads.putSync(download);
    }
  });
}

/// Drops the reserved rows of one entry once its real chapters are queued.
///
/// Must run inside a write transaction.
void dropReservations(List<Chapter> reservations) {
  for (final chapter in reservations) {
    final id = chapter.id;
    if (id == null) continue;
    isar.downloads.deleteSync(id);
    isar.chapters.deleteSync(id);
  }
}

/// Removes the reservation of an entry whose analysis failed, so the manager
/// does not keep an empty row nothing will ever fill.
void dropBulkReservation(Source source, MManga entry) {
  final url = entry.link?.trim();
  if (url == null || url.isEmpty) return;
  final mangaId = findBulkManga(source, url)?.id;
  if (mangaId == null) return;
  final reservations = [
    for (final chapter
        in isar.chapters.where().mangaIdEqualTo(mangaId).findAllSync())
      if ((chapter.url ?? '').trim().isEmpty) chapter,
  ];
  if (reservations.isEmpty) return;
  isar.writeTxnSync(() => dropReservations(reservations));
}

/// Deletes the reservations a process stop left behind.
///
/// A row in [kBulkReservationStatus] is never dispatched and holds no data, so
/// clearing it at startup keeps the manager from listing a batch nobody is
/// working on any more.
void sweepBulkReservations() {
  // The Download collection has no generated query extensions, so the status
  // filter runs in memory.
  final stale = [
    for (final row in isar.downloads.where().findAllSync())
      if (row.status == kBulkReservationStatus) row,
  ];
  if (stale.isEmpty) return;
  isar.writeTxnSync(() {
    for (final download in stale) {
      final id = download.id;
      if (id == null) continue;
      isar.downloads.deleteSync(id);
      final chapter = isar.chapters.getSync(id);
      if (chapter != null && (chapter.url ?? '').trim().isEmpty) {
        isar.chapters.deleteSync(id);
      }
    }
  });
}

/// Stored entry of one source URL, or null when the library does not have it.
Manga? findBulkManga(Source source, String url) {
  try {
    return isar.mangas
        .filter()
        .sourceIdEqualTo(source.id)
        .and()
        .linkEqualTo(url)
        .findFirstSync();
  } catch (_) {
    // A corrupt row must not abort the whole batch.
    return null;
  }
}

/// Library row for one catalogue entry, before any of its chapters is known.
Manga mangaRowFor(Source source, MManga item, MManga detail) {
  final link = item.link?.trim() ?? '';
  final name = item.name?.trim().isNotEmpty == true
      ? item.name!.trim()
      : (detail.name ?? link);
  return Manga(
    source: source.name ?? '',
    author: detail.author ?? '',
    artist: detail.artist ?? '',
    genre: detail.genre ?? item.genre,
    imageUrl: detail.imageUrl ?? item.imageUrl,
    lang: source.lang ?? '',
    link: link,
    name: name,
    status: Status.unknown,
    description: detail.description ?? '',
    sourceId: source.id,
    itemType: source.itemType,
    isManga: source.itemType == ItemType.manga,
  );
}
