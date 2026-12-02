import 'dart:async';
import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:watchtower/modules/home/services/tmdb_home_cache.dart';
import 'package:watchtower/services/connectivity_service.dart';
import 'package:watchtower/services/tmdb_api_config.dart';

// ─────────────────────────────────────────────────────────────────────────────
// TMDB Media model (compatible avec AnilistMedia pour réutiliser les widgets)
// ─────────────────────────────────────────────────────────────────────────────

class TmdbMedia {
  final int id;
  final String? titleEn;
  final String? titleFr;
  final String? posterPath;
  final String? backdropPath;
  final String? overview;
  final double? voteAverage;
  final int? voteCount;
  final String? releaseDate;
  final String? firstAirDate;
  final List<int> genreIds;
  final String mediaType; // 'movie' | 'tv'
  final String? originalLanguage;
  final String? originalTitle;
  final double? popularity;

  const TmdbMedia({
    required this.id,
    required this.mediaType,
    this.titleEn,
    this.titleFr,
    this.posterPath,
    this.backdropPath,
    this.overview,
    this.voteAverage,
    this.voteCount,
    this.releaseDate,
    this.firstAirDate,
    this.genreIds = const [],
    this.originalLanguage,
    this.originalTitle,
    this.popularity,
  });

  String get displayTitle => titleFr ?? titleEn ?? 'Sans titre';

  String? get bestCover => posterPath == null
      ? null
      : posterPath!.startsWith('http')
      ? posterPath
      : 'https://image.tmdb.org/t/p/w500$posterPath';

  String? get bannerImage => backdropPath == null
      ? null
      : backdropPath!.startsWith('http')
      ? backdropPath
      : 'https://image.tmdb.org/t/p/w1280$backdropPath';

  int? get averageScore =>
      voteAverage != null ? (voteAverage! * 10).round() : null;

  factory TmdbMedia.fromMovieJson(Map<String, dynamic> j) => TmdbMedia(
    id: (j['id'] as num).toInt(),
    mediaType: 'movie',
    titleEn: j['title'] as String?,
    titleFr: j['title'] as String?,
    posterPath: j['poster_path'] as String?,
    backdropPath: j['backdrop_path'] as String?,
    overview: j['overview'] as String?,
    voteAverage: (j['vote_average'] as num?)?.toDouble(),
    voteCount: (j['vote_count'] as num?)?.toInt(),
    releaseDate: j['release_date'] as String?,
    genreIds:
        (j['genre_ids'] as List?)?.whereType<int>().toList(growable: false) ??
        const [],
    originalLanguage: j['original_language'] as String?,
    originalTitle: j['original_title'] as String? ?? j['title'] as String?,
    popularity: (j['popularity'] as num?)?.toDouble(),
  );

  factory TmdbMedia.fromTvJson(Map<String, dynamic> j) => TmdbMedia(
    id: (j['id'] as num).toInt(),
    mediaType: 'tv',
    titleEn: j['name'] as String?,
    titleFr: j['name'] as String?,
    posterPath: j['poster_path'] as String?,
    backdropPath: j['backdrop_path'] as String?,
    overview: j['overview'] as String?,
    voteAverage: (j['vote_average'] as num?)?.toDouble(),
    voteCount: (j['vote_count'] as num?)?.toInt(),
    firstAirDate: j['first_air_date'] as String?,
    genreIds:
        (j['genre_ids'] as List?)?.whereType<int>().toList(growable: false) ??
        const [],
    originalLanguage: j['original_language'] as String?,
    originalTitle: j['original_name'] as String? ?? j['name'] as String?,
    popularity: (j['popularity'] as num?)?.toDouble(),
  );

  factory TmdbMedia.fromCreditJson(Map<String, dynamic> j) {
    final type =
        j['media_type'] as String? ??
        (j.containsKey('title') || j.containsKey('release_date')
            ? 'movie'
            : 'tv');
    return type == 'movie'
        ? TmdbMedia.fromMovieJson(j)
        : TmdbMedia.fromTvJson(j);
  }

  /// Round-trips through [fromMovieJson]/[fromTvJson] so a disk-cached hub can
  /// be rebuilt without re-fetching TMDB. The keys mirror the API response.
  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    if (mediaType == 'movie') 'title': titleEn else 'name': titleEn,
    'poster_path': posterPath,
    'backdrop_path': backdropPath,
    'overview': overview,
    'vote_average': voteAverage,
    'vote_count': voteCount,
    if (mediaType == 'movie') 'release_date': releaseDate
    else 'first_air_date': firstAirDate,
    'genre_ids': genreIds,
    'original_language': originalLanguage,
    if (mediaType == 'movie') 'original_title': originalTitle
    else 'original_name': originalTitle,
    'popularity': popularity,
  };

  factory TmdbMedia.fromCacheJson(Map<String, dynamic> j, String mediaType) =>
      mediaType == 'movie'
      ? TmdbMedia.fromMovieJson(j)
      : TmdbMedia.fromTvJson(j);
}

/// Payload used by the media detail route.
///
/// The tag is created by the card that opened the page so repeated titles
/// across different rails can still animate independently.
class TmdbMediaDetailRoute {
  final TmdbMedia media;
  final String heroTag;

  const TmdbMediaDetailRoute({required this.media, required this.heroTag});
}

// ─────────────────────────────────────────────────────────────────────────────
// TMDB Home data
// ─────────────────────────────────────────────────────────────────────────────

class TmdbHome {
  final List<TmdbMedia> trendingMovies;
  final List<TmdbMedia> popularMovies;
  final List<TmdbMedia> topRatedMovies;
  final List<TmdbMedia> nowPlayingMovies;
  final List<TmdbMedia> upcomingMovies;
  final List<TmdbMedia> trendingTv;
  final List<TmdbMedia> popularTv;
  final List<TmdbMedia> topRatedTv;
  final List<TmdbMedia> airingTodayTv;
  final List<TmdbMedia> onTheAirTv;

