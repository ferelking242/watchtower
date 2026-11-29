import 'dart:async';
import 'dart:math' as math;
import 'package:watchtower/l10n/generated/app_localizations.dart';

import 'package:flutter/material.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:watchtower/modules/anime/anime_directory_screen.dart';
import 'package:watchtower/modules/anime/anilist_cinematic_hero.dart';
import 'package:watchtower/modules/home/services/anilist_discovery_service.dart';
import 'package:watchtower/modules/home/widgets/category_row.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/media/app_ui_components.dart';
import 'package:watchtower/modules/media/collection_cards.dart';
import 'package:watchtower/modules/media/media_section_skeletons.dart';
import 'package:watchtower/modules/media/widgets/wave_pull_refresh.dart';
import 'package:watchtower/modules/media/content_cards.dart';
import 'package:watchtower/modules/watch/home/gallery_component_renderer.dart';
import 'package:watchtower/utils/adaptive_overlay_menu.dart';

/// AniList discovery feed. Every visual card is rendered by the same gallery
/// renderer used by WatchExtensionHomeScreen and the component gallery.
class AnimeDiscoveryFeed extends ConsumerStatefulWidget {
  const AnimeDiscoveryFeed({
    required this.home,
    required this.onRefresh,
    super.key,
  });

  final AnilistHome home;
  final Future<void> Function() onRefresh;

  @override
  ConsumerState<AnimeDiscoveryFeed> createState() => _AnimeDiscoveryFeedState();
}

class _AnimeDiscoveryFeedState extends ConsumerState<AnimeDiscoveryFeed> {
  AnilistHome get home => widget.home;
  String? _selectedGenre;

  void _open(AnilistMedia media) {
    context.push('/anilistDetail', extra: media);
  }

  void _browse(String title, AnilistBrowseFilter filter) {
    context.push('/anilistBrowse', extra: (filter, title));
  }

  AnilistBrowseFilter _filter(
    String? genre, {
    String? format,
    int? studioId,
    String? sort,
    String? country,
    int page = 1,
  }) => AnilistBrowseFilter(
    mediaType: 'ANIME',
    genre: genre,
    format: format,
    studioId: studioId,
    sort: sort,
    country: country,
    page: page,
  );

  List<CategoryDef> get _genres =>
      enrichCategoryImages(animeCategories(), home.allAnimes);

  List<_GenreSpotlight> _genreChoices() {
    return [
      for (final genre in _genres)
        if (genre.imageUrl != null &&
            home.allAnimes.any(
              (media) => media.genres.any(
                (candidate) =>
                    candidate.toLowerCase() ==
                    (genre.genre ?? genre.label).toLowerCase(),
              ),
            ))
          _GenreSpotlight(
            definition: genre,
            item: ContentItem(
              key: 'anime-genre-${genre.label.toLowerCase()}',
              title: genre.label,
              posterUrl: genre.imageUrl,
              backdropUrl: genre.imageUrl,
              imageUrl: genre.imageUrl,
              badge: genre.label,
              coverUrls: [
                genre.imageUrl!,
                for (final media in home.allAnimes)
                  if (media.genres.any(
                    (candidate) =>
                        candidate.toLowerCase() ==
                        (genre.genre ?? genre.label).toLowerCase(),
                  ))
                    media.bestBackdrop ?? media.bestCover,
              ].whereType<String>().toSet().take(4).toList(growable: false),
            ),
          ),
    ];
  }

  List<_StudioSpotlight> _studioEntries() {
    final all = home.allAnimes;
    final result = <_StudioSpotlight>[];
    for (final studio in home.topStudios) {
      final productions = all
          .where((media) => media.studios.any((entry) => entry.id == studio.id))
          .toList(growable: false);
      final covers = productions
          .map((media) => media.bestBackdrop ?? media.bestCover)
          .whereType<String>()
          .toSet()
          .take(4)
          .toList(growable: false);
      if (covers.isEmpty) continue;
      result.add(
        _StudioSpotlight(
          studio: studio,
          item: ContentItem(
            key: 'anime-studio-${studio.id}',
            title: studio.name,
            posterUrl: covers.first,
            backdropUrl: covers.first,
            imageUrl: covers.first,
            logoUrl: studioBrandMarkUrl(studio.name),
            coverUrls: covers,
            badge: 'Studio',
            countryCode: productions.first.countryOfOrigin ?? 'JP',
            meta: studio.name,
          ),
        ),
      );
    }
    return result;
  }

