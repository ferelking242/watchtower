import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/services/anti_bot/anti_bot_detection.dart';

/// Regression tests for the “Cloudflare challenge while the WebView shows the
/// homepage” bug: 403/503 alone must never be classified as Cloudflare, and a
/// normal page must never be reported as a resolved challenge.
void main() {
  group('Cloudflare detection — HTTP responses', () {
    test('Test 1: 403 without Cloudflare evidence is NOT Cloudflare', () {
      final a = assessHttpResponse(
        statusCode: 403,
        headers: {'server': 'nginx'},
        body: '{"error":"forbidden"}',
      );
      expect(a.challenge, isFalse);
      expect(a.blocked, isFalse);
      expect(a.cloudflareInvolved, isFalse);
      expect(a.pageType, AntiBotPageType.unknown);
    });

    test('Test 2: 403 + Server: cloudflare → block only with a block page',
        () {
      final plain = assessHttpResponse(
        statusCode: 403,
        headers: {'Server': 'cloudflare'},
        body: '{"error":"rate limited"}',
      );
      expect(plain.challenge, isFalse);
      // The CDN header alone is not proof of a block page.
      expect(plain.blocked, isFalse);

      final blocked = assessHttpResponse(
        statusCode: 403,
        headers: {'server': 'Cloudflare'},
        body: '<html><head><title>Attention Required! | Cloudflare</title>'
            '</head><body>You have been blocked</body></html>',
      );
      expect(blocked.blocked, isTrue);
      expect(blocked.challenge, isFalse);
      expect(blocked.cloudflareInvolved, isTrue);
    });

    test('Test 3: 503 without Cloudflare is NOT automatically Cloudflare', () {
      final a = assessHttpResponse(
        statusCode: 503,
        headers: {'content-type': 'text/html'},
        body: '<html><body>Service temporarily unavailable</body></html>',
      );
      expect(a.challenge, isFalse);
      expect(a.blocked, isFalse);
      expect(a.cloudflareInvolved, isFalse);
    });

    test('Test 4: 503 + a real Cloudflare challenge page IS a challenge', () {
      final a = assessHttpResponse(
        statusCode: 503,
        headers: {'server': 'cloudflare', 'cf-ray': 'abc123-CDG'},
        body: '<html><title>Just a moment...</title>'
            '<script src="/cdn-cgi/challenge-platform/h/b/orchestrate/chl_page/v1">'
            '</script></html>',
      );
      expect(a.challenge, isTrue);
      expect(a.cloudflareInvolved, isTrue);
    });

    test('Test 5: HTML "Just a moment..." → challenge (even with HTTP 200)',
        () {
      final a = assessHttpResponse(
        statusCode: 200,
        headers: {'content-type': 'text/html'},
        body: '<html><head><title>Just a moment...</title></head><body>'
            'Checking your browser before accessing the site.</body></html>',
      );
      expect(a.pageType, AntiBotPageType.challenge);
    });

    test('Test 6: normal homepage → NORMAL, never a challenge', () {
      final a = assessHttpResponse(
        statusCode: 200,
        headers: {'server': 'cloudflare', 'cf-ray': 'x'},
        body: '<html><title>My site</title><body>Hello world</body></html>',
      );
      expect(a.pageType, AntiBotPageType.normal);
      expect(a.challenge, isFalse);
      expect(a.blocked, isFalse);
      // CDN involvement is still reported for diagnostics.
      expect(a.cloudflareInvolved, isTrue);
    });

    test('challenge markers in JavaScript/JSON payloads are not page challenges',
        () {
      const sourceLikeBody = '''
        const markers = [
          "just a moment",
          "checking your browser",
          "challenge-platform",
          "cf-chl",
          "attention required"
        ];
      ''';

      for (final contentType in [
        'application/javascript; charset=utf-8',
        'application/json; charset=utf-8',
      ]) {
        final a = assessHttpResponse(
          statusCode: 200,
          headers: {
            'server': 'cloudflare',
            'cf-ray': 'abc123-CDG',
            'content-type': contentType,
          },
          body: sourceLikeBody,
        );

        expect(a.pageType, AntiBotPageType.normal, reason: contentType);
        expect(a.challenge, isFalse, reason: contentType);
        expect(a.blocked, isFalse, reason: contentType);
        expect(a.cloudflareInvolved, isTrue, reason: contentType);
      }
    });

    test('cf-mitigated challenge header remains actionable for JavaScript', () {
      final a = assessHttpResponse(
        statusCode: 200,
        headers: {
          'content-type': 'application/javascript',
          'cf-mitigated': 'challenge',
        },
        body: 'const app = true;',
      );
      expect(a.challenge, isTrue);
      expect(a.evidence, contains('header:cf-mitigated=challenge'));
    });

    test('a healthy page may embed the challenge script without being one',
        () {
      // Bot Fight Mode injects /cdn-cgi/challenge-platform/... into every page
      // of a protected zone and many sites embed a Turnstile widget in their
      // own forms. Treating those as an interstitial opened the bypass panel
      // and raised the toast on sources that were never blocked.
      final healthy = assessHttpResponse(
        statusCode: 200,
        headers: {
          'server': 'cloudflare',
          'cf-ray': 'abc123-CDG',
          'content-type': 'text/html; charset=utf-8',
        },
        body: '<html><head><title>My site</title></head><body>'
            '<h1>Videos</h1>'
            '<script src="/cdn-cgi/challenge-platform/scripts/jsd/main.js">'
            '</script>'
            '<form><div class="cf-turnstile" data-sitekey="x"></div></form>'
            '</body></html>',
      );
      expect(healthy.pageType, AntiBotPageType.normal);
      expect(healthy.challenge, isFalse);
      expect(healthy.blocked, isFalse);
      // CDN involvement stays reported for diagnostics.
      expect(healthy.cloudflareInvolved, isTrue);

      // The same markers on an actual refusal are a real challenge.
      final refused = assessHttpResponse(
        statusCode: 403,
        headers: {
          'server': 'cloudflare',
          'cf-ray': 'abc123-CDG',
          'content-type': 'text/html',
        },
        body: '<html><title>My site</title><body>'
            '<script src="/cdn-cgi/challenge-platform/scripts/jsd/main.js">'
            '</script></body></html>',
      );
      expect(refused.pageType, AntiBotPageType.challenge);
      expect(refused.cloudflareInvolved, isTrue);
    });

    test(
      'a playable HTML page with generic “un instant” copy is not a challenge',
      () {
        final page = assessHttpResponse(
          statusCode: 200,
          headers: {
            'server': 'cloudflare',
            'cf-ray': 'abc123-CDG',
            'content-type': 'text/html; charset=utf-8',
          },
          body: '<!doctype html><html><head><title>Episode</title>'
              '<script>const internal = "cf_chl";'
              'const path = "/cdn-cgi/challenge-platform/scripts/jsd/main.js";'
              '</script></head><body class="has-player">'
              '<h1>Episode 706</h1><p>Disponible en un instant.</p>'
              '<video src="/stream.m3u8"></video>'
              '<div class="cf-turnstile" data-sitekey="x"></div>'
              '</body></html>',
        );

        expect(page.pageType, AntiBotPageType.normal);
        expect(page.challenge, isFalse);
        expect(page.cloudflareInvolved, isTrue);
        expect(page.isHttpError, isFalse);
      },
    );

    test(
      'Cloudflare challenge script markers remain actionable on a refusal',
      () {
        final page = assessHttpResponse(
          statusCode: 403,
          headers: {
            'server': 'cloudflare',
            'content-type': 'text/html; charset=utf-8',
          },
          body: '<html><body><script>window.cf_chl_opt = {};'
              '</script></body></html>',
        );

        expect(page.pageType, AntiBotPageType.challenge);
        expect(page.challenge, isTrue);
        expect(page.evidence, contains('body:cf_chl'));
      },
    );

    test('a visible French verification page is still a 200 challenge', () {
      final page = assessHttpResponse(
        statusCode: 200,
        headers: {
          'server': 'cloudflare',
          'cf-ray': 'abc123-CDG',
          'content-type': 'text/html; charset=utf-8',
        },
        body: '<html><head><title>Un instant…</title>'
            '<script src="/cdn-cgi/challenge-platform/chl_page"></script>'
            '</head><body><p>Vérification de sécurité en cours.</p>'
            '<p>Activez JavaScript pour continuer.</p></body></html>',
      );

      expect(page.pageType, AntiBotPageType.challenge);
      expect(page.challenge, isTrue);
      expect(page.isHttpError, isFalse);
    });

    test('Test 7: a JSON API 403 is never rewritten as Cloudflare', () {
      final a = assessHttpResponse(
        statusCode: 403,
        headers: {'server': 'cloudflare'},
        body: '{"errors":[{"message":"Invalid API key"}]}',
      );
      expect(a.challenge, isFalse);
      expect(a.blocked, isFalse);
      // Message layer agrees with the response layer.
      expect(
        assessErrorMessage('HTTP 403 — access denied').cloudflareInvolved,
        isFalse,
      );
      expect(
        assessErrorMessage('Failed to bypass Cloudflare').cloudflareInvolved,
        isTrue,
      );
    });
  });

  group('Cloudflare detection — bypass URL and WebView pages', () {
    test('Test 8: the bypass URL is the exact failing URL, never the site root',
        () {
      expect(
        resolveBypassUrl('https://imhentai.xxx/api/search?page=1'),
        'https://imhentai.xxx/api/search?page=1',
      );
      expect(resolveBypassUrl('not a url'), isNull);
      expect(resolveBypassUrl('ftp://site.com/x'), isNull);
    });

    test('Test 9: a healthy page without clearance is never “resolved”', () {
      final page = parsePageProbe(
        '{"ok":true,"title":"Home","text":"Welcome to the site"}',
      );
      expect(page.pageType, AntiBotPageType.normal);
      // No cf_clearance cookie → nothing was bypassed, so no “resolved” claim.
      expect(
        canMarkChallengeResolved(
          challengeSeen: false,
          cfClearancePresent: false,
          currentPage: page.pageType,
        ),
        isFalse,
      );
    });

    test('Test 9b: an auto-solved managed challenge still resolves', () {
      // Cloudflare can serve a managed challenge that clears between two
      // probes: the page is already normal while cf_clearance exists. That
      // must resolve, otherwise the source stays stuck on the empty state.
      expect(
        canMarkChallengeResolved(
          challengeSeen: false,
          cfClearancePresent: true,
          currentPage: AntiBotPageType.normal,
        ),
        isTrue,
      );
    });

    test('Test 9c: a French Cloudflare interstitial is a challenge', () {
      // Cloudflare localises the page; the app must not report “no challenge”
      // just because the markers are not English.
      final page = parsePageProbe(
        '{"ok":true,"title":"Un instant…","text":'
        '"Vérification de sécurité en cours. Ce site utilise un service de '
        'sécurité pour se protéger."}',
      );
      expect(page.pageType, AntiBotPageType.challenge);
      expect(page.cloudflareInvolved, isTrue);
    });

    test('Test 10: a real challenge page is detected in the WebView probe', () {
      final page = parsePageProbe(
        '{"ok":true,"title":"Just a moment...","text":"Verify you are human"}',
      );
      expect(page.pageType, AntiBotPageType.challenge);
      expect(
        canMarkChallengeResolved(
          challengeSeen: true,
          cfClearancePresent: true,
          // Still on the challenge page → not resolved.
          currentPage: AntiBotPageType.challenge,
        ),
        isFalse,
      );
    });

    test('Test 11: cf_clearance + challenge cleared → retry is allowed', () {
      expect(
        canMarkChallengeResolved(
          challengeSeen: true,
          cfClearancePresent: true,
          currentPage: AntiBotPageType.normal,
        ),
        isTrue,
      );
      // Challenge seen and cleared, but cookie missing → no “resolved” claim.
      expect(
        canMarkChallengeResolved(
          challengeSeen: true,
          cfClearancePresent: false,
          currentPage: AntiBotPageType.normal,
        ),
        isFalse,
      );
    });

    test('Test 11b: an unclassifiable post-challenge page still resolves', () {
      // After solving a challenge the WebView often lands on an API JSON body
      // or a redirect the text probe cannot classify (`unknown`). As long as
      // cf_clearance is present the bypass is real, so the panel must persist
      // it and mark the source resolved — otherwise the app kept throwing the
      // user back onto the same challenge.
      expect(
        canMarkChallengeResolved(
          challengeSeen: true,
          cfClearancePresent: true,
          currentPage: AntiBotPageType.unknown,
        ),
        isTrue,
      );
      // No cookie → still not resolved, whatever the page type.
      expect(
        canMarkChallengeResolved(
          challengeSeen: true,
          cfClearancePresent: false,
          currentPage: AntiBotPageType.unknown,
        ),
        isFalse,
      );
      // A page still showing the challenge never resolves.
      expect(
        canMarkChallengeResolved(
          challengeSeen: true,
          cfClearancePresent: true,
          currentPage: AntiBotPageType.challenge,
        ),
        isFalse,
      );
    });

    test('Test 12: extension 403 vs WebView 200 are distinct states', () {
      final api = assessHttpResponse(
        statusCode: 403,
        headers: {'server': 'cloudflare'},
        body: '{"error":"forbidden"}',
      );
      final webViewPage = parsePageProbe(
        '{"ok":true,"title":"Home","text":"Welcome"}',
      );
      // The API was refused…
      expect(api.challenge, isFalse);
      // …but the page loads normally: no challenge to report.
      expect(webViewPage.pageType, AntiBotPageType.normal);
      expect(
        canMarkChallengeResolved(
          challengeSeen: false,
          cfClearancePresent: false,
          currentPage: webViewPage.pageType,
        ),
        isFalse,
      );
    });

    test('a Cloudflare block page in the WebView is not a challenge', () {
      final page = parsePageProbe(
        '{"ok":true,"title":"Attention Required! | Cloudflare",'
        '"text":"You have been blocked"}',
      );
      expect(page.pageType, AntiBotPageType.blocked);
      expect(page.challenge, isFalse);
    });
  });

  group('Cloudflare detection — message heuristics', () {
    test('plain 403/503/timeout messages are not Cloudflare', () {
      for (final msg in [
        'HTTP 403 Forbidden',
        'statusCode: 403',
        '503 Service Unavailable',
        'Connection timeout',
        'Invalid OAuth code_challenge',
      ]) {
        final a = assessErrorMessage(msg);
        expect(a.cloudflareInvolved, isFalse, reason: msg);
        expect(a.challenge, isFalse, reason: msg);
      }
    });

    test('an extension challenge message is actionable', () {
      // MissAV (and other extensions) report the interstitial in their own
      // words; that phrase must open the bypass panel, not the error screen.
      final a = assessErrorMessage(
        'Error: MissAV: Cloudflare challenge (HTTP 403) — '
        'https://missav.ws/en/new?sort=views',
      );
      expect(a.challenge, isTrue);
      expect(a.cloudflareInvolved, isTrue);
      expect(isCloudflareError('MissAV: Cloudflare challenge — https://x.y/z'),
          isTrue);
      // A bare “challenge” stays ignored.
      expect(isCloudflareError('invalid OAuth code_challenge'), isFalse);
    });

    test('a Surrit refusal is not a challenge the browser can clear', () {
      // MissAV playback fails with a plain media error when the CDN refuses the
      // client. Raising "Battre le challenge" there opened a WebView on a
      // healthy page that could change nothing, which is exactly the dead
      // button users reported. Only real interstitial markers may open it.
      const surritError =
          'Failed to open https://surrit.com/96d8d22e/playlist.m3u8 '
          '(HTTP 403): Failed to open segment';
      expect(isCloudflareError(surritError), isFalse);
      expect(isCloudflareError('HTTP 403'), isFalse);
      expect(isCloudflareError(null), isFalse);
    });

    test('real Cloudflare markers are detected', () {
      expect(assessErrorMessage('Just a moment...').challenge, isTrue);
      expect(assessErrorMessage('Failed to bypass Cloudflare').blocked, isTrue);
      expect(
        assessErrorMessage('Attention Required! | Cloudflare').blocked,
        isTrue,
      );
    });

    test('diagnostic logs never contain query values', () {
      expect(
        redactUrl('https://site.com/api?token=secret&page=1'),
        'https://site.com/api?redacted',
      );
      expect(redactUrl('https://site.com/path'), 'https://site.com/path');
      final line = antiBotLogLine(
        assessment: assessHttpResponse(
          statusCode: 403,
          headers: {'server': 'cloudflare', 'cf-ray': 'abc'},
          body: '',
        ),
        url: 'https://site.com/api?token=secret',
        statusCode: 403,
        headers: {'server': 'cloudflare'},
      );
      expect(line, contains('pageType=unknown'));
      expect(line, contains('httpError=true'));
      expect(line, isNot(contains('secret')));
    });
  });
}