  const TmdbHome({
    this.trendingMovies = const [],
    this.popularMovies = const [],
    this.topRatedMovies = const [],
    this.nowPlayingMovies = const [],
    this.upcomingMovies = const [],
    this.trendingTv = const [],
    this.popularTv = const [],
    this.topRatedTv = const [],
    this.airingTodayTv = const [],
    this.onTheAirTv = const [],
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
    'trendingMovies': trendingMovies.map((m) => m.toJson()).toList(),
    'popularMovies': popularMovies.map((m) => m.toJson()).toList(),
    'topRatedMovies': topRatedMovies.map((m) => m.toJson()).toList(),
    'nowPlayingMovies': nowPlayingMovies.map((m) => m.toJson()).toList(),
    'upcomingMovies': upcomingMovies.map((m) => m.toJson()).toList(),
    'trendingTv': trendingTv.map((m) => m.toJson()).toList(),
    'popularTv': popularTv.map((m) => m.toJson()).toList(),
    'topRatedTv': topRatedTv.map((m) => m.toJson()).toList(),
    'airingTodayTv': airingTodayTv.map((m) => m.toJson()).toList(),
    'onTheAirTv': onTheAirTv.map((m) => m.toJson()).toList(),
  };

  factory TmdbHome.fromJson(Map<String, dynamic> json) {
    List<TmdbMedia> list(String key, String mediaType) =>
        (json[key] as List? ?? [])
            .whereType<Map>()
            .map((e) => TmdbMedia.fromCacheJson(e.cast<String, dynamic>(), mediaType))
            .toList(growable: false);
    return TmdbHome(
      trendingMovies: list('trendingMovies', 'movie'),
      popularMovies: list('popularMovies', 'movie'),
      topRatedMovies: list('topRatedMovies', 'movie'),
      nowPlayingMovies: list('nowPlayingMovies', 'movie'),
      upcomingMovies: list('upcomingMovies', 'movie'),
      trendingTv: list('trendingTv', 'tv'),
      popularTv: list('popularTv', 'tv'),
      topRatedTv: list('topRatedTv', 'tv'),
      airingTodayTv: list('airingTodayTv', 'tv'),
      onTheAirTv: list('onTheAirTv', 'tv'),
    );
  }

  /// Whether the payload carries any usable content (a fully-empty cached hub
  /// is treated as no cache at all).
  bool get isEmpty =>
      trendingMovies.isEmpty &&
      popularMovies.isEmpty &&
      topRatedMovies.isEmpty &&
      nowPlayingMovies.isEmpty &&
      upcomingMovies.isEmpty &&
      trendingTv.isEmpty &&
      popularTv.isEmpty &&
      topRatedTv.isEmpty &&
      airingTodayTv.isEmpty &&
      onTheAirTv.isEmpty;
}

class TmdbGenre {
  final int id;
  final String name;

  const TmdbGenre({required this.id, required this.name});

  factory TmdbGenre.fromJson(Map<String, dynamic> json) => TmdbGenre(
    id: (json['id'] as num).toInt(),
    name: json['name'] as String? ?? 'Autre',
  );
}

class TmdbWatchProvider {
  final int id;
  final String name;
  final String? logoPath;

  const TmdbWatchProvider({
    required this.id,
    required this.name,
    this.logoPath,
  });

  String? get logoUrl =>
      logoPath == null ? null : 'https://image.tmdb.org/t/p/w185$logoPath';

  factory TmdbWatchProvider.fromJson(Map<String, dynamic> json) =>
      TmdbWatchProvider(
        id: (json['provider_id'] as num).toInt(),
        name: json['provider_name'] as String? ?? 'Service',
        logoPath: json['logo_path'] as String?,
      );
}

class TmdbCastMember {
  final int id;
  final String name;
  final String character;
  final String? profilePath;

  const TmdbCastMember({
    required this.id,
    required this.name,
    required this.character,
    this.profilePath,
  });

  String? get profileUrl => profilePath == null
      ? null
      : 'https://image.tmdb.org/t/p/w185$profilePath';

  factory TmdbCastMember.fromJson(Map<String, dynamic> json) => TmdbCastMember(
    id: (json['id'] as num?)?.toInt() ?? 0,
    name: json['name'] as String? ?? 'Artiste',
    character: json['character'] as String? ?? '',
    profilePath: json['profile_path'] as String?,
  );
}

class TmdbCrewMember {
  final int id;
  final String name;
  final String department;
  final String job;
  final String? profilePath;

  const TmdbCrewMember({
    required this.id,
    required this.name,
    required this.department,
    required this.job,
    this.profilePath,
  });

  String? get profileUrl => profilePath == null
      ? null
      : 'https://image.tmdb.org/t/p/w185$profilePath';

  factory TmdbCrewMember.fromJson(Map<String, dynamic> json) => TmdbCrewMember(
    id: (json['id'] as num?)?.toInt() ?? 0,
    name: json['name'] as String? ?? 'Artiste',
    department: json['department'] as String? ?? '',
    job: json['job'] as String? ?? '',
    profilePath: json['profile_path'] as String?,
  );
}

class TmdbPersonRef {
  final int id;
  final String name;
  final String? profilePath;
  final String? knownForDepartment;

  const TmdbPersonRef({
    required this.id,
    required this.name,
    this.profilePath,
    this.knownForDepartment,
  });

  String? get profileUrl => profilePath == null
      ? null
      : 'https://image.tmdb.org/t/p/w185$profilePath';
}

class TmdbPersonDetails {
  final int id;
  final String name;
  final String? biography;
  final String? birthday;
  final String? deathday;
  final String? placeOfBirth;
  final String? knownForDepartment;
  final String? profilePath;
  final String? homepage;
  final String? imdbId;
  final String? facebookId;
  final String? instagramId;
  final String? twitterId;
  final double? popularity;
  final List<String> alsoKnownAs;
  final List<String> profilePaths;
  final List<TmdbMedia> credits;

  const TmdbPersonDetails({
    required this.id,
    required this.name,
    this.biography,
    this.birthday,
    this.deathday,
    this.placeOfBirth,
    this.knownForDepartment,
    this.profilePath,
    this.homepage,
    this.imdbId,
    this.facebookId,
    this.instagramId,
    this.twitterId,
    this.popularity,
    this.alsoKnownAs = const [],
    this.profilePaths = const [],
    this.credits = const [],
  });

  String? get profileUrl => profilePath == null
      ? null
      : 'https://image.tmdb.org/t/p/w500$profilePath';

  List<TmdbMedia> get movies =>
      credits.where((credit) => credit.mediaType == 'movie').toList();

  List<TmdbMedia> get tvShows =>
      credits.where((credit) => credit.mediaType == 'tv').toList();

