import 'package:watchtower/local_indexer/models/local_indexed_item.dart';

/// A logical work assembled from the indexed files that share a canonical key
/// and season. The Smart Library lists works, not raw files, so movies and
/// series read like a real library: one poster, an episode count and the
/// episode numbers that are missing between the ones on disk.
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

  /// A single-file movie (or an unclassified one) has nothing to number.
  bool get isMovie => !isSeries;

  bool get isMusic => kind == LocalMediaKind.music;

  int get fileCount => files.length;

  int get totalSize => files.fold(0, (sum, f) => sum + f.fileSize);

  List<int> get _episodeNumbers =>
      files.map((f) => f.episode).whereType<int>().where((e) => e > 0).toList()
        ..sort();

  /// Episode numbers present on disk, ascending.
  List<int> get episodes => _episodeNumbers;

  int? get lastEpisode => _episodeNumbers.isEmpty ? null : _episodeNumbers.last;

  /// Numbers absent between the first and the last indexed episode. An empty
  /// list means the season is contiguous as far as the index can tell.
  List<int> get missingEpisodes {
    final present = _episodeNumbers.toSet();
    if (present.length < 2) return const [];
    final first = present.reduce((a, b) => a < b ? a : b);
    final last = present.reduce((a, b) => a > b ? a : b);
    // A single file named "E1200" must not invent 1199 holes.
    if (last - first > 500) return const [];
    return [
      for (var e = first; e <= last; e++)
        if (!present.contains(e)) e,
    ];
  }

  /// Episode label for the card subtitle, e.g. "12 épisodes" or "Film".
  String get episodeLabel {
    if (!isSeries) return '';
    final count = episodes.isEmpty ? fileCount : episodes.length;
    return '$count';
  }

  /// Groups indexed files into works.
  ///
  /// Series are split per season so "S01" and "S02" become separate entries
  /// with their own gap analysis; movies stay whole.
  static List<LocalWork> group(List<LocalIndexedItem> items) {
    final buckets = <String, List<LocalIndexedItem>>{};
    for (final item in items) {
      final String bucketKey;
      if (item.kind == LocalMediaKind.music) {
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
        final seasonKey =
            item.kind == LocalMediaKind.series ||
                item.kind == LocalMediaKind.anime
            ? 's${item.season ?? 1}'
            : 'film';
        bucketKey = '${item.kind.name}:${item.canonicalKey}:$seasonKey';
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
          canonicalKey: first.canonicalKey,
          title: first.kind == LocalMediaKind.music
              ? (first.album?.trim().isNotEmpty ?? false
                    ? first.album!.trim()
                    : first.title)
              : _representativeTitle(files),
          kind: first.kind,
          season: first.kind == LocalMediaKind.movie ||
                  first.kind == LocalMediaKind.music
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
