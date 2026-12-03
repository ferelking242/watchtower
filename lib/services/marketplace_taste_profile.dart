import 'package:flutter/foundation.dart';
import 'package:watchtower/models/catalog_taxonomy.dart';

/// One thing the user already consumes, reduced to what the catalogue can
/// match on: a library row, a history row, or a source they installed.
@immutable
class TasteSeed {
  /// Catalogue item type (`ItemType.index`, or `7` for subtitle providers).
  final int itemType;

  /// Catalogue tags, already normalised (see [CatalogTaxonomy.normalize]).
  final List<String> tags;

  /// Declared language code of the row, when it has one.
  final String? language;

  /// How strongly this seed speaks for the user. A favourite weighs more than
  /// a row that was merely added, and an installed source more than a single
  /// library entry.
  final int weight;

  /// Source name, for installed-source seeds. Only used to word the reason.
  final String? label;

  const TasteSeed({
    required this.itemType,
    this.tags = const [],
    this.language,
    this.weight = 1,
    this.label,
  });
}

/// A catalogue entry that fits what the user already consumes.
@immutable
class TasteMatch<T> {
  final T entry;

  /// 0..7. Only meaningful relative to the other matches of the same profile.
  final double score;

  /// The shared tag that produced [score], when one did.
  final String? tag;

  /// Installed source whose tags produced [score], when one did.
  final String? becauseOf;

  const TasteMatch({
    required this.entry,
    required this.score,
    this.tag,
    this.becauseOf,
  });
}

/// What the catalogue learned from the user's library, history and installed
/// sources.
///
/// The profile is built once per catalogue load and then answers "does this
/// entry fit?" in constant time, so ranking a few thousand sources costs one
/// pass with no allocation per comparison.
///
/// Nothing here is a usage statistic: weights come from data the user already
/// owns (library rows, opened items, installed sources) and are never shown as
/// numbers. The UI only reads [TasteMatch.tag] / [TasteMatch.becauseOf] to
/// explain a pick in words.
@immutable
class MarketplaceTasteProfile {
  /// Tag → accumulated weight.
  final Map<String, int> tagWeights;

  /// Item type → accumulated weight.
  final Map<int, int> mediumWeights;

  /// Language code → accumulated weight.
  final Map<String, int> languageWeights;

  /// Tag → installed source that contributed the most to it, for the reason.
  final Map<String, String> tagSources;

  /// How many seeds were folded in. Zero means nothing is known.
  final int seedCount;

  /// How many of those seeds were installed sources.
  final int installedCount;

  final int _maxTag;
  final int _maxMedium;
  final int _maxLanguage;

  /// Below this the profile is a guess built from one or two rows, which is not
  /// enough to call a recommendation. The section stays hidden instead.
  static const int minSeeds = 3;

  const MarketplaceTasteProfile._({
    required this.tagWeights,
    required this.mediumWeights,
    required this.languageWeights,
    required this.tagSources,
    required this.seedCount,
    required this.installedCount,
    required int maxTag,
    required int maxMedium,
    required int maxLanguage,
  }) : _maxTag = maxTag,
       _maxMedium = maxMedium,
       _maxLanguage = maxLanguage;

  static const MarketplaceTasteProfile empty = MarketplaceTasteProfile._(
    tagWeights: {},
    mediumWeights: {},
    languageWeights: {},
    tagSources: {},
    seedCount: 0,
    installedCount: 0,
    maxTag: 1,
    maxMedium: 1,
    maxLanguage: 1,
  );

  bool get isEmpty => seedCount == 0;

  /// Whether the profile knows enough to headline a "recommended" section.
  bool get isUsable => seedCount >= minSeeds;

  /// Folds [seeds] into a profile.
  ///
  /// Weights stay relative: [matchOf] divides by the heaviest tag, medium and
  /// language, so a profile built from 300 rows and one built from 3 produce
  /// scores on the same scale and `minScore` keeps its meaning.
  factory MarketplaceTasteProfile.build(Iterable<TasteSeed> seeds) {
    final tags = <String, int>{};
    final mediums = <int, int>{};
    final languages = <String, int>{};
    final sourceWeights = <String, int>{};
    final sourceLabels = <String, String>{};
    var seedCount = 0;
    var installedCount = 0;

    for (final seed in seeds) {
      final weight = seed.weight <= 0 ? 1 : seed.weight;
      seedCount++;
      final label = seed.label;
      if (label != null) installedCount++;

      mediums.update(
        seed.itemType,
        (value) => value + weight,
        ifAbsent: () => weight,
      );

      final language = seed.language?.trim().toLowerCase();
      if (language != null && language.isNotEmpty && language != 'all') {
        languages.update(
          language,
          (value) => value + weight,
          ifAbsent: () => weight,
        );
      }

      for (final tag in seed.tags) {
        final normalised = CatalogTaxonomy.normalize(tag);
        if (normalised.isEmpty) continue;
        tags.update(
          normalised,
          (value) => value + weight,
          ifAbsent: () => weight,
        );
        if (label != null && weight > (sourceWeights[normalised] ?? 0)) {
          sourceWeights[normalised] = weight;
          sourceLabels[normalised] = label;
        }
      }
    }

    if (tags.isEmpty && mediums.isEmpty && languages.isEmpty) {
      return empty;
    }
    return MarketplaceTasteProfile._(
      tagWeights: tags,
      mediumWeights: mediums,
      languageWeights: languages,
      tagSources: sourceLabels,
      seedCount: seedCount,
      installedCount: installedCount,
      maxTag: _maxOf(tags.values),
      maxMedium: _maxOf(mediums.values),
      maxLanguage: _maxOf(languages.values),
    );
  }

