import 'dart:async';
import 'dart:ui' as ui;

import 'package:extended_image/extended_image.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/eval/model/m_chapter.dart';
import 'package:watchtower/eval/model/m_manga.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/models/source.dart';
import 'package:watchtower/modules/home/services/tmdb_discovery_service.dart';
import 'package:watchtower/modules/media/app_ui_components.dart';
import 'package:watchtower/modules/media/catalog_filter_sheet.dart';
import 'package:watchtower/modules/media/content_cards.dart';
import 'package:watchtower/modules/media/extension_image_headers.dart';
import 'package:watchtower/l10n/generated/app_localizations.dart';
import 'package:watchtower/modules/media/media_home_widgets.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:watchtower/modules/media/overlay_filter_menu.dart';
import 'package:watchtower/services/get_custom_list.dart';
import 'package:watchtower/services/get_detail.dart';
import 'package:watchtower/modules/widgets/manga_image_card_widget.dart';
import 'package:watchtower/utils/adaptive_overlay_menu.dart';
import 'package:watchtower/utils/headers.dart';

const _tmdbBackground = Color(0xFF0B0B11);

class TmdbCastCrewScreen extends StatefulWidget {
  final TmdbMedia media;

  const TmdbCastCrewScreen({super.key, required this.media});

  @override
  State<TmdbCastCrewScreen> createState() => _TmdbCastCrewScreenState();
}

class _TmdbCastCrewScreenState extends State<TmdbCastCrewScreen> {
  late Future<TmdbMediaDetails> _details;
  int _tabIndex = 0;

  @override
  void initState() {
    super.initState();
    _details = fetchTmdbMediaDetails(widget.media);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _tmdbBackground,
      body: FutureBuilder<TmdbMediaDetails>(
        future: _details,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const _PeopleLoading();
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return Center(
              child: Text(
                context.l10n.media_cast_load_failed,
                style: TextStyle(color: Colors.white70),
              ),
            );
          }
          final details = snapshot.data!;
          final isCrew = _tabIndex == 1;
          return SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 18, 12),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: context.l10n.catalog_back,
                        onPressed: () => context.pop(),
                        icon: const Icon(Broken.arrow_left, color: Colors.white),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        context.l10n.tmdb_cast_and_crew,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  child: _CastCrewSwitcher(
                    index: _tabIndex,
                    onChanged: (index) => setState(() => _tabIndex = index),
                  ),
                ),
                const SizedBox(height: 18),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: _CastCrewPeopleList(
                      key: ValueKey(_tabIndex),
                      media: widget.media,
                      details: details,
                      crew: isCrew,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _CastCrewSwitcher extends StatelessWidget {
  final int index;
  final ValueChanged<int> onChanged;

  const _CastCrewSwitcher({required this.index, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 58,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFF1D1E22),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        children: [
          _CastCrewTab(
            selected: index == 0,
            icon: Icons.people_outline_rounded,
            label: context.l10n.media_cast,
            onTap: () => onChanged(0),
          ),
          _CastCrewTab(
            selected: index == 1,
            icon: Icons.handyman_outlined,
            label: context.l10n.tmdb_crew,
            onTap: () => onChanged(1),
          ),
        ],
      ),
    );
  }
}

class _CastCrewTab extends StatelessWidget {
  final bool selected;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _CastCrewTab({
    required this.selected,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            color: selected ? const Color(0xFF8DDBB7) : Colors.transparent,
            borderRadius: BorderRadius.circular(26),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: selected ? const Color(0xFF101714) : Colors.white70),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  color: selected ? const Color(0xFF101714) : Colors.white70,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CastCrewPeopleList extends StatelessWidget {
  final TmdbMedia media;
  final TmdbMediaDetails details;
  final bool crew;

  const _CastCrewPeopleList({
    super.key,
    required this.media,
    required this.details,
    required this.crew,
  });

  @override
  Widget build(BuildContext context) {
    if (crew && details.crew.isEmpty || !crew && details.cast.isEmpty) {
      return const _PeopleEmpty();
    }
    final count = crew ? details.crew.length : details.cast.length;
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(22, 0, 22, 32),
      physics: const BouncingScrollPhysics(),
      itemCount: count,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, index) {
        final castPerson = crew ? null : details.cast[index];
        final crewPerson = crew ? details.crew[index] : null;
        final personName = crewPerson?.name ?? castPerson!.name;
        final personImage = crewPerson?.profileUrl ?? castPerson!.profileUrl;
        final personId = crewPerson?.id ?? castPerson!.id;
        final personProfilePath = crewPerson?.profilePath ?? castPerson!.profilePath;
        final subtitle = crew
            ? 'Job : ${crewPerson!.job.isNotEmpty ? crewPerson.job : 'N/A'}'
            : 'As : ${castPerson!.character.isNotEmpty ? castPerson.character : 'N/A'}';
        final episodeLabel = !crew && media.mediaType == 'tv' && (details.numberOfEpisodes ?? 0) > 0
            ? context.l10n.media_episodes_count(details.numberOfEpisodes ?? 0)
            : null;
        return _CastCrewPersonCard(
          imageUrl: personImage,
          name: personName,
          subtitle: subtitle,
          meta: episodeLabel,
          onTap: () => context.push(
            '/flixPerson',
            extra: TmdbPersonRef(id: personId, name: personName, profilePath: personProfilePath),
          ),
        );
      },
    );
  }
}

class _CastCrewPersonCard extends StatelessWidget {
  final String? imageUrl;
  final String name;
  final String subtitle;
  final String? meta;
  final VoidCallback onTap;

  const _CastCrewPersonCard({
    required this.imageUrl,
    required this.name,
    required this.subtitle,
    required this.meta,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF202126),
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: Row(
            children: [
              Container(
                width: 68,
                height: 68,
                padding: const EdgeInsets.all(5),
                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                child: ClipOval(
                  child: imageUrl == null
                      ? const ColoredBox(
                          color: Color(0xFF54565B),
                          child: Icon(Broken.user, color: Colors.black54),
                        )
                      : ExtendedImage.network(
                          imageUrl!,
                          fit: BoxFit.cover,
                          cache: true,
                          loadStateChanged: (state) =>
                              state.extendedImageLoadState == LoadState.completed
                              ? null
                              : const AppShimmerBlock(radius: 40),
                        ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white70, fontSize: 11),
                    ),
                    if (meta != null) ...[
                      const SizedBox(height: 3),
                      Text(meta!, style: const TextStyle(color: Colors.white54, fontSize: 10)),
                    ],
                  ],
                ),
              ),
              const Icon(Broken.arrow_right_3, color: Colors.white54),
            ],
          ),
        ),
      ),
    );
  }
}

