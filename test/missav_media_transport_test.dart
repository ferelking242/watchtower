import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/services/anti_bot/browser_fetch.dart';

/// MissAV playback is decided by two independent things: the transport that
/// reaches Surrit at all, and the `Referer` that Surrit validates. These tests
/// pin both, because getting either wrong shows up as the same user-visible
/// symptom — a spinner followed by a failed stream.
void main() {
  const uuid = '96d8d22e-6c4c-455a-82e6-2f01f3c4c609';
  const master = 'https://surrit.com/$uuid/playlist.m3u8';
  const page = 'https://missav.ws/en/dldss-575';

  group('isMissAvMediaUrl', () {
    test('matches the master playlist and every segment form', () {
      expect(BrowserFetchService.isMissAvMediaUrl(master), isTrue);
      expect(
        BrowserFetchService.isMissAvMediaUrl('https://surrit.com/$uuid/720p/video.m3u8'),
        isTrue,
      );
      // Segments are served with a .jpeg name but carry MPEG-TS: matching on
      // the extension alone would let them bypass the referer fix.
      expect(
        BrowserFetchService.isMissAvMediaUrl('https://surrit.com/$uuid/1080p/video0.jpeg'),
        isTrue,
      );
      expect(
        BrowserFetchService.isMissAvMediaUrl('https://sub.surrit.com/$uuid/video0.ts'),
        isTrue,
      );
    });

    test('ignores other hosts, other schemes and junk', () {
      expect(BrowserFetchService.isMissAvMediaUrl(page), isFalse);
      expect(BrowserFetchService.isMissAvMediaUrl('https://notsurrit.com/a.m3u8'), isFalse);
      expect(BrowserFetchService.isMissAvMediaUrl('http://surrit.com/a.m3u8'), isFalse);
      expect(BrowserFetchService.isMissAvMediaUrl('not a url'), isFalse);
      expect(BrowserFetchService.isMissAvMediaUrl(''), isFalse);
    });
  });

  group('applyMissAvMediaReferer', () {
    test('keeps a MissAV page referer as-is', () {
      final result = BrowserFetchService.applyMissAvMediaReferer(master, {
        'Referer': page,
        'User-Agent': 'libmpv/2.2.0',
      });

      expect(result['Referer'], page);
      expect(result['User-Agent'], 'libmpv/2.2.0');
    });

    test('replaces a self-referential surrit referer with the site origin', () {
      // Surrit refuses its own host as a referer exactly like a missing one,
      // so the helper must not pass the media URL through.
      final result = BrowserFetchService.applyMissAvMediaReferer(master, {
        'Referer': master,
      });

      expect(result['Referer'], 'https://missav.ws/');
    });

    test('adds the referer when the map has none', () {
      final result = BrowserFetchService.applyMissAvMediaReferer(
        master,
        {'User-Agent': 'libmpv/2.2.0'},
      );

      expect(result['Referer'], 'https://missav.ws/');
    });

    test('does not mutate the caller map', () {
      final original = <String, String>{'Referer': master};
      BrowserFetchService.applyMissAvMediaReferer(master, original);

      expect(original['Referer'], master);
    });

    test('leaves non-media requests untouched', () {
      final headers = <String, String>{'Referer': page};
      expect(
        BrowserFetchService.applyMissAvMediaReferer('https://missav.ws/en/new', headers),
        headers,
      );
    });
  });

  group('isMissAvHlsPlaylistRefusal', () {
    test('treats a Surrit 403 on a playlist as a client verdict', () {
      expect(BrowserFetchService.isMissAvHlsPlaylistRefusal(master, 403), isTrue);
    });

    test('does not claim other statuses or other hosts', () {
      expect(BrowserFetchService.isMissAvHlsPlaylistRefusal(master, 404), isFalse);
      expect(BrowserFetchService.isMissAvHlsPlaylistRefusal(page, 403), isFalse);
    });
  });
}