  factory TmdbPersonDetails.fromJson(Map<String, dynamic> json) {
    final combined = (json['combined_credits'] as Map?)
        ?.cast<String, dynamic>();
    final cast = (combined?['cast'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => TmdbMedia.fromCreditJson(item.cast<String, dynamic>()))
        .where((item) => item.posterPath != null)
        .toList(growable: false);
    final crew = (combined?['crew'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => TmdbMedia.fromCreditJson(item.cast<String, dynamic>()))
        .where((item) => item.posterPath != null)
        .toList(growable: false);
    final credits = <TmdbMedia>[
      ...cast,
      ...crew.where(
        (item) => cast.every(
          (castItem) =>
              castItem.id != item.id || castItem.mediaType != item.mediaType,
        ),
      ),
    ];
    final imageProfiles = ((json['images'] as Map?)?['profiles'] as List? ?? [])
        .whereType<Map>()
        .map((item) => item['file_path'] as String?)
        .whereType<String>()
        .where((path) => path.isNotEmpty)
        .toSet()
        .toList();
    if (json['profile_path'] is String &&
        (json['profile_path'] as String).isNotEmpty &&
        !imageProfiles.contains(json['profile_path'])) {
      imageProfiles.insert(0, json['profile_path'] as String);
    }
    final externalIds = (json['external_ids'] as Map?)?.cast<String, dynamic>();
    return TmdbPersonDetails(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name'] as String? ?? 'Artiste',
      biography: json['biography'] as String?,
      birthday: json['birthday'] as String?,
      deathday: json['deathday'] as String?,
      placeOfBirth: json['place_of_birth'] as String?,
      knownForDepartment: json['known_for_department'] as String?,
      profilePath: json['profile_path'] as String?,
      homepage: json['homepage'] as String?,
      imdbId: json['imdb_id'] as String? ?? externalIds?['imdb_id'] as String?,
      facebookId: externalIds?['facebook_id'] as String?,
      instagramId: externalIds?['instagram_id'] as String?,
      twitterId: externalIds?['twitter_id'] as String?,
      popularity: (json['popularity'] as num?)?.toDouble(),
      alsoKnownAs:
          (json['also_known_as'] as List?)?.whereType<String>().toList(
            growable: false,
          ) ??
          const [],
      profilePaths: imageProfiles,
      credits: credits,
    );
  }
}

class TmdbVideo {
  final String key;
  final String name;
  final String site;
  final String type;
  final bool official;
  final String languageCode;

  const TmdbVideo({
    required this.key,
    required this.name,
    required this.site,
    required this.type,
    required this.official,
    this.languageCode = '',
  });

  bool get isYoutube => site.toLowerCase() == 'youtube';

  String get watchUrl => isYoutube
      ? 'https://www.youtube.com/watch?v=$key'
      : 'https://$site.com/watch?v=$key';

  factory TmdbVideo.fromJson(Map<String, dynamic> json) => TmdbVideo(
    key: json['key'] as String? ?? '',
    name: json['name'] as String? ?? 'Vidéo',
    site: json['site'] as String? ?? '',
    type: json['type'] as String? ?? 'Video',
    official: json['official'] as bool? ?? false,
    languageCode: json['iso_639_1'] as String? ?? '',
  );
}

class TmdbSeason {
  final int seasonNumber;
  final String name;
  final String? overview;
  final String? airDate;
  final String? posterPath;
  final int episodeCount;

  const TmdbSeason({
    required this.seasonNumber,
    required this.name,
    this.overview,
    this.airDate,
    this.posterPath,
    this.episodeCount = 0,
  });

  String? get posterUrl =>
      posterPath == null ? null : 'https://image.tmdb.org/t/p/w500$posterPath';

  factory TmdbSeason.fromJson(Map<String, dynamic> json) => TmdbSeason(
    seasonNumber: (json['season_number'] as num?)?.toInt() ?? 0,
    name: json['name'] as String? ?? 'Saison',
    overview: json['overview'] as String?,
    airDate: json['air_date'] as String?,
    posterPath: json['poster_path'] as String?,
    episodeCount: (json['episode_count'] as num?)?.toInt() ?? 0,
  );
}

class TmdbEpisode {
  final int id;
  final int episodeNumber;
  final int seasonNumber;
  final String name;
  final String? overview;
  final String? airDate;
  final String? stillPath;
  final double? voteAverage;
  final int? voteCount;
  final int? runtime;

  const TmdbEpisode({
    required this.id,
    required this.episodeNumber,
    required this.seasonNumber,
    required this.name,
    this.overview,
    this.airDate,
    this.stillPath,
    this.voteAverage,
    this.voteCount,
    this.runtime,
  });

  String? get stillUrl =>
      stillPath == null ? null : 'https://image.tmdb.org/t/p/w500$stillPath';

  factory TmdbEpisode.fromJson(Map<String, dynamic> json) => TmdbEpisode(
    id: (json['id'] as num?)?.toInt() ?? 0,
    episodeNumber: (json['episode_number'] as num?)?.toInt() ?? 0,
    seasonNumber: (json['season_number'] as num?)?.toInt() ?? 0,
    name: json['name'] as String? ?? 'Épisode',
    overview: json['overview'] as String?,
    airDate: json['air_date'] as String?,
    stillPath: json['still_path'] as String?,
    voteAverage: (json['vote_average'] as num?)?.toDouble(),
    voteCount: (json['vote_count'] as num?)?.toInt(),
    runtime: (json['runtime'] as num?)?.toInt(),
  );
}

class TmdbMediaDetails {
  final int? runtime;
  final int? numberOfSeasons;
  final int? numberOfEpisodes;
  final List<int> episodeRunTimes;
  final String? tagline;
  final String? status;
  final List<TmdbGenre> genres;
  final List<TmdbCastMember> cast;
  final List<TmdbCrewMember> crew;
  final List<TmdbVideo> videos;
  final List<String> backdropPaths;
  final List<TmdbMedia> recommendations;
  final List<TmdbMedia> similar;
  final List<TmdbSeason> seasons;
  final List<TmdbWatchProvider> watchProviders;
  final String? originalTitle;
  final double? popularity;
  final int? budget;
  final int? revenue;
  final String? homepage;
  final String? imdbId;
  final List<String> productionCountries;
  final List<String> productionCompanies;
  final List<String> networks;
  final List<String> originCountries;
  final List<String> spokenLanguages;
  final List<String> createdBy;
  final String? type;
  final String? lastAirDate;
  final String? inProduction;

  const TmdbMediaDetails({
    this.runtime,
    this.numberOfSeasons,
    this.numberOfEpisodes,
    this.episodeRunTimes = const [],
    this.tagline,
    this.status,
    this.genres = const [],
    this.cast = const [],
    this.crew = const [],
    this.videos = const [],
    this.backdropPaths = const [],
    this.recommendations = const [],
    this.similar = const [],
    this.seasons = const [],
    this.watchProviders = const [],
    this.originalTitle,
    this.popularity,
    this.budget,
    this.revenue,
    this.homepage,
    this.imdbId,
    this.productionCountries = const [],
    this.productionCompanies = const [],
    this.networks = const [],
    this.originCountries = const [],
    this.spokenLanguages = const [],
    this.createdBy = const [],
    this.type,
    this.lastAirDate,
    this.inProduction,
  });

  factory TmdbMediaDetails.fromJson(
    Map<String, dynamic> json,
    String mediaType,
  ) {
    final genres = (json['genres'] as List? ?? [])
        .whereType<Map>()
        .map((item) => TmdbGenre.fromJson(item.cast<String, dynamic>()))
        .toList(growable: false);
    final credits = json['credits'] as Map?;
    final cast = (credits?['cast'] as List? ?? [])
        .whereType<Map>()
        .map((item) => TmdbCastMember.fromJson(item.cast<String, dynamic>()))
        .where((item) => item.name.isNotEmpty)
        .toList(growable: false);
    final crew = (credits?['crew'] as List? ?? [])
        .whereType<Map>()
        .map((item) => TmdbCrewMember.fromJson(item.cast<String, dynamic>()))
        .where((item) => item.name.isNotEmpty)
        .toList(growable: false);
    final videos =
        ((json['videos'] as Map?)?['results'] as List? ?? [])
            .whereType<Map>()
            .map((item) => TmdbVideo.fromJson(item.cast<String, dynamic>()))
            .where((item) => item.key.isNotEmpty && item.isYoutube)
            .toList()
          ..sort((a, b) {
            int rank(TmdbVideo video) {
              final typeRank = switch (video.type) {
                'Trailer' => 0,
                'Teaser' => 1,
                'Featurette' => 2,
                _ => 3,
              };
              final languageRank = switch (video.languageCode) {
                'fr' => 0,
                'en' => 1,
                _ => 2,
              };
              return typeRank * 10 + languageRank;
            }

            return rank(a).compareTo(rank(b));
          });
    final selectedVideos = videos.take(20).toList(growable: false);
    final images = (json['images'] as Map?)?['backdrops'] as List? ?? [];
    final backdropPaths = images
        .whereType<Map>()
        .map((item) => item['file_path'] as String?)
        .whereType<String>()
        .where((path) => path.isNotEmpty)
        .toList(growable: false);
    final recommendations =
        ((json['recommendations'] as Map?)?['results'] as List? ?? [])
            .whereType<Map>()
            .map(
              (item) => mediaType == 'movie'
                  ? TmdbMedia.fromMovieJson(item.cast<String, dynamic>())
                  : TmdbMedia.fromTvJson(item.cast<String, dynamic>()),
            )
            .where((item) => item.posterPath != null)
            .take(20)
            .toList(growable: false);
    final similar = ((json['similar'] as Map?)?['results'] as List? ?? [])
        .whereType<Map>()
        .map(
          (item) => mediaType == 'movie'
              ? TmdbMedia.fromMovieJson(item.cast<String, dynamic>())
              : TmdbMedia.fromTvJson(item.cast<String, dynamic>()),
        )
        .where((item) => item.posterPath != null)
        .take(20)
        .toList(growable: false);
    final seasons = (json['seasons'] as List? ?? [])
        .whereType<Map>()
        .map((item) => TmdbSeason.fromJson(item.cast<String, dynamic>()))
        .where((season) => season.seasonNumber >= 0)
        .toList(growable: false);
    final providerRegion =
        ((json['watch/providers'] as Map?)?['results'] as Map?)?['US'] as Map?;
    final providerGroups = [
      providerRegion?['flatrate'],
      providerRegion?['free'],
      providerRegion?['ads'],
      providerRegion?['rent'],
      providerRegion?['buy'],
    ];
    final watchProviders = providerGroups
        .expand((group) => group is List ? group : const [])
        .whereType<Map>()
        .map((item) => TmdbWatchProvider.fromJson(item.cast<String, dynamic>()))
        .where((item) => item.logoPath != null)
        .fold<List<TmdbWatchProvider>>(<TmdbWatchProvider>[], (
          items,
          provider,
        ) {
          if (items.every((item) => item.id != provider.id)) {
            items.add(provider);
          }
          return items;
        });

    final episodeRunTimes =
        (json['episode_run_time'] as List?)
            ?.whereType<num>()
            .map((value) => value.toInt())
            .where((value) => value > 0)
            .toList(growable: false) ??
        const [];
    final originCountries =
        (json['origin_country'] as List?)
            ?.whereType<String>()
            .where((value) => value.isNotEmpty)
            .toList(growable: false) ??
        const [];
    final spokenLanguages =
        (json['spoken_languages'] as List?)
            ?.whereType<Map>()
            .map(
              (item) =>
                  item['name'] as String? ?? item['iso_639_1'] as String? ?? '',
            )
            .where((value) => value.isNotEmpty)
            .toList(growable: false) ??
        const [];
    final createdBy =
        (json['created_by'] as List?)
            ?.whereType<Map>()
            .map((item) => item['name'] as String? ?? '')
            .where((value) => value.isNotEmpty)
            .toList(growable: false) ??
        const [];

    return TmdbMediaDetails(
      runtime: (json['runtime'] as num?)?.toInt(),
      numberOfSeasons: (json['number_of_seasons'] as num?)?.toInt(),
      numberOfEpisodes: (json['number_of_episodes'] as num?)?.toInt(),
      episodeRunTimes: episodeRunTimes,
      tagline: json['tagline'] as String?,
      status: json['status'] as String?,
      genres: genres,
      cast: cast,
      crew: crew,
      videos: selectedVideos,
      backdropPaths: backdropPaths,
      recommendations: recommendations,
      similar: similar,
      seasons: seasons,
      watchProviders: watchProviders,
      originalTitle:
          json['original_title'] as String? ?? json['original_name'] as String?,
      popularity: (json['popularity'] as num?)?.toDouble(),
      budget: (json['budget'] as num?)?.toInt(),
      revenue: (json['revenue'] as num?)?.toInt(),
      homepage: json['homepage'] as String?,
      imdbId:
          json['imdb_id'] as String? ??
          ((json['external_ids'] as Map?)?['imdb_id'] as String?),
      productionCountries:
          (json['production_countries'] as List?)
              ?.whereType<Map>()
              .map(
                (item) =>
                    item['name'] as String? ??
                    item['iso_3166_1'] as String? ??
                    '',
              )
              .where((value) => value.isNotEmpty)
              .toList(growable: false) ??
          const [],
      productionCompanies:
          (json['production_companies'] as List?)
              ?.whereType<Map>()
              .map((item) => item['name'] as String? ?? '')
              .where((value) => value.isNotEmpty)
              .toList(growable: false) ??
          const [],
      networks:
          (json['networks'] as List?)
              ?.whereType<Map>()
              .map((item) => item['name'] as String? ?? '')
              .where((value) => value.isNotEmpty)
              .toList(growable: false) ??
          const [],
      originCountries: originCountries,
      spokenLanguages: spokenLanguages,
      createdBy: createdBy,
      type: json['type'] as String?,
      lastAirDate: json['last_air_date'] as String?,
      inProduction: (json['in_production'] as bool?) == null
          ? null
          : ((json['in_production'] as bool) ? 'Oui' : 'Non'),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// TMDB API constants
// ─────────────────────────────────────────────────────────────────────────────

const _tmdbBase = tmdbApiBase;
const _tmdbToken = tmdbReadToken;
const _headers = tmdbApiHeaders;

// ─────────────────────────────────────────────────────────────────────────────
// Fetch helpers
// ─────────────────────────────────────────────────────────────────────────────

Future<List<TmdbMedia>> _fetchMovies(String path) async {
  if (_tmdbToken.isEmpty) {
    throw StateError(
      'TMDB_READ_TOKEN is missing from this build. '
      'Configure the GitHub Actions secret and dart-define.',
    );
  }
  final uri = Uri.parse('$_tmdbBase$path?language=fr-FR&page=1');
  final res = await http
      .get(uri, headers: _headers)
      .timeout(const Duration(seconds: 20));
  if (res.statusCode != 200) return const [];
  final data = jsonDecode(res.body) as Map<String, dynamic>;
  final results = data['results'] as List? ?? [];
  return results
      .whereType<Map>()
      .map((e) => TmdbMedia.fromMovieJson(e.cast<String, dynamic>()))
      .where((m) => m.posterPath != null)
      .toList(growable: false);
}

Future<List<TmdbMedia>> _fetchTv(String path) async {
  if (_tmdbToken.isEmpty) {
    throw StateError(
      'TMDB_READ_TOKEN is missing from this build. '
      'Configure the GitHub Actions secret and dart-define.',
    );
  }
  final uri = Uri.parse('$_tmdbBase$path?language=fr-FR&page=1');
  final res = await http
      .get(uri, headers: _headers)
      .timeout(const Duration(seconds: 20));
  if (res.statusCode != 200) return const [];
  final data = jsonDecode(res.body) as Map<String, dynamic>;
  final results = data['results'] as List? ?? [];
  return results
      .whereType<Map>()
      .map((e) => TmdbMedia.fromTvJson(e.cast<String, dynamic>()))
      .where((m) => m.posterPath != null)
      .toList(growable: false);
}

Future<List<TmdbMedia>> fetchTmdbMoviePage({
  required String path,
  int page = 1,
}) async {
  if (_tmdbToken.isEmpty) {
    throw StateError(
      'TMDB_READ_TOKEN is missing from this build. '
      'Configure the GitHub Actions secret and dart-define.',
    );
  }
  final baseUri = Uri.parse('$_tmdbBase$path');
  final query = <String, String>{
    ...baseUri.queryParameters,
    'language': 'fr-FR',
    'page': '$page',
  };
  final uri = baseUri.replace(queryParameters: query);
  final res = await http
      .get(uri, headers: _headers)
      .timeout(const Duration(seconds: 20));
  if (res.statusCode != 200) return const [];
  final data = jsonDecode(res.body) as Map<String, dynamic>;
  final results = data['results'] as List? ?? [];
  return results
      .whereType<Map>()
      .map((e) => TmdbMedia.fromMovieJson(e.cast<String, dynamic>()))
      .where((m) => m.posterPath != null)
      .toList(growable: false);
}

Future<List<TmdbMedia>> fetchTmdbTvPage({
  required String path,
  int page = 1,
}) async {
  if (_tmdbToken.isEmpty) {
    throw StateError(
      'TMDB_READ_TOKEN is missing from this build. '
      'Configure the GitHub Actions secret and dart-define.',
    );
  }
  final baseUri = Uri.parse('$_tmdbBase$path');
  final query = <String, String>{
    ...baseUri.queryParameters,
    'language': 'fr-FR',
    'page': '$page',
  };
  final uri = baseUri.replace(queryParameters: query);
  final res = await http
      .get(uri, headers: _headers)
      .timeout(const Duration(seconds: 20));
  if (res.statusCode != 200) return const [];
  final data = jsonDecode(res.body) as Map<String, dynamic>;
  final results = data['results'] as List? ?? [];
  return results
      .whereType<Map>()
      .map((e) => TmdbMedia.fromTvJson(e.cast<String, dynamic>()))
      .where((media) => media.posterPath != null)
      .toList(growable: false);
}

Future<List<TmdbPersonRef>> fetchTmdbPeoplePage({
  required String path,
  int page = 1,
}) async {
  if (_tmdbToken.isEmpty) {
    throw StateError(
      'TMDB_READ_TOKEN is missing from this build. '
      'Configure the GitHub Actions secret and dart-define.',
    );
  }
  final baseUri = Uri.parse('$_tmdbBase$path');
  final query = <String, String>{
    ...baseUri.queryParameters,
    'language': 'fr-FR',
    'page': '$page',
  };
  final uri = baseUri.replace(queryParameters: query);
  final res = await http
      .get(uri, headers: _headers)
      .timeout(const Duration(seconds: 20));
  if (res.statusCode != 200) return const [];
  final data = jsonDecode(res.body) as Map<String, dynamic>;
  final results = data['results'] as List? ?? [];
  return results
      .whereType<Map>()
      .map(
        (item) => TmdbPersonRef(
          id: (item['id'] as num?)?.toInt() ?? 0,
          name: item['name'] as String? ?? 'Artiste',
          profilePath: item['profile_path'] as String?,
          knownForDepartment: item['known_for_department'] as String?,
        ),
      )
      .where((person) => person.id != 0 && person.name.isNotEmpty)
      .toList(growable: false);
}

Future<List<TmdbGenre>> fetchTmdbMovieGenres() async {
  if (_tmdbToken.isEmpty) {
    throw StateError(
      'TMDB_READ_TOKEN is missing from this build. '
      'Configure the GitHub Actions secret and dart-define.',
    );
  }
  final uri = Uri.parse('$_tmdbBase/genre/movie/list?language=fr-FR');
  final res = await http
      .get(uri, headers: _headers)
      .timeout(const Duration(seconds: 20));
  if (res.statusCode != 200) return const [];
  final data = jsonDecode(res.body) as Map<String, dynamic>;
  return (data['genres'] as List? ?? [])
      .whereType<Map>()
      .map((e) => TmdbGenre.fromJson(e.cast<String, dynamic>()))
      .toList(growable: false);
}

Future<List<TmdbGenre>> fetchTmdbTvGenres() async {
  if (_tmdbToken.isEmpty) {
    throw StateError(
      'TMDB_READ_TOKEN is missing from this build. '
      'Configure the GitHub Actions secret and dart-define.',
    );
  }
  final uri = Uri.parse('$_tmdbBase/genre/tv/list?language=fr-FR');
  final res = await http
      .get(uri, headers: _headers)
      .timeout(const Duration(seconds: 20));
  if (res.statusCode != 200) return const [];
  final data = jsonDecode(res.body) as Map<String, dynamic>;
  return (data['genres'] as List? ?? [])
      .whereType<Map>()
      .map((e) => TmdbGenre.fromJson(e.cast<String, dynamic>()))
      .toList(growable: false);
}

Future<List<TmdbWatchProvider>> fetchTmdbWatchProviders() async {
  if (_tmdbToken.isEmpty) {
    throw StateError(
      'TMDB_READ_TOKEN is missing from this build. '
      'Configure the GitHub Actions secret and dart-define.',
    );
  }
  final uri = Uri.parse(
    '$_tmdbBase/watch/providers/movie?language=fr-FR&watch_region=US',
  );
  final res = await http
      .get(uri, headers: _headers)
      .timeout(const Duration(seconds: 20));
  if (res.statusCode != 200) return const [];
  final data = jsonDecode(res.body) as Map<String, dynamic>;
  return (data['results'] as List? ?? [])
      .whereType<Map>()
      .map((e) => TmdbWatchProvider.fromJson(e.cast<String, dynamic>()))
      .where((provider) => provider.logoPath != null)
      .take(12)
      .toList(growable: false);
}

Future<TmdbMediaDetails> fetchTmdbMediaDetails(TmdbMedia media) async {
  if (_tmdbToken.isEmpty) {
    throw StateError(
      'TMDB_READ_TOKEN is missing from this build. '
      'Configure the GitHub Actions secret and dart-define.',
    );
  }
  final uri = Uri.parse('$_tmdbBase/${media.mediaType}/${media.id}').replace(
    queryParameters: {
      'language': 'fr-FR',
      'append_to_response':
          'credits,videos,images,recommendations,similar,seasons,watch/providers,external_ids',
      'include_image_language': 'fr,null',
      'include_video_language': 'fr-FR,en-US,null',
      'watch_region': 'US',
    },
  );
  final res = await http
      .get(uri, headers: _headers)
      .timeout(const Duration(seconds: 20));
  if (res.statusCode != 200) {
    throw StateError('TMDB detail request failed (${res.statusCode}).');
  }
  final json = jsonDecode(res.body);
  if (json is! Map) {
    throw const FormatException('TMDB returned an invalid detail payload.');
  }
  return TmdbMediaDetails.fromJson(
    json.cast<String, dynamic>(),
    media.mediaType,
  );
}

Future<List<TmdbEpisode>> fetchTmdbSeasonEpisodes(
  TmdbMedia media,
  int seasonNumber,
) async {
  if (_tmdbToken.isEmpty) {
    throw StateError(
      'TMDB_READ_TOKEN is missing from this build. '
      'Configure the GitHub Actions secret and dart-define.',
    );
  }
  final uri = Uri.parse(
    '$_tmdbBase/tv/${media.id}/season/$seasonNumber',
  ).replace(queryParameters: const {'language': 'fr-FR'});
  final res = await http
      .get(uri, headers: _headers)
      .timeout(const Duration(seconds: 20));
  if (res.statusCode != 200) {
    throw StateError('TMDB season request failed (${res.statusCode}).');
  }
  final json = jsonDecode(res.body);
  if (json is! Map) {
    throw const FormatException('TMDB returned an invalid season payload.');
  }
  return (json['episodes'] as List? ?? [])
      .whereType<Map>()
      .map((item) => TmdbEpisode.fromJson(item.cast<String, dynamic>()))
      .toList(growable: false);
}

Future<TmdbPersonDetails> fetchTmdbPersonDetails(TmdbPersonRef person) async {
  if (_tmdbToken.isEmpty) {
    throw StateError(
      'TMDB_READ_TOKEN is missing from this build. '
      'Configure the GitHub Actions secret and dart-define.',
    );
  }
  final uri = Uri.parse('$_tmdbBase/person/${person.id}').replace(
    queryParameters: const {
      'language': 'fr-FR',
      'append_to_response': 'combined_credits,external_ids,images',
      'include_image_language': 'fr,null,en',
    },
  );
  final res = await http
      .get(uri, headers: _headers)
      .timeout(const Duration(seconds: 20));
  if (res.statusCode != 200) {
    throw StateError('TMDB person request failed (${res.statusCode}).');
  }
  final json = jsonDecode(res.body);
  if (json is! Map) {
    throw const FormatException('TMDB returned an invalid person payload.');
  }
  return TmdbPersonDetails.fromJson(json.cast<String, dynamic>());
}

Future<TmdbHome> _fetchTmdbHome() async {
  // Offline and we already know it: serve the last good payload directly rather
  // than firing ten requests that can only fail. Without a cache, throw so the
  // hub shows its inline "no connection" notice.
  if (ConnectivityService.instance.isOffline) {
    final cached = await TmdbHomeCache.instance.read();
    if (cached != null) return cached;
    throw const OfflineRequestError();
  }

  try {
    final results = await Future.wait([
      _fetchMovies('/trending/movie/week'),
      _fetchMovies('/movie/popular'),
      _fetchMovies('/movie/top_rated'),
      _fetchMovies('/movie/now_playing'),
      _fetchMovies('/movie/upcoming'),
      _fetchTv('/trending/tv/week'),
      _fetchTv('/tv/popular'),
      _fetchTv('/tv/top_rated'),
      _fetchTv('/tv/airing_today'),
      _fetchTv('/tv/on_the_air'),
    ]);

    final home = TmdbHome(
      trendingMovies: results[0],
      popularMovies: results[1],
      topRatedMovies: results[2],
      nowPlayingMovies: results[3],
      upcomingMovies: results[4],
      trendingTv: results[5],
      popularTv: results[6],
      topRatedTv: results[7],
      airingTodayTv: results[8],
      onTheAirTv: results[9],
    );
    if (!home.isEmpty) unawaited(TmdbHomeCache.instance.write(home));
    return home;
  } catch (error) {
    // Offline (or a failing TMDB): fall back to the last good payload so the
    // hub still renders its sections and cached covers instead of a wall.
    final cached = await TmdbHomeCache.instance.read();
    if (cached != null) return cached;
    rethrow;
  }
}

final tmdbHomeProvider = FutureProvider.autoDispose<TmdbHome>(
  (_) => _fetchTmdbHome(),
);

// ─────────────────────────────────────────────────────────────────────────────
// Discover + keyword sections (documentaires, téléréalité, talk-shows…)
// ─────────────────────────────────────────────────────────────────────────────

/// Generic discover fetch used by keyword-driven hub sections.
Future<List<TmdbMedia>> fetchTmdbDiscover({
  required bool isTv,
  required String query,
  int page = 1,
}) => isTv
    ? fetchTmdbTvPage(path: '/discover/tv?$query', page: page)
    : fetchTmdbMoviePage(path: '/discover/movie?$query', page: page);

/// Documentary flavours: TMDB genre 99 refined with verified keywords
/// (https://www.themoviedb.org/keyword/<id>-<slug>).
const tmdbDocumentaryKeywords = <TmdbGenre>[
  TmdbGenre(id: 221355, name: 'Nature'),
  TmdbGenre(id: 246377, name: 'Musique'),
  TmdbGenre(id: 159290, name: 'Sport'),
  TmdbGenre(id: 156836, name: 'Espace'),
];

/// Reality-TV / talk-show / romance-reality hub queries. TV genres:
/// 10764 = Réalité, 10767 = Talk-show, 128 = keyword "love triangle".
const tmdbRealityTvQuery = 'with_genres=10764';
const tmdbLoveRealityTvQuery = 'with_genres=10764&with_keywords=128';
const tmdbLoveRealityMovieQuery = 'with_genres=10749';
const tmdbTalkShowQuery = 'with_genres=10767';

/// Verified TMDB keyword tags shown in the hub “Catégories” section. Each id
/// maps to a real TMDB keyword so /discover returns a true catalogue.
const tmdbCategoryTags = <TmdbGenre>[
  TmdbGenre(id: 9715, name: 'Super-héros'),
  TmdbGenre(id: 12377, name: 'Zombie'),
  TmdbGenre(id: 3133, name: 'Vampire'),
  TmdbGenre(id: 616, name: 'Sorcière'),
  TmdbGenre(id: 2343, name: 'Magie'),
  TmdbGenre(id: 4379, name: 'Voyage dans le temps'),
  TmdbGenre(id: 10349, name: 'Survival'),
  TmdbGenre(id: 10714, name: 'Tueur en série'),
  TmdbGenre(id: 128, name: 'Triangle amoureux'),
  TmdbGenre(id: 1936, name: 'Chantage'),
  TmdbGenre(id: 3801, name: 'Voyage spatial'),
  TmdbGenre(id: 156836, name: 'Course à l\'espace'),
  TmdbGenre(id: 207445, name: 'Vie en prison'),
  TmdbGenre(id: 3398, name: 'Sortie de prison'),
  TmdbGenre(id: 10327, name: 'Non-morts'),
  TmdbGenre(id: 15095, name: 'Soif de vengeance'),
];

/// Plot / story-hook tags shown in the hub “Histoires” section.
const tmdbPlotKeywords = <TmdbGenre>[
  TmdbGenre(id: 128, name: 'Triangle amoureux'),
  TmdbGenre(id: 10714, name: 'Tueur en série'),
  TmdbGenre(id: 15095, name: 'Vengeance'),
  TmdbGenre(id: 1936, name: 'Chantage'),
  TmdbGenre(id: 207445, name: 'Vie en prison'),
  TmdbGenre(id: 3398, name: 'Seconde chance'),
  TmdbGenre(id: 4379, name: 'Boucle temporelle'),
  TmdbGenre(id: 10349, name: 'Lutte pour survivre'),
  TmdbGenre(id: 12377, name: 'Épidémie zombie'),
  TmdbGenre(id: 3133, name: 'Malédiction'),
];

const _tmdbKeywordPosterCache = <int, String?>{};

/// Fetches a representative poster for a keyword/genre-discover tag. The
/// result is cached so hub sections do not spam TMDB on rebuilds.
Future<String?> fetchTmdbTagPoster({
  required int tagId,
  required bool isTv,
  String extraQuery = '',
}) async {
  final cacheKey = tagId * 2 + (isTv ? 1 : 0);
  if (_tmdbKeywordPosterCache.containsKey(cacheKey)) {
    return _tmdbKeywordPosterCache[cacheKey];
  }
  try {
    final query =
        'with_keywords=$tagId${extraQuery.isEmpty ? '' : '&$extraQuery'}';
    final results = await fetchTmdbDiscover(
      isTv: isTv,
      query: query,
    ).timeout(const Duration(seconds: 12));
    final cover = results.isEmpty
        ? null
        : (results.first.bestCover ?? results.first.bannerImage);
    _tmdbKeywordPosterCache[cacheKey] = cover;
    return cover;
  } catch (_) {
    return null;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Genre name helpers
// ─────────────────────────────────────────────────────────────────────────────

const _movieGenres = {
  28: 'Action',
  12: 'Aventure',
  16: 'Animation',
  35: 'Comédie',
  80: 'Crime',
  99: 'Documentaire',
  18: 'Drame',
  10751: 'Famille',
  14: 'Fantastique',
  36: 'Histoire',
  27: 'Horreur',
  10402: 'Musique',
  9648: 'Mystère',
  10749: 'Romance',
  878: 'Science-Fiction',
  10770: 'Téléfilm',
  53: 'Thriller',
  10752: 'Guerre',
  37: 'Western',
};

const _tvGenres = {
  10759: 'Action & Aventure',
  16: 'Animation',
  35: 'Comédie',
  80: 'Crime',
  99: 'Documentaire',
  18: 'Drame',
  10751: 'Famille',
  10762: 'Enfants',
  9648: 'Mystère',
  10763: 'Actualités',
  10764: 'Réalité',
  10765: 'Sci-Fi & Fantastique',
  10766: 'Soap',
  10767: 'Talk-show',
  10768: 'Guerre & Politique',
  37: 'Western',
};

String tmdbMovieGenreName(int id) => _movieGenres[id] ?? 'Autre';
String tmdbTvGenreName(int id) => _tvGenres[id] ?? 'Autre';

List<String> tmdbMovieGenreNames(List<int> ids) =>
    ids.map(tmdbMovieGenreName).where((g) => g != 'Autre').take(3).toList();

/// Tous les libellés de genres TMDB (films + séries), utilisés par la feuille
/// de filtres de la page « voir tout ». Fusion à l'exécution car plusieurs
/// clés existent dans les deux maps (une const avec clés dupliquées est un
/// refusé à la compilation).
Map<int, String> get tmdbGenreNamesById => {
  ..._movieGenres,
  ..._tvGenres,
};

List<String> tmdbTvGenreNames(List<int> ids) =>
    ids.map(tmdbTvGenreName).where((g) => g != 'Autre').take(3).toList();

// ─────────────────────────────────────────────────────────────────────────────
// Search-page helpers (multi-search, collections, people, discover rails)
// ─────────────────────────────────────────────────────────────────────────────

/// A search hit from /search/multi: a movie, a TV show or a person.
enum TmdbMultiKind { movie, tv, person }

class TmdbMultiResult {
  final TmdbMultiKind kind;
  final TmdbMedia? media;
  final TmdbPersonRef? person;

  const TmdbMultiResult({required this.kind, this.media, this.person});

  factory TmdbMultiResult.fromJson(Map<String, dynamic> j) {
    final type = j['media_type'] as String? ?? 'movie';
    if (type == 'person') {
      return TmdbMultiResult(
        kind: TmdbMultiKind.person,
        person: TmdbPersonRef(
          id: (j['id'] as num).toInt(),
          name: j['name'] as String? ?? '',
          profilePath: j['profile_path'] as String?,
          knownForDepartment: j['known_for_department'] as String?,
        ),
      );
    }
    return TmdbMultiResult(
      kind: type == 'tv' ? TmdbMultiKind.tv : TmdbMultiKind.movie,
      media: type == 'tv'
          ? TmdbMedia.fromTvJson(j)
          : TmdbMedia.fromMovieJson(j),
    );
  }
}

Future<List<T>> _tmdbGetJson<T>(
  String path,
  Map<String, String> extra,
  T Function(Map<String, dynamic>) map,
  String listKey,
) async {
  if (_tmdbToken.isEmpty) {
    throw StateError('TMDB_READ_TOKEN is missing from this build.');
  }
  final baseUri = Uri.parse('$_tmdbBase$path');
  final uri = baseUri.replace(
    queryParameters: {
      ...baseUri.queryParameters,
      'language': 'fr-FR',
      ...extra,
    },
  );
  final res = await http
      .get(uri, headers: _headers)
      .timeout(const Duration(seconds: 20));
  if (res.statusCode != 200) return const [];
  final data = jsonDecode(res.body) as Map<String, dynamic>;
  final results = data[listKey] as List? ?? [];
  return results
      .whereType<Map>()
      .map((raw) => map(Map<String, dynamic>.from(raw)))
      .toList(growable: false);
}

/// /search/multi — movies + TV + people in one call.
Future<List<TmdbMultiResult>> fetchTmdbMultiSearch({
  required String query,
  int page = 1,
}) async {
  final encoded = Uri.encodeQueryComponent(query);
  return _tmdbGetJson(
    '/search/multi?query=$encoded',
    {'page': '$page', 'include_adult': 'false'},
    TmdbMultiResult.fromJson,
    'results',
  );
}

/// Trending list used by the search empty state (Films chauds / Séries chaudes).
Future<List<TmdbMedia>> fetchTmdbTrending({required bool isTv}) async =>
    isTv ? _fetchTv('/trending/tv/week') : _fetchMovies('/trending/movie/week');

/// Popular people for the search empty state (Célébrités populaires).
Future<List<TmdbPersonRef>> fetchTmdbPopularPeople({int page = 1}) async {
  final people = await fetchTmdbPeoplePage(
    path: '/person/popular',
    page: page,
  );
  return people;
}

/// A TMDB list/collection (e.g. "Studio Ghibli", Marvel marathon).
class TmdbCollectionRef {
  final int id;
  final String name;
  final String? overview;
  final String? posterPath;
  final String? backdropPath;

  const TmdbCollectionRef({
    required this.id,
    required this.name,
    this.overview,
    this.posterPath,
    this.backdropPath,
  });

  String? get posterUrl => posterPath == null
      ? null
      : 'https://image.tmdb.org/t/p/w500$posterPath';
}

/// /search/collection — named collections matching the query.
Future<List<TmdbCollectionRef>> fetchTmdbCollections({
  required String query,
  int page = 1,
}) async {
  final encoded = Uri.encodeQueryComponent(query);
  final results = await _tmdbGetJson(
    '/search/collection?query=$encoded',
    {'page': '$page'},
    (j) => TmdbCollectionRef(
      id: (j['id'] as num).toInt(),
      name: j['name'] as String? ?? '',
      overview: j['overview'] as String?,
      posterPath: j['poster_path'] as String?,
      backdropPath: j['backdrop_path'] as String?,
    ),
    'results',
  );
  return results.where((c) => c.name.isNotEmpty).toList(growable: false);
}

/// All movies inside a collection.
Future<List<TmdbMedia>> fetchTmdbCollectionItems(int collectionId) async {
  if (_tmdbToken.isEmpty) {
    throw StateError('TMDB_READ_TOKEN is missing from this build.');
  }
  final res = await http
      .get(
        Uri.parse('$_tmdbBase/collection/$collectionId'),
        headers: _headers,
      )
      .timeout(const Duration(seconds: 20));
  if (res.statusCode != 200) return const [];
  final data = jsonDecode(res.body) as Map<String, dynamic>;
  final parts = data['parts'] as List? ?? [];
  return parts
      .whereType<Map>()
      .map(
        (e) => TmdbMedia.fromMovieJson(
          Map<String, dynamic>.from(e),
        ),
      )
      .where((m) => m.posterPath != null)
      .toList(growable: false);
}

/// One curated hub query shown on the search empty state.
class TmdbSearchRail {
  final String label;
  final bool isTv;
  final String query;

  const TmdbSearchRail({
    required this.label,
    required this.isTv,
    required this.query,
  });
}

/// Discover rails powering the search-page tabs: per-kind curated queries.
const tmdbSearchRails = <TmdbSearchRail>[
  TmdbSearchRail(
    label: 'Films chauds',
    isTv: false,
    query: 'sort_by=popularity.desc',
  ),
  TmdbSearchRail(label: 'Nouveautés', isTv: false, query: 'sort_by=primary_release_date.desc&vote_count.gte=80'),
  TmdbSearchRail(label: 'Mieux notés', isTv: false, query: 'sort_by=vote_average.desc&vote_count.gte=1500'),
  TmdbSearchRail(label: 'Action', isTv: false, query: 'with_genres=28&sort_by=popularity.desc'),
  TmdbSearchRail(label: 'Comédie', isTv: false, query: 'with_genres=35&sort_by=popularity.desc'),
  TmdbSearchRail(label: 'Animation', isTv: false, query: 'with_genres=16&sort_by=popularity.desc'),
  TmdbSearchRail(label: 'Horreur', isTv: false, query: 'with_genres=27&sort_by=popularity.desc'),
  TmdbSearchRail(label: 'Romance', isTv: false, query: 'with_genres=10749&sort_by=popularity.desc'),
  TmdbSearchRail(label: 'Science-fiction', isTv: false, query: 'with_genres=878&sort_by=popularity.desc'),
  TmdbSearchRail(label: 'Documentaire', isTv: false, query: 'with_genres=99&sort_by=popularity.desc'),
  TmdbSearchRail(label: 'Séries chaudes', isTv: true, query: 'sort_by=popularity.desc'),
  TmdbSearchRail(label: 'Séries · Nouveautés', isTv: true, query: 'sort_by=first_air_date.desc&vote_count.gte=60'),
  TmdbSearchRail(label: 'Séries · Mieux notées', isTv: true, query: 'sort_by=vote_average.desc&vote_count.gte=1200'),
  TmdbSearchRail(label: 'Séries · Reality', isTv: true, query: 'with_genres=10764&sort_by=popularity.desc'),
  TmdbSearchRail(label: 'Séries · Crime', isTv: true, query: 'with_genres=80&sort_by=popularity.desc'),
  TmdbSearchRail(label: 'Séries · Sci-Fi', isTv: true, query: 'with_genres=10765&sort_by=popularity.desc'),
  TmdbSearchRail(label: 'Séries · Anime', isTv: true, query: 'with_genres=16&with_keywords=210024&sort_by=popularity.desc'),
  TmdbSearchRail(label: 'Séries · Documentaires', isTv: true, query: 'with_genres=99&sort_by=popularity.desc'),
];

/// Fetch a discover rail by label.
Future<List<TmdbMedia>> fetchTmdbSearchRail(TmdbSearchRail rail, {int page = 1}) =>
    fetchTmdbDiscover(isTv: rail.isTv, query: rail.query, page: page);