class TmdbPersonScreen extends ConsumerStatefulWidget {
  final TmdbPersonRef person;
  final Source? extensionSource;
  final MManga? extensionPerson;

  const TmdbPersonScreen({
    super.key,
    required this.person,
    this.extensionSource,
    this.extensionPerson,
  });

  @override
  ConsumerState<TmdbPersonScreen> createState() => _TmdbPersonScreenState();
}

class _TmdbPersonScreenState extends ConsumerState<TmdbPersonScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final ScrollController _scrollController = ScrollController();
  late Future<TmdbPersonDetails> _details;
  Future<MManga>? _extensionDetails;

  bool get _isExtensionProfile => widget.extensionSource != null && widget.extensionPerson != null;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: _isExtensionProfile ? 2 : 3,
      vsync: this,
      initialIndex: _isExtensionProfile ? 1 : 0,
    )
      ..addListener(_onTabChanged);
    if (_isExtensionProfile) {
      final source = widget.extensionSource!;
      final profile = widget.extensionPerson!;
      _extensionDetails = ref.read(
        getDetailProvider(url: profile.link ?? '', source: source).future,
      );
    } else {
      _details = fetchTmdbPersonDetails(widget.person);
    }
  }

  void _onTabChanged() {
    if (!_tabController.indexIsChanging && mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (_isExtensionProfile) {
      // Reached through a Navigator.push from the extension home, so this route
      // inherits no scope: install the extension headers here or the profile
      // artwork is fetched headerless and a hotlink-protected CDN answers 403.
      return ExtensionImageHeaders(
        headers: ref.watch(
          headersProvider(
            source: widget.extensionSource?.name ?? '',
            lang: widget.extensionSource?.lang ?? '',
            sourceId: widget.extensionSource?.id,
          ),
        ),
        sourceId: widget.extensionSource?.id,
        child: Scaffold(
          backgroundColor: _tmdbBackground,
          body: FutureBuilder<MManga>(
            future: _extensionDetails,
            builder: (context, snapshot) => _buildExtensionProfile(context, snapshot.data),
          ),
        ),
      );
    }
    return Scaffold(
      backgroundColor: _tmdbBackground,
      body: FutureBuilder<TmdbPersonDetails>(
        future: _details,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const _PeopleLoading();
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return Center(
              child: Text(
                context.l10n.media_load_page_failed,
                style: TextStyle(color: Colors.white70),
              ),
            );
          }
          final person = snapshot.data!;
          return CustomScrollView(
            controller: _scrollController,
            slivers: [
              SliverAppBar(
                pinned: true,
                stretch: true,
                expandedHeight: 330,
                toolbarHeight: 64,
                backgroundColor: _tmdbBackground,
                surfaceTintColor: Colors.transparent,
                automaticallyImplyLeading: false,
                leadingWidth: 68,
                leading: Padding(
                  padding: const EdgeInsetsDirectional.only(start: 12),
                  child: _PersonHeroButton(
                    tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                    onPressed: () => context.pop(),
                  ),
                ),
                title: AnimatedBuilder(
                  animation: _scrollController,
                  builder: (context, _) {
                    final visible = _scrollController.hasClients && _scrollController.offset > 250;
                    return AnimatedOpacity(
                      opacity: visible ? 1 : 0,
                      duration: const Duration(milliseconds: 160),
                      child: Text(
                        person.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                      ),
                    );
                  },
                ),
                flexibleSpace: FlexibleSpaceBar(
                  collapseMode: CollapseMode.parallax,
                  stretchModes: const [StretchMode.zoomBackground],
                  background: _PersonHero(person: person),
                ),
              ),
              SliverPersistentHeader(
                pinned: true,
                delegate: _PersonTabsDelegate(controller: _tabController),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 24, 18, 44),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: KeyedSubtree(
                      key: ValueKey(_tabController.index),
                      child: _buildTab(context, person),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildTab(BuildContext context, TmdbPersonDetails person) {
    switch (_tabController.index) {
      case 1:
        return _PersonCreditsGrid(
          title: context.l10n.media_films,
          credits: person.movies,
          onTap: (media) => context.push('/flixMediaDetail', extra: media),
        );
      case 2:
        return _PersonCreditsGrid(
          title: context.l10n.media_series_lower,
          credits: person.tvShows,
          onTap: (media) => context.push('/flixMediaDetail', extra: media),
        );
      default:
        return _PersonAboutTab(person: person);
    }
  }

  Widget _buildExtensionProfile(BuildContext context, MManga? details) {
    final profile = widget.extensionPerson!;
    final title = details?.name?.trim().isNotEmpty == true
        ? details!.name!.trim()
        : (profile.name?.trim().isNotEmpty == true ? profile.name!.trim() : 'Profil');
    final image = details?.imageUrl?.trim().isNotEmpty == true
        ? details!.imageUrl!.trim()
        : profile.imageUrl?.trim();
    return CustomScrollView(
      controller: _scrollController,
      slivers: [
        SliverAppBar(
          pinned: true,
          stretch: true,
          expandedHeight: 330,
          toolbarHeight: 64,
          backgroundColor: _tmdbBackground,
          surfaceTintColor: Colors.transparent,
          automaticallyImplyLeading: false,
          leadingWidth: 68,
          leading: Padding(
            padding: const EdgeInsetsDirectional.only(start: 12),
            child: _PersonHeroButton(
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              onPressed: () => context.pop(),
            ),
          ),
          title: AnimatedBuilder(
            animation: _scrollController,
            builder: (context, _) {
              final visible = _scrollController.hasClients && _scrollController.offset > 250;
              return AnimatedOpacity(
                opacity: visible ? 1 : 0,
                duration: const Duration(milliseconds: 160),
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                ),
              );
            },
          ),
          flexibleSpace: FlexibleSpaceBar(
            collapseMode: CollapseMode.parallax,
            stretchModes: const [StretchMode.zoomBackground],
            background: _ExtensionPersonHero(name: title, imageUrl: image),
          ),
        ),
        SliverPersistentHeader(
          pinned: true,
          delegate: _PersonTabsDelegate(
            controller: _tabController,
            labels: const ['About', 'Movies'],
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 24, 18, 44),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: KeyedSubtree(
                key: ValueKey(_tabController.index),
                child: _tabController.index == 0
                    ? _ExtensionPersonAbout(item: profile, details: details)
                    : _ExtensionPersonVideos(
                        profile: profile,
                        details: details,
                        source: widget.extensionSource,
                        scrollController: _scrollController,
                        onOpen: (video) => _openExtensionVideo(video),
                      ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _openExtensionVideo(MChapter video) async {
    final source = widget.extensionSource!;
    final profile = widget.extensionPerson!;
    final url = video.url?.trim();
    if (url == null || url.isEmpty) return;
    final name = video.name?.trim();
    final item = MManga(
      name: name?.isNotEmpty == true ? name : url,
      link: url,
      imageUrl: video.thumbnailUrl ?? profile.imageUrl,
      status: Status.unknown,
    );
    await pushToMangaReaderDetail(
      ref: ref,
      context: context,
      getManga: item,
      lang: source.lang ?? '',
      source: source.name ?? '',
      sourceId: source.id,
      itemType: source.itemType,
    );
  }

  @override
  void dispose() {
    _tabController
      ..removeListener(_onTabChanged)
      ..dispose();
    _scrollController.dispose();
    super.dispose();
  }
}

class _ExtensionPersonHero extends StatelessWidget {
  final String name;
  final String? imageUrl;

  const _ExtensionPersonHero({required this.name, required this.imageUrl});

  @override
  Widget build(BuildContext context) {
    final image = imageUrl?.trim();
    return Stack(
      fit: StackFit.expand,
      children: [
        if (image == null || image.isEmpty)
          const ColoredBox(color: Color(0xFF25252A))
        else
          ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 26, sigmaY: 26),
            child: ExtendedImage.network(
              image,
              fit: BoxFit.cover,
              cache: true,
              loadStateChanged: (state) => state.extendedImageLoadState == LoadState.completed
                  ? null
                  : const AppShimmerBlock(radius: 0),
            ),
          ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x22000000), Color(0xF5000000)],
              stops: [0.05, 1],
            ),
          ),
        ),
        SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 62, 18, 18),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                _ActorAvatar(url: image),
                const SizedBox(height: 12),
                Text(
                  name,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    shadows: [Shadow(color: Colors.black54, blurRadius: 10)],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ExtensionPersonAbout extends StatelessWidget {
  final MManga item;
  final MManga? details;

  const _ExtensionPersonAbout({required this.item, required this.details});

  @override
  Widget build(BuildContext context) {
    final description = details?.description?.trim().isNotEmpty == true
        ? details!.description!.trim()
        : item.description?.trim();
    final genres = <String>{
      ...(details?.genre ?? const <String>[]),
      ...(item.genre ?? const <String>[]),
    }.where((value) => value.trim().isNotEmpty).toList(growable: false);
    final author = details?.author?.trim();
    final artist = details?.artist?.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _PeopleSectionTitle(title: context.l10n.tmdb_about),
        const SizedBox(height: 10),
        Text(
          description?.isNotEmpty == true
              ? description!
              : context.l10n.tmdb_no_description,
          style: const TextStyle(color: Colors.white70, height: 1.55),
        ),
        if ((author?.isNotEmpty == true) || (artist?.isNotEmpty == true)) ...[
          const SizedBox(height: 20),
          if (author?.isNotEmpty == true)
            _ExtensionInfoLine(label: context.l10n.tmdb_author, value: author!),
          if (artist?.isNotEmpty == true)
            _ExtensionInfoLine(label: context.l10n.tmdb_artist, value: artist!),
        ],
        if (genres.isNotEmpty) ...[
          const SizedBox(height: 20),
          _PeopleSectionTitle(title: context.l10n.tmdb_tags),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final genre in genres)
                Chip(
                  label: Text(genre),
                  visualDensity: VisualDensity.compact,
                  backgroundColor: const Color(0xFF20212A),
                  side: BorderSide(color: Colors.white.withValues(alpha: .12)),
                  labelStyle: const TextStyle(color: Colors.white70),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _ExtensionInfoLine extends StatelessWidget {
  final String label;
  final String value;

  const _ExtensionInfoLine({required this.label, required this.value});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 88,
          child: Text(label, style: const TextStyle(color: Colors.white54, fontSize: 12)),
        ),
        Expanded(
          child: Text(value, style: const TextStyle(color: Colors.white, fontSize: 12)),
        ),
      ],
    ),
  );
}

/// "Movies" tab of an extension person page. Renders the profile's videos as
/// a grid by default and exposes the same filter sheet and three-dot menu as
/// the "see all" catalogue, so the page behaves like every other catalogue
/// surface instead of a bare fixed list with a download-all button.
class _ExtensionPersonVideos extends ConsumerStatefulWidget {
  final MManga profile;
  final MManga? details;
  final Source? source;
  final ScrollController scrollController;
  final ValueChanged<MChapter> onOpen;

  const _ExtensionPersonVideos({
    required this.profile,
    required this.details,
    required this.source,
    required this.scrollController,
    required this.onOpen,
  });

  @override
  ConsumerState<_ExtensionPersonVideos> createState() => _ExtensionPersonVideosState();
}

class _ExtensionPersonVideosState extends ConsumerState<_ExtensionPersonVideos> {
  CatalogFilterState _filter = CatalogFilterState();
  String _searchQuery = '';
  final List<MChapter> _extra = [];
  final Set<String> _selectedVideoUrls = {};
  MManga? _refreshedDetails;
  int _page = 1;
  bool _loadingMore = false;
  bool _refreshing = false;
  bool _refreshFailed = false;
  bool _selecting = false;
  bool _hasMore = true;
  Object? _loadMoreError;

  /// Real catalogue size announced by the extension (XVideos profile
  /// `nb_videos`). When set, the header shows it instead of the number of
  /// cards loaded so far.
  int? _total;

  /// Serialises page loads: the scroll listener, the background drain and the
  /// "Tout télécharger" wait all share one in-flight request.
  Future<void>? _loadMoreTask;

  /// The single in-flight background drain, shared by every caller so a second
  /// request waits on the loop already running instead of starting a rival one.
  Future<void>? _drainTask;

  /// Bumped on refresh: a drain started before it must stop, otherwise the old
  /// loop keeps paging against the freshly reset list.
  int _drainEpoch = 0;

  /// Safety bound on the background drain, so a broken `hasNextPage` cannot
  /// page forever. A 4k-video profile fits well inside it.
  static const int _autoDrainPageCap = 250;

  /// The tab renders inside one scroll box, so a profile with thousands of
  /// videos would build every card at once and freeze the UI. Only this many
  /// are laid out; the rest stay in [_videos] (and in the bulk download) behind
  /// an "Afficher plus" button.
  int _renderLimit = 120;
  static const int _renderStep = 120;

  MManga get _details => _refreshedDetails ?? widget.details ?? widget.profile;

  List<MChapter> get _videos => [
    ...(_details.chapters ?? const <MChapter>[]),
    ..._extra,
  ].where((video) => video.url?.trim().isNotEmpty == true).toList(growable: false);

  /// `profile_<hex of the profile path>` — the extension pages a profile
  /// listing with the same zero-based JSON endpoint the first page uses.
  String? get _profileListId {
    final link = widget.profile.link?.trim();
    if (link == null || link.isEmpty) return null;
    final uri = Uri.tryParse(link);
    final path = uri?.path;
    if (path == null || path.isEmpty) return null;
    final buffer = StringBuffer('profile_');
    for (final rune in path.runes) {
      buffer.write(rune.toRadixString(16).padLeft(4, '0'));
    }
    return buffer.toString();
  }

  @override
  void initState() {
    super.initState();
    widget.scrollController.addListener(_onScroll);
    // The header must show the real catalogue size, and "Tout télécharger"
    // must cover every video — not just the first page the profile shipped.
    // Drain the remaining pages in the background instead of waiting for the
    // user to scroll to the bottom. Deferred to after the first frame: the
    // drain calls setState, which must not run inside initState.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_drainAll());
    });
  }

  @override
  void dispose() {
    widget.scrollController.removeListener(_onScroll);
    super.dispose();
  }

  void _onScroll() {
    if (!widget.scrollController.hasClients || _loadingMore || !_hasMore) {
      return;
    }
    final position = widget.scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 480) _loadMore();
  }

  /// Loads every remaining page until the extension says there is none, so the
  /// count and the bulk download cover the whole listing. Pages are fetched one
  /// after another: the extension runtime serves a source's calls in order, so
  /// firing them together would only queue them anyway. A single drain runs at
  /// a time; a second caller waits on the one already in flight.
  Future<void> _drainAll() {
    final inFlight = _drainTask;
    if (inFlight != null) return inFlight;
    final task = _drainAllPages();
    _drainTask = task;
    return task.whenComplete(() {
      if (identical(_drainTask, task)) _drainTask = null;
    });
  }

  Future<void> _drainAllPages() async {
    final epoch = _drainEpoch;
    var stalls = 0;
    while (mounted && epoch == _drainEpoch && _hasMore && _page < _autoDrainPageCap) {
      final before = _videos.length;
      await _loadMore();
      if (!mounted || epoch != _drainEpoch || !_hasMore) return;
      // A page that adds nothing is not necessarily the end: profile listings
      // sometimes repeat a card across page boundaries. Only give up after
      // several consecutive empty pages, so a repeat cannot truncate the count.
      stalls = _videos.length == before ? stalls + 1 : 0;
      if (stalls >= 3) {
        if (mounted) setState(() => _hasMore = false);
        return;
      }
    }
    if (mounted && epoch == _drainEpoch && _page >= _autoDrainPageCap && _hasMore) {
      setState(() => _hasMore = false);
    }
  }

  /// Completes once every page has been loaded (or loading stopped), used
  /// before a bulk download so the selection covers the whole catalogue.
  Future<void> _ensureAllLoaded() => _drainAll();

  Future<void> _loadMore() {
    final inFlight = _loadMoreTask;
    if (inFlight != null) return inFlight;
    final task = _loadMoreOnce();
    _loadMoreTask = task;
    return task.whenComplete(() {
      if (identical(_loadMoreTask, task)) _loadMoreTask = null;
    });
  }

  Future<void> _loadMoreOnce() async {
    final listId = _profileListId;
    final source = widget.source;
    if (listId == null || source == null || _loadingMore || !_hasMore) return;
    final epoch = _drainEpoch;
    setState(() {
      _loadingMore = true;
      _loadMoreError = null;
      _refreshFailed = false;
    });
    try {
      final nextPage = _page + 1;
      final pages = await ref.read(
        getCustomListProvider(source: source, listId: listId, page: nextPage).future,
      );
      // A refresh reset the listing while this page was in flight: its cards
      // belong to the previous list and must not be appended.
      if (!mounted || epoch != _drainEpoch) return;
      final known = _videos.map((video) => video.url).toSet();
      final fresh = (pages?.list ?? const <MManga>[])
          .where((item) => item.link?.trim().isNotEmpty == true)
          .where((item) => !known.contains(item.link!.trim()))
          .map(
            (item) => MChapter(
              name: item.name,
              url: item.link,
              thumbnailUrl: item.imageUrl,
              duration: _durationFromDescription(item.description),
            ),
          )
          .toList(growable: false);
      setState(() {
        _page = nextPage;
        _extra.addAll(fresh);
        final announced = pages?.total;
        if (announced != null && announced > 0) _total = announced;
        // Follow the extension's own signal. A page that only repeats known
        // cards must not silently end the drain; the stall guard in [_drainAll]
        // stops a genuinely looping listing.
        _hasMore = pages?.hasNextPage ?? false;
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingMore = false;
        _loadMoreError = error;
      });
    }
  }

  String? _durationFromDescription(String? raw) {
    final text = raw?.trim();
    if (text == null || text.isEmpty) return null;
    final withoutLabel = text.replaceFirst(
      RegExp(r'^(?:duration|length|durée)\s*[:：]\s*', caseSensitive: false),
      '',
    );
    final clock = RegExp(r'\d{1,3}:\d{2}(?::\d{2})?').firstMatch(withoutLabel);
    if (clock != null) return clock.group(0);
    return withoutLabel;
  }

  /// Videos matching the length preset chosen in the filter sheet.
  ///
  /// The sheet's generic sections (years, genres, sort) have no meaning for a
  /// flat list of videos, so the length preset is carried by the "type" field
  /// and the sheet is shown without the others. A video whose duration cannot
  /// be parsed is kept: hiding it would look like a missing video rather than
  /// a filtered one.
  List<MChapter> _visible(List<MChapter> videos) {
    final query = _searchQuery.trim().toLowerCase();
    final matching = query.isEmpty
        ? videos
        : videos
              .where((video) => (video.name ?? '').toLowerCase().contains(query))
              .toList(growable: false);
    final minimumMinutes = int.tryParse(_filter.type);
    if (minimumMinutes == null) return matching;
    return matching
        .where((video) {
          final duration = _parseDuration(video.duration);
          return duration != null &&
              duration.inSeconds >= minimumMinutes * 60;
        })
        .toList(growable: false);
  }

  static Duration? _parseDuration(String? raw) {
    final text = raw
        ?.trim()
        .replaceFirst(
          RegExp(
            r'^(?:duration|length|durée)\s*[:：]\s*',
            caseSensitive: false,
          ),
          '',
        )
        .toLowerCase();
    if (text == null || text.isEmpty) return null;
    final clock = RegExp(
      r'(?<!\d)(\d{1,3}(?::\d{1,2}){1,2})(?!\d)',
    ).firstMatch(text);
    if (clock != null) {
      final parts = clock.group(1)!.split(':').map(int.tryParse).toList();
      if (parts.any((part) => part == null)) return null;
      if (parts.length == 2) {
        final minutes = parts[0]!;
        final seconds = parts[1]!;
        if (seconds > 59) return null;
        return Duration(minutes: minutes, seconds: seconds);
      }
      final hours = parts[0]!;
      final minutes = parts[1]!;
      final seconds = parts[2]!;
      if (minutes > 59 || seconds > 59) return null;
      return Duration(hours: hours, minutes: minutes, seconds: seconds);
    }

    int unit(String pattern) =>
        int.tryParse(RegExp(pattern).firstMatch(text)?.group(1) ?? '') ?? 0;
    final hours = unit(r'(\d+)\s*(?:h|hr|hrs|hours?)');
    final minutes = unit(r'(\d+)\s*(?:m|min|mins|minutes?)');
    final seconds = unit(r'(\d+)\s*(?:s|sec|secs|seconds?)');
    if (hours + minutes + seconds == 0) return null;
    return Duration(hours: hours, minutes: minutes, seconds: seconds);
  }

  /// Length presets carried by the sheet's "type" section: the values are the
  /// minimum minutes a video must run for, and `all` clears the filter.
  List<CatalogTypeOption> _typeOptions(AppLocalizations l10n) => [
    CatalogTypeOption(l10n.media_all_durations, 'all'),
    CatalogTypeOption('10 min +', '10'),
    CatalogTypeOption('20 min +', '20'),
    CatalogTypeOption('40 min +', '40'),
  ];

  Widget _buildFilterButton() {
    return AdaptiveOverlayMenuButton(
      menuWidth: 300,
      trigger: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Icon(
          Broken.slider_horizontal,
          size: 18,
          color: _filter.isDefault
              ? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.45)
              : Theme.of(context).colorScheme.primary,
        ),
      ),
      contentBuilder: (close) => CatalogFilterOverlay(
        initial: _filter,
        typeOptions: _typeOptions(context.l10n),
        sortOptions: const [],
        genreOptions: const [],
        showYearsSection: false,
        showRatingSection: false,
        showGenreSection: false,
        showSortSection: false,
        typeSectionLabel: context.l10n.media_duration,
        close: close,
        onChanged: (value) => setState(() => _filter = value),
        searchValue: _searchQuery,
        onSearchChanged: (value) => setState(() => _searchQuery = value),
      ),
    );
  }

  Future<void> _refreshVideos() async {
    final source = widget.source;
    final url = widget.profile.link?.trim();
    if (source == null || url == null || url.isEmpty || _refreshing) return;
    setState(() {
      _refreshing = true;
      _loadMoreError = null;
      _refreshFailed = false;
    });
    try {
      final details = await ref.refresh(
        getDetailProvider(url: url, source: source).future,
      );
      if (!mounted) return;
      setState(() {
        _refreshedDetails = details;
        _extra.clear();
        _page = 1;
        _total = null;
        _hasMore = true;
        _loadingMore = false;
        _selectedVideoUrls.clear();
        _refreshing = false;
        _refreshFailed = false;
        // Invalidate any drain/load started against the previous list, so it
        // cannot re-add stale cards after the refresh cleared [_extra].
        _drainEpoch++;
        _drainTask = null;
        _loadMoreTask = null;
      });
      unawaited(_drainAll());
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _refreshing = false;
        _refreshFailed = true;
        _loadMoreError = error;
      });
    }
  }

  void _toggleSelectionMode() {
    setState(() {
      _selecting = !_selecting;
      if (!_selecting) _selectedVideoUrls.clear();
    });
  }

  void _toggleVideoSelection(MChapter video) {
    final url = video.url?.trim();
    if (url == null || url.isEmpty) return;
    setState(() {
      if (!_selectedVideoUrls.add(url)) _selectedVideoUrls.remove(url);
    });
  }

  void _onVideoTap(MChapter video) {
    if (_selecting) {
      _toggleVideoSelection(video);
    } else {
      widget.onOpen(video);
    }
  }

  MManga _downloadItem(MChapter video) => MManga(
    name: _title(video),
    link: video.url,
    imageUrl: _thumbnail(video),
    description: video.duration,
    status: Status.unknown,
  );

  List<MManga> get _allDownloadItems =>
      _videos.map(_downloadItem).toList(growable: false);

  List<MManga> get _selectedDownloadItems => _videos
      .where((video) => _selectedVideoUrls.contains(video.url?.trim()))
      .map(_downloadItem)
      .toList(growable: false);

  void _downloadSelected() {
    final source = widget.source;
    final items = _selectedDownloadItems;
    if (source == null || items.isEmpty) return;
    CatalogBulkDownload.handleMenu(
      context,
      ref,
      source,
      items,
      CatalogBulkDownloadAction.downloadAll,
    );
  }

  /// Menu entry point: loads every remaining page first so "Tout télécharger"
  /// (and the count in its confirmation sheet) covers the whole catalogue
  /// instead of only the cards already on screen.
  Future<void> _handleMenuAction(CatalogBulkDownloadAction action) async {
    if (action == CatalogBulkDownloadAction.downloadAll) {
      await _ensureAllLoaded();
      if (!mounted) return;
    }
    if (!mounted) return;
    CatalogBulkDownload.handleMenu(
      context,
      ref,
      widget.source,
      _selectedDownloadItems.isNotEmpty
          ? _selectedDownloadItems
          : _allDownloadItems,
      action,
    );
  }

  @override
  Widget build(BuildContext context) {
    final videos = _videos;
    if (videos.isEmpty) return const _PeopleEmpty();
    final filtered = _visible(videos);
    final visible = filtered.length > _renderLimit
        ? filtered.sublist(0, _renderLimit)
        : filtered;
    final isFrench = Localizations.localeOf(context).languageCode == 'fr';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                _countLabel(context, videos.length),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            CatalogDownloadMenuButton(
              itemType: widget.source?.itemType,
              onSelected: (action) => unawaited(_handleMenuAction(action)),
              onRefresh: () => _refreshVideos(),
              onSelectMultiple: _toggleSelectionMode,
              selectionActive: _selecting,
              selectedCount: _selectedDownloadItems.length,
              onDownloadSelection: _downloadSelected,
            ),
            _buildFilterButton(),
          ],
        ),
        const SizedBox(height: 14),
        _buildItems(context, visible),
        if (filtered.length > _renderLimit) _buildShowMore(filtered.length),
        if (_hasMore || _loadMoreError != null) _buildFooter(context),
      ],
    );
  }

  /// "Afficher plus" bar: the tab is one scroll box, so the full list is only
  /// laid out on demand.
  Widget _buildShowMore(int total) {
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Center(
        child: OutlinedButton(
          onPressed: () => setState(() => _renderLimit += _renderStep),
          child: Text(
            context.l10n.media_show_more(total - _renderLimit),
          ),
        ),
      ),
    );
  }

  /// Header count. Shows the extension's announced total when it provides one
  /// (XVideos `nb_videos`), otherwise the number of cards loaded, with a `+`
  /// while more pages remain.
  String _countLabel(BuildContext context, int loaded) {
    final l10n = context.l10n;
    final total = _total;
    if (total != null && total > loaded) {
      return l10n.media_videos_loaded(
        loaded,
        total,
        _hasMore ? '…' : '',
      );
    }
    final count = total != null && total > 0 ? total : loaded;
    return '${l10n.media_videos_count(count)}${_hasMore ? '+' : ''}';
  }

  Widget _buildFooter(BuildContext context) {
    final isFrench = Localizations.localeOf(context).languageCode == 'fr';
    if (_loadMoreError != null) {
      return Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Center(
          child: TextButton.icon(
            onPressed: () {
              setState(() => _loadMoreError = null);
              if (_refreshFailed) {
                _refreshVideos();
              } else {
                _loadMore();
              }
            },
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: Text(context.l10n.media_load_failed_retry),
          ),
        ),
      );
    }
    return const Padding(
      padding: EdgeInsets.only(top: 18),
      child: Center(child: AppShimmerBlock(radius: AppUI.cardRadius)),
    );
  }

  Widget _buildItems(BuildContext context, List<MChapter> visible) {
    if (visible.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Center(
          child: Text(
            context.l10n.media_no_video_filter,
            style: TextStyle(color: Colors.white54, fontSize: 13),
          ),
        ),
      );
    }
    if (_filter.layout == CatalogLayout.list) {
      return Column(
        children: [
          for (final video in visible)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _onVideoTap(video),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(9),
                        child: SizedBox(
                          width: 116,
                          height: 66,
                          child: ContentImage(
                            url: _thumbnail(video),
                            radius: 9,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _title(video),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (_duration(video) != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                _duration(video)!,
                                style: const TextStyle(
                                  color: Colors.white54,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (_selecting) ...[
                        const SizedBox(width: 8),
                        _selectionBadge(video),
                      ],
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    }
    final deviceColumns = AppUI.mediaGridColumns(context);
    final columns = catalogDisplayColumns(
      deviceColumns: deviceColumns,
      layout: _filter.layout,
      columns: _filter.columns,
    );
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        childAspectRatio: 1.25,
        crossAxisSpacing: AppUI.mediaGridCrossAxisSpacing,
        mainAxisSpacing: 14,
      ),
      itemCount: visible.length,
      itemBuilder: (context, index) {
        final video = visible[index];
        return Stack(
          children: [
            Positioned.fill(
              child: LandscapeCard(
                item: _item(video),
                width: double.infinity,
                onTap: () => _onVideoTap(video),
              ),
            ),
            if (_selecting)
              Positioned(
                top: 5,
                right: 5,
                child: IgnorePointer(child: _selectionBadge(video)),
              ),
          ],
        );
      },
    );
  }

  Widget _selectionBadge(MChapter video) {
    final selected = _selectedVideoUrls.contains(video.url?.trim());
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: selected
            ? Theme.of(context).colorScheme.primary
            : Colors.black.withValues(alpha: .66),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white70, width: 1),
      ),
      child: Icon(
        selected ? Icons.check_rounded : Icons.add_rounded,
        size: 18,
        color: Colors.white,
      ),
    );
  }

  String _title(MChapter video) {
    final name = video.name?.trim();
    return name?.isNotEmpty == true ? name! : 'Video';
  }

  String? _duration(MChapter video) {
    final value = video.duration?.trim();
    return value?.isNotEmpty == true ? value : null;
  }

  ContentItem _item(MChapter video) => ContentItem(
    key: 'extension-video-${video.url ?? video.hashCode}',
    title: _title(video),
    posterUrl: _thumbnail(video),
    backdropUrl: _thumbnail(video),
    description: _duration(video),
  );

  String? _thumbnail(MChapter video) {
    for (final candidate in [video.thumbnailUrl, _details.imageUrl, widget.profile.imageUrl]) {
      final value = candidate?.trim();
      if (value?.isNotEmpty == true) return value;
    }
    return null;
  }
}

