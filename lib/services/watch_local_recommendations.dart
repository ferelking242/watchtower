import 'package:isar_community/isar.dart';
import 'package:watchtower/main.dart';
import 'package:watchtower/models/chapter.dart';
import 'package:watchtower/models/download.dart';
import 'package:watchtower/models/manga.dart';

/// A library title that shares genres with the one being watched.
class LocalRecommendation {
  const LocalRecommendation({
    required this.manga,
    required this.sharedGenres,
    required this.downloadedEpisodes,
  });

  final Manga manga;
  final int sharedGenres;

  /// Episodes of [manga] present on disk. Zero means the title is in the
  /// library but not downloaded.
  final int downloadedEpisodes;
}

/// "Pour vous" for a title, computed from the library instead of the network.
///
/// The player tab used to call the extension's `getRecommendations`, which
/// needs the source to be reachable and returns whatever the site promotes.
/// The library already knows what the user watches: same genres (thriller,
/// adventure, …), same medium. Titles with downloaded episodes come first, so
/// the shelf suggests things that are actually watchable offline.
List<LocalRecommendation> localRecommendationsFor(
  Manga current, {
  int limit = 18,
}) {
  final genres = _normalizedGenres(current);
  final candidates = isar.mangas
      .where()
      .findAllSync()
      .where(
        (m) =>
            m.id != null &&
            m.id != current.id &&
            m.itemType == current.itemType &&
            m.favorite == true,
      );
  if (candidates.isEmpty) return const [];

  final downloadedChapterIds = isar.downloads
      .where()
      .findAllSync()
      .where((download) => download.isDownload == true)
      .map((download) => download.id)
      .whereType<int>()
      .toSet();

  final result = <LocalRecommendation>[];
  for (final candidate in candidates) {
    final shared = genres.isEmpty
        ? 0
        : _normalizedGenres(candidate).intersection(genres).length;
    if (genres.isNotEmpty && shared == 0) continue;
    result.add(
      LocalRecommendation(
        manga: candidate,
        sharedGenres: shared,
        downloadedEpisodes: _downloadedEpisodeCount(
          candidate,
          downloadedChapterIds,
        ),
      ),
    );
  }

  result.sort((a, b) {
    if (a.downloadedEpisodes != b.downloadedEpisodes) {
      return b.downloadedEpisodes.compareTo(a.downloadedEpisodes);
    }
    if (a.sharedGenres != b.sharedGenres) {
      return b.sharedGenres.compareTo(a.sharedGenres);
    }
    return (b.manga.lastRead ?? 0).compareTo(a.manga.lastRead ?? 0);
  });
  return result.take(limit).toList();
}

int _downloadedEpisodeCount(Manga manga, Set<int> downloadedChapterIds) {
  if (downloadedChapterIds.isEmpty) return 0;
  final chapters = isar.chapters
      .filter()
      .mangaIdEqualTo(manga.id!)
      .findAllSync();
  return chapters.where((c) => downloadedChapterIds.contains(c.id)).length;
}

Set<String> _normalizedGenres(Manga manga) => (manga.genre ?? const <String>[])
    .map((g) => g.trim().toLowerCase())
    .where((g) => g.isNotEmpty)
    .toSet();

/// "Pour vous" for the library as a whole.
///
/// The profile is the library itself: every downloaded title votes for its
/// genres, weighted by how many downloaded titles carry them. Candidates are
/// the library titles that are *not* downloaded yet, so the shelf proposes
/// something to grab next instead of repeating what is already on disk. No
/// network call is involved — this is the local counterpart of the per-title
/// shelf, and it works offline.
///
/// Returns an empty list when nothing is downloaded: without a download there
/// is no taste profile to rank against.
List<LocalRecommendation> libraryRecommendations({
  required ItemType itemType,
  int limit = 18,
}) {
  final library = isar.mangas
      .where()
      .findAllSync()
      .where((m) => m.id != null && m.itemType == itemType && m.favorite == true)
      .toList();
  if (library.isEmpty) return const [];

  final downloadedChapterIds = isar.downloads
      .where()
      .findAllSync()
      .where((download) => download.isDownload == true)
      .map((download) => download.id)
      .whereType<int>()
      .toSet();

  final chaptersByManga = <int, List<int>>{};
  for (final chapter in isar.chapters.where().findAllSync()) {
    final mangaId = chapter.mangaId;
    final id = chapter.id;
    if (mangaId == null || id == null) continue;
    (chaptersByManga[mangaId] ??= <int>[]).add(id);
  }

  return rankLibraryRecommendations(
    library: library,
    chapterIdsByManga: chaptersByManga,
    downloadedChapterIds: downloadedChapterIds,
    limit: limit,
  );
}

/// Pure ranking behind [libraryRecommendations].
///
/// Split out so the ordering can be tested without an Isar instance: every
/// input is plain data, and nothing here touches the database.
List<LocalRecommendation> rankLibraryRecommendations({
  required List<Manga> library,
  required Map<int, List<int>> chapterIdsByManga,
  required Set<int> downloadedChapterIds,
  int limit = 18,
}) {
  if (library.isEmpty || downloadedChapterIds.isEmpty) return const [];

  int downloadedCount(Manga manga) {
    final ids = chapterIdsByManga[manga.id] ?? const <int>[];
    return ids.where(downloadedChapterIds.contains).length;
  }

  // Taste profile: genre -> number of downloaded titles carrying it.
  final genreWeight = <String, int>{};
  for (final manga in library) {
    if (downloadedCount(manga) == 0) continue;
    for (final genre in _normalizedGenres(manga)) {
      genreWeight[genre] = (genreWeight[genre] ?? 0) + 1;
    }
  }
  if (genreWeight.isEmpty) return const [];

  final result = <LocalRecommendation>[];
  for (final manga in library) {
    if (downloadedCount(manga) > 0) continue;
    var score = 0;
    for (final genre in _normalizedGenres(manga)) {
      score += genreWeight[genre] ?? 0;
    }
    if (score == 0) continue;
    result.add(
      LocalRecommendation(
        manga: manga,
        sharedGenres: score,
        downloadedEpisodes: 0,
      ),
    );
  }

  result.sort((a, b) {
    if (a.sharedGenres != b.sharedGenres) {
      return b.sharedGenres.compareTo(a.sharedGenres);
    }
    return (b.manga.lastRead ?? 0).compareTo(a.manga.lastRead ?? 0);
  });
  return result.take(limit).toList();
}
