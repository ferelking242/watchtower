import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:watchtower/services/anti_bot/browser_fetch.dart';
import 'package:watchtower/services/http/offline_interceptor.dart';

/// MissAV playback is decided by one thing: the `Referer` Surrit validates.
///
/// Verified against the live CDN — no referer or a non-MissAV one gets a
/// 4545-byte "Attention Required" 403, a `missav.ws` page gets the playlist,
/// and the `User-Agent` and TLS stack make no difference (curl, Dart's
/// `HttpClient` and the Rust client all behave identically).
///
/// A wrong referer shows up as the user's symptom: a spinner, then a dead
/// stream. These tests pin the helper that builds the value, the interceptor
/// that enforces it on every hop, and the browser-UA handling around it.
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

  group('MissAvMediaRefererInterceptor', () {
    Future<Map<String, String>> intercept(
      String url,
      Map<String, String> headers,
    ) async {
      final request = http.Request('GET', Uri.parse(url))
        ..headers.addAll(headers);
      final out = await MissAvMediaRefererInterceptor()
          .interceptRequest(request: request);
      return out.headers;
    }

    test('replaces a self-referential surrit referer', () async {
      final headers = await intercept(master, {'Referer': master});
      expect(headers['Referer'], 'https://missav.ws/');
    });

    test('adds the site origin referer when the map has none', () async {
      final headers = await intercept(master, {'User-Agent': 'libmpv/2.2.0'});
      expect(headers['Referer'], 'https://missav.ws/');
      expect(headers['User-Agent'], 'libmpv/2.2.0');
    });

    test('keeps a MissAV page referer', () async {
      final headers = await intercept(master, {'Referer': page});
      expect(headers['Referer'], page);
    });

    test('handles the lowercase casing dart:io uses for referer', () async {
      // `http` keys headers case-insensitively, so the helper has to find the
      // entry whatever casing the extension used, then rewrite its value.
      final headers = await intercept(master, {'referer': master});
      expect(headers['Referer'], 'https://missav.ws/');
    });

    test('leaves non-media requests untouched', () async {
      final headers = await intercept('https://missav.ws/en/new', {});
      expect(headers.containsKey('Referer'), isFalse);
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