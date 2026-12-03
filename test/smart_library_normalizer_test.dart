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

    test('groups "Naruto ep 1" and "Naruto ep 4" under one work', () {
      final first = NameNormalizer.normalize(
        '/storage/emulated/0/Download/Naruto ep 1.mp4',
      );
      final fourth = NameNormalizer.normalize(
        '/storage/emulated/0/Download/Naruto ep 4.mp4',
      );

      expect(first.title, 'Naruto');
      expect(first.episode, 1);
      expect(fourth.title, 'Naruto');
      expect(fourth.episode, 4);
      expect(first.canonicalKey, fourth.canonicalKey);
    });

    test('sets TikTok clips aside under the app, not as episodes', () {
      final result = NameNormalizer.normalize(
        '/storage/emulated/0/TikTok/funny_dance.mp4',
      );

      expect(result.kind, LocalMediaKind.social);
      expect(result.canonicalKey, 'social:tiktok');
      expect(result.title, 'Funny dance');
      expect(result.episode, isNull);
    });

    test('keeps Instagram Reels under Instagram, not a generic bucket', () {
      final result = NameNormalizer.normalize(
        '/storage/emulated/0/Instagram/Reels/reel_12345.mp4',
      );

      expect(result.kind, LocalMediaKind.social);
      expect(result.canonicalKey, 'social:instagram');
    });

    test('does not mistake a movie folder for a social app', () {
      final result = NameNormalizer.normalize(
        '/Movies/Interstellar.2014.1080p.BluRay.mkv',
      );

      expect(result.kind, LocalMediaKind.movie);
      expect(result.title, 'Interstellar');
    });

    test('does not turn a movie whose title starts with an app name into a clip', () {
      final result = NameNormalizer.normalize(
        '/Movies/Threads.1984.1080p.BluRay.mkv',
      );

      expect(result.kind, isNot(LocalMediaKind.social));
      expect(result.title, 'Threads');
    });

    test('reads the app from a screen recording filename', () {
      final tiktok = NameNormalizer.normalize(
        '/storage/emulated/0/DCIM/ScreenRecorder/'
        'Screen_Recording_20261129_063536_TikTok.mp4',
      );
      final youtube = NameNormalizer.normalize(
        '/storage/emulated/0/DCIM/ScreenRecorder/'
        'Screen_Recording_20261106_200315_YouTube.mp4',
      );

      expect(tiktok.kind, LocalMediaKind.social);
      expect(tiktok.canonicalKey, 'social:tiktok');
      expect(tiktok.title, 'TikTok 2026-11-29 06:35');
      expect(tiktok.episode, isNull);
      expect(youtube.kind, LocalMediaKind.social);
      expect(youtube.canonicalKey, 'social:youtube');
      expect(youtube.title, 'YouTube 2026-11-06 20:03');
    });

    test('recognizes a suffixed social folder such as TikTokYou', () {
      final result = NameNormalizer.normalize(
        '/storage/emulated/0/Download/TikTokYou/'
        '0da43e2849844cd5021da087ea3cd1ff (1).mp4',
      );

      expect(result.kind, LocalMediaKind.social);
      expect(result.canonicalKey, 'social:tiktok');
      expect(result.title, 'TikTok clip');
      expect(result.episode, isNull);
    });

    test('treats a plain screen recording as a clip, not a series', () {
      final result = NameNormalizer.normalize(
        '/storage/emulated/0/DCIM/ScreenRecorder/'
        'Screen_Recording_20261129_202133.mp4',
      );

      // Personal capture, not a film: sending it to TMDB matched the wrong
      // movie. It stays a camera clip with a readable title.
      expect(result.kind, LocalMediaKind.social);
      expect(result.canonicalKey, 'social:camera');
      expect(result.title, 'Screen Recording 2026-11-29 20:21');
      expect(result.season, isNull);
      expect(result.episode, isNull);
    });

    test('gives an opaque camera clip a readable date instead of a hash', () {
      final result = NameNormalizer.normalize(
        '/storage/emulated/0/DCIM/Camera/'
        '01f1543393ce7e3e291a1fc53d243538_1763215919452.mp4',
      );

      expect(result.kind, LocalMediaKind.social);
      expect(result.canonicalKey, 'social:camera');
      expect(result.title, startsWith('Clip '));
      expect(result.episode, isNull);
      expect(result.chapter, isNull);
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

    test('groups every season under one work and reports per-season gaps', () {
      final items = [
        _item('/Shows/Breaking.Bad.S01E01.mkv'),
        _item('/Shows/Breaking.Bad.S01E03.mkv'),
        _item('/Shows/Breaking.Bad.S02E01.mkv'),
      ];

      final works = LocalWork.group(items);

      expect(works, hasLength(1));
      final work = works.single;
      expect(work.seasons, [1, 2]);
      expect(work.seasonLabel, 'S1–S2');
      expect(work.episodeCount, 3);
      expect(work.missingEpisodes, [2]);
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

    test('groups social clips per app and keeps them out of the series', () {
      final items = [
        _item('/storage/emulated/0/TikTok/clip_one.mp4'),
        _item('/storage/emulated/0/TikTok/clip_two.mp4'),
        _item('/storage/emulated/0/Instagram/Reels/reel_1.mp4'),
      ];

      final works = LocalWork.group(items);

      expect(works, hasLength(2));
      final tiktok = works.firstWhere(
        (work) => work.canonicalKey == 'social:tiktok',
      );
      expect(tiktok.isSocial, isTrue);
      expect(tiktok.isSeries, isFalse);
      expect(tiktok.title, 'TikTok');
      expect(tiktok.fileCount, 2);
      expect(tiktok.season, isNull);
    });

    test('keeps a social card tied to its app after a title edit', () {
      final item = _item('/storage/emulated/0/TikTok/clip_one.mp4')
        ..title = 'My clip'
        ..canonicalKey = 'my clip';

      final work = LocalWork.group([item]).single;

      expect(work.isSocial, isTrue);
      expect(work.canonicalKey, 'social:tiktok');
      expect(work.title, 'TikTok');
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
