import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/services/marketplace_taste_profile.dart';

/// Small stand-in for a catalogue entry; the profile only needs a name.
class _Entry {
  final String name;
  final int itemType;
  final List<String> tags;
  final List<String> languages;

  const _Entry(
    this.name, {
    this.itemType = 0,
    this.tags = const [],
    this.languages = const [],
  });

  @override
  String toString() => name;
}

MarketplaceTasteProfile _profile() => MarketplaceTasteProfile.build(const [
  TasteSeed(itemType: 0, tags: ['read', 'romance', 'drama'], language: 'fr'),
  TasteSeed(itemType: 0, tags: ['read', 'romance'], language: 'fr'),
  TasteSeed(itemType: 0, tags: ['read', 'romance', 'action'], language: 'en'),
  TasteSeed(
    itemType: 1,
    tags: ['watch', 'action'],
    language: 'fr',
    weight: 3,
    label: 'VoirAnime',
  ),
]);

List<TasteMatch<_Entry>> _rank(MarketplaceTasteProfile profile, List<_Entry> entries) {
  return profile.rank<_Entry>(
    entries,
    tagsOf: (entry) => entry.tags,
    itemTypeOf: (entry) => entry.itemType,
    nameOf: (entry) => entry.name,
    languagesOf: (entry) => entry.languages,
    exclude: (entry) => entry.name.startsWith('installed-'),
    limit: 5,
  );
}

void main() {
  group('MarketplaceTasteProfile.build', () {
    test('accumulates tag, medium and language weights', () {
      final profile = _profile();
      expect(profile.seedCount, 4);
      expect(profile.installedCount, 1);
      expect(profile.tagWeight('romance'), 3);
      expect(profile.tagWeight('action'), 4);
      expect(profile.mediumWeight(0), 3);
      expect(profile.mediumWeight(1), 3);
      expect(profile.languageWeight('FR'), 5);
    });

    test('normalises the tags it is given', () {
      final profile = MarketplaceTasteProfile.build(const [
        TasteSeed(itemType: 0, tags: [' Romance ', 'DRAMA']),
      ]);
      expect(profile.tagWeight('romance'), 1);
      expect(profile.tagWeight('drama'), 1);
    });

    test('an empty profile is empty and not usable', () {
      expect(MarketplaceTasteProfile.empty.isEmpty, isTrue);
      expect(MarketplaceTasteProfile.empty.isUsable, isFalse);
      expect(MarketplaceTasteProfile.build(const []).isEmpty, isTrue);
    });

    test('needs three seeds before it claims to know the user', () {
      final two = MarketplaceTasteProfile.build(const [
        TasteSeed(itemType: 0, tags: ['read']),
        TasteSeed(itemType: 0, tags: ['read']),
      ]);
      expect(two.isUsable, isFalse);
      expect(_profile().isUsable, isTrue);
    });

    test('a seed without tags still teaches the medium', () {
      final profile = MarketplaceTasteProfile.build(const [
        TasteSeed(itemType: 3),
      ]);
      expect(profile.isEmpty, isFalse);
      expect(profile.mediumWeight(3), 1);
    });
  });

  group('strongestSharedTag', () {
    test('ignores language tags so the reason reads like a taste', () {
      final profile = MarketplaceTasteProfile.build(const [
        TasteSeed(itemType: 0, tags: ['french'], language: 'fr'),
        TasteSeed(itemType: 0, tags: ['french'], language: 'fr'),
      ]);
      expect(profile.strongestSharedTag(const ['french']), isNull);
    });

    test('prefers the tag the user showed the most interest in', () {
      final profile = _profile();
      expect(
        profile.strongestSharedTag(const ['drama', 'action', 'romance']),
        'action',
      );
    });
  });

  group('matchOf', () {
    test('a source sharing the top tag beats an unrelated one', () {
      final profile = _profile();
      final fitting = profile.matchOf<_Entry>(
        entry: const _Entry('fitting', tags: ['read', 'romance']),
        tags: const ['read', 'romance'],
        itemType: 0,
      );
      final unrelated = profile.matchOf<_Entry>(
        entry: const _Entry('unrelated', tags: ['game']),
        tags: const ['game'],
        itemType: 4,
      );
      expect(fitting.score, greaterThan(unrelated.score));
      expect(fitting.tag, 'romance');
    });

    test('reports the installed source behind a shared tag', () {
      final profile = _profile();
      final match = profile.matchOf<_Entry>(
        entry: const _Entry('x'),
        tags: const ['watch', 'action'],
        itemType: 1,
      );
      expect(match.becauseOf, 'VoirAnime');
    });

    test('has no reason when nothing is shared', () {
      final match = _profile().matchOf<_Entry>(
        entry: const _Entry('x'),
        tags: const ['mecha'],
        itemType: 4,
      );
      expect(match.tag, isNull);
      expect(match.becauseOf, isNull);
    });
  });

  group('rank', () {
    test('orders by fit and drops installed sources', () {
      final ranked = _rank(_profile(), const [
        _Entry('installed-romance', tags: ['read', 'romance']),
        _Entry('weak', tags: ['mecha'], itemType: 4),
        _Entry('romance-source', tags: ['read', 'romance']),
        _Entry('action-source', tags: ['read', 'action', 'romance']),
      ]);
      expect(ranked.map((match) => match.entry.name), [
        'action-source',
        'romance-source',
      ]);
    });

    test('prefers the language the library is mostly in', () {
      final ranked = _rank(_profile(), const [
        _Entry('foreign', tags: ['read'], languages: ['de']),
        _Entry('local', tags: ['read'], languages: ['fr']),
      ]);
      expect(ranked.map((match) => match.entry.name), ['local', 'foreign']);
    });

    test('caps the list at the requested limit', () {
      final many = [
        for (var i = 0; i < 20; i++)
          _Entry('source-$i', tags: const ['read', 'romance']),
      ];
      expect(_rank(_profile(), many).length, 5);
    });

    test('is deterministic for equal scores', () {
      final entries = const [
        _Entry('zulu', tags: ['read', 'romance']),
        _Entry('alpha', tags: ['read', 'romance']),
      ];
      final first = _rank(_profile(), entries).map((m) => m.entry.name);
      final second = _rank(_profile(), entries.reversed.toList())
          .map((m) => m.entry.name);
      expect(first, ['alpha', 'zulu']);
      expect(second, first);
    });

    test('returns nothing when the profile knows nothing', () {
      expect(
        _rank(MarketplaceTasteProfile.empty, const [
          _Entry('anything', tags: ['read', 'romance']),
        ]),
        isEmpty,
      );
    });
  });
}
