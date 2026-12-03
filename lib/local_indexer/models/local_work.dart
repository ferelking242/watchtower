import 'package:watchtower/local_indexer/models/local_indexed_item.dart';
import 'package:watchtower/local_indexer/normalizer/social_source.dart';

/// A logical work assembled from the indexed files that share a canonical key.
/// The Smart Library lists works, not raw files, so movies and series read like
/// a real library: one poster, an episode count and the episode numbers that
/// are missing between the ones on disk.
///
/// A series is one work across all its seasons; [seasons] exposes the season
/// numbers and the detail page splits the episodes by season.
class LocalWork {
  final String canonicalKey;
  final String title;
  final LocalMediaKind kind;
  final int? season;

  /// Files belonging to this work, ordered by season then episode.
  final List<LocalIndexedItem> files;

  const LocalWork({
    required this.canonicalKey,
    required this.title,
    required this.kind,
    required this.files,
    this.season,
  });

  bool get isSeries =>
      kind == LocalMediaKind.series || kind == LocalMediaKind.anime;

  /// A movie has no episode numbering.
  bool get isMovie => kind == LocalMediaKind.movie;

  bool get isMusic => kind == LocalMediaKind.music;

  /// Clips downloaded from TikTok, Instagram, Facebook… and personal camera
  /// captures, grouped per source.
  bool get isSocial => kind == LocalMediaKind.social;

  bool get isAdult => kind == LocalMediaKind.adult;

  int get fileCount => files.length;

  int get totalSize => files.fold(0, (sum, f) => sum + f.fileSize);

  List<int> get _episodeNumbers =>
      files.map((f) => f.episode).whereType<int>().where((e) => e > 0).toList()
        ..sort();

  /// Episode numbers present on disk, ascending. Season numbers are not part
  /// of this list; [files] keeps the season beside each episode.
  List<int> get episodes => _episodeNumbers;

  int? get lastEpisode => _episodeNumbers.isEmpty ? null : _episodeNumbers.last;

  /// Season numbers present on disk, ascending.
  List<int> get seasons {
    final values = files.map((f) => f.season ?? 1).toSet().toList()..sort();
    return values;
  }

  /// "S1" for a one-season show, "S1–S3" for a multi-season work.
  String get seasonLabel {
    final values = seasons;
    if (values.isEmpty) return '';
    if (values.length == 1) return 'S${values.first}';
    return 'S${values.first}–S${values.last}';
  }

  /// Number of episode files, counting the same episode number once per
  /// season. Using a global set made a ten-season show look like ten episodes.
  int get episodeCount => files
      .where((f) => f.episode != null && f.episode! > 0)
      .length;

  /// Numbers absent between the first and the last indexed episode, computed
  /// per season. An empty list means every season is contiguous as far as the
  /// index can tell.
  List<int> get missingEpisodes {
    final bySeason = <int, Set<int>>{};
    for (final file in files) {
      final episode = file.episode;
      if (episode == null || episode <= 0) continue;
      bySeason.putIfAbsent(file.season ?? 1, () => <int>{}).add(episode);
    }
    final missing = <int>[];
    for (final present in bySeason.values) {
      if (present.length < 2) continue;
      final first = present.reduce((a, b) => a < b ? a : b);
      final last = present.reduce((a, b) => a > b ? a : b);
      // A single file named "E1200" must not invent 1199 holes.
      if (last - first > 500) continue;
      for (var e = first; e <= last; e++) {
        if (!present.contains(e)) missing.add(e);
      }
    }
    return missing;
  }

  /// Episode label for the card subtitle, e.g. "12 épisodes" or "Film".
  String get episodeLabel {
    if (!isSeries) return '';
    final count = episodeCount > 0 ? episodeCount : fileCount;
    return '$count';
  }