  static int _maxOf(Iterable<int> values) {
    var max = 1;
    for (final value in values) {
      if (value > max) max = value;
    }
    return max;
  }

  /// Strength of [tag] for this user, 0 when they never showed interest in it.
  int tagWeight(String tag) => tagWeights[CatalogTaxonomy.normalize(tag)] ?? 0;

  int mediumWeight(int itemType) => mediumWeights[itemType] ?? 0;

  int languageWeight(String code) =>
      languageWeights[code.trim().toLowerCase()] ?? 0;

  /// The tag that best explains a match for an entry carrying [tags].
  ///
  /// Language and adult tags are skipped: "because you like French" says
  /// nothing a user would recognise as a taste, so the reason prefers a genre
  /// or content tag.
  String? strongestSharedTag(List<String> tags) {
    String? best;
    var bestWeight = 0;
    for (final tag in tags) {
      final normalised = CatalogTaxonomy.normalize(tag);
      // The medium ("read", "watch") and the language are already scored on
      // their own axis; naming one as the reason would say "because you like
      // reading", which is not a reason.
      if (normalised == 'read' ||
          normalised == 'watch' ||
          CatalogTaxonomy.isLanguageTag(normalised) ||
          CatalogTaxonomy.isAdultTag(normalised)) {
        continue;
      }
      final weight = tagWeights[normalised] ?? 0;
      if (weight <= bestWeight) continue;
      best = normalised;
      bestWeight = weight;
    }
    return best;
  }

  /// Scores one catalogue entry.
  ///
  /// Tags dominate (a source covering the genres the user reads is the best
  /// possible fit), medium comes next (someone who only reads should not be
  /// shown games), language last: it breaks ties between equally good sources.
  TasteMatch<T> matchOf<T>({
    required T entry,
    required List<String> tags,
    required int itemType,
    List<String> languages = const [],
  }) {
    var tagScore = 0.0;
    for (final tag in tags) {
      final weight = tagWeights[CatalogTaxonomy.normalize(tag)] ?? 0;
      if (weight > 0) tagScore += weight / _maxTag;
    }

    final mediumScore = (mediumWeights[itemType] ?? 0) / _maxMedium;

    var languageScore = 0.0;
    for (final code in languages) {
      final weight = languageWeight(code);
      if (weight <= 0) continue;
      final normalised = weight / _maxLanguage;
      if (normalised > languageScore) languageScore = normalised;
    }

    final shared = strongestSharedTag(tags);
    return TasteMatch<T>(
      entry: entry,
      score: tagScore * 3 + mediumScore * 2 + languageScore * 2,
      tag: shared,
      becauseOf: shared == null ? null : tagSources[shared],
    );
  }

  /// The entries that fit the user best, strongest first.
  ///
  /// Ties break on the name, so the same profile always produces the same list.
  List<TasteMatch<T>> rank<T>(
    Iterable<T> candidates, {
    required List<String> Function(T) tagsOf,
    required int Function(T) itemTypeOf,
    required String Function(T) nameOf,
    List<String> Function(T)? languagesOf,
    bool Function(T)? exclude,
    int limit = 12,
    double minScore = 3,
  }) {
    final matches = <TasteMatch<T>>[];
    for (final candidate in candidates) {
      if (exclude != null && exclude(candidate)) continue;
      final match = matchOf<T>(
        entry: candidate,
        tags: tagsOf(candidate),
        itemType: itemTypeOf(candidate),
        languages: languagesOf?.call(candidate) ?? const [],
      );
      if (match.score < minScore) continue;
      matches.add(match);
    }
    matches.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      return nameOf(a.entry).toLowerCase().compareTo(
        nameOf(b.entry).toLowerCase(),
      );
    });
    return matches.length <= limit ? matches : matches.sublist(0, limit);
  }
}
