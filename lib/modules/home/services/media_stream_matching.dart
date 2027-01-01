import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:watchtower/eval/model/m_chapter.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/models/video.dart';
import 'package:watchtower/models/source.dart';
import 'package:watchtower/modules/home/services/anilist_discovery_service.dart';
import 'package:watchtower/modules/home/services/anime_source_matcher.dart';
import 'package:watchtower/utils/intelligent_search.dart';

/// What the user asked the player to open.
enum MediaStreamKind { movie, series }

/// Numeric rank of an extension's quality label, the way CloudStream ranks
/// `ExtractorLink.quality`: a number, best first.
///
/// Unknown labels ("auto", "HD", "") rank 0 and never beat a real resolution.
int qualityRank(String? quality) {
  final q = (quality ?? '').toLowerCase().replaceAll(' ', '');
  if (q.isEmpty) return 0;
  final digits = RegExp(r'(\d{3,4})').firstMatch(q);
  if (digits != null) {
    final value = int.tryParse(digits.group(1)!) ?? 0;
    // "2160" and "4k" describe the same link; keep 4k on top.
    if (value >= 2000) return 2160;
    if (value >= 1000) return value >= 1440 ? 1440 : 1080;
    if (value >= 700) return 720;
    if (value >= 400) return 480;
    if (value >= 300) return 360;
    return value;
  }
  if (q.contains('4k') || q.contains('uhd')) return 2160;
  if (q.contains('fhd') || q.contains('fullhd')) return 1080;
  if (q.contains('hd')) return 720;
  if (q.contains('sd')) return 480;
  return 0;
}

/// Best first, duplicates dropped: two mirrors of the same file are one link.
List<Video> rankVideos(Iterable<Video> videos) {
  final byUrl = <String, Video>{};
  for (final video in videos) {
    final url = video.url.trim();
    if (url.isEmpty) continue;
    final existing = byUrl[url];
    if (existing == null ||
        qualityRank(video.quality) > qualityRank(existing.quality)) {
      byUrl[url] = video;
    }
  }
  final ranked = byUrl.values.toList()
    ..sort(
      (a, b) => qualityRank(b.quality).compareTo(qualityRank(a.quality)),
    );
  return ranked;
}

/// One hub item (an AniList episode, a TMDB film, a TMDB season episode) reduced
/// to what the engine and the player need.
///
/// The engine is media-agnostic on purpose: anime, films and series all end up
/// as "find a title in an extension, pick the matching chapter, verify that it
/// returns a stream". Only the matching rules differ, and those live in the
/// [strategy].
class MediaStreamRequest {
  /// Display title — the player's title bar and its search log lines.
  final String title;

  /// Search queries in priority order, most specific first.
  final List<String> queryTitles;

  /// Titles a Japanese catalogue should try before the translated ones.
  final List<String> nativeTitles;

  final MediaStreamKind kind;

  /// Release year, when the hub knows it. Used to reject namesakes.
  final int? year;

  final int? season;
  final int? episode;

  /// "S2E5 · Le nom de l'épisode" — shown while resolving.
  final String? episodeLabel;

  final String? posterUrl;
  final String? backdropUrl;
  final String? overview;

  /// Stable identity for the result cache (provider id + episode).
  final String cacheKey;

  /// Which extension catalogue is scanned. Films and series share the `anime`
  /// catalogue: in this app every "watch" extension registers under that type.
  final ItemType itemType;

  /// Matching rules for this request. Also carries the async preparation (the
  /// anime strategy needs the AniList detail for its year/relation checks).
  final MediaMatchStrategy strategy;

  MediaStreamRequest({
    required this.title,
    required List<String> queryTitles,
    this.nativeTitles = const [],
    required this.kind,
    this.year,
    this.season,
    this.episode,
    this.episodeLabel,
    this.posterUrl,
    this.backdropUrl,
    this.overview,
    required this.cacheKey,
    this.itemType = ItemType.anime,
    required this.strategy,
  }) : queryTitles = _uniqueTitles(queryTitles);

  /// True when this request wants a single film-like entry rather than one
  /// episode of a list.
  bool get isMovie => kind == MediaStreamKind.movie;

