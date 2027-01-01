import 'package:watchtower/models/manga.dart';
import 'package:watchtower/modules/home/services/anilist_discovery_service.dart';
import 'package:watchtower/modules/home/services/media_stream_matching.dart';
import 'package:watchtower/modules/home/services/tmdb_discovery_service.dart';

/// Hub adapters: every watch hub (anime, films, series) flattens its item into
/// one [MediaStreamRequest] so the engine and the player stay media-agnostic.

/// One AniList episode — the anime hub's rows.
MediaStreamRequest animeEpisodeRequest({
  required AnilistMedia media,
  required AniZipEpisode episode,
}) {
  final titles = <String>[
    media.displayTitle,
    media.titleEnglish ?? '',
    media.titleRomaji ?? '',
    media.titleNative ?? '',
    ...media.synonyms,
  ];
  return MediaStreamRequest(
    title: media.displayTitle,
    queryTitles: titles,
    nativeTitles: [media.titleNative ?? '', media.titleRomaji ?? ''],
    kind: MediaStreamKind.series,
    year: media.seasonYear,
    episode: episode.episodeNumber,
    episodeLabel: episode.displayTitle,
    posterUrl: media.bestCover,
    backdropUrl: media.bestBackdrop,
    overview: media.description,
    cacheKey: 'anilist:${media.id}:${episode.episodeNumber}',
    itemType: ItemType.anime,
    strategy: AnimeMatchStrategy(media: media, episode: episode),
  );
}

/// A TMDB film, or one episode of a TMDB series.
///
/// [episode] wins over [season]/[episodeNumber] when both are given (the
/// episode list of the detail screen knows its own numbers).
MediaStreamRequest tmdbMediaRequest({
  required TmdbMedia media,
  TmdbEpisode? episode,
  int season = 1,
  int episodeNumber = 1,
  int? year,
}) {
  final isMovie = media.mediaType == 'movie';
  final releaseYear = year ??
      int.tryParse(
        (isMovie ? media.releaseDate : media.firstAirDate)
                ?.split('-')
                .first ??
            '',
      );
  final kind = isMovie ? MediaStreamKind.movie : MediaStreamKind.series;
  final wantedSeason = isMovie ? null : (episode?.seasonNumber ?? season);
  final wantedEpisode = isMovie
      ? null
      : (episode?.episodeNumber ?? episodeNumber);
  final label = isMovie
      ? null
      : episode == null
      ? 'S$wantedSeason · E$wantedEpisode'
      : 'S${episode.seasonNumber} · E${episode.episodeNumber} · ${episode.name}';
  final titles = <String>[
    media.displayTitle,
    media.titleEn ?? '',
    media.originalTitle ?? '',
  ];

  return MediaStreamRequest(
    title: media.displayTitle,
    queryTitles: titles,
    kind: kind,
    year: releaseYear,
    season: wantedSeason,
    episode: wantedEpisode,
    episodeLabel: label,
    posterUrl: media.bestCover,
    backdropUrl: media.bannerImage,
    overview: episode?.overview ?? media.overview,
    cacheKey: isMovie
        ? 'tmdb:movie:${media.id}'
        : 'tmdb:tv:${media.id}:$wantedSeason:$wantedEpisode',
    itemType: ItemType.anime,
    strategy: SeasonEpisodeStrategy(
      titles: titles,
      kind: kind,
      year: releaseYear,
      season: wantedSeason,
      episode: wantedEpisode,
    ),
  );
}