class _PersonHero extends StatelessWidget {
  final TmdbPersonDetails person;

  const _PersonHero({required this.person});

  @override
  Widget build(BuildContext context) {
    final image = person.profileUrl;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (image == null)
          const ColoredBox(color: Color(0xFF25252A))
        else
          ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: 26, sigmaY: 26),
            child: ExtendedImage.network(
              image,
              fit: BoxFit.cover,
              cache: true,
              loadStateChanged: (state) => state.extendedImageLoadState == LoadState.completed
                  ? null
                  : const AppShimmerBlock(radius: 0),
            ),
          ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x22000000), Color(0xF5000000)],
              stops: [0.05, 1],
            ),
          ),
        ),
        Positioned.fill(
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 62, 18, 18),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  _ActorAvatar(url: image),
                  const SizedBox(height: 12),
                  Text(
                    person.name,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      shadows: [Shadow(color: Colors.black54, blurRadius: 10)],
                    ),
                  ),
                  if (person.knownForDepartment?.isNotEmpty == true) ...[
                    const SizedBox(height: 7),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: .42),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                        child: Text(
                          person.knownForDepartment!,
                          style: const TextStyle(color: Colors.white, fontSize: 11),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PersonHeroButton extends StatelessWidget {
  final String tooltip;
  final VoidCallback onPressed;

  const _PersonHeroButton({required this.tooltip, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Material(
        color: Colors.black.withValues(alpha: .38),
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: IconButton(
          tooltip: tooltip,
          onPressed: onPressed,
          color: Colors.white,
          icon: const Icon(Broken.arrow_left_3, size: 21),
        ),
      ),
    );
  }
}

class _PersonTabsDelegate extends SliverPersistentHeaderDelegate {
  final TabController controller;
  final List<String> labels;

  const _PersonTabsDelegate({
    required this.controller,
    this.labels = const ['About', 'Movies', 'TV Shows'],
  });

  @override
  double get minExtent => 58;

  @override
  double get maxExtent => 58;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Material(
      color: Colors.black,
      elevation: overlapsContent ? 2 : 0,
      child: AnimatedBuilder(
        animation: controller,
        builder: (context, _) => Row(
          children: [
            for (var index = 0; index < labels.length; index++)
              _PersonTab(
                label: labels[index],
                selected: controller.index == index,
                onTap: () => controller.animateTo(index),
              ),
          ],
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _PersonTabsDelegate oldDelegate) =>
      oldDelegate.controller != controller || oldDelegate.labels != labels;
}

class _PersonTab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _PersonTab({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 5),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: selected ? const Color(0xFFFF8A00) : Colors.white70,
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
              const SizedBox(height: 9),
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: selected ? 30 : 0,
                height: 3,
                decoration: BoxDecoration(
                  color: const Color(0xFFFF8A00),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PersonAboutTab extends StatelessWidget {
  final TmdbPersonDetails person;

  const _PersonAboutTab({required this.person});

  @override
  Widget build(BuildContext context) {
    final images = person.profilePaths.isEmpty && person.profileUrl != null
        ? [person.profilePath!]
        : person.profilePaths;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _PeopleSectionTitle(title: context.l10n.tmdb_biography),
        const SizedBox(height: 10),
        _ExpandableBiography(text: person.biography),
        const SizedBox(height: 25),
        _PersonInfoGrid(person: person),
        const SizedBox(height: 25),
        if (images.isNotEmpty) ...[
          _PeopleSectionTitle(title: context.l10n.tmdb_images),
          const SizedBox(height: 10),
          SizedBox(
            height: 170,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: images.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, index) => _PersonImage(path: images[index]),
            ),
          ),
          const SizedBox(height: 25),
        ],
        _PeopleSectionTitle(title: context.l10n.tmdb_social_links),
        const SizedBox(height: 11),
        _PersonSocialLinks(person: person),
      ],
    );
  }
}

class _ExpandableBiography extends StatefulWidget {
  final String? text;

  const _ExpandableBiography({required this.text});

  @override
  State<_ExpandableBiography> createState() => _ExpandableBiographyState();
}

class _ExpandableBiographyState extends State<_ExpandableBiography> {
  bool expanded = false;

  @override
  Widget build(BuildContext context) {
    final text = widget.text?.trim();
    if (text == null || text.isEmpty) {
      return const Text(
        'Aucune biographie disponible.',
        style: TextStyle(color: Colors.white60, height: 1.5),
      );
    }
    final canExpand = text.length > 260;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          text,
          maxLines: expanded ? null : 5,
          overflow: expanded ? TextOverflow.visible : TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white70, fontSize: 12, height: 1.42),
        ),
        if (canExpand)
          GestureDetector(
            onTap: () => setState(() => expanded = !expanded),
            child: Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                expanded ? 'read less' : 'read more',
                style: const TextStyle(
                  color: Color(0xFFFF8A00),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _PersonInfoGrid extends StatelessWidget {
  final TmdbPersonDetails person;

  const _PersonInfoGrid({required this.person});

  @override
  Widget build(BuildContext context) {
    final cards = <_PersonInfoData>[
      _PersonInfoData(
        icon: Broken.cake,
        label: context.l10n.media_age,
        value: _age(person.birthday, person.deathday),
      ),
      _PersonInfoData(
        icon: Broken.calendar,
        label: context.l10n.media_born_on,
        value: _formatDate(context, person.birthday),
      ),
      _PersonInfoData(
        icon: Broken.location,
        label: context.l10n.media_from,
        value: person.placeOfBirth?.trim().isNotEmpty == true ? person.placeOfBirth! : '—',
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 650 ? 3 : 2;
        final width = (constraints.maxWidth - (columns - 1) * 10) / columns;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: cards
              .map(
                (card) => SizedBox(
                  width: width,
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 84),
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                      color: const Color(0xFF151515),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(card.icon, color: const Color(0xFFFF8A00), size: 16),
                            const SizedBox(width: 8),
                            Text(
                              card.label,
                              style: const TextStyle(color: Colors.white60, fontSize: 11),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          card.value,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            height: 1.25,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
              .toList(),
        );
      },
    );
  }
}

class _PersonInfoData {
  final IconData icon;
  final String label;
  final String value;

  const _PersonInfoData({required this.icon, required this.label, required this.value});
}

class _ActorAvatar extends StatelessWidget {
  final String? url;

  const _ActorAvatar({required this.url});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 112,
      height: 112,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withValues(alpha: .85), width: 3),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .35),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipOval(
        child: url == null
            ? const ColoredBox(
                color: Color(0xFF25252A),
                child: Icon(Broken.user, color: Colors.white54, size: 32),
              )
            : ExtendedImage.network(
                url!,
                fit: BoxFit.cover,
                cache: true,
                loadStateChanged: (state) => state.extendedImageLoadState == LoadState.completed
                    ? null
                    : const AppShimmerBlock(radius: 60),
              ),
      ),
    );
  }
}