  ContentItem _relationGroupItem(
    AnilistRelationGroup group, {
    required String groupLabel,
  }) {
    final relatedMedia = home.allAnimes
        .where((media) => group.mediaIds.contains(media.id))
        .toList(growable: false);
    final representative = relatedMedia.isEmpty ? null : relatedMedia.first;
    final image =
        group.representative.coverImage ??
        representative?.bestBackdrop ??
        representative?.bestCover;
    final coverUrls = [
      if (image != null) image,
      for (final media in relatedMedia)
        media.bestBackdrop ?? media.bestCover,
    ].whereType<String>().toSet().take(4).toList(growable: false);
    return ContentItem(
      key: 'anilist-$groupLabel-${group.mediaIds.join('-')}',
      title: group.representative.title,
      posterUrl: representative?.bestCover ?? image,
      backdropUrl: image,
      imageUrl: image,
      coverUrls: coverUrls,
      logoUrl: representative?.mainStudio == null
          ? null
          : studioBrandMarkUrl(representative!.mainStudio!),
      countryCode: representative?.countryOfOrigin,
      description:
          '${group.members.length} titres liés par les relations AniList.',
      badge: '${group.members.length} anime',
    );
  }

  void _browseRelationGroup(String title, AnilistRelationGroup group) {
    _browse(
      title,
      AnilistBrowseFilter(
        mediaType: 'ANIME',
        mediaIds: group.mediaIds,
        sort: 'POPULARITY_DESC',
      ),
    );
  }

  void _browseRelationGroups(
    String title,
    List<AnilistRelationGroup> groups,
  ) {
    final ids = groups.expand((group) => group.mediaIds).toSet().toList();
    if (ids.isEmpty) return;
    _browse(
      title,
      AnilistBrowseFilter(
        mediaType: 'ANIME',
        mediaIds: ids,
        sort: 'POPULARITY_DESC',
      ),
    );
  }

  List<ContentItem> _countryItems(AppLocalizations l10n) {
    final usedArtwork = <String>{};
    return [
      for (final country in animeCountryOptions(l10n))
        _countryItem(country, home.allAnimes, usedArtwork),
    ];
  }

  ContentItem _countryItem(
    (String, String) country,
    List<AnilistMedia> all,
    Set<String> usedArtwork,
  ) {
    final matching = all
        .where((media) => media.countryOfOrigin?.toUpperCase() == country.$1)
        .toList(growable: false);
    AnilistMedia? representative;
    for (final media in [...matching, ...all]) {
      final image = media.bestBackdrop ?? media.bestCover;
      if (image != null && usedArtwork.add(image)) {
        representative = media;
        break;
      }
    }
    final image = representative?.bestBackdrop ?? representative?.bestCover;
    return ContentItem(
      key: 'anime-country-${country.$1}',
      title: country.$2,
      posterUrl: representative?.bestCover,
      backdropUrl: representative?.bestBackdrop,
      imageUrl: image,
      badge: 'Pays',
      countryCode: country.$1,
    );
  }

  GalleryComponentContext _context({
    required String componentId,
    required List<ContentItem> items,
    required String title,
    required ValueChanged<int> onOpen,
    Map<String, dynamic> params = const {},
    VoidCallback? onSeeAll,
  }) => GalleryComponentContext(
    componentId: componentId,
    items: items,
    title: title,
    params: params,
    onOpen: onOpen,
    onSeeAll: onSeeAll,
  );

