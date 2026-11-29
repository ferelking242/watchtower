import 'dart:async';
  import 'dart:convert';
  import 'dart:io' if (dart.library.js_interop) 'package:watchtower/utils/io_stub.dart';
  import 'package:connectivity_plus/connectivity_plus.dart';
  import 'package:flutter/foundation.dart';
  import 'package:flutter_riverpod/flutter_riverpod.dart';
  import 'package:http/http.dart' as http;

  import 'package:watchtower/modules/home/services/anilist_browse_cache.dart';
import 'package:watchtower/modules/home/services/anilist_home_cache.dart';

  // ─────────────────────────────────────────────────────────────────────────────
  // Studio model
  // ─────────────────────────────────────────────────────────────────────────────

  class AnilistStudio {
    final int id;
    final String name;
    final int? favourites;

    const AnilistStudio({required this.id, required this.name, this.favourites});

    factory AnilistStudio.fromJson(Map<String, dynamic> json) => AnilistStudio(
          id: (json['id'] as num?)?.toInt() ?? 0,
          name: (json['name'] as String?)?.trim() ?? '',
          favourites: (json['favourites'] as num?)?.toInt(),
        );

    Map<String, dynamic> toJson() => {
      'id': id,
      'name': name,
      'favourites': favourites,
    };
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // Core media model
  // ─────────────────────────────────────────────────────────────────────────────

  class AnilistMedia {
    final int id;
    final String? titleRomaji;
    final String? titleEnglish;
    final String? titleNative;
    final List<String> synonyms;
    final String? coverLarge;
    final String? coverExtraLarge;
    final String? bannerImage;
    final String? description;
    final String type;
    final String? format;
    final String? countryOfOrigin;
    final int? averageScore;
    final int? episodes;
    final int? chapters;
    final List<String> genres;

    /// Airing lifecycle (`RELEASING`, `FINISHED`, `NOT_YET_RELEASED`…).
    final String? status;

    /// Broadcast season (`WINTER`…`FALL`).
    final String? season;

    /// Broadcast year.
    final int? seasonYear;

    /// Episode runtime in minutes (anime).
    final int? duration;

    /// AniList popularity score (number of users with the media on a list).
    final int? popularity;

    /// AniList favourites count.
    final int? favourites;

    /// Adapted-from material (`ORIGINAL`, `MANGA`, `LIGHT_NOVEL`…).
    final String? source;

    /// Main animation studios.
    final List<AnilistStudio> studios;

    /// Related media fetched for discovery grouping.
    final List<AnilistRelation> relations;

    /// Next episode number when the media is currently airing.
    final int? nextEpisodeNumber;

    /// Airing time of the next episode.
    final DateTime? nextAiringAt;

    const AnilistMedia({
      required this.id,
      required this.type,
      this.format,
      this.countryOfOrigin,
      this.titleRomaji,
      this.titleEnglish,
      this.titleNative,
      this.synonyms = const [],
      this.coverLarge,
      this.coverExtraLarge,
      this.bannerImage,
      this.description,
      this.averageScore,
      this.episodes,
      this.chapters,
      this.genres = const [],
      this.status,
      this.season,
      this.seasonYear,
      this.duration,
      this.popularity,
      this.favourites,
      this.source,
      this.studios = const [],
      this.relations = const [],
      this.nextEpisodeNumber,
      this.nextAiringAt,
    });

    String get displayTitle =>
        titleEnglish ?? titleRomaji ?? titleNative ?? 'Untitled';

    String? get bestCover => coverExtraLarge ?? coverLarge;

    /// Wide artwork preferred for genre cards and banners, falling back to the
    /// portrait cover when AniList has no banner for the title.
    String? get bestBackdrop => bannerImage ?? coverExtraLarge ?? coverLarge;

    /// Name of the main studio, or `null` when unknown.
    String? get mainStudio =>
        studios.isEmpty ? null : (studios.first.name.isEmpty ? null : studios.first.name);

    /// Comma-separated studio names for compact meta lines.
    String? get studiosLabel =>
        studios.isEmpty ? null : studios.map((s) => s.name).join(' · ');

    bool get isNovel => format == 'NOVEL';

    factory AnilistMedia.fromJson(Map<String, dynamic> json) {
      final title = (json['title'] as Map?)?.cast<String, dynamic>() ?? const {};
      final cover =
          (json['coverImage'] as Map?)?.cast<String, dynamic>() ?? const {};
      final genresRaw = json['genres'];
      final studiosRaw = (json['studios'] as Map?)?.cast<String, dynamic>();
      final studioNodes = studiosRaw?['nodes'];
      final relationsRaw = (json['relations'] as Map?)?.cast<String, dynamic>();
      final relationNodes = relationsRaw?['nodes'];
      final relationEdges = relationsRaw?['edges'];
      final relations = <AnilistRelation>[];
      if (relationNodes is List) {
        for (var i = 0; i < relationNodes.length; i++) {
          final node = relationNodes[i];
          if (node is! Map) continue;
          final edge = relationEdges is List && i < relationEdges.length
              ? relationEdges[i] as Map?
              : null;
          relations.add(
            AnilistRelation.fromNode(
              node.cast<String, dynamic>(),
              edge?['relationType'] as String?,
            ),
          );
        }
      }
      final nextAiring =
          (json['nextAiringEpisode'] as Map?)?.cast<String, dynamic>();
      final airingAt = (nextAiring?['airingAt'] as num?)?.toInt();
      return AnilistMedia(
        id: (json['id'] as num).toInt(),
        type: (json['type'] as String?) ?? 'ANIME',
        format: json['format'] as String?,
        countryOfOrigin: json['countryOfOrigin'] as String?,
        titleRomaji: title['romaji'] as String?,
        titleEnglish: title['english'] as String?,
        titleNative: title['native'] as String?,
        synonyms: (json['synonyms'] as List?)
                ?.whereType<String>()
                .where((title) => title.trim().isNotEmpty)
                .toList(growable: false) ??
            const [],
        coverLarge: cover['large'] as String?,
        coverExtraLarge: cover['extraLarge'] as String?,
        bannerImage: json['bannerImage'] as String?,
        description: (json['description'] as String?)
            ?.replaceAll(RegExp(r'<[^>]*>'), '')
            .trim(),
        averageScore: (json['averageScore'] as num?)?.toInt(),
        episodes: (json['episodes'] as num?)?.toInt(),
        chapters: (json['chapters'] as num?)?.toInt(),
        genres: genresRaw is List
            ? genresRaw.whereType<String>().toList(growable: false)
            : const [],
        status: json['status'] as String?,
        season: json['season'] as String?,
        seasonYear: (json['seasonYear'] as num?)?.toInt(),
        duration: (json['duration'] as num?)?.toInt(),
        popularity: (json['popularity'] as num?)?.toInt(),
        favourites: (json['favourites'] as num?)?.toInt(),
        source: json['source'] as String?,
        studios: studioNodes is List
            ? studioNodes
                  .whereType<Map>()
                  .map((s) => AnilistStudio.fromJson(s.cast<String, dynamic>()))
                  .toList(growable: false)
            : const [],
        relations: relations,
        nextEpisodeNumber: (nextAiring?['episode'] as num?)?.toInt(),
        nextAiringAt: airingAt == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(airingAt * 1000),
      );
    }

    /// Round-trips through the same shape as [AnilistMedia.fromJson] so the
    /// home payload can be persisted for offline cold starts.
    Map<String, dynamic> toJson() => {
      'id': id,
      'type': type,
      'format': format,
      'countryOfOrigin': countryOfOrigin,
      'title': {
        'romaji': titleRomaji,
        'english': titleEnglish,
        'native': titleNative,
      },
      'synonyms': synonyms,
      'coverImage': {
        'large': coverLarge,
        'extraLarge': coverExtraLarge,
      },
      'bannerImage': bannerImage,
      'description': description,
      'averageScore': averageScore,
      'episodes': episodes,
      'chapters': chapters,
      'genres': genres,
      'status': status,
      'season': season,
      'seasonYear': seasonYear,
      'duration': duration,
      'popularity': popularity,
      'favourites': favourites,
      'source': source,
      'studios': {
        'nodes': studios.map((studio) => studio.toJson()).toList(),
      },
      'relations': {
        'nodes': relations.map((relation) => relation.toNodeJson()).toList(),
        'edges': relations
            .map((relation) => {'relationType': relation.relationType})
            .toList(),
      },
      'nextAiringEpisode': nextAiringAt == null
          ? null
          : {
              'episode': nextEpisodeNumber,
              'airingAt': nextAiringAt!.millisecondsSinceEpoch ~/ 1000,
            },
    };
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // Tag with percentage
  // ─────────────────────────────────────────────────────────────────────────────

  class AnilistTag {
    final String name;
    final int rank;

    const AnilistTag({required this.name, required this.rank});

    factory AnilistTag.fromJson(Map<String, dynamic> json) => AnilistTag(
          name: (json['name'] as String?) ?? '',
          rank: (json['rank'] as num?)?.toInt() ?? 0,
        );
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // Voice Actor
  // ─────────────────────────────────────────────────────────────────────────────

  class AnilistVoiceActor {
    final int id;
    final String name;
    final String? imageUrl;
    final String language;
    final String? siteUrl;

    const AnilistVoiceActor({
      required this.id,
      required this.name,
      this.imageUrl,
      required this.language,
      this.siteUrl,
    });

    factory AnilistVoiceActor.fromJson(Map<String, dynamic> json, String lang) {
      final name = (json['name'] as Map?)?.cast<String, dynamic>() ?? {};
      final image = (json['image'] as Map?)?.cast<String, dynamic>() ?? {};
      return AnilistVoiceActor(
        id: (json['id'] as num).toInt(),
        name: (name['full'] as String?) ?? 'Unknown',
        imageUrl: image['medium'] as String?,
        language: lang,
        siteUrl: json['siteUrl'] as String?,
      );
    }
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // Character with optional voice actor
  // ─────────────────────────────────────────────────────────────────────────────

  class AnilistCharacter {
    final int id;
    final String name;
    final String? imageUrl;
    final String? role;
    final String? siteUrl;
    final AnilistVoiceActor? voiceActor;

    const AnilistCharacter({
      required this.id,
      required this.name,
      this.imageUrl,
      this.role,
      this.siteUrl,
      this.voiceActor,
    });

    factory AnilistCharacter.fromJson(
      Map<String, dynamic> node,
      String? role, {
      AnilistVoiceActor? va,
    }) {
      final nm = (node['name'] as Map?)?.cast<String, dynamic>() ?? {};
      final image = (node['image'] as Map?)?.cast<String, dynamic>() ?? {};
      return AnilistCharacter(
        id: (node['id'] as num).toInt(),
        name: (nm['full'] as String?) ?? 'Unknown',
        imageUrl: image['medium'] as String?,
        role: role,
        siteUrl: node['siteUrl'] as String?,
        voiceActor: va,
      );
    }
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // Staff
  // ─────────────────────────────────────────────────────────────────────────────

  class AnilistStaff {
    final int id;
    final String name;
    final String? imageUrl;
    final String? role;
    final String? siteUrl;

    const AnilistStaff({
      required this.id,
      required this.name,
      this.imageUrl,
      this.role,
      this.siteUrl,
    });

    factory AnilistStaff.fromJson(Map<String, dynamic> node, String? role) {
      final nm = (node['name'] as Map?)?.cast<String, dynamic>() ?? {};
      final image = (node['image'] as Map?)?.cast<String, dynamic>() ?? {};
      return AnilistStaff(
        id: (node['id'] as num).toInt(),
        name: (nm['full'] as String?) ?? 'Unknown',
        imageUrl: image['medium'] as String?,
        role: role,
        siteUrl: node['siteUrl'] as String?,
      );
    }
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // Rankings
  // ─────────────────────────────────────────────────────────────────────────────

  class AnilistRanking {
    final int rank;
    final String type;
    final bool allTime;
    final String context;
    final int? year;
    final String? season;

    const AnilistRanking({
      required this.rank,
      required this.type,
      required this.allTime,
      required this.context,
      this.year,
      this.season,
    });

    factory AnilistRanking.fromJson(Map<String, dynamic> json) => AnilistRanking(
          rank: (json['rank'] as num?)?.toInt() ?? 0,
          type: (json['type'] as String?) ?? 'RATED',
          allTime: (json['allTime'] as bool?) ?? false,
          context: (json['context'] as String?) ?? '',
          year: (json['year'] as num?)?.toInt(),
          season: json['season'] as String?,
        );
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // Score distribution
  // ─────────────────────────────────────────────────────────────────────────────

  class AnilistScoreDistribution {
    final int score;
    final int amount;
    const AnilistScoreDistribution({required this.score, required this.amount});
    factory AnilistScoreDistribution.fromJson(Map<String, dynamic> json) =>
        AnilistScoreDistribution(
          score: (json['score'] as num?)?.toInt() ?? 0,
          amount: (json['amount'] as num?)?.toInt() ?? 0,
        );
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // Status distribution
  // ─────────────────────────────────────────────────────────────────────────────

  class AnilistStatusDistribution {
    final String status;
    final int amount;
    const AnilistStatusDistribution({required this.status, required this.amount});
    factory AnilistStatusDistribution.fromJson(Map<String, dynamic> json) =>
        AnilistStatusDistribution(
          status: (json['status'] as String?) ?? '',
          amount: (json['amount'] as num?)?.toInt() ?? 0,
        );
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // Review
  // ─────────────────────────────────────────────────────────────────────────────

  class AnilistReview {
    final int id;
    final String? summary;
    final String? body;
    final int? score;
    final int? rating;
    final String? authorName;
    final String? authorAvatar;
    final String? siteUrl;

    const AnilistReview({
      required this.id,
      this.summary,
      this.body,
      this.score,
      this.rating,
      this.authorName,
      this.authorAvatar,
      this.siteUrl,
    });

    factory AnilistReview.fromJson(Map<String, dynamic> json) {
      final user = (json['user'] as Map?)?.cast<String, dynamic>() ?? {};
      final avatar = (user['avatar'] as Map?)?.cast<String, dynamic>() ?? {};
      return AnilistReview(
        id: (json['id'] as num).toInt(),
        summary: json['summary'] as String?,
        body: (json['body'] as String?)
            ?.replaceAll(RegExp(r'<[^>]*>'), '')
            .trim(),
        score: (json['score'] as num?)?.toInt(),
        rating: (json['rating'] as num?)?.toInt(),
        authorName: user['name'] as String?,
        authorAvatar: avatar['medium'] as String?,
        siteUrl: json['siteUrl'] as String?,
      );
    }
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // Relation
  // ─────────────────────────────────────────────────────────────────────────────

  class AnilistRelation {
    final int id;
    final String title;
    final String type;
    final String? format;
    final String? coverImage;
    final String? relationType;

    const AnilistRelation({
      required this.id,
      required this.title,
      required this.type,
      this.format,
      this.coverImage,
      this.relationType,
    });

    factory AnilistRelation.fromNode(
        Map<String, dynamic> node, String? relationType) {
      final title = (node['title'] as Map?)?.cast<String, dynamic>() ?? {};
      final cover = (node['coverImage'] as Map?)?.cast<String, dynamic>() ?? {};
      return AnilistRelation(
        id: (node['id'] as num).toInt(),
        title: (title['english'] as String?) ??
            (title['romaji'] as String?) ??
            (title['native'] as String?) ??
            'Unknown',
        type: (node['type'] as String?) ?? 'ANIME',
        format: node['format'] as String?,
        coverImage:
            cover['extraLarge'] as String? ?? cover['large'] as String?,
        relationType: relationType,
      );
    }

    Map<String, dynamic> toNodeJson() => {
      'id': id,
      'type': type,
      'format': format,
      'title': {'english': title},
      'coverImage': {'large': coverImage},
    };
  }

  class AnilistRelationGroup {
    final AnilistRelation representative;
    final List<AnilistRelation> members;
    final int? popularity;

    const AnilistRelationGroup({
      required this.representative,
      required this.members,
      this.popularity,
    });

    List<int> get mediaIds =>
        members.map((member) => member.id).toList(growable: false);
  }

  const Set<String> _franchiseRelationTypes = {
    'PREQUEL',
    'SEQUEL',
    'PARENT',
    'SIDE_STORY',
    'SPIN_OFF',
    'ALTERNATIVE',
    'SUMMARY',
  };

  const Set<String> _collectionRelationTypes = {
    'COMPILATION',
    'CONTAINS',
  };

  List<AnilistRelationGroup> buildAnilistFranchiseGroups(
    Iterable<AnilistMedia> media,
  ) => _buildAnilistRelationGroups(media, _franchiseRelationTypes);

  List<AnilistRelationGroup> buildAnilistCollectionGroups(
    Iterable<AnilistMedia> media,
  ) => _buildAnilistRelationGroups(media, _collectionRelationTypes);

  List<AnilistRelationGroup> _buildAnilistRelationGroups(
    Iterable<AnilistMedia> source,
    Set<String> acceptedRelations,
  ) {
    final seeds = <int, AnilistMedia>{
      for (final item in source)
        if (item.type == 'ANIME') item.id: item,
    };
    final nodes = <int, AnilistRelation>{
      for (final item in seeds.values)
        item.id: AnilistRelation(
          id: item.id,
          title: item.displayTitle,
          type: item.type,
          format: item.format,
          coverImage: item.bestCover,
        ),
    };
    final parents = <int, int>{};

    int find(int id) {
      final parent = parents.putIfAbsent(id, () => id);
      if (parent == id) return id;
      final root = find(parent);
      parents[id] = root;
      return root;
    }

    void connect(int first, int second) {
      final firstRoot = find(first);
      final secondRoot = find(second);
      if (firstRoot != secondRoot) parents[secondRoot] = firstRoot;
    }

    for (final item in seeds.values) {
      for (final relation in item.relations) {
        if (relation.type != 'ANIME' ||
            !acceptedRelations.contains(relation.relationType)) {
          continue;
        }
        final existing = nodes[relation.id];
        if (existing == null ||
            (existing.coverImage == null && relation.coverImage != null)) {
          nodes[relation.id] = relation;
        }
        connect(item.id, relation.id);
      }
    }

    final idsByRoot = <int, Set<int>>{};
    for (final id in parents.keys) {
      idsByRoot.putIfAbsent(find(id), () => <int>{}).add(id);
    }

    final groups = <AnilistRelationGroup>[];
    for (final ids in idsByRoot.values) {
      if (ids.length < 2) continue;
      final seedRepresentatives = ids
          .map((id) => seeds[id])
          .whereType<AnilistMedia>()
          .where((item) => item.bestCover != null)
          .toList()
        ..sort(
          (first, second) =>
              (second.popularity ?? 0).compareTo(first.popularity ?? 0),
        );
      final representative = seedRepresentatives.isNotEmpty
          ? nodes[seedRepresentatives.first.id]!
          : ids
              .map((id) => nodes[id])
              .whereType<AnilistRelation>()
              .firstWhere(
                (node) => node.coverImage != null,
                orElse: () => nodes[ids.first]!,
              );
      if (representative.coverImage == null) continue;

      final members = ids
          .map((id) => nodes[id])
          .whereType<AnilistRelation>()
          .toList()
        ..sort((first, second) => first.id.compareTo(second.id));
      groups.add(
        AnilistRelationGroup(
          representative: representative,
          members: members,
          popularity: seedRepresentatives.isEmpty
              ? null
              : seedRepresentatives.first.popularity,
        ),
      );
    }
    groups.sort(
      (first, second) =>
          (second.popularity ?? 0).compareTo(first.popularity ?? 0),
    );
    return groups;
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // Extended detail model
  // ─────────────────────────────────────────────────────────────────────────────

  class AnilistMediaDetail {
    final AnilistMedia base;
    final String? status;
    final String? season;
    final int? seasonYear;
    final int? startYear;
    final int? startMonth;
    final int? startDay;
    final int? endYear;
    final int? endMonth;
    final int? endDay;
    final int? duration;
    final String? source;
    final String? trailerSite;
    final String? trailerUrl;
    final int? favourites;
    final int? popularity;
    final int? meanScore;
    final List<String> studios;
    final List<AnilistCharacter> characters;
    final List<AnilistStaff> staff;
    final List<AnilistRelation> relations;
    final List<AnilistTag> tags;
    final List<AnilistMedia> recommendations;
    final List<AnilistReview> reviews;
    final List<Map<String, String>> externalLinks;
    final List<AnilistRanking> rankings;
    final List<AnilistScoreDistribution> scoreDistribution;
    final List<AnilistStatusDistribution> statusDistribution;

    const AnilistMediaDetail({
      required this.base,
      this.status,
      this.season,
      this.seasonYear,
      this.startYear,
      this.startMonth,
      this.startDay,
      this.endYear,
      this.endMonth,
      this.endDay,
      this.duration,
      this.source,
      this.trailerSite,
      this.trailerUrl,
      this.favourites,
      this.popularity,
      this.meanScore,
      this.studios = const [],
      this.characters = const [],
      this.staff = const [],
      this.relations = const [],
      this.tags = const [],
      this.recommendations = const [],
      this.reviews = const [],
      this.externalLinks = const [],
      this.rankings = const [],
      this.scoreDistribution = const [],
      this.statusDistribution = const [],
    });
  }

  // ─────────────────────────────────────────────────────────────────────────────
  // Home data bundle
  // ─────────────────────────────────────────────────────────────────────────────

  class AnilistHome {
    final List<AnilistMedia> trendingAnimes;
    final List<AnilistMedia> popularAnimes;
    final List<AnilistMedia> upcomingAnimes;
    final List<AnilistMedia> latestAnimes;
    final List<AnilistMedia> recentlyUpdatedAnimes;
    final List<AnilistMedia> topRatedAnimes;
    final List<AnilistMedia> animeMovies;
    final List<AnilistMedia> trendingMangas;
    final List<AnilistMedia> popularMangas;
    final List<AnilistMedia> latestMangas;
    final List<AnilistMedia> trendingManhwa;
    final List<AnilistMedia> trendingManhua;
    final List<AnilistMedia> trendingNovels;
    final List<AnilistMedia> popularNovels;
    final List<AnilistMedia> latestNovels;

    /// Highest-rated anime movies (separate from popularity-sorted [animeMovies]).
    final List<AnilistMedia> topMovies;

    /// Currently airing anime ordered by popularity.
    final List<AnilistMedia> airingAnimes;

    /// Audience favourites, ordered by AniList favourites count.
    final List<AnilistMedia> favouriteAnimes;

    /// Long-running series (many episodes).
    final List<AnilistMedia> longRunningAnimes;

    /// Most popular studios.
    final List<AnilistStudio> topStudios;

    const AnilistHome({
      this.trendingAnimes = const [],
      this.popularAnimes = const [],
      this.upcomingAnimes = const [],
      this.latestAnimes = const [],
      this.recentlyUpdatedAnimes = const [],
      this.topRatedAnimes = const [],
      this.animeMovies = const [],
      this.trendingMangas = const [],
      this.popularMangas = const [],
      this.latestMangas = const [],
      this.trendingManhwa = const [],
      this.trendingManhua = const [],
      this.trendingNovels = const [],
      this.popularNovels = const [],
      this.latestNovels = const [],
      this.topMovies = const [],
      this.airingAnimes = const [],
      this.favouriteAnimes = const [],
      this.longRunningAnimes = const [],
      this.topStudios = const [],
    });

    /// Every anime list, de-duplicated, used to seed genre cards and studios.
    List<AnilistMedia> get allAnimes {
      final seen = <int>{};
      final out = <AnilistMedia>[];
      for (final list in [
        trendingAnimes,
        popularAnimes,
        topRatedAnimes,
        airingAnimes,
        favouriteAnimes,
        recentAnimes,
        longRunningAnimes,
        animeMovies,
        topMovies,
        upcomingAnimes,
        latestAnimes,
      ]) {
        for (final media in list) {
          if (seen.add(media.id)) out.add(media);
        }
      }
      return out;
    }

    /// Recently released anime, de-duplicated.
    List<AnilistMedia> get recentAnimes => [
      ...recentlyUpdatedAnimes,
      ...latestAnimes,
    ];

    bool get isEmpty => allAnimes.isEmpty && allMangas.isEmpty && allNovels.isEmpty;

    List<AnilistMedia> get allMangas => [
      ...trendingMangas,
      ...popularMangas,
      ...latestMangas,
      ...trendingManhwa,
      ...trendingManhua,
    ];

    List<AnilistMedia> get allNovels => [...trendingNovels, ...popularNovels, ...latestNovels];

    Map<String, dynamic> toJson() => {
      'trendingAnimes': _listJson(trendingAnimes),
      'popularAnimes': _listJson(popularAnimes),
      'upcomingAnimes': _listJson(upcomingAnimes),
      'latestAnimes': _listJson(latestAnimes),
      'recentlyUpdatedAnimes': _listJson(recentlyUpdatedAnimes),
      'topRatedAnimes': _listJson(topRatedAnimes),
      'animeMovies': _listJson(animeMovies),
      'trendingMangas': _listJson(trendingMangas),
      'popularMangas': _listJson(popularMangas),
      'latestMangas': _listJson(latestMangas),
      'trendingManhwa': _listJson(trendingManhwa),
      'trendingManhua': _listJson(trendingManhua),
      'trendingNovels': _listJson(trendingNovels),
      'popularNovels': _listJson(popularNovels),
      'latestNovels': _listJson(latestNovels),
      'topMovies': _listJson(topMovies),
      'airingAnimes': _listJson(airingAnimes),
      'favouriteAnimes': _listJson(favouriteAnimes),
      'longRunningAnimes': _listJson(longRunningAnimes),
      'topStudios': topStudios.map((studio) => studio.toJson()).toList(),
    };

    static List<Map<String, dynamic>> _listJson(List<AnilistMedia> items) =>
        items.map((item) => item.toJson()).toList(growable: false);

    static List<AnilistMedia> _listFrom(dynamic raw) {
      if (raw is! List) return const [];
      return raw
          .whereType<Map>()
          .map((item) => AnilistMedia.fromJson(item.cast<String, dynamic>()))
          .toList(growable: false);
    }

    factory AnilistHome.fromJson(Map<String, dynamic> json) => AnilistHome(
      trendingAnimes: _listFrom(json['trendingAnimes']),
      popularAnimes: _listFrom(json['popularAnimes']),
      upcomingAnimes: _listFrom(json['upcomingAnimes']),
      latestAnimes: _listFrom(json['latestAnimes']),
      recentlyUpdatedAnimes: _listFrom(json['recentlyUpdatedAnimes']),
      topRatedAnimes: _listFrom(json['topRatedAnimes']),
      animeMovies: _listFrom(json['animeMovies']),
      trendingMangas: _listFrom(json['trendingMangas']),
      popularMangas: _listFrom(json['popularMangas']),
      latestMangas: _listFrom(json['latestMangas']),
      trendingManhwa: _listFrom(json['trendingManhwa']),
      trendingManhua: _listFrom(json['trendingManhua']),
      trendingNovels: _listFrom(json['trendingNovels']),
      popularNovels: _listFrom(json['popularNovels']),
      latestNovels: _listFrom(json['latestNovels']),
      topMovies: _listFrom(json['topMovies']),
      airingAnimes: _listFrom(json['airingAnimes']),
      favouriteAnimes: _listFrom(json['favouriteAnimes']),
      longRunningAnimes: _listFrom(json['longRunningAnimes']),
      topStudios: json['topStudios'] is List
          ? (json['topStudios'] as List)
                .whereType<Map>()
                .map((item) => AnilistStudio.fromJson(item.cast<String, dynamic>()))
                .toList(growable: false)
          : const [],
    );
  }

  const _anilistEndpoint = 'https://graphql.anilist.co';
  // ─────────────────────────────────────────────────────────────────────────────
  // Home query
  // ─────────────────────────────────────────────────────────────────────────────

  const _anilistHomeQuery = r'''
  query Home($perPage: Int = 20) {
    trendingAnimes: Page(page: 1, perPage: $perPage) {
      media(type: ANIME, sort: TRENDING_DESC, isAdult: false) {
        id type format countryOfOrigin averageScore meanScore popularity favourites episodes duration source status season seasonYear bannerImage description genres
        title { romaji english native }
        coverImage { large extraLarge }
        studios(isMain: true) { nodes { id name favourites } }
        relations {
          nodes {
            id type format
            title { romaji english native }
            coverImage { large extraLarge }
          }
          edges { relationType }
        }
        nextAiringEpisode { episode airingAt }
      }
    }
    popularAnimes: Page(page: 1, perPage: $perPage) {
      media(type: ANIME, sort: POPULARITY_DESC, isAdult: false) {
        id type format averageScore meanScore popularity favourites episodes duration source status season seasonYear genres
        title { romaji english native }
        coverImage { large extraLarge }
        studios(isMain: true) { nodes { id name favourites } }
        relations {
          nodes {
            id type format
            title { romaji english native }
            coverImage { large extraLarge }
          }
          edges { relationType }
        }
      }
    }
    upcomingAnimes: Page(page: 1, perPage: $perPage) {
      media(type: ANIME, status: NOT_YET_RELEASED, sort: [POPULARITY_DESC, TRENDING_DESC], isAdult: false) {
        id type format averageScore genres bannerImage
        title { romaji english native }
        coverImage { large extraLarge }
      }
    }
    latestAnimes: Page(page: 1, perPage: $perPage) {
      media(type: ANIME, status: FINISHED, sort: [SCORE_DESC, POPULARITY_DESC], averageScore_greater: 75, popularity_greater: 20000, isAdult: false) {
        id type format averageScore genres
        title { romaji english native }
        coverImage { large extraLarge }
      }
    }
    recentlyUpdatedAnimes: Page(page: 1, perPage: $perPage) {
      media(type: ANIME, sort: [UPDATED_AT_DESC, POPULARITY_DESC], status: RELEASING, isAdult: false, countryOfOrigin: "JP") {
        id type format averageScore genres
        title { romaji english native }
        coverImage { large extraLarge }
      }
    }
    topRatedAnimes: Page(page: 1, perPage: $perPage) {
      media(type: ANIME, sort: SCORE_DESC, isAdult: false, averageScore_greater: 80) {
        id type format averageScore genres episodes
        title { romaji english native }
        coverImage { large extraLarge }
      }
    }
    animeMovies: Page(page: 1, perPage: $perPage) {
      media(type: ANIME, format: MOVIE, sort: [POPULARITY_DESC, SCORE_DESC], isAdult: false) {
        id type format averageScore meanScore popularity favourites episodes duration source status season seasonYear genres bannerImage
        title { romaji english native }
        coverImage { large extraLarge }
        studios(isMain: true) { nodes { id name favourites } }
      }
    }
    topMovies: Page(page: 1, perPage: $perPage) {
      media(type: ANIME, format: MOVIE, sort: [SCORE_DESC, POPULARITY_DESC], averageScore_greater: 75, isAdult: false) {
        id type format averageScore popularity favourites duration genres bannerImage
        title { romaji english native }
        coverImage { large extraLarge }
        studios(isMain: true) { nodes { id name favourites } }
      }
    }
    airingAnimes: Page(page: 1, perPage: $perPage) {
      media(type: ANIME, status: RELEASING, sort: POPULARITY_DESC, isAdult: false) {
        id type format status season seasonYear averageScore popularity favourites episodes duration genres bannerImage
        title { romaji english native }
        coverImage { large extraLarge }
        studios(isMain: true) { nodes { id name favourites } }
        nextAiringEpisode { episode airingAt }
      }
    }
    favouriteAnimes: Page(page: 1, perPage: $perPage) {
      media(type: ANIME, sort: FAVOURITES_DESC, isAdult: false) {
        id type format status seasonYear averageScore popularity favourites episodes genres bannerImage
        title { romaji english native }
        coverImage { large extraLarge }
        studios(isMain: true) { nodes { id name favourites } }
      }
    }
    longRunningAnimes: Page(page: 1, perPage: $perPage) {
      media(type: ANIME, episodes_greater: 100, sort: [POPULARITY_DESC, SCORE_DESC], isAdult: false) {
        id type format status averageScore popularity favourites episodes duration genres
        title { romaji english native }
        coverImage { large extraLarge }
        studios(isMain: true) { nodes { id name favourites } }
      }
    }
    topStudios: Page(page: 1, perPage: 12) {
      studios(sort: FAVOURITES_DESC) { id name favourites }
    }
    trendingMangas: Page(page: 1, perPage: $perPage) {
      media(type: MANGA, format_not: NOVEL, countryOfOrigin: "JP", sort: TRENDING_DESC) {
        id type format countryOfOrigin averageScore chapters bannerImage description genres
        title { romaji english native }
        coverImage { large extraLarge }
      }
    }
    popularMangas: Page(page: 1, perPage: $perPage) {
      media(type: MANGA, format_not: NOVEL, countryOfOrigin: "JP", sort: POPULARITY_DESC) {
        id type format countryOfOrigin averageScore chapters genres
        title { romaji english native }
        coverImage { large extraLarge }
      }
    }
    latestMangas: Page(page: 1, perPage: $perPage) {
      media(type: MANGA, format_not: NOVEL, countryOfOrigin: "JP", status: FINISHED, sort: [SCORE_DESC, POPULARITY_DESC], averageScore_greater: 75, popularity_greater: 10000) {
        id type format countryOfOrigin averageScore chapters genres
        title { romaji english native }
        coverImage { large extraLarge }
      }
    }
    trendingManhwa: Page(page: 1, perPage: $perPage) {
      media(type: MANGA, format_not: NOVEL, countryOfOrigin: "KR", sort: TRENDING_DESC) {
        id type format countryOfOrigin averageScore chapters genres
        title { romaji english native }
        coverImage { large extraLarge }
      }
    }
    trendingManhua: Page(page: 1, perPage: $perPage) {
      media(type: MANGA, format_not: NOVEL, countryOfOrigin: "CN", sort: TRENDING_DESC) {
        id type format countryOfOrigin averageScore chapters genres
        title { romaji english native }
        coverImage { large extraLarge }
      }
    }
    trendingNovels: Page(page: 1, perPage: $perPage) {
      media(type: MANGA, format: NOVEL, sort: TRENDING_DESC) {
        id type format averageScore chapters bannerImage description genres
        title { romaji english native }
        coverImage { large extraLarge }
      }
    }
    popularNovels: Page(page: 1, perPage: $perPage) {
      media(type: MANGA, format: NOVEL, sort: POPULARITY_DESC) {
        id type format averageScore chapters genres
        title { romaji english native }
        coverImage { large extraLarge }
      }
    }
    latestNovels: Page(page: 1, perPage: $perPage) {
      media(type: MANGA, format: NOVEL, status: FINISHED, sort: [SCORE_DESC, POPULARITY_DESC], averageScore_greater: 65) {
        id type format averageScore chapters genres
        title { romaji english native }
        coverImage { large extraLarge }
      }
    }
  }
  ''';

  List<AnilistMedia> _parseList(dynamic page) {
    if (page is! Map) return const [];
    final media = page['media'];
    if (media is! List) return const [];
    return media
        .whereType<Map>()
        .map((e) => AnilistMedia.fromJson(e.cast<String, dynamic>()))
        .toList(growable: false);
  }

  List<AnilistStudio> _parseStudios(dynamic page) {
    if (page is! Map) return const [];
    final studios = page['studios'];
    if (studios is! List) return const [];
    return studios
        .whereType<Map>()
        .map((e) => AnilistStudio.fromJson(e.cast<String, dynamic>()))
        .toList(growable: false);
  }

  Future<AnilistHome> _fetchAnilistHome() async {
    try {
      final conn = await Connectivity().checkConnectivity();
      if (conn.isEmpty || conn.every((c) => c == ConnectivityResult.none)) {
        throw const SocketException('No network connection');
      }
    } catch (_) {}

    try {
      final response = await http
          .post(
            Uri.parse(_anilistEndpoint),
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode({
              'query': _anilistHomeQuery,
              'variables': {'perPage': 15},
            }),
          )
          .timeout(const Duration(seconds: 30));

      if (response.statusCode != 200) {
        throw Exception('AniList returned ${response.statusCode}');
      }

      final body = jsonDecode(response.body) as Map<String, dynamic>;
      final data = body['data'] as Map<String, dynamic>? ?? const {};
      final home = AnilistHome(
        trendingAnimes: _parseList(data['trendingAnimes']),
        popularAnimes: _parseList(data['popularAnimes']),
        upcomingAnimes: _parseList(data['upcomingAnimes']),
        latestAnimes: _parseList(data['latestAnimes']),
        recentlyUpdatedAnimes: _parseList(data['recentlyUpdatedAnimes']),
        topRatedAnimes: _parseList(data['topRatedAnimes']),
        animeMovies: _parseList(data['animeMovies']),
        trendingMangas: _parseList(data['trendingMangas']),
        popularMangas: _parseList(data['popularMangas']),
        latestMangas: _parseList(data['latestMangas']),
        trendingManhwa: _parseList(data['trendingManhwa']),
        trendingManhua: _parseList(data['trendingManhua']),
        trendingNovels: _parseList(data['trendingNovels']),
        popularNovels: _parseList(data['popularNovels']),
        latestNovels: _parseList(data['latestNovels']),
        topMovies: _parseList(data['topMovies']),
        airingAnimes: _parseList(data['airingAnimes']),
        favouriteAnimes: _parseList(data['favouriteAnimes']),
        longRunningAnimes: _parseList(data['longRunningAnimes']),
        topStudios: _parseStudios(data['topStudios']),
      );
      unawaited(AnilistHomeCache.instance.write(home));
      anilistOfflineNotifier.value = false;
      return home;
    } catch (error) {
      // Keep discovery usable offline: the last good payload beats an error
      // wall, and the hub's images already come from their own disk cache.
      final cached = await AnilistHomeCache.instance.read();
      if (cached != null) {
        anilistOfflineNotifier.value = true;
        return cached;
      }
      rethrow;
    }
  }

  /// Loads the hub without leaving the skeleton up for the whole fetch.
  ///
  /// The request can take 30 s, and on a throttled radio it often does. The
  /// last good payload is therefore shown after a short grace period while the
  /// fetch keeps running, so the next visit is fresh. Without this the hub sat
  /// on its skeleton until the network answered, which reads exactly like a
  /// frozen app.
  Future<AnilistHome> _loadAnilistHome() async {
    final cached = await AnilistHomeCache.instance.read();
    if (cached == null) return _fetchAnilistHome();

    final fetch = _fetchAnilistHome();
    final settle = Completer<AnilistHome>();
    final grace = Timer(const Duration(milliseconds: 900), () {
      if (!settle.isCompleted) settle.complete(cached);
    });
    fetch.then(
      (home) {
        if (!settle.isCompleted) settle.complete(home);
      },
      onError: (Object _) {
        if (!settle.isCompleted) settle.complete(cached);
      },
    );
    try {
      return await settle.future;
    } finally {
      grace.cancel();
    }
  }

  final anilistHomeProvider =
      FutureProvider.autoDispose<AnilistHome>((_) => _loadAnilistHome());
  // ─────────────────────────────────────────────────────────────────────────────
  // Detail query (expanded: staff, VA, reviews, full stats)
  // ─────────────────────────────────────────────────────────────────────────────

  const _anilistDetailQuery = r'''
  query MediaDetail($id: Int!) {
    Media(id: $id) {
      id type format status season seasonYear episodes chapters duration source
      averageScore meanScore popularity favourites bannerImage description countryOfOrigin
      title { romaji english native }
      synonyms
      coverImage { large extraLarge }
      genres
      startDate { year month day }
      endDate { year month day }
      studios(isMain: true) { nodes { name } }
      tags { name rank isMediaSpoiler }
      characters(sort: [ROLE, RELEVANCE], perPage: 25) {
        nodes { id siteUrl name { full } image { medium } }
        edges {
          role
          voiceActors {
            id siteUrl language name { full } image { medium }
          }
        }
      }
      staff(sort: RELEVANCE, perPage: 12) {
        nodes { id siteUrl name { full } image { medium } }
        edges { role }
      }
      relations {
        nodes { id type format title { romaji english } coverImage { large } }
        edges { relationType }
      }
      recommendations(sort: RATING_DESC, perPage: 8) {
        nodes {
          mediaRecommendation {
            id type format title { romaji english } coverImage { large } averageScore
          }
        }
      }
      reviews(sort: RATING_DESC, perPage: 5) {
        nodes { id summary body score rating siteUrl user { name avatar { medium } } }
      }
      externalLinks { site url type }
      trailer { id site }
      rankings { rank type format season year allTime context }
      stats {
        scoreDistribution { score amount }
        statusDistribution { status amount }
      }
    }
  }
  ''';

  Future<AnilistMediaDetail> _fetchMediaDetail(int id) async {
    final res = await http
        .post(
          Uri.parse(_anilistEndpoint),
          headers: const {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          body: jsonEncode({
            'query': _anilistDetailQuery,
            'variables': {'id': id},
          }),
        )
        .timeout(const Duration(seconds: 20));

    if (res.statusCode != 200) {
      throw Exception('AniList detail failed (${res.statusCode})');
    }

    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final m = (body['data']?['Media'] as Map?)?.cast<String, dynamic>();
    if (m == null) throw Exception('Media not found');

    final base = AnilistMedia.fromJson(m);

    // studios
    final studios = ((m['studios']?['nodes'] as List?) ?? [])
        .whereType<Map>()
        .map((s) => (s['name'] as String?) ?? '')
        .where((s) => s.isNotEmpty)
        .toList(growable: false);

    // characters + voice actors
    final charNodes = (m['characters']?['nodes'] as List?) ?? [];
    final charEdges = (m['characters']?['edges'] as List?) ?? [];
    final characters = <AnilistCharacter>[];
    for (var i = 0; i < charNodes.length; i++) {
      final node = charNodes[i] as Map?;
      if (node == null) continue;
      final edge = i < charEdges.length ? charEdges[i] as Map? : null;
      final role = edge?['role'] as String?;
      final vaList = (edge?['voiceActors'] as List?) ?? [];
      AnilistVoiceActor? va;
      if (vaList.isNotEmpty) {
        final vaNode = vaList.first as Map?;
        if (vaNode != null) {
          va = AnilistVoiceActor.fromJson(vaNode.cast<String, dynamic>(), (vaNode['language'] as String?) ?? 'Japanese');
        }
      }
      characters.add(AnilistCharacter.fromJson(node.cast<String, dynamic>(), role, va: va));
    }

    // staff
    final staffNodes = (m['staff']?['nodes'] as List?) ?? [];
    final staffEdges = (m['staff']?['edges'] as List?) ?? [];
    final staffList = <AnilistStaff>[];
    for (var i = 0; i < staffNodes.length; i++) {
      final node = staffNodes[i] as Map?;
      if (node == null) continue;
      final edge = i < staffEdges.length ? staffEdges[i] as Map? : null;
      final role = edge?['role'] as String?;
      staffList.add(AnilistStaff.fromJson(node.cast<String, dynamic>(), role));
    }

    // relations
    final relNodes = (m['relations']?['nodes'] as List?) ?? [];
    final relEdges = (m['relations']?['edges'] as List?) ?? [];
    final relations = <AnilistRelation>[];
    for (var i = 0; i < relNodes.length; i++) {
      final node = relNodes[i] as Map?;
      if (node == null) continue;
      final edge = i < relEdges.length ? relEdges[i] as Map? : null;
      relations.add(AnilistRelation.fromNode(node.cast<String, dynamic>(), edge?['relationType'] as String?));
    }

    // tags with percentage (filter spoilers, take top 15)
    final tags = ((m['tags'] as List?) ?? [])
        .whereType<Map>()
        .where((t) => t['isMediaSpoiler'] != true)
        .map((t) => AnilistTag.fromJson(t.cast<String, dynamic>()))
        .where((t) => t.name.isNotEmpty)
        .take(15)
        .toList(growable: false);

    // recommendations
    final recommendations = ((m['recommendations']?['nodes'] as List?) ?? [])
        .whereType<Map>()
        .map((n) => n['mediaRecommendation'] as Map?)
        .whereType<Map>()
        .map((r) => AnilistMedia.fromJson(r.cast<String, dynamic>()))
        .toList(growable: false);

    // reviews
    final reviews = ((m['reviews']?['nodes'] as List?) ?? [])
        .whereType<Map>()
        .map((r) => AnilistReview.fromJson(r.cast<String, dynamic>()))
        .toList(growable: false);

    // external links
    final externalLinks = ((m['externalLinks'] as List?) ?? [])
        .whereType<Map>()
        .where((l) => l['url'] != null && l['site'] != null)
        .map((l) => {'site': l['site'] as String, 'url': l['url'] as String})
        .toList(growable: false);

    // trailer
    String? trailerSite = m['trailer']?['site'] as String?;
    String? trailerUrl;
    final trailerId = m['trailer']?['id'] as String?;
    if (trailerId != null && trailerSite == 'youtube') {
      trailerUrl = 'https://www.youtube.com/watch?v=$trailerId';
    } else if (trailerId != null && trailerSite == 'dailymotion') {
      trailerUrl = 'https://www.dailymotion.com/video/$trailerId';
    }

    // rankings
    final rankings = ((m['rankings'] as List?) ?? [])
        .whereType<Map>()
        .map((r) => AnilistRanking.fromJson(r.cast<String, dynamic>()))
        .toList(growable: false);

    // score distribution
    final scoreDistribution = ((m['stats']?['scoreDistribution'] as List?) ?? [])
        .whereType<Map>()
        .map((s) => AnilistScoreDistribution.fromJson(s.cast<String, dynamic>()))
        .where((s) => s.amount > 0)
        .toList(growable: false);

    // status distribution
    final statusDistribution = ((m['stats']?['statusDistribution'] as List?) ?? [])
        .whereType<Map>()
        .map((s) => AnilistStatusDistribution.fromJson(s.cast<String, dynamic>()))
        .where((s) => s.amount > 0)
        .toList(growable: false);

    return AnilistMediaDetail(
      base: base,
      status: m['status'] as String?,
      season: m['season'] as String?,
      seasonYear: (m['seasonYear'] as num?)?.toInt(),
      startYear: (m['startDate']?['year'] as num?)?.toInt(),
      startMonth: (m['startDate']?['month'] as num?)?.toInt(),
      startDay: (m['startDate']?['day'] as num?)?.toInt(),
      endYear: (m['endDate']?['year'] as num?)?.toInt(),
      endMonth: (m['endDate']?['month'] as num?)?.toInt(),
      endDay: (m['endDate']?['day'] as num?)?.toInt(),
      duration: (m['duration'] as num?)?.toInt(),
      source: m['source'] as String?,
      trailerSite: trailerSite,
      trailerUrl: trailerUrl,
      favourites: (m['favourites'] as num?)?.toInt(),
      popularity: (m['popularity'] as num?)?.toInt(),
      meanScore: (m['meanScore'] as num?)?.toInt(),
      studios: studios,
      characters: characters,
      staff: staffList,
      relations: relations,
      tags: tags,
      recommendations: recommendations,
      reviews: reviews,
      externalLinks: externalLinks,
      rankings: rankings,
      scoreDistribution: scoreDistribution,
      statusDistribution: statusDistribution,
    );
  }

  final anilistMediaDetailProvider =
      FutureProvider.autoDispose.family<AnilistMediaDetail, int>((ref, id) {
    return _fetchMediaDetail(id);
  });

// ─────────────────────────────────────────────────────────────────────────────
// Browse filter + paginated page model
// ─────────────────────────────────────────────────────────────────────────────

class AnilistBrowseFilter {
  final String mediaType;
  final String? genre;
  final String? format;
  final String? country;
  final int? studioId;
  final List<int>? mediaIds;

  /// AniList `MediaSort` value (e.g. `POPULARITY_DESC`, `SCORE_DESC`,
  /// `TRENDING_DESC`, `START_DATE_DESC`, `FAVOURITES_DESC`).
  final String? sort;
  final int page;

  const AnilistBrowseFilter({
    required this.mediaType,
    this.genre,
    this.format,
    this.country,
    this.studioId,
    this.mediaIds,
    this.sort,
    this.page = 1,
  });

  AnilistBrowseFilter copyWith({
    String? mediaType,
    String? genre,
    String? format,
    String? country,
    int? studioId,
    List<int>? mediaIds,
    String? sort,
    int? page,
  }) {
    return AnilistBrowseFilter(
      mediaType: mediaType ?? this.mediaType,
      genre: genre ?? this.genre,
      format: format ?? this.format,
      country: country ?? this.country,
      studioId: studioId ?? this.studioId,
      mediaIds: mediaIds ?? this.mediaIds,
      sort: sort ?? this.sort,
      page: page ?? this.page,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AnilistBrowseFilter &&
      other.mediaType == mediaType &&
      other.genre == genre &&
      other.format == format &&
      other.country == country &&
      other.studioId == studioId &&
      listEquals(other.mediaIds, mediaIds) &&
      other.sort == sort &&
      other.page == page;

  @override
  int get hashCode => Object.hash(
    mediaType,
    genre,
    format,
    country,
    studioId,
    mediaIds == null ? null : Object.hashAll(mediaIds!),
    sort,
    page,
  );
}

class AnilistBrowsePage {
  final List<AnilistMedia> items;
  final bool hasNextPage;
  final int currentPage;

  const AnilistBrowsePage({
    required this.items,
    required this.hasNextPage,
    required this.currentPage,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// Offline notifier
// ─────────────────────────────────────────────────────────────────────────────

final anilistOfflineNotifier = ValueNotifier<bool>(false);

// ─────────────────────────────────────────────────────────────────────────────
// Browse provider
// ─────────────────────────────────────────────────────────────────────────────

const String _anilistBrowseMediaFields = r'''
fragment AnilistBrowseMedia on Media {
  id type format status season seasonYear countryOfOrigin averageScore meanScore popularity favourites episodes chapters duration source genres bannerImage
  title { romaji english native }
  coverImage { large extraLarge }
  studios(isMain: true) { nodes { id name favourites } }
  nextAiringEpisode { episode airingAt }
}
''';
const String _anilistBrowseQuery = r'''
query ($type: MediaType, $genre: String, $format: MediaFormat, $country: CountryCode, $ids: [Int], $sort: [MediaSort], $page: Int, $perPage: Int) {
  Page(page: $page, perPage: $perPage) {
    pageInfo { currentPage hasNextPage }
    media(type: $type, genre: $genre, format: $format, countryOfOrigin: $country, id_in: $ids, sort: $sort, isAdult: false) {
      ...AnilistBrowseMedia
    }
  }
}
''' + _anilistBrowseMediaFields;
const String _anilistStudioBrowseQuery = r'''
query ($studioId: Int, $sort: [MediaSort], $page: Int, $perPage: Int) {
  Studio(id: $studioId) {
    media(page: $page, perPage: $perPage, sort: $sort) {
      pageInfo { currentPage hasNextPage }
      nodes { ...AnilistBrowseMedia }
    }
  }
}
''' + _anilistBrowseMediaFields;

Map<String, dynamic> buildAnilistBrowseRequest(AnilistBrowseFilter filter) {
  if (filter.studioId != null && filter.mediaIds != null) {
    throw ArgumentError('Studio and explicit media ID filters cannot combine.');
  }
  final isStudioBrowse = filter.studioId != null;
  final variables = isStudioBrowse
      ? <String, dynamic>{
          'studioId': filter.studioId,
          'page': filter.page,
          'perPage': 30,
          'sort': [filter.sort ?? 'POPULARITY_DESC'],
        }
      : <String, dynamic>{
          'type': filter.mediaType,
          'page': filter.page,
          'perPage': 30,
          if (filter.genre != null) 'genre': filter.genre,
          if (filter.format != null) 'format': filter.format,
          if (filter.country != null) 'country': filter.country,
          if (filter.mediaIds != null) 'ids': filter.mediaIds,
          'sort': [filter.sort ?? 'POPULARITY_DESC'],
        };
  return {
    'query': isStudioBrowse
        ? _anilistStudioBrowseQuery
        : _anilistBrowseQuery,
    'variables': variables,
  };
}

Future<AnilistBrowsePage> fetchAnilistBrowsePage(
  AnilistBrowseFilter filter, {
  http.Client? client,
}) async {
  try {
    final page = await _fetchAnilistBrowsePageOnline(filter, client: client);
    if (client == null) {
      unawaited(AnilistBrowseCache.instance.write(filter, page));
    }
    anilistOfflineNotifier.value = false;
    return page;
  } catch (error) {
    if (client == null) {
      final cached = await AnilistBrowseCache.instance.read(filter);
      if (cached != null) {
        anilistOfflineNotifier.value = true;
        return cached;
      }
    }
    rethrow;
  }
}

Future<AnilistBrowsePage> _fetchAnilistBrowsePageOnline(
  AnilistBrowseFilter filter, {
  http.Client? client,
}) async {
  final isStudioBrowse = filter.studioId != null;
  final requestBody = jsonEncode(buildAnilistBrowseRequest(filter));
  final uri = Uri.parse('https://graphql.anilist.co');
  const headers = {'Content-Type': 'application/json'};
  final response = client == null
      ? await http.post(uri, headers: headers, body: requestBody)
      : await client.post(uri, headers: headers, body: requestBody);

  if (response.statusCode != 200) {
    throw Exception('AniList browse error: ${response.statusCode}');
  }

  final payload = jsonDecode(response.body) as Map<String, dynamic>;
  final errors = payload['errors'];
  if (errors is List && errors.isNotEmpty) {
    final messages = errors
        .whereType<Map>()
        .map((error) => error['message']?.toString())
        .whereType<String>()
        .join('; ');
    throw Exception(
      messages.isEmpty
          ? 'AniList browse query failed.'
          : 'AniList browse query failed: $messages',
    );
  }

  final data =
      (payload['data'] as Map?)?.cast<String, dynamic>() ??
      const <String, dynamic>{};
  late final Map<String, dynamic> page;
  late final List<dynamic> mediaList;
  if (isStudioBrowse) {
    final studio = (data['Studio'] as Map?)?.cast<String, dynamic>();
    if (studio == null) {
      throw Exception('AniList studio ${filter.studioId} was not found.');
    }
    page =
        (studio['media'] as Map?)?.cast<String, dynamic>() ??
        const <String, dynamic>{};
    mediaList = (page['nodes'] as List?) ?? [];
  } else {
    page =
        (data['Page'] as Map?)?.cast<String, dynamic>() ??
        const <String, dynamic>{};
    mediaList = (page['media'] as List?) ?? [];
  }
  final pageInfo = (page['pageInfo'] as Map?)?.cast<String, dynamic>() ?? {};

  final parsedItems = mediaList
      .whereType<Map>()
      .map((m) => AnilistMedia.fromJson(m.cast<String, dynamic>()))
      .toList(growable: false);
  final items = !isStudioBrowse
      ? parsedItems
      : parsedItems
            .where(
              (media) =>
                  media.type == filter.mediaType &&
                  (filter.genre == null ||
                      media.genres.any(
                        (genre) =>
                            genre.toLowerCase() == filter.genre!.toLowerCase(),
                      )) &&
                  (filter.format == null || media.format == filter.format) &&
                  (filter.country == null ||
                      media.countryOfOrigin == filter.country),
            )
            .toList(growable: false);

  return AnilistBrowsePage(
    items: items,
    hasNextPage: pageInfo['hasNextPage'] as bool? ?? false,
    currentPage: (pageInfo['currentPage'] as num?)?.toInt() ?? filter.page,
  );
}

final anilistBrowseProvider =
    FutureProvider.autoDispose.family<AnilistBrowsePage, AnilistBrowseFilter>(
  (ref, filter) => fetchAnilistBrowsePage(filter),
);

// ─────────────────────────────────────────────────────────────────────────────
// Thread model + provider
// ─────────────────────────────────────────────────────────────────────────────

class AnilistThread {
  final int id;
  final String title;
  final String siteUrl;
  final int viewCount;
  final int replyCount;
  final int likeCount;
  final int? repliedAt;
  final String userName;
  final String? userAvatar;
  final List<String> categories;

  const AnilistThread({
    required this.id,
    required this.title,
    required this.siteUrl,
    required this.viewCount,
    required this.replyCount,
    required this.likeCount,
    this.repliedAt,
    required this.userName,
    this.userAvatar,
    this.categories = const [],
  });

  factory AnilistThread.fromJson(Map<String, dynamic> json) {
    final user = (json['user'] as Map?)?.cast<String, dynamic>() ?? {};
    final cats = (json['categories'] as List?) ?? [];
    final id = (json['id'] as num).toInt();
    return AnilistThread(
      id: id,
      title: json['title'] as String? ?? '',
      siteUrl: json['siteUrl'] as String? ?? 'https://anilist.co/forum/thread/$id',
      viewCount: (json['viewCount'] as num?)?.toInt() ?? 0,
      replyCount: (json['replyCount'] as num?)?.toInt() ?? 0,
      likeCount: (json['likeCount'] as num?)?.toInt() ?? 0,
      repliedAt: (json['repliedAt'] as num?)?.toInt(),
      userName: user['name'] as String? ?? 'Anonymous',
      userAvatar: (user['avatar'] as Map?)?['medium'] as String?,
      categories: cats
          .whereType<Map>()
          .map((c) => c['name'] as String? ?? '')
          .where((s) => s.isNotEmpty)
          .toList(),
    );
  }

  String timeAgo() {
    if (repliedAt == null) return '';
    final diff = DateTime.now()
        .difference(DateTime.fromMillisecondsSinceEpoch(repliedAt! * 1000));
    if (diff.inDays > 365) return '${(diff.inDays / 365).floor()} years ago';
    if (diff.inDays > 30) return '${(diff.inDays / 30).floor()} months ago';
    if (diff.inDays > 0) return '${diff.inDays} days ago';
    if (diff.inHours > 0) return '${diff.inHours} hours ago';
    if (diff.inMinutes > 0) return '${diff.inMinutes} minutes ago';
    return 'just now';
  }
}

Future<List<AnilistThread>> _fetchThreads(int mediaId) async {
  const query = r'''
query ($mediaId: Int, $page: Int) {
  Page(page: $page, perPage: 20) {
    threads(mediaCategoryId: $mediaId, sort: [REPLIED_AT_DESC]) {
      id title siteUrl viewCount replyCount likeCount repliedAt
      user { name avatar { medium } }
      categories { name }
    }
  }
}
''';
  final response = await http.post(
    Uri.parse('https://graphql.anilist.co'),
    headers: {'Content-Type': 'application/json'},
    body: jsonEncode({'query': query, 'variables': {'mediaId': mediaId, 'page': 1}}),
  ).timeout(const Duration(seconds: 20));
  if (response.statusCode != 200) throw Exception('Threads HTTP ${response.statusCode}');
  final data = jsonDecode(response.body) as Map<String, dynamic>;
  final list = (data['data']?['Page']?['threads'] as List?) ?? [];
  return list
      .whereType<Map>()
      .map((t) => AnilistThread.fromJson(t.cast<String, dynamic>()))
      .toList();
}

final threadsProvider = FutureProvider.autoDispose.family<List<AnilistThread>, int>(
  (ref, mediaId) => _fetchThreads(mediaId),
);

// ─────────────────────────────────────────────────────────────────────────────
// Activity model + provider
// ─────────────────────────────────────────────────────────────────────────────

class AnilistActivity {
  final int id;
  final String? status;
  final String? progress;
  final int createdAt;
  final String userName;
  final String? userAvatar;
  final String? mediaTitle;
  final String? mediaCover;
  final String? mediaType;

  const AnilistActivity({
    required this.id,
    this.status,
    this.progress,
    required this.createdAt,
    required this.userName,
    this.userAvatar,
    this.mediaTitle,
    this.mediaCover,
    this.mediaType,
  });

  factory AnilistActivity.fromJson(Map<String, dynamic> json) {
    final user = (json['user'] as Map?)?.cast<String, dynamic>() ?? {};
    final media = (json['media'] as Map?)?.cast<String, dynamic>() ?? {};
    final title = (media['title'] as Map?)?.cast<String, dynamic>() ?? {};
    final cover = (media['coverImage'] as Map?)?.cast<String, dynamic>() ?? {};
    return AnilistActivity(
      id: (json['id'] as num).toInt(),
      status: json['status'] as String?,
      progress: json['progress'] as String?,
      createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
      userName: user['name'] as String? ?? 'Anonymous',
      userAvatar: (user['avatar'] as Map?)?['medium'] as String?,
      mediaTitle: (title['english'] as String?) ?? (title['romaji'] as String?),
      mediaCover: cover['medium'] as String?,
      mediaType: media['type'] as String?,
    );
  }

  String get actionText {
    final s = status ?? '';
    final p = progress ?? '';
    if (p.isNotEmpty) return '$s $p';
    return s;
  }

  String timeAgo() {
    final diff = DateTime.now()
        .difference(DateTime.fromMillisecondsSinceEpoch(createdAt * 1000));
    if (diff.inDays > 365) return '${(diff.inDays / 365).floor()} years ago';
    if (diff.inDays > 30) return '${(diff.inDays / 30).floor()} months ago';
    if (diff.inDays > 0) return '${diff.inDays} days ago';
    if (diff.inHours > 0) return '${diff.inHours} hours ago';
    if (diff.inMinutes > 0) return '${diff.inMinutes} minutes ago';
    return 'just now';
  }
}

Future<List<AnilistActivity>> _fetchActivities(int mediaId) async {
  const query = r'''
query ($mediaId: Int, $page: Int) {
  Page(page: $page, perPage: 25) {
    activities(mediaId: $mediaId, sort: [ID_DESC]) {
      ... on ListActivity {
        id status progress createdAt
        user { name avatar { medium } }
        media { type title { romaji english } coverImage { medium } }
      }
    }
  }
}
''';
  final response = await http.post(
    Uri.parse('https://graphql.anilist.co'),
    headers: {'Content-Type': 'application/json'},
    body: jsonEncode({'query': query, 'variables': {'mediaId': mediaId, 'page': 1}}),
  ).timeout(const Duration(seconds: 20));
  if (response.statusCode != 200) throw Exception('Activities HTTP ${response.statusCode}');
  final data = jsonDecode(response.body) as Map<String, dynamic>;
  final list = (data['data']?['Page']?['activities'] as List?) ?? [];
  return list
      .whereType<Map>()
      .where((a) => (a).containsKey('id') && a['id'] != null)
      .map((a) => AnilistActivity.fromJson((a).cast<String, dynamic>()))
      .toList();
}

final activitiesProvider = FutureProvider.autoDispose.family<List<AnilistActivity>, int>(
  (ref, mediaId) => _fetchActivities(mediaId),
);

// ─────────────────────────────────────────────────────────────────────────────
// AniZip episode metadata (title, synopsis, thumbnail, duration)
// API: https://api.ani.zip/mappings?anilist_id={id}
// ─────────────────────────────────────────────────────────────────────────────

class AniZipEpisode {
  final int episodeNumber;
  final String? titleEn;
  final String? titleJa;
  final String? overview;
  final String? image;
  final String? airDate;
  final int? runtime; // minutes

  const AniZipEpisode({
    required this.episodeNumber,
    this.titleEn,
    this.titleJa,
    this.overview,
    this.image,
    this.airDate,
    this.runtime,
  });

  String get displayTitle => titleEn?.isNotEmpty == true
      ? titleEn!
      : 'Episode $episodeNumber';
}

Future<List<AniZipEpisode>> _fetchAniZipEpisodes(int anilistId) async {
  final uri = Uri.parse('https://api.ani.zip/mappings?anilist_id=$anilistId');
  try {
    final resp = await http.get(uri, headers: {'Accept': 'application/json'})
        .timeout(const Duration(seconds: 15));
    if (resp.statusCode != 200) return [];
    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    final episodesMap = data['episodes'] as Map<String, dynamic>? ?? {};
    final result = <AniZipEpisode>[];
    for (final entry in episodesMap.entries) {
      final ep = entry.value as Map<String, dynamic>? ?? {};
      final epNum = (ep['episodeNumber'] as num?)?.toInt() ??
          int.tryParse(entry.key) ??
          0;
      // Skip specials (episode 0 or negative unless it's the only episode)
      if (epNum < 1 && episodesMap.length > 1) continue;
      final titleMap = ep['title'] as Map<String, dynamic>? ?? {};
      result.add(AniZipEpisode(
        episodeNumber: epNum,
        titleEn: titleMap['en'] as String?,
        titleJa: titleMap['ja'] as String?,
        overview: ep['overview'] as String?,
        image: ep['image'] as String?,
        airDate: ep['airDate'] as String?,
        runtime: ep['runtime'] as int?,
      ));
    }
    result.sort((a, b) => a.episodeNumber.compareTo(b.episodeNumber));
    return result;
  } catch (_) {
    return [];
  }
}

final aniZipEpisodesProvider =
    FutureProvider.autoDispose.family<List<AniZipEpisode>, int>(
  (ref, anilistId) => _fetchAniZipEpisodes(anilistId),
);
