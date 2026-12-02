import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/services/watch_local_recommendations.dart';

/// The library "Pour vous" shelf ranks library titles by genre affinity with
/// what is *downloaded*: the profile comes from downloaded titles, the
/// candidates are the ones still to grab, and the ranking is weighted so a
/// genre carried by several downloads outranks one carried by a single title.
///
/// These tests exercise the pure ranking the shelf uses. Isar is not opened
/// here on purpose: the ordering is plain data in, plain data out, and the
/// repo's tests run without the native `libisar` binary.
void main() {
  Manga manga(
    int id,
    String name,
    List<String> genres, {
    int lastRead = 0,
  }) {
    return Manga(
      id: id,
      name: name,
      genre: genres,
      itemType: ItemType.anime,
      favorite: true,
      source: 'test',
      author: '',
      artist: '',
      imageUrl: '',
      lang: 'en',
      link: 'https://example.test/$id',
      status: Status.ongoing,
      description: '',
      sourceId: 1,
      lastRead: lastRead,
    );
  }

  test('suggests undownloaded titles ranked by weighted genre affinity', () {
    final library = [
      manga(1, 'Thriller A', ['Thriller', 'Adventure']),
      manga(2, 'Thriller B', ['Thriller']),
      manga(3, 'Adventure Only', ['Adventure']),
      manga(4, 'Thriller Candidate', ['Thriller']),
      manga(5, 'Romance Candidate', ['Romance']),
    ];
    final chapters = <int, List<int>>{
      1: [10, 11],
      2: [20],
      3: [30],
      4: [40],
      5: [50],
    };
    // Titles 1 and 2 are downloaded; 3, 4 and 5 are not.
    final downloaded = {10, 11, 20};

    final recs = rankLibraryRecommendations(
      library: library,
      chapterIdsByManga: chapters,
      downloadedChapterIds: downloaded,
    );
    final names = recs.map((r) => r.manga.name).toList();

    // Thriller weighs 2 (titles 1 and 2), adventure 1 (title 1 only).
    expect(names, ['Thriller Candidate', 'Adventure Only']);
    expect(recs.first.sharedGenres, 2);
    expect(recs.last.sharedGenres, 1);
    // No genre in common with the profile, so it is dropped.
    expect(names, isNot(contains('Romance Candidate')));
    // Already-downloaded titles are never suggested back.
    expect(names, isNot(contains('Thriller A')));
    expect(names, isNot(contains('Thriller B')));
    expect(recs.every((r) => r.downloadedEpisodes == 0), isTrue);
  });

  test('returns nothing when no title is downloaded', () {
    final recs = rankLibraryRecommendations(
      library: [manga(1, 'A', ['Action']), manga(2, 'B', ['Action'])],
      chapterIdsByManga: {
        1: [10],
        2: [20],
      },
      downloadedChapterIds: const {},
    );
    expect(recs, isEmpty);
  });

  test('breaks affinity ties on most recently read', () {
    final recs = rankLibraryRecommendations(
      library: [
        manga(1, 'Downloaded', ['Action']),
        manga(2, 'Older', ['Action'], lastRead: 100),
        manga(3, 'Newer', ['Action'], lastRead: 900),
      ],
      chapterIdsByManga: {
        1: [10],
        2: [20],
        3: [30],
      },
      downloadedChapterIds: {10},
    );
    expect(recs.map((r) => r.manga.name).toList(), ['Newer', 'Older']);
  });

  test('caps the shelf at the requested limit', () {
    final library = [manga(1, 'Downloaded', ['Action'])];
    final chapters = <int, List<int>>{1: [10]};
    for (var i = 2; i <= 30; i++) {
      library.add(manga(i, 'Candidate $i', ['Action']));
      chapters[i] = [i * 10];
    }
    final recs = rankLibraryRecommendations(
      library: library,
      chapterIdsByManga: chapters,
      downloadedChapterIds: {10},
      limit: 5,
    );
    expect(recs, hasLength(5));
  });
}