  Widget _gallerySection({
    required String componentId,
    required List<AnilistMedia> media,
    required String title,
    required ValueChanged<AnilistMedia> onOpen,
    Map<String, dynamic> params = const {},
    VoidCallback? onSeeAll,
  }) {
    if (media.isEmpty) return const SizedBox.shrink();
    final items = media.map(ContentItem.fromAnilist).toList(growable: false);
    return _galleryItemsSection(
      componentId: componentId,
      items: items,
      title: title,
      onOpen: (index) => onOpen(media[index]),
      params: params,
      onSeeAll: onSeeAll,
    );
  }

  Widget _galleryItemsSection({
    required String componentId,
    required List<ContentItem> items,
    required String title,
    required ValueChanged<int> onOpen,
    Map<String, dynamic> params = const {},
    VoidCallback? onSeeAll,
  }) {
    if (items.isEmpty) return const SizedBox.shrink();
    return GalleryComponentRenderer.section(
      _context(
        componentId: componentId,
        items: items,
        title: title,
        params: params,
        onOpen: onOpen,
        onSeeAll: onSeeAll,
      ),
    );
  }

  Widget _worldSection({
    required BuildContext context,
    required List<ContentItem> countries,
  }) {
    final pagePadding = AppUI.pagePadding(context);
    final previewCountries = countries.take(6).toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSectionHeader(
          title: context.l10n.anime_feed_explore_world,
          actionLabel: context.l10n.common_see_all,
          onAction: () => context.push(
            '/animeDirectory',
            extra: AnimeDirectoryKind.countries,
          ),
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: pagePadding),
          child: GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              childAspectRatio: 1.42,
            ),
            itemCount: previewCountries.length,
            itemBuilder: (context, index) {
              final country = previewCountries[index];
              final code = country.countryCode;
              final cover = country.imageUrl ?? country.backdropUrl;
              return AnimeDirectoryCard(
                title: country.title,
                coverUrls: cover == null ? const [] : [cover],
                flag: code == null ? '🌍' : countryFlag(code),
                height: 80,
                onTap: () {
                  if (code != null) {
                    _browse(
                      'Anime · ${country.title}',
                      _filter(null, country: code),
                    );
                  }
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _animeHero(BuildContext context) {
    final items = home.trendingAnimes.take(10).toList(growable: false);
    return AnilistCinematicHero(
      items: items,
      onTap: (index) => _open(items[index]),
      onLibraryPressed: () => context.push('/Library'),
      onSearchPressed: () => context.push('/globalSearch'),
    );
  }

  Widget _twoRowTagGrid({
    required BuildContext context,
    required String title,
    required List<ContentItem> items,
    required ValueChanged<int> onOpen,
    required VoidCallback onSeeAll,
  }) {
    if (items.isEmpty) return const SizedBox.shrink();
    final pagePadding = AppUI.pagePadding(context);
    final tileWidth = math
        .min(190.0, (MediaQuery.sizeOf(context).width - 48) / 2)
        .toDouble();
    const tileHeight = 58.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSectionHeader(
          title: title,
          actionLabel: 'Tout >',
          onAction: onSeeAll,
        ),
        SizedBox(
          height: tileHeight * 2 + 8,
          child: GridView.builder(
            padding: EdgeInsets.symmetric(horizontal: pagePadding),
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisExtent: tileWidth,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
            ),
            itemCount: items.length,
            itemBuilder: (context, index) => TagCard(
              item: items[index],
              width: tileWidth,
              height: tileHeight,
              compact: true,
              onTap: () => onOpen(index),
            ),
          ),
        ),
      ],
    );
  }