  static List<String> _uniqueTitles(List<String> titles) {
    final seen = <String>{};
    final unique = <String>[];
    for (final title in titles) {
      final trimmed = title.trim();
      if (trimmed.isEmpty) continue;
      if (seen.add(normalizeTitle(trimmed))) unique.add(trimmed);
    }
    return List.unmodifiable(unique);
  }
}

/// Result of comparing an extension row against the hub item.
class MediaTitleScore {
  final int score;
  final bool rejected;
  final int? candidateYear;

  const MediaTitleScore(this.score, {this.rejected = false, this.candidateYear});
}

/// How a [MediaStreamRequest] is matched against what an extension returns.
abstract class MediaMatchStrategy {
  /// Loads whatever the matching needs (AniList detail, TMDB season…).
  ///
  /// Called once by the engine before the scan; a failure must degrade the
  /// matching, never abort it.
  Future<void> prepare(WidgetRef ref) async {}

  /// Search queries for [source], most specific first.
  List<String> queryTitles(Source source, MediaStreamRequest request);

  /// Scores a search row or a detail row by its name.
  MediaTitleScore scoreTitle(String? candidateName);

  /// Picks the chapter to hand to `getVideoList`.
  MChapter? pickEpisode(List<MChapter> chapters);
}

/// Arbitrary balance between the hub title and the extension's spelling.
int _titleScore(String candidateName, List<String> normalizedQueries) {
  final candidate = normalizeTitle(candidateName);
  if (candidate.isEmpty) return 0;
  var best = 0;
  for (final query in normalizedQueries) {
    if (query.isEmpty) continue;
    if (candidate == query) return 100;
    final similarity = diceSimilarity(query, candidate);
    if (titleMatches(query, candidate) || similarity >= 0.72) {
      final score = 70 + (similarity * 25).round();
      if (score > best) best = score > 95 ? 95 : score;
    } else if (candidate.contains(query) || query.contains(candidate)) {
      if (best < 68) best = 68;
    }
  }
  return best;
}

/// Films and series: the hub has no AniList graph, only a title, a year and an
/// optional season/episode.
class SeasonEpisodeStrategy implements MediaMatchStrategy {
  final List<String> titles;
  final int? year;
  final MediaStreamKind kind;
  final int? season;
  final int? episode;

  late final List<String> _normalizedTitles = titles
      .map(normalizeTitle)
      .where((title) => title.isNotEmpty)
      .toList(growable: false);

  SeasonEpisodeStrategy({
    required this.titles,
    required this.kind,
    this.year,
    this.season,
    this.episode,
  });

  @override
  Future<void> prepare(WidgetRef ref) async {}

  /// The hub already ordered the spellings (local title, English, original),
  /// which is also the order a catalogue of any language should be probed with.
  /// Nothing to load: the hub already gave every title spelling it knows.
  @override
  Future<void> prepare(WidgetRef ref) async {}

  @override
  List<String> queryTitles(Source source, MediaStreamRequest request) =>
      request.queryTitles;

  @override
  MediaTitleScore scoreTitle(String? candidateName) {
    final raw = candidateName?.trim() ?? '';
    if (raw.isEmpty) return const MediaTitleScore(0, rejected: true);

    final candidateYear = yearOf(raw);
    final withoutYear = candidateYear == null
        ? raw
        : raw.replaceFirst('$candidateYear', ' ');
    var score = _titleScore(withoutYear, _normalizedTitles);

    if (score == 0) {
      // Catalogues often decorate the row ("VF", "VOSTFR", "Série complète"):
      // match on the leading words instead of rejecting a correct row.
      score = _titleScore(raw, _normalizedTitles);
    }
    if (score < 60) {
      return MediaTitleScore(score, rejected: true, candidateYear: candidateYear);
    }

    if (year != null && candidateYear != null) {
      final delta = (year! - candidateYear).abs();
      if (delta >= 2) {
        return MediaTitleScore(0, rejected: true, candidateYear: candidateYear);
      }
      if (delta == 0 && score < 100) score = score + 5 > 100 ? 100 : score + 5;
    }
    return MediaTitleScore(score, candidateYear: candidateYear);
  }

