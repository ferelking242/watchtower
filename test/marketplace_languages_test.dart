import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/modules/browse/marketplace_languages.dart';

void main() {
  group('effectiveMarketplaceLanguages', () {
    test('an empty selection follows the device language', () {
      expect(
        effectiveMarketplaceLanguages(const {}, const Locale('fr')),
        {'french'},
      );
    });

    test('an unknown device language disables the filter', () {
      // Filtering on a language the vocabulary does not know would empty the
      // catalogue, so the safest answer is "no filter".
      expect(effectiveMarketplaceLanguages(const {}, const Locale('xx')), isEmpty);
      expect(effectiveMarketplaceLanguages(const {}, null), isEmpty);
    });

    test('the all sentinel wins over any device language', () {
      expect(
        effectiveMarketplaceLanguages({
          kMarketplaceAllLanguages,
        }, const Locale('fr')),
        isEmpty,
      );
    });

    test('an explicit selection is used as-is', () {
      expect(
        effectiveMarketplaceLanguages({'english', 'japanese'}, const Locale('fr')),
        {'english', 'japanese'},
      );
    });
  });

  group('marketplaceEntryMatchesLanguages', () {
    test('everything passes when there is no filter', () {
      expect(marketplaceEntryMatchesLanguages(const ['pt'], const {}), isTrue);
    });

    test('multilingual entries always pass', () {
      expect(
        marketplaceEntryMatchesLanguages(const ['multi'], {'french'}),
        isTrue,
      );
      expect(
        marketplaceEntryMatchesLanguages(const ['fr'], {'multilingual'}),
        isTrue,
      );
    });

    test('an entry with no known language is kept', () {
      // Hiding it would be a guess about content the catalogue does not
      // describe.
      expect(marketplaceEntryMatchesLanguages(const [], {'french'}), isTrue);
      expect(marketplaceEntryMatchesLanguages(const ['zz'], {'french'}), isTrue);
    });

    test('a declared language must be in the selection', () {
      expect(marketplaceEntryMatchesLanguages(const ['fr'], {'french'}), isTrue);
      expect(
        marketplaceEntryMatchesLanguages(const ['pt'], {'french'}),
        isFalse,
      );
      expect(
        marketplaceEntryMatchesLanguages(const ['pt', 'en'], {'french'}),
        isFalse,
      );
    });
  });

  group('catalogueLanguageTags', () {
    test('keeps vocabulary order and drops duplicates', () {
      final tags = catalogueLanguageTags([
        const ['pt', 'fr'],
        const ['fr'],
        const ['zz'],
      ]);
      expect(tags, ['french', 'portuguese']);
    });

    test('is empty for a catalogue with no declared language', () {
      expect(catalogueLanguageTags([const [], const []]), isEmpty);
    });
  });

  group('describeMarketplaceLanguages', () {
    String name(String tag) => tag;

    test('the all sentinel renders as a single marker', () {
      expect(
        describeMarketplaceLanguages({kMarketplaceAllLanguages}, null, name),
        '*',
      );
    });

    test('an empty selection describes the device language', () {
      expect(
        describeMarketplaceLanguages(const {}, const Locale('fr'), name),
        'french',
      );
    });

    test('several languages are sorted', () {
      expect(
        describeMarketplaceLanguages({'japanese', 'english'}, null, name),
        'english, japanese',
      );
    });
  });

  group('flags', () {
    test('every language tag has a flag', () {
      for (final tag in [
        'french',
        'english',
        'japanese',
        'korean',
        'chinese',
        'spanish',
        'portuguese',
        'italian',
        'german',
        'arabic',
        'russian',
        'multilingual',
      ]) {
        expect(marketplaceLanguageFlag(tag), isNotEmpty, reason: tag);
      }
    });

    test('an unknown tag falls back to a neutral glyph', () {
      expect(marketplaceLanguageFlag('klingon'), '\u{1F5FA}');
    });
  });
}