  Widget _featuredStudioCard(
    BuildContext context,
    _StudioSpotlight featured,
    double width,
  ) {
    final productions = home.allAnimes
        .where(
          (media) => media.studios.any((s) => s.id == featured.studio.id),
        )
        .take(3)
        .toList(growable: false);
    final entries = [
      for (final media in productions)
        CollectionEntry(
          title: media.displayTitle,
          meta: media.format,
          thumbUrl: media.bestBackdrop ?? media.bestCover,
          onTap: () => _open(media),
        ),
    ];
    if (entries.isEmpty) {
      entries.add(
        CollectionEntry(
          title: featured.item.title,
          meta: 'Studio',
          thumbUrl: featured.item.imageUrl,
          onTap: () => _browse(
            featured.studio.name,
            _filter(null, studioId: featured.studio.id),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSectionHeader(
          title: context.l10n.anime_feed_featured_studio,
          actionLabel: 'Tout >',
          onAction: () => context.push(
            '/animeDirectory',
            extra: AnimeDirectoryKind.studios,
          ),
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: AppUI.pagePadding(context)),
          child: UniverseCarouselCard(
            universes: entries,
            width: width,
            height: 170,
          ),
        ),
      ],
    );
  }

  Widget _popularStudiosRail(
    BuildContext context,
    List<_StudioSpotlight> studios,
    double fullWidth,
  ) {
    if (studios.isEmpty) return const SizedBox.shrink();
    final chunks = <List<_StudioSpotlight>>[
      for (var i = 0; i < studios.length; i += 3)
        studios.sublist(i, math.min(i + 3, studios.length)),
    ];
    final cardWidth = math.min(430.0, fullWidth);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSectionHeader(
          title: context.l10n.anime_feed_popular_studios,
          actionLabel: 'Tout >',
          onAction: () => context.push(
            '/animeDirectory',
            extra: AnimeDirectoryKind.studios,
          ),
        ),
        SizedBox(
          height: 185,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(
              horizontal: AppUI.pagePadding(context),
            ),
            itemCount: chunks.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final chunk = chunks[index];
              return UniverseCarouselCard(
                width: cardWidth,
                height: 170,
                universes: [
                  for (final entry in chunk)
                    CollectionEntry(
                      title: entry.studio.name,
                      meta: entry.item.meta,
                      thumbUrl: entry.item.imageUrl,
                      onTap: () => _browse(
                        entry.studio.name,
                        _filter(null, studioId: entry.studio.id),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _catalogueHeader(
    BuildContext context,
    List<_GenreSpotlight> genres,
  ) {
    final active = _selectedGenre != null;
    return AppSectionHeader(
      title: context.l10n.anime_feed_catalogue,
      actionLabel: 'Tout >',
      onAction: () => _browse(
        context.l10n.anime_feed_popular_anime,
        _filter(null),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AdaptiveOverlayMenuButton(
            menuWidth: 260,
            trigger: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Icon(
                Broken.filter,
                size: 20,
                color: active ? Theme.of(context).colorScheme.primary : null,
              ),
            ),
            contentBuilder: (close) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const AdaptiveOverlaySection(title: 'Genre'),
                AdaptiveOverlayItem(
                  icon: Broken.category,
                  label: 'Tous',
                  selected: _selectedGenre == null,
                  onTap: () {
                    close();
                    setState(() => _selectedGenre = null);
                  },
                ),
                for (final entry in genres)
                  AdaptiveOverlayItem(
                    icon: Broken.tag,
                    label: entry.definition.label,
                    selected:
                        _selectedGenre ==
                        (entry.definition.genre ?? entry.definition.label),
                    onTap: () {
                      close();
                      setState(
                        () => _selectedGenre =
                            entry.definition.genre ?? entry.definition.label,
                      );
                    },
                  ),
              ],
            ),
          ),
          AdaptiveOverlayMenuButton(
            menuWidth: 240,
            trigger: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Icon(Broken.more_2, size: 22),
            ),
            contentBuilder: (close) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AdaptiveOverlayItem(
                  icon: Broken.refresh,
                  label: 'Rafraîchir',
                  onTap: () {
                    close();
                    unawaited(widget.onRefresh());
                  },
                ),
                AdaptiveOverlayItem(
                  icon: Broken.category,
                  label: 'Tout >',
                  onTap: () {
                    close();
                    _browse(
                      context.l10n.anime_feed_popular_anime,
                      _filter(null),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final genres = _genreChoices();
    final genreItems = genres.map((entry) => entry.item).toList();
    final countryItems = _countryItems(context.l10n);
    final firstCataloguePage = ref.watch(
      anilistBrowseProvider(_filter(null, page: 1)),
    );
    final secondCataloguePage = ref.watch(
      anilistBrowseProvider(_filter(null, page: 2)),
    );
    final pageOneItems = firstCataloguePage.when(
      data: (page) => page.items,
      error: (_, _) => home.popularAnimes,
      loading: () => home.popularAnimes,
    );
    final pageTwoItems = secondCataloguePage.when(
      data: (page) => page.items,
      error: (_, _) => const <AnilistMedia>[],
      loading: () => const <AnilistMedia>[],
    );
    final seenCatalogueIds = <int>{};
    final catalogue = <AnilistMedia>[
      for (final media in [...pageOneItems, ...pageTwoItems])
        if (seenCatalogueIds.add(media.id) && seenCatalogueIds.length <= 60)
          media,
    ];
    final displayedCatalogue = _selectedGenre == null
        ? catalogue
        : catalogue
              .where(
                (media) => media.genres.any(
                  (genre) =>
                      genre.toLowerCase() == _selectedGenre!.toLowerCase(),
                ),
              )
              .toList(growable: false);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final pagePadding = AppUI.pagePadding(context);
    final fullCardWidth = screenWidth - pagePadding * 2;
    final studioEntries = _studioEntries();
    final franchiseGroups = buildAnilistFranchiseGroups(home.allAnimes);
    final collectionGroups = buildAnilistCollectionGroups(home.allAnimes);

    return WavePullRefresh(
      onRefresh: widget.onRefresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: ClampingScrollPhysics(),
        ),
        slivers: [
          SliverToBoxAdapter(child: _animeHero(context)),
          SliverToBoxAdapter(
            child: _gallerySection(
              componentId: 'poster',
              media: home.latestAnimes.take(12).toList(growable: false),
              title: context.l10n.anime_feed_featured,
              params: const {'width': 112},
              onOpen: _open,
              onSeeAll: () => _browse(
                context.l10n.anime_feed_featured,
                _filter(null, sort: 'START_DATE_DESC'),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: _gallerySection(
              componentId: 'top-anime',
              media: home.topRatedAnimes.take(10).toList(growable: false),
              title: context.l10n.anime_feed_top10,
              params: {
                'title': context.l10n.anime_feed_top10,
                'subtitle': context.l10n.anime_feed_top10_subtitle,
                'flat': true,
                'fill': true,
                'width': screenWidth,
                'edgePadding': pagePadding,
                'bleed': true,
              },
              onOpen: _open,
              onSeeAll: () => _browse(
                context.l10n.anime_feed_top_anime,
                _filter(null, sort: 'SCORE_DESC'),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: _galleryItemsSection(
              componentId: 'tag',
              items: genreItems.take(8).toList(growable: false),
              title: context.l10n.anime_feed_explore_tags,
              params: const {'width': 154, 'compact': true},
              onOpen: (index) {
                final genre =
                    genres[index].definition.genre ??
                    genres[index].definition.label;
                _browse(genre, _filter(genre));
              },
              onSeeAll: () => context.push(
                '/animeDirectory',
                extra: AnimeDirectoryKind.tags,
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: _gallerySection(
              componentId: 'movie-details',
              media: home.animeMovies.take(3).toList(growable: false),
              title: context.l10n.anime_feed_discover,
              params: {'width': fullCardWidth, 'fill': true},
              onOpen: _open,
              onSeeAll: () => _browse(
                context.l10n.anime_feed_anime_movies,
                _filter(null, format: 'MOVIE'),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: _gallerySection(
              componentId: 'poster',
              media: home.trendingAnimes,
              title: context.l10n.anime_feed_trending,
              params: const {'width': 112},
              onOpen: _open,
              onSeeAll: () => _browse(
                'Tendances',
                _filter(null, sort: 'TRENDING_DESC'),
              ),
            ),
          ),
          if (collectionGroups.isNotEmpty)
            SliverToBoxAdapter(
              child: _galleryItemsSection(
                componentId: 'collection',
                items: [
                  for (final group in collectionGroups)
                    _relationGroupItem(group, groupLabel: 'collection'),
                ],
                title: context.l10n.anime_feed_collections,
                params: const {'width': 380},
                onOpen: (index) => _browseRelationGroup(
                  collectionGroups[index].representative.title,
                  collectionGroups[index],
                ),
                onSeeAll: () => _browseRelationGroups(
                  context.l10n.anime_feed_anime_collections,
                  collectionGroups,
                ),
              ),
            ),
          if (franchiseGroups.isNotEmpty)
            SliverToBoxAdapter(
              child: _galleryItemsSection(
                componentId: 'collection',
                items: [
                  for (final group in franchiseGroups)
                    _relationGroupItem(group, groupLabel: 'franchise'),
                ],
                title: context.l10n.anime_feed_franchises,
                params: {
                  'width': fullCardWidth,
                  'fill': true,
                  'flat': true,
                  'bigTitle': true,
                },
                onOpen: (index) => _browseRelationGroup(
                  franchiseGroups[index].representative.title,
                  franchiseGroups[index],
                ),
                onSeeAll: () => _browseRelationGroups(
                  context.l10n.anime_feed_anime_franchises,
                  franchiseGroups,
                ),
              ),
            ),
          if (studioEntries.isNotEmpty)
            SliverToBoxAdapter(
              child: _featuredStudioCard(
                context,
                studioEntries.first,
                fullCardWidth,
              ),
            ),
          if (studioEntries.isNotEmpty)
            SliverToBoxAdapter(
              child: _popularStudiosRail(
                context,
                studioEntries,
                fullCardWidth,
              ),
            ),
          SliverToBoxAdapter(
            child: _twoRowTagGrid(
              context: context,
              title: context.l10n.anime_feed_genres,
              items: genreItems,
              onOpen: (index) {
                if (index < genres.length) {
                  final genre =
                      genres[index].definition.genre ??
                      genres[index].definition.label;
                  _browse(genre, _filter(genre));
                }
              },
              onSeeAll: () => context.push(
                '/animeDirectory',
                extra: AnimeDirectoryKind.genres,
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: _worldSection(context: context, countries: countryItems),
          ),
          SliverToBoxAdapter(child: _catalogueHeader(context, genres)),
          if (displayedCatalogue.isNotEmpty)
            SliverPadding(
              padding: EdgeInsets.symmetric(
                horizontal: AppUI.pagePadding(context),
              ),
              sliver: SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 12,
                  childAspectRatio: AppUI.mediaGridChildAspectRatio(context),
                ),
                itemCount: displayedCatalogue.length,
                itemBuilder: (context, index) {
                  final media = displayedCatalogue[index];
                  final cardWidth =
                      (MediaQuery.sizeOf(context).width -
                          AppUI.pagePadding(context) * 2 -
                          20) /
                      3;
                  return GalleryComponentRenderer.card(
                    _context(
                      componentId: 'poster',
                      items: [ContentItem.fromAnilist(media)],
                      title: 'Catalogue anime',
                      params: {'width': cardWidth},
                      onOpen: (_) => _open(media),
                    ),
                  );
                },
              ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 120)),
        ],
      ),
    );
  }
}

class _StudioSpotlight {
  const _StudioSpotlight({required this.studio, required this.item});

  final AnilistStudio studio;
  final ContentItem item;
}

class _GenreSpotlight {
  const _GenreSpotlight({required this.definition, required this.item});

  final CategoryDef definition;
  final ContentItem item;
}

/// Loading screen for the anime, manga and novel hubs.
///
/// It draws the shape the real feed will take, section by section, with the
/// section titles already spelled out: those strings never change, so hiding
/// them behind a grey bar only made the page look broken. Only the artwork is
/// a placeholder, and the geometry comes from the shared section skeletons so
/// nothing moves when the data lands.
class AnimeDiscoveryLoadingScreen extends StatelessWidget {
  const AnimeDiscoveryLoadingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppShimmerScope(
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: ClampingScrollPhysics(),
        ),
        slivers: [
          const SliverToBoxAdapter(child: MediaHeroSkeleton()),
          SliverToBoxAdapter(
            child: MediaPosterRailSkeleton(title: l10n.anime_feed_featured),
          ),
          SliverToBoxAdapter(
            child: MediaRankedRailSkeleton(title: l10n.anime_feed_top10),
          ),
          SliverToBoxAdapter(
            child: _tagRailSkeleton(context, l10n.anime_feed_explore_tags),
          ),
          SliverToBoxAdapter(
            child: MediaBannerRailSkeleton(title: l10n.anime_feed_discover),
          ),
          SliverToBoxAdapter(
            child: MediaPosterRailSkeleton(title: l10n.anime_feed_trending),
          ),
          SliverToBoxAdapter(
            child: _studioRailSkeleton(
              context,
              l10n.anime_feed_popular_studios,
            ),
          ),
          SliverToBoxAdapter(
            child: _tagGridSkeleton(context, l10n.anime_feed_genres),
          ),
          SliverToBoxAdapter(
            child: _countryGridSkeleton(context, l10n.anime_feed_explore_world),
          ),
          SliverToBoxAdapter(
            child: _catalogueSkeleton(context, l10n.anime_feed_catalogue),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 120)),
        ],
      ),
    );
  }

  /// Mirrors the 154 px tag cards of the `tag` gallery component.
  Widget _tagRailSkeleton(BuildContext context, String title) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      AppSectionHeader(title: title, actionLabel: context.l10n.common_see_all),
      SizedBox(
        height: 196,
        child: ListView.separated(
          physics: const NeverScrollableScrollPhysics(),
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.symmetric(horizontal: AppUI.pagePadding(context)),
          itemCount: 6,
          separatorBuilder: (_, _) => const SizedBox(width: 10),
          itemBuilder: (_, _) => const SizedBox(
            width: 154,
            child: AppShimmerBlock(radius: 14),
          ),
        ),
      ),
    ],
  );

  /// Mirrors `_popularStudiosRail`: 170 px cards in a 185 px row.
  Widget _studioRailSkeleton(BuildContext context, String title) {
    final cardWidth = math.min(
      430.0,
      MediaQuery.sizeOf(context).width - AppUI.pagePadding(context) * 2,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSectionHeader(title: title, actionLabel: context.l10n.common_see_all),
        SizedBox(
          height: 185,
          child: ListView.separated(
            physics: const NeverScrollableScrollPhysics(),
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(
              horizontal: AppUI.pagePadding(context),
            ),
            itemCount: 3,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (_, _) => SizedBox(
              width: cardWidth,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: const AppShimmerBlock(radius: 18),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Mirrors `_twoRowTagGrid`: two rows of 58 px tiles.
  Widget _tagGridSkeleton(BuildContext context, String title) {
    final tileWidth = math
        .min(190.0, (MediaQuery.sizeOf(context).width - 48) / 2)
        .toDouble();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppSectionHeader(title: title, actionLabel: context.l10n.common_see_all),
        Padding(
          padding: EdgeInsets.symmetric(
            horizontal: AppUI.pagePadding(context),
          ).copyWith(bottom: 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < 8; i++)
                SizedBox(
                  width: tileWidth,
                  height: 58,
                  child: const AppShimmerBlock(radius: 12),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// Mirrors the three-column country grid of `_worldSection`.
  Widget _countryGridSkeleton(BuildContext context, String title) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      AppSectionHeader(title: title, actionLabel: context.l10n.common_see_all),
      Padding(
        padding: EdgeInsets.symmetric(horizontal: AppUI.pagePadding(context)),
        child: GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
            childAspectRatio: 1.42,
          ),
          itemCount: 6,
          itemBuilder: (_, _) => const AppShimmerBlock(radius: 11),
        ),
      ),
    ],
  );

  /// Mirrors the catalogue grid: three poster columns, same aspect ratio.
  Widget _catalogueSkeleton(BuildContext context, String title) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      AppSectionHeader(title: title, actionLabel: context.l10n.common_see_all),
      Padding(
        padding: EdgeInsets.symmetric(horizontal: AppUI.pagePadding(context)),
        child: GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 10,
            mainAxisSpacing: 12,
            childAspectRatio: AppUI.mediaGridChildAspectRatio(context),
          ),
          itemCount: 9,
          itemBuilder: (_, _) =>
              const AppShimmerBlock(radius: AppUI.cardRadius),
        ),
      ),
    ],
  );
}
