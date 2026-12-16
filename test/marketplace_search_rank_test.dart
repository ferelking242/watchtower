import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/modules/browse/marketplace_search_rank.dart';
import 'package:watchtower/utils/intelligent_search.dart';

int score(String query, {required String name, String? lang, String? siteUrl}) =>
    extensionSearchScore(
      normalizedQuery: normalizeTitle(query),
      name: name,
      lang: lang,
      siteUrl: siteUrl,
    );

void main() {
  group('extensionSearchScore', () {
    test('an exact name beats every other field', () {
      expect(score('xvideos', name: 'Xvideos'), 0);
      expect(
        score('xvideos', name: 'Xvideos', lang: 'xvideos', siteUrl: 'xvideos'),
        0,
      );
    });

    test('name hits rank before metadata hits', () {
      final exact = score('eporner', name: 'Éporner');
      final prefix = score('eporner', name: 'Eporner Mirror');
      final word = score('tube', name: 'Porn Tube');
      final substring = score('tube', name: 'PornTube');
      final language = score('tube', name: 'Éporner', lang: 'tube');
      final url = score('tube', name: 'Éporner', siteUrl: 'https://tube.example');

      expect(exact, lessThan(prefix));
      expect(prefix, lessThan(word));
      expect(word, lessThan(substring));
      expect(substring, lessThan(language));
      expect(language, lessThan(url));
    });

    test('accents are folded on both sides', () {
      // The old filter compared raw lower-case strings, so "eporner" never
      // matched "Éporner".
      expect(score('eporner', name: 'Éporner'), 0);
      expect(score('éporner', name: 'Eporner'), 0);
      expect(score('xvideo', name: 'XVIDEOS'), 1);
    });

    test('non-matching entries score -1', () {
      expect(score('xvideo', name: 'Éporner', lang: 'fr'), -1);
      expect(score('', name: 'Xvideos'), -1);
    });

    test('a query naming one extension sorts it above later matches', () {
      final entries = <(String, String?)>[
        ('Éporner', 'de'),
        ('Xvideos', 'en'),
        ('XNXX', 'en'),
        ('Xvideos Premium', 'en'),
      ];
      // Mirrors the marketplace: non-matches are dropped, then ranked.
      final ranked =
          entries
              .where((e) => score('xvideo', name: e.$1, lang: e.$2) >= 0)
              .toList()
            ..sort(
              (a, b) => score('xvideo', name: a.$1, lang: a.$2).compareTo(
                score('xvideo', name: b.$1, lang: b.$2),
              ),
            );
      expect(ranked.map((e) => e.$1), ['Xvideos', 'Xvideos Premium']);
    });
  });
}