  /// Groups indexed files into works.
  ///
  /// A series is one work across all seasons. The detail page groups its
  /// [files] by season, so "S01" and "S02" no longer produce two cards.
  static List<LocalWork> group(List<LocalIndexedItem> items) {
    final buckets = <String, List<LocalIndexedItem>>{};
    for (final item in items) {
      final String bucketKey;
      if (item.kind == LocalMediaKind.social) {
        // One card per app: all TikTok clips share "social:tiktok", all
        // Instagram clips "social:instagram", and so on. A user-edited title
        // replaces the canonical key, so recover the app from the path too.
        bucketKey =
            SocialSource.fromKey(item.canonicalKey)?.canonicalKey ??
            SocialSource.detect(item.filePath)?.canonicalKey ??
            item.canonicalKey;
      } else if (item.kind == LocalMediaKind.music) {
        // A track is not a "work": group the whole album so the Smart Library
        // shows one card per album instead of one per song. Fall back to the
        // artist, then to the canonical key for a loose single.
        final album = item.album?.trim();
        final artist = item.artist?.trim();
        final albumKey = (album != null && album.isNotEmpty)
            ? album.toLowerCase()
            : (artist != null && artist.isNotEmpty
                  ? 'artist:${artist.toLowerCase()}'
                  : 'single:${item.canonicalKey}');
        bucketKey = 'music:${(artist ?? '').toLowerCase()}:$albumKey';
      } else {
        bucketKey = '${item.kind.name}:${item.canonicalKey}';
      }
      buckets.putIfAbsent(bucketKey, () => []).add(item);
    }

    final works = <LocalWork>[];
    for (final entry in buckets.entries) {
      final files = entry.value.toList()
        ..sort((a, b) {
          final sa = a.season ?? 0;
          final sb = b.season ?? 0;
          if (sa != sb) return sa.compareTo(sb);
          return (a.episode ?? 0).compareTo(b.episode ?? 0);
        });
      final first = files.first;
      works.add(
        LocalWork(
          canonicalKey: first.kind == LocalMediaKind.social
              ? entry.key
              : first.canonicalKey,
          title: first.kind == LocalMediaKind.music
              ? (first.album?.trim().isNotEmpty ?? false
                    ? first.album!.trim()
                    : first.title)
              : first.kind == LocalMediaKind.social
              ? _socialTitle(files)
              : _representativeTitle(files),
          kind: first.kind,
          season:
              first.kind == LocalMediaKind.movie ||
                  first.kind == LocalMediaKind.music ||
                  first.kind == LocalMediaKind.social ||
                  first.kind == LocalMediaKind.adult
              ? null
              : (first.season ?? 1),
          files: files,
        ),
      );
    }

    works.sort((a, b) {
      final c = a.title.toLowerCase().compareTo(b.title.toLowerCase());
      if (c != 0) return c;
      return (a.season ?? 0).compareTo(b.season ?? 0);
    });
    return works;
  }

  /// The app name is the social work title; fall back to the file path when a
  /// user edit replaced the `social:` canonical key with a plain title.
  static String _socialTitle(List<LocalIndexedItem> files) {
    final first = files.first;
    final source =
        SocialSource.fromKey(first.canonicalKey) ??
        SocialSource.detect(first.filePath);
    return source?.label ?? first.title;
  }

  /// Picks the title that best represents every file in the bucket.
  ///
  /// Files of one work usually share the same parsed title, but a season can
  /// contain an odd filename ("Show - 01 - Pilot") whose parse differs. Using
  /// `files.first` made the displayed title depend on episode order; the most
  /// frequent title (then the most confident one) is stable across rescans and
  /// matches what the player shows.
  static String _representativeTitle(List<LocalIndexedItem> files) {
    final counts = <String, int>{};
    final display = <String, String>{};
    final confidence = <String, double>{};
    for (final file in files) {
      final title = file.title.trim();
      if (title.isEmpty) continue;
      final key = title.toLowerCase();
      counts[key] = (counts[key] ?? 0) + 1;
      display.putIfAbsent(key, () => title);
      final previous = confidence[key] ?? 0;
      if (file.confidence > previous) confidence[key] = file.confidence;
    }
    if (counts.isEmpty) return files.first.title;
    final best = counts.keys.reduce((a, b) {
      final byCount = counts[b]!.compareTo(counts[a]!);
      if (byCount != 0) return byCount > 0 ? b : a;
      final byConfidence = (confidence[b] ?? 0).compareTo(confidence[a] ?? 0);
      if (byConfidence != 0) return byConfidence > 0 ? b : a;
      return b.length > a.length ? b : a;
    });
    return display[best]!;
  }
}
