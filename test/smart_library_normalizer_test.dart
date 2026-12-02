import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/local_indexer/models/local_indexed_item.dart';
import 'package:watchtower/local_indexer/models/local_work.dart';
import 'package:watchtower/local_indexer/normalizer/name_normalizer.dart';

void main() {
  group('Smart Library filename normalization', () {
    test('extracts a standard TV episode without release noise', () {
      final result = NameNormalizer.normalize(
        '/Shows/Breaking.Bad.S01E03.1080p.WEB-DL.x265-GROUP.mkv',
      );

      expect(result.title, 'Breaking Bad');
      expect(result.kind, LocalMediaKind.series);
      expect(result.season, 1);
      expect(result.episode, 3);
      expect(result.quality, '1080p');
      expect(result.codec, 'x265');
    });

    test('supports anime episode numbers and explicit anime folders', () {
      final result = NameNormalizer.normalize(
        '/Anime/One.Piece.1122.mkv',
      );

      expect(result.title, 'One Piece');
      expect(result.kind, LocalMediaKind.anime);
      expect(result.episode, 1122);
    });

    test('does not turn a movie year into an episode', () {
      final result = NameNormalizer.normalize(
        '/Movies/Interstellar.2014.1080p.BluRay.mkv',
      );

      expect(result.title, 'Interstellar');
      expect(result.kind, LocalMediaKind.movie);
      expect(result.episode, isNull);
    });

    test('keeps a numeric movie title such as 1917', () {
      final result = NameNormalizer.normalize(
        '/Movies/1917.2019.1080p.mkv',
      );

      expect(result.title, '1917');
      expect(result.kind, LocalMediaKind.movie);
      expect(result.episode, isNull);
    });

    test('understands 1x01 and Season 1 Episode 2 notation', () {
      final first = NameNormalizer.normalize('/Shows/The.Office.1x01.mkv');
      final second = NameNormalizer.normalize(
        '/Shows/The.Office.Season.1.Episode.2.mkv',
      );

      expect(first.season, 1);
      expect(first.episode, 1);
      expect(second.season, 1);
      expect(second.episode, 2);
    });

    test('recognizes comic archive formats without indexing novels', () {
      expect(
        NameNormalizer.normalize('/Manga/One.Piece.Chapter.001.cb7').kind,
        LocalMediaKind.manga,
      );
      final chapter = NameNormalizer.normalize(
        '/Manga/One Piece/Chapter 12.cbz',
      );
      expect(chapter.title, 'One Piece');
      expect(chapter.chapter, 12);
      expect(chapter.kind, LocalMediaKind.manga);
      final volume = NameNormalizer.normalize(
        '/Manga/Berserk/Vol. 2/page.cbz',
      );
      expect(volume.title, 'Berserk');
      expect(volume.volume, 2);
      expect(
        NameNormalizer.normalize('/Downloads/Berserk Vol 02.zip').kind,
        LocalMediaKind.manga,
      );
      expect(
        NameNormalizer.normalize('/Books/Novel.epub').kind,
        LocalMediaKind.novel,
      );
    });

    test('classifies audio files as music and parses artist/title/album', () {
      final result = NameNormalizer.normalize(
        '/Music/Daft Punk/Random Access Memories/01 - Get Lucky.flac',
      );

      expect(result.kind, LocalMediaKind.music);
      expect(result.title, 'Get Lucky');
      expect(result.artist, 'Daft Punk');
      expect(result.album, 'Random Access Memories');
    });

    test('reads a music artist from the filename when folders are generic', () {
      final result = NameNormalizer.normalize('/storage/emulated/0/Download/Nirvana - Smells Like Teen Spirit.mp3');

      expect(result.kind, LocalMediaKind.music);
      expect(result.title, 'Smells Like Teen Spirit');
      expect(result.artist, 'Nirvana');
    });

    test('strips a leading track number from a plain music filename', () {
      final result = NameNormalizer.normalize('/Music/Album/07 Wonderwall.m4a');

      expect(result.kind, LocalMediaKind.music);
      expect(result.title, 'Wonderwall');
    });

    test('never classifies audio as a movie or series', () {
      for (final ext in ['.mp3', '.flac', '.opus', '.wav', '.m4a']) {
        expect(
          NameNormalizer.normalize('/Media/Some.2020.Song$ext').kind,
          LocalMediaKind.music,
        );
      }
    });

    test('episode titles do not split a season into separate works', () {
      final first = NameNormalizer.normalize(
        '/Shows/Breaking.Bad.S01E01.1080p.WEB-DL.mkv',
      );
      final second = NameNormalizer.normalize(
        '/Shows/Breaking.Bad.S01E02.1080p.WEB-DL.mkv',
      );

      expect(first.title, 'Breaking Bad');
      expect(second.title, 'Breaking Bad');
      expect(first.canonicalKey, second.canonicalKey);
    });

    test('drops the episode name that follows a bare episode number', () {
      final result = NameNormalizer.normalize(
        '/Shows/The.Walking.Dead.-.01.-.Days.Gone.Bye.mkv',
      );

      expect(result.title, 'The Walking Dead');
      expect(result.episode, 1);
    });

    test('keeps a work name that follows an episode marker', () {
      final result = NameNormalizer.normalize(
        '/Shows/S01E01 - Pilot.mkv',
      );

      expect(result.title, 'Pilot');
      expect(result.episode, 1);
    });

    test('uses the show folder when the filename only has the episode name', () {
      final result = NameNormalizer.normalize(
        '/Shows/Breaking Bad/Season 1/S01E01 - Pilot.mkv',
      );

      expect(result.title, 'Breaking Bad');
      expect(result.canonicalKey, 'breaking bad');
      expect(result.episode, 1);
    });
  });

  group('Smart Library work grouping', () {
    test('groups every episode of a season under one work', () {
      final items = [
        _item('/Shows/Breaking.Bad.S01E01.mkv'),
        _item('/Shows/Breaking.Bad.S01E02.mkv'),
        _item('/Shows/Breaking.Bad.S01E03.mkv'),
      ];

      final works = LocalWork.group(items);

      expect(works, hasLength(1));
      expect(works.single.title, 'Breaking Bad');
      expect(works.single.files, hasLength(3));
      expect(works.single.episodes, [1, 2, 3]);
      expect(works.single.missingEpisodes, isEmpty);
    });

    test('keeps seasons apart and reports the missing episode', () {
      final items = [
        _item('/Shows/Breaking.Bad.S01E01.mkv'),
        _item('/Shows/Breaking.Bad.S01E03.mkv'),
        _item('/Shows/Breaking.Bad.S02E01.mkv'),
      ];

      final works = LocalWork.group(items);

      expect(works, hasLength(2));
      final seasonOne = works.firstWhere((work) => work.season == 1);
      expect(seasonOne.missingEpisodes, [2]);
      final seasonTwo = works.firstWhere((work) => work.season == 2);
      expect(seasonTwo.episodes, [1]);
    });

    test('groups an episode named after its title with the rest of the season',
        () {
      final items = [
        _item('/Shows/Breaking Bad/Season 1/S01E01 - Pilot.mkv'),
        _item('/Shows/Breaking Bad/Season 1/Breaking.Bad.S01E02.mkv'),
        _item('/Shows/Breaking Bad/Season 1/S01E03.mkv'),
      ];

      final works = LocalWork.group(items);

      expect(works, hasLength(1));
      expect(works.single.title, 'Breaking Bad');
      expect(works.single.episodes, [1, 2, 3]);
    });
  });
}

LocalIndexedItem _item(String path) {
  final parsed = NameNormalizer.normalize(path);
  return LocalIndexedItem()
    ..canonicalKey = parsed.canonicalKey
    ..title = parsed.title
    ..kind = parsed.kind
    ..season = parsed.season
    ..episode = parsed.episode
    ..filePath = path
    ..fileSize = 1024
    ..modifiedAt = 0
    ..rawFilename = path.split('/').last
    ..confidence = parsed.confidence
    ..indexedAt = 0;
}