class _PersonImage extends StatelessWidget {
  final String path;

  const _PersonImage({required this.path});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(9),
      child: SizedBox(
        width: 113,
        child: ExtendedImage.network(
          'https://image.tmdb.org/t/p/w300$path',
          fit: BoxFit.cover,
          cache: true,
          loadStateChanged: (state) => state.extendedImageLoadState == LoadState.completed
              ? null
              : const AppShimmerBlock(radius: 0),
        ),
      ),
    );
  }
}

class _PersonSocialLinks extends StatelessWidget {
  final TmdbPersonDetails person;

  const _PersonSocialLinks({required this.person});

  @override
  Widget build(BuildContext context) {
    final links = <_PersonSocialLink>[
      if (person.facebookId?.isNotEmpty == true)
        _PersonSocialLink(
          label: context.l10n.tmdb_facebook,
          icon: Broken.global,
          url: 'https://www.facebook.com/${person.facebookId}',
        ),
      if (person.instagramId?.isNotEmpty == true)
        _PersonSocialLink(
          label: context.l10n.tmdb_instagram,
          icon: Broken.instagram,
          url: 'https://www.instagram.com/${person.instagramId}',
        ),
      if (person.twitterId?.isNotEmpty == true)
        _PersonSocialLink(
          label: context.l10n.tmdb_x,
          icon: Broken.global,
          url: 'https://x.com/${person.twitterId}',
        ),
      if (person.imdbId?.isNotEmpty == true)
        _PersonSocialLink(
          label: context.l10n.tmdb_imdb,
          icon: Broken.video,
          url: 'https://www.imdb.com/name/${person.imdbId}',
        ),
      if (person.homepage?.isNotEmpty == true)
        _PersonSocialLink(
          label: context.l10n.tmdb_website,
          icon: Broken.link,
          url: person.homepage!,
        ),
    ];
    if (links.isEmpty) {
      return Text(
        context.l10n.tmdb_no_link,
        style: const TextStyle(color: Colors.white54),
      );
    }
    return Wrap(
      spacing: 9,
      runSpacing: 9,
      children: links
          .map(
            (link) => OutlinedButton.icon(
              onPressed: () => launchUrl(Uri.parse(link.url), mode: LaunchMode.externalApplication),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFFF8A00),
                side: const BorderSide(color: Color(0xFFFF8A00)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
              ),
              icon: Icon(link.icon, size: 16),
              label: Text(
                link.label,
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
              ),
            ),
          )
          .toList(),
    );
  }
}