  @override
  MChapter? pickEpisode(List<MChapter> chapters) {
    final usable = chapters
        .where((chapter) => (chapter.url ?? '').trim().isNotEmpty)
        .where((chapter) => !_isTrailer(chapter.name ?? ''))
        .toList(growable: false);
    if (usable.isEmpty) return null;

    if (kind == MediaStreamKind.movie || episode == null) {
      return _pickMovie(usable);
    }

    final wantedSeason = season ?? 1;
    final wantedEpisode = episode!;

    // 1. Exact "S02E05" / "2x05" / "Saison 2 Épisode 5".
    for (final chapter in usable) {
      final marker = episodeMarker(chapter.name, chapter.url);
      if (marker == null) continue;
      if (marker.episode != wantedEpisode) continue;
      if (marker.season == null) continue;
      if (marker.season == wantedSeason) return chapter;
    }

    // 2. Flat list ("Épisode 5") — only trustworthy on the first season, or
    //    when the extension never numbers seasons at all.
    final anySeasonMarker = usable.any(
      (chapter) => episodeMarker(chapter.name, chapter.url)?.season != null,
    );
    if (!anySeasonMarker && wantedSeason <= 1) {
      for (final chapter in usable) {
        final marker = episodeMarker(chapter.name, chapter.url);
        if (marker?.episode == wantedEpisode) return chapter;
      }
    }

    // 3. A single entry is the whole film/show (some catalogues ignore
    //    numbering completely).
    if (usable.length == 1 && wantedEpisode <= 1) return usable.first;

    return null;
  }

  MChapter? _pickMovie(List<MChapter> usable) {
    for (final chapter in usable) {
      final name = normalizeTitle(chapter.name ?? '');
      if (name.contains('film') || name.contains('movie')) return chapter;
    }
    for (final chapter in usable) {
      if (episodeMarker(chapter.name, chapter.url)?.episode == 1) return chapter;
    }
    return usable.first;
  }

  static bool _isTrailer(String name) {
    final lower = name.toLowerCase();
    return lower.contains('bande-annonce') ||
        lower.contains('bande annonce') ||
        lower.contains('trailer') ||
        lower.contains('teaser') ||
        lower.contains('extrait');
  }
}

/// Anime: keeps the AniList-specific rules (year, format, sequels, OVA/specials)
/// that were tuned for the anime hub.
class AnimeMatchStrategy implements MediaMatchStrategy {
  final AnilistMedia media;
  final AniZipEpisode episode;
  final int? year;

  AnilistMediaDetail? _metadata;

  AnimeMatchStrategy({required this.media, required this.episode, this.year});

  AnilistMediaDetail? get metadata => _metadata;

  @override
  Future<void> prepare(WidgetRef ref) async {
    try {
      _metadata = await ref
          .read(anilistMediaDetailProvider(media.id).future)
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      // The AniList title alone is enough: the detail only sharpens the year
      // and relation checks.
      _metadata = null;
    }
  }

  @override
  List<String> queryTitles(Source source, MediaStreamRequest request) {
    final isJapaneseExtension =
        (source.lang ?? '').toLowerCase().startsWith('ja');
    final titles = <String>[
      if (isJapaneseExtension) media.titleNative ?? '',
      if (isJapaneseExtension) media.titleRomaji ?? '',
      if (!isJapaneseExtension) media.displayTitle,
      media.titleEnglish ?? '',
      media.titleRomaji ?? '',
      media.titleNative ?? '',
      ...media.synonyms,
      ...?_metadata?.base.synonyms,
    ];
    final unique = <String>{};
    for (final title in titles) {
      final trimmed = title.trim();
      if (trimmed.isNotEmpty) unique.add(trimmed);
      if (unique.length == 4) break;
    }
    return unique.toList(growable: false);
  }

  @override
  MediaTitleScore scoreTitle(String? candidateName) {
    final match = AnimeSourceMatcher.scoreSeries(
      media: media,
      metadata: _metadata,
      candidateName: candidateName,
    );
    return MediaTitleScore(
      match.score,
      rejected: match.rejected,
      candidateYear: match.candidateYear,
    );
  }

