import 'package:flutter/foundation.dart';
import 'package:isar_community/isar.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:watchtower/main.dart' show isar;
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/utils/intelligent_search.dart';

/// One row of a search suggestion list.
class TitleSuggestion {
  const TitleSuggestion(this.title, {this.fromHistory = false});

  final String title;

  /// True for a query the user already ran, false for a title completion.
  final bool fromHistory;
}

/// Title completions shared by every search field (global search, marketplace,
/// manga, watch, home).
///
/// The corpus holds work titles only: the names stored in the library plus a
/// seed of well-known works. Characters, actors and places are never in it, so
/// suggesting "Naruto" for "Na" can never surface a character or a location.
/// Ranking reuses [titleMatchScore], the scoring the intelligent search applies
/// to extension rows, so the first completion is also the first result.
class TitleSuggestions {
  TitleSuggestions._();

  static const _historyKey = 'search_history_titles';
  static const _maxHistory = 40;

  /// Suggestions kept below this score are dropped: below it the match is a
  /// loose similarity ("na" → "Nana" is fine, "na" → "Inuyasha" is not).
  static const _minScore = 520;

  /// Score given to a title reached through a known alternative name.
  static const _variantScore = 900;

  static List<String> _titles = const [];
  static List<String> _history = const [];
  static bool _loaded = false;

  /// Loads the library titles and the recorded queries once per process.
  static Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    final titles = <String>{};
    try {
      for (final manga in isar.mangas.where().findAllSync()) {
        final name = manga.name?.trim();
        if (name != null && name.isNotEmpty) titles.add(name);
      }
    } catch (_) {
      // No database (headless CLI, tests): the seed alone still completes.
    }
    titles.addAll(knownWorkTitles().map(_displayTitle));
    _titles = titles.toList(growable: false);
    try {
      final prefs = await SharedPreferences.getInstance();
      _history = prefs.getStringList(_historyKey) ?? const [];
    } catch (_) {
      _history = const [];
    }
  }

  /// Records a query, most recent first, without duplicates.
  static Future<void> record(String query) async {
    final value = query.trim();
    if (value.isEmpty) return;
    _history = [
      value,
      ..._history.where((e) => normalizeTitle(e) != normalizeTitle(value)),
    ].take(_maxHistory).toList(growable: false);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_historyKey, _history);
    } catch (_) {}
  }

  static List<String> get history => _history;

  /// Suggestions for [query], best first.
  ///
  /// An empty query lists the recent searches, then a few titles from the
  /// library, exactly like a search page that has nothing typed yet.
  static List<TitleSuggestion> forQuery(String query, {int limit = 8}) {
    final q = query.trim();
    if (q.isEmpty) {
      final out = <TitleSuggestion>[];
      final seen = <String>{};
      for (final entry in _history) {
        if (seen.add(normalizeTitle(entry))) {
          out.add(TitleSuggestion(entry, fromHistory: true));
        }
      }
      for (final title in _titles) {
        if (out.length >= limit) break;
        if (seen.add(normalizeTitle(title))) out.add(TitleSuggestion(title));
      }
      return out.take(limit).toList(growable: false);
    }

    final scored = <(int, String)>[];
    for (final title in _titles) {
      final score = titleMatchScore(q, title);
      if (score >= _minScore) scored.add((score, title));
    }
    // A known alternative title ("attaque des titans") must complete with its
    // siblings even when only one of them is in the library.
    final matched = normalizeTitle(q);
    for (final variant in intelligentQueryVariants(q)) {
      final normalized = normalizeTitle(variant);
      if (normalized == matched) continue;
      for (final sibling in knownWorkTitles()) {
        final display = _displayTitle(sibling);
        if (normalizeTitle(display) == normalized) {
          // A known alternative title is authoritative: "attaque des titans"
          // ranks "Shingeki No Kyojin" first even though the strings share
          // nothing.
          scored.add((_variantScore, display));
        }
      }
    }

    scored.sort((a, b) {
      if (a.$1 != b.$1) return b.$1.compareTo(a.$1);
      return a.$2.length.compareTo(b.$2.length);
    });
    final out = <TitleSuggestion>[];
    final seen = <String>{};
    for (final (_, title) in scored) {
      if (!seen.add(normalizeTitle(title))) continue;
      out.add(TitleSuggestion(title));
      if (out.length >= limit) break;
    }
    return out;
  }

  /// Best completion for [query] when it is strictly longer than what the user
  /// typed, i.e. what the space key applies when auto-correction is on.
  static String? completion(String query) {
    final q = query.trim();
    if (q.isEmpty) return null;
    final normalizedQuery = normalizeTitle(q);
    for (final suggestion in forQuery(q, limit: 3)) {
      if (suggestion.fromHistory) continue;
      final title = normalizeTitle(suggestion.title);
      // Only an unfinished word is completed: typing "Naruto" must not turn
      // into "Naruto Shippuden" when the space key is pressed.
      if (title.startsWith('$normalizedQuery ')) continue;
      if (title != normalizedQuery && title.startsWith(normalizedQuery)) {
        return suggestion.title;
      }
    }
    return null;
  }

  static String _displayTitle(String raw) => raw
      .split(' ')
      .map((word) => word.isEmpty ? word : word[0].toUpperCase() + word.substring(1))
      .join(' ');

  @visibleForTesting
  static void debugLoad({
    List<String> titles = const [],
    List<String> history = const [],
  }) {
    _loaded = true;
    _titles = titles.isEmpty
        ? knownWorkTitles().map(_displayTitle).toList(growable: false)
        : titles;
    _history = history;
  }
}