class _PersonSocialLink {
  final String label;
  final IconData icon;
  final String url;

  const _PersonSocialLink({required this.label, required this.icon, required this.url});
}

class _PersonCreditsGrid extends StatelessWidget {
  final String title;
  final List<TmdbMedia> credits;
  final ValueChanged<TmdbMedia> onTap;

  const _PersonCreditsGrid({required this.title, required this.credits, required this.onTap});

  @override
  Widget build(BuildContext context) {
    if (credits.isEmpty) {
      return const _PeopleEmpty();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${credits.length} $title',
          style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 14),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: credits.length,
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 160,
            mainAxisExtent: 252,
            crossAxisSpacing: 12,
            mainAxisSpacing: 18,
          ),
          itemBuilder: (_, index) =>
              _PersonCreditCard(media: credits[index], onTap: () => onTap(credits[index])),
        ),
      ],
    );
  }
}

class _PersonCreditCard extends StatelessWidget {
  final TmdbMedia media;
  final VoidCallback onTap;

  const _PersonCreditCard({required this.media, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (media.bestCover != null)
                    ExtendedImage.network(
                      media.bestCover!,
                      fit: BoxFit.cover,
                      cache: true,
                      loadStateChanged: (state) =>
                          state.extendedImageLoadState == LoadState.completed
                          ? null
                          : const AppShimmerBlock(radius: 0),
                    )
                  else
                    const ColoredBox(
                      color: Color(0xFF25252A),
                      child: Icon(Broken.video, color: Colors.white54),
                    ),
                  if (media.voteAverage != null)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: const Color(0xFFFF8A00),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                          child: Text(
                            media.voteAverage!.toStringAsFixed(1),
                            style: const TextStyle(
                              color: Colors.black,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            media.displayTitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              height: 1.25,
            ),
          ),
        ],
      ),
    );
  }
}