  @override
  MChapter? pickEpisode(List<MChapter> chapters) => AnimeSourceMatcher.matchEpisode(
    requested: episode,
    chapters: chapters,
    mediaFormat: media.format,
  );
}

/// `S02E05` → (2, 5). Also understands `2x05`, `Saison 2 Épisode 5` and plain
/// `Épisode 5` (season left null then).
@immutable
class EpisodeMarker {
  final int? season;
  final int? episode;

  const EpisodeMarker({this.season, this.episode});
}

final _seasonEpisodeRegex = RegExp(
  r'(?:s|saison|season)\s*0*(\d{1,2})[\s._-]*'
  r'(?:e|ep|ép|episode|épisode|ep\.?)\s*0*(\d{1,4})\b',
  caseSensitive: false,
);
final _crossRegex = RegExp(
  r'\b0*(\d{1,2})\s*x\s*0*(\d{1,4})\b',
  caseSensitive: false,
);
final _episodeRegex = RegExp(
  r'(?:\b(?:e|ep|ép|episode|épisode|ep\.?)\s*[-:#. ]?\s*0*(\d{1,4})\b)',
  caseSensitive: false,
);
final _seasonWordRegex = RegExp(
  r'\b(?:s|saison|season)\s*0*(\d{1,2})\b',
  caseSensitive: false,
);
final _yearRegex = RegExp(r'\b(19\d{2}|20\d{2})\b');
final _urlEpisodeRegex = RegExp(
  r'(?:episode|episodes|ep|saison|season)[-_/=]?0*(\d{1,4})\b',
  caseSensitive: false,
);

/// Season/episode numbers read from a chapter label, then from its URL.
EpisodeMarker? episodeMarker(String? name, String? url) {
  for (final text in [name ?? '', url ?? '']) {
    if (text.trim().isEmpty) continue;
    final seasonEpisode = _seasonEpisodeRegex.firstMatch(text);
    if (seasonEpisode != null) {
      return EpisodeMarker(
        season: int.tryParse(seasonEpisode.group(1)!),
        episode: int.tryParse(seasonEpisode.group(2)!),
      );
    }
    final cross = _crossRegex.firstMatch(text);
    if (cross != null) {
      return EpisodeMarker(
        season: int.tryParse(cross.group(1)!),
        episode: int.tryParse(cross.group(2)!),
      );
    }
    final episode = _episodeRegex.firstMatch(text);
    if (episode != null) {
      return EpisodeMarker(
        season: int.tryParse(_seasonWordRegex.firstMatch(text)?.group(1) ?? ''),
        episode: int.tryParse(episode.group(1)!),
      );
    }
    final urlEpisode = _urlEpisodeRegex.firstMatch(text);
    if (urlEpisode != null) {
      return EpisodeMarker(episode: int.tryParse(urlEpisode.group(1)!));
    }
  }
  return null;
}

/// First 4-digit year found in [text] (`Naruto (2002)` → 2002).
int? yearOf(String? text) {
  final match = _yearRegex.firstMatch(text ?? '');
  return match == null ? null : int.tryParse(match.group(1)!);
}

/// Resolution of a quality label, 0 when the extension did not say.
int qualityRank(String? quality) {
  final value = (quality ?? '').trim().toLowerCase();
  if (value.isEmpty) return 0;
  final resolution = RegExp(r'(\d{3,4})').firstMatch(value);
  if (resolution != null) {
    final parsed = int.tryParse(resolution.group(1)!) ?? 0;
    if (parsed >= 240) return parsed;
  }
  if (value.contains('4k') || value.contains('uhd')) return 2160;
  if (value.contains('full hd') || value.contains('fhd')) return 1080;
  if (value.contains('hd')) return 720;
  if (value.contains('sd')) return 480;
  return 0;
}

/// Best link first, keeping the extension's order for equal resolutions.
List<Video> rankVideos(List<Video> videos) {
  final ranked = List<Video>.of(videos);
  ranked.sort(
    (a, b) => qualityRank(b.quality).compareTo(qualityRank(a.quality)),
  );
  return ranked;
}