String _formatDate(BuildContext context, String? raw) {
  final date = raw == null ? null : DateTime.tryParse(raw);
  if (date == null) return '—';
  return DateFormat.yMMMMd(
    Localizations.localeOf(context).toLanguageTag(),
  ).format(date);
}

String _age(String? birthday, String? deathday) {
  final born = birthday == null ? null : DateTime.tryParse(birthday);
  if (born == null) return '—';
  final end = deathday == null ? DateTime.now() : DateTime.tryParse(deathday) ?? DateTime.now();
  var age = end.year - born.year;
  if (end.month < born.month || (end.month == born.month && end.day < born.day)) {
    age--;
  }
  return age < 0 ? '—' : '$age';
}

class _CastCrewRow extends StatelessWidget {
  final String? imageUrl;
  final String name;
  final String subtitle;
  final VoidCallback onTap;

  const _CastCrewRow({
    required this.imageUrl,
    required this.name,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(vertical: 3),
      onTap: onTap,
      leading: _PersonAvatar(url: imageUrl),
      title: Text(
        name,
        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        subtitle.isEmpty ? '—' : subtitle,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: Colors.white54),
      ),
      trailing: const Icon(Broken.arrow_right_3, color: Colors.white38),
    );
  }
}

class _PersonAvatar extends StatelessWidget {
  final String? url;
  final bool large;

  const _PersonAvatar({required this.url, this.large = false});

  @override
  Widget build(BuildContext context) {
    final size = large ? 132.0 : 54.0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(large ? 16 : 12),
      child: SizedBox(
        width: size,
        height: large ? 176 : size,
        child: url == null
            ? const ColoredBox(
                color: Color(0xFF252532),
                child: Icon(Broken.user, color: Colors.white38),
              )
            : ExtendedImage.network(
                url!,
                fit: BoxFit.cover,
                cache: true,
                loadStateChanged: (state) {
                  if (state.extendedImageLoadState == LoadState.completed) {
                    return null;
                  }
                  return const AppShimmerBlock(radius: 0);
                },
              ),
      ),
    );
  }
}

class _PersonMeta extends StatelessWidget {
  final String label;
  final String value;

  const _PersonMeta({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 7),
      child: Text('$label • $value', style: const TextStyle(color: Colors.white60, fontSize: 12)),
    );
  }
}

class _PersonInfoLine extends StatelessWidget {
  final IconData icon;
  final String text;

  const _PersonInfoLine({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: Colors.white54, size: 17),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text, style: const TextStyle(color: Colors.white70)),
        ),
      ],
    );
  }
}

class _PersonTextCard extends StatelessWidget {
  final String text;

  const _PersonTextCard({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .05),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(text, style: const TextStyle(color: Colors.white70, height: 1.55)),
    );
  }
}

class _PeopleSectionTitle extends StatelessWidget {
  final String title;
  final int? count;

  const _PeopleSectionTitle({required this.title, this.count});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
          ),
        ),
        if (count != null) Text('$count', style: const TextStyle(color: Colors.white54)),
      ],
    );
  }
}

class _PeopleEmpty extends StatelessWidget {
  const _PeopleEmpty();

  @override
  Widget build(BuildContext context) {
    return Text(
      context.l10n.tmdb_no_info,
      style: const TextStyle(color: Colors.white54),
    );
  }
}

class _PeopleLoading extends StatelessWidget {
  const _PeopleLoading();

  @override
  Widget build(BuildContext context) {
    return AppShimmerScope(
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: 8,
        itemBuilder: (_, index) => const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: SizedBox(height: 66, child: AppShimmerBlock()),
        ),
      ),
    );
  }
}
