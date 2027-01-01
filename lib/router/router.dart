import 'dart:io'
    if (dart.library.js_interop) 'package:watchtower/utils/io_stub.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/models/settings.dart';
import 'package:watchtower/models/source.dart';
import 'package:watchtower/models/track.dart';
import 'package:watchtower/models/track_preference.dart';
import 'package:watchtower/models/track_search.dart';
import 'package:watchtower/modules/anti_bot/cloudflare_challenge_screen.dart';
import 'package:watchtower/modules/auth/auth_callback_screen.dart';
import 'package:watchtower/modules/anime/anime_player_view.dart';
import 'package:watchtower/modules/anime/anime_discovery_screen.dart';
import 'package:watchtower/modules/anime/anime_directory_screen.dart';
import 'package:watchtower/modules/manga/manga_discovery_screen.dart';
import 'package:watchtower/modules/browse/extension/edit_code.dart';
import 'package:watchtower/modules/browse/extension/extension_detail.dart';
import 'package:watchtower/modules/browse/extension/widgets/create_extension.dart';
import 'package:watchtower/modules/calendar/calendar_screen.dart';
import 'package:watchtower/modules/calendar/schedule_screen.dart';
import 'package:watchtower/modules/manga/detail/widgets/migrate_screen.dart';
import 'package:watchtower/modules/mass_migration/mass_migration_source_selection_screen.dart';
import 'package:watchtower/modules/manga/detail/widgets/recommendation_screen.dart';
import 'package:watchtower/modules/manga/detail/widgets/watch_order_screen.dart';
import 'package:watchtower/modules/more/data_and_storage/create_backup.dart';
import 'package:watchtower/modules/more/data_and_storage/data_and_storage.dart';
import 'package:watchtower/modules/more/data_and_storage/auto_backup_settings_screen.dart';
import 'package:watchtower/modules/more/data_and_storage/restore_progress_screen.dart';
import 'package:watchtower/modules/more/download_queue/download_queue_screen.dart';
import 'package:watchtower/modules/more/settings/appearance/custom_navigation_settings.dart';
import 'package:watchtower/modules/more/settings/browse/source_repositories.dart';
import 'package:watchtower/modules/more/settings/player/custom_button_screen.dart';
import 'package:watchtower/modules/more/settings/player/player_advanced_screen.dart';
import 'package:watchtower/modules/more/settings/player/player_audio_screen.dart';
import 'package:watchtower/modules/more/settings/player/player_decoder_screen.dart';
import 'package:watchtower/modules/more/settings/player/player_overview_screen.dart';
import 'package:watchtower/modules/more/settings/player/player_gesture_screen.dart';
import 'package:watchtower/modules/more/settings/player/player_subtitle_screen.dart';
import 'package:watchtower/modules/more/settings/player/player_script_editor_screen.dart';
import 'package:watchtower/modules/more/settings/player/player_torrent_screen.dart';
import 'package:watchtower/modules/more/settings/reader/providers/reader_state_provider.dart';
import 'package:watchtower/modules/more/statistics/statistics_screen.dart';
import 'package:watchtower/modules/novel/novel_reader_view.dart';
import 'package:watchtower/modules/telegram/telegram_screen.dart';
import 'package:watchtower/modules/tracker_library/tracker_library_screen.dart';
import 'package:watchtower/modules/updates/updates_screen.dart';
import 'package:watchtower/modules/updates/notifications_screen.dart';
import 'package:watchtower/modules/more/categories/categories_screen.dart';
import 'package:watchtower/modules/more/settings/downloads/downloads_screen.dart';
import 'package:watchtower/modules/more/settings/downloads/local_source_import_page.dart';
import 'package:watchtower/modules/more/settings/downloads/smart_library_screen.dart';
import 'package:watchtower/modules/more/settings/player/player_screen.dart';
import 'package:watchtower/modules/more/settings/sync/sync.dart';
import 'package:watchtower/modules/more/settings/track/track.dart';
import 'package:watchtower/modules/more/settings/track/manage_trackers/manage_trackers.dart';
import 'package:watchtower/modules/more/settings/track/manage_trackers/tracking_detail.dart';
import 'package:watchtower/modules/webview/webview.dart';
import 'package:watchtower/modules/browse/browse_screen.dart';
import 'package:watchtower/modules/browse/marketplace_screen.dart';
import 'package:watchtower/modules/browse/extension/extension_lang.dart';
import 'package:watchtower/modules/browse/extension_diagnostic_screen.dart';
import 'package:watchtower/modules/browse/global_search/global_search_screen.dart';
import 'package:watchtower/modules/browse/global_search/anime_episode_source_search_screen.dart';
import 'package:watchtower/modules/main_view/main_screen.dart';
import 'package:watchtower/modules/dev/component_gallery_screen.dart';
import 'package:watchtower/modules/history/history_screen.dart';
import 'package:watchtower/modules/library/main_library_screen.dart';
import 'package:watchtower/modules/library/migration_import_screen.dart';
import 'package:watchtower/modules/home/anilist_detail_screen.dart';
import 'package:watchtower/modules/home/services/anilist_discovery_service.dart';
import 'package:watchtower/modules/novel/novel_discovery_screen.dart';
import 'package:watchtower/modules/music/music_discovery_screen.dart';
import 'package:watchtower/modules/music/pages/search/music_search_screen.dart';
import 'package:watchtower/modules/game/game_discovery_screen.dart';
import 'package:watchtower/modules/short/short_home_screen.dart';
import 'package:watchtower/modules/short/short_library_screen.dart';
import 'package:watchtower/modules/short/short_reel_page.dart';
import 'package:watchtower/modules/plugin/nfile/ui/screens/home_screen.dart'
    as nfile_home;
import 'package:watchtower/modules/home/services/tmdb_discovery_service.dart';
import 'package:watchtower/modules/home/widgets/tmdb_cards.dart';
import 'package:watchtower/modules/media/media_hub_screen.dart';
import 'package:watchtower/modules/media/media_home_widgets.dart';
import 'package:watchtower/modules/search/tmdb_search_screen.dart';
import 'package:watchtower/modules/media/media_instant_player_screen.dart';
import 'package:watchtower/modules/media/media_stream_requests.dart';
import 'package:watchtower/modules/home/services/media_stream_matching.dart';
import 'package:watchtower/modules/media/tmdb_media_detail_screen.dart';
import 'package:watchtower/modules/media/tmdb_people_screen.dart';
import 'package:watchtower/modules/live_tv/screens/live_tv_screen.dart';
import 'package:watchtower/modules/home/widgets/watchtower_search_screen.dart';
import 'package:watchtower/modules/manga/detail/manga_detail_main.dart';
import 'package:watchtower/modules/manga/home/manga_home_screen.dart';
import 'package:watchtower/modules/novel/home/novel_home_screen.dart';
import 'package:watchtower/modules/reel/reel_host_screen.dart';
import 'package:watchtower/modules/watch/reel/creator_profile_screen.dart';
import 'package:watchtower/modules/watch/home/watch_extension_home_screen.dart';
import 'package:watchtower/modules/manga/reader/reader_view.dart';
import 'package:watchtower/modules/more/about/about_screen.dart';
import 'package:watchtower/modules/more/about/log_viewer_screen.dart';
import 'package:watchtower/modules/more/settings/appearance/app_language_screen.dart';
import 'package:watchtower/modules/more/settings/appearance/appearance_screen.dart';
import 'package:watchtower/modules/profile/change_password_screen.dart';
import 'package:watchtower/modules/profile/profile_screen.dart';
import 'package:watchtower/modules/more/settings/appearance/ui_settings_screen.dart';
import 'package:watchtower/modules/more/settings/browse/browse_screen.dart';
import 'package:watchtower/modules/more/settings/general/general_screen.dart';
import 'package:watchtower/modules/more/settings/general/recommendations_screen.dart';
import 'package:watchtower/modules/more/settings/general/extension_cookie_manager_screen.dart';
import 'package:watchtower/modules/more/settings/library/library_settings_screen.dart';
import 'package:watchtower/modules/more/settings/reader/reader_screen.dart';
import 'package:watchtower/modules/more/settings/settings_screen.dart';
import 'package:watchtower/modules/more/settings/settings_subpage_route.dart';
import 'package:watchtower/modules/more/settings/security/security_screen.dart';
import 'package:watchtower/modules/more/settings/advanced/advanced_screen.dart';
import 'package:watchtower/modules/onboarding/onboarding_screen.dart';
import 'package:watchtower/modules/onboarding/onboarding_state.dart';
import 'package:watchtower/modules/transfer/transfer_screen.dart';
import 'package:watchtower/modules/browse/local_how_to_screen.dart';
import 'package:watchtower/modules/search/watchtower_discover_screen.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:flutter/cupertino.dart';
import 'package:watchtower/remote/remote_mode_screen.dart';
import 'package:watchtower/remote/remote_setup_screen.dart';
import 'package:watchtower/modules/more/settings/tv/remote_controls_screen.dart';
import 'package:watchtower/services/diagnostics/diagnostics_service.dart';
import 'package:watchtower/services/session_restore.dart';
part 'router.g.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
@riverpod
GoRouter router(Ref ref) {
  final router = RouterNotifier();
  // The navigation order is read, never watched: a restore imports a settings
  // blob and invalidates `navigationOrderStateProvider` in the middle of the
  // run. Watching it here rebuilt the GoRouter, which rebuilt the whole stack
  // from `initialLocation` and closed the restore page while its job was still
  // writing the library. The dock reads the order itself, so only the fallback
  // destination needs it — resolved at call time, when it is still current.
  String mainLocation() {
    final hiddenItems = ref.read(hideItemsStateProvider);
    return ref
        .read(navigationOrderStateProvider)
        .where((e) => !hiddenItems.contains(e))
        .first;
  }

  // Redirect to onboarding on first launch (marker file absent).
  // needsOnboarding is set in main() before runApp() and imported from
  // onboarding_state.dart which is already imported in this file.
  // The tab the user was on when the OS killed the app: starting there keeps
  // the restored page's Back gesture on the tab they actually left.
  final lastTab = needsOnboarding ? null : SessionRestore.instance.pendingTab;
  final destination = needsOnboarding
      ? '/onboarding'
      : (lastTab ?? mainLocation());

  return GoRouter(
    observers: [],
    initialLocation: destination,
    debugLogDiagnostics: kDebugMode,
    refreshListenable: router,
    routes: [...router._routes],
    navigatorKey: navigatorKey,
    onException: (context, state, router) => router.go(mainLocation()),
    redirect: (context, state) {
      if (state.matchedLocation == '/more') return '/settings';
      return null;
    },
  );
}

@riverpod
class RouterCurrentLocationState extends _$RouterCurrentLocationState {
  bool _didSubscribe = false;
  GoRouter? _listenedRouter;
  @override
  String? build() {
    ref.keepAlive();
    // Delay listener‐registration until after the first frame.
    if (!_didSubscribe) {
      _didSubscribe = true;
      // Schedule the registration to run after the first build/frame:
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _listener();
        // Re-seed once the router has definitely resolved its first location:
        // the delegate may still have been empty during this first build.
        final location = _currentLocation();
        if (location != null && location != state) state = location;
      });
    }
    // Seed the state with the location the router already resolved from
    // `initialLocation`. Returning null here left the dock without any
    // highlighted item on the very first frame (Hub stayed uncoloured at
    // launch), because the delegate listener only fires on later navigations.
    return _currentLocation();
  }

  String? _currentLocation() {
    try {
      final router = ref.read(routerProvider);
      final matches = router.routerDelegate.currentConfiguration;
      if (matches.isEmpty) return null;
      final RouteMatch lastMatch = matches.last;
      final RouteMatchList matchList = lastMatch is ImperativeRouteMatch
          ? lastMatch.matches
          : matches;
      return matchList.uri.toString();
    } catch (_) {
      return null;
    }
  }

  void _listener() {
    final router = ref.read(routerProvider);
    if (identical(_listenedRouter, router)) return;
    _listenedRouter = router;
    router.routerDelegate.addListener(() {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // go_router 17.x: ImperativeRouteMatch (created by context.push) does
        // not implement _getsLastRouteFromMatches — throws UnimplementedError
        // when the router tries to serialize route info after navigation.
        final location = _currentLocation();
        if (location != null) {
          state = location;
          SessionRestore.instance.observeBaseLocation(
            location,
            isBaseLayer: _isBaseLayer(router),
          );
          // Breadcrumb for the diagnostics report: a native abort leaves no
          // Dart stack, so the last route is often the only clue to the screen
          // that was open when the process died.
          DiagnosticsService.instance.markRoute(location);
        }
      });
    });
  }

  void refresh() {
    _listener();
  }

  /// True when the router sits on a plain destination: no page has been pushed
  /// on top, so the location is the tab a restored screen belongs over.
  bool _isBaseLayer(GoRouter router) {
    try {
      return router.routerDelegate.currentConfiguration.matches.length <= 1;
    } catch (_) {
      return true;
    }
  }
}

class RouterNotifier extends ChangeNotifier {
  List<RouteBase> get _routes => [
    ShellRoute(
      builder: (context, state, child) => MainScreen(child: child),
      routes: [
        _genericRoute(name: "Library", child: const MainLibraryScreen()),
        _genericRoute(
          name: "authCallback",
          path: "/auth/callback",
          child: const AuthCallbackScreen(),
        ),
        _genericRoute(
          name: "componentGallery",
          path: "/componentGallery",
          child: const ComponentGalleryScreen(),
        ),
        _genericRoute(
          name: "MangaLibrary",
          child: const MangaDiscoveryScreen(),
        ),
        _genericRoute(
          name: "AnimeLibrary",
          child: const AnimeDiscoveryScreen(),
        ),
        _genericRoute(
          name: "MoviesLibrary",
          child: const MediaHomeScreen(kind: MediaHubKind.movies),
        ),
        _genericRoute(
          name: "SeriesLibrary",
          child: const MediaHomeScreen(kind: MediaHubKind.series),
        ),
        _genericRoute(
          name: "NovelLibrary",
          child: const NovelDiscoveryScreen(),
        ),
        _genericRoute(
          name: "MusicLibrary",
          child: const MusicDiscoveryScreen(),
        ),
        _genericRoute(name: "MusicSearch", child: const MusicSearchScreen()),
        _genericRoute(
          name: "MusicLibraryPage",
          child: const MusicDiscoveryScreen(initialRoute: 'library'),
        ),
        // Watchtower → Réglages → Music Hub: opens the music module straight on
        // its own settings page (same page as the gear icon inside the hub)
        // instead of dropping the user on the hub home.
        _genericRoute(
          name: "MusicHubSettings",
          child: const MusicDiscoveryScreen(initialRoute: 'settings'),
        ),
        _genericRoute(name: "GameLibrary", child: const GameDiscoveryScreen()),
        _genericRoute(name: "ShortLibrary", child: const ShortLibraryScreen()),
        // Page plugin dédiée supprimée : les extensions vivent dans le
        // Marketplace (onglet Music pour metadata/audio-source, onglet
        // Outils pour les outils natifs File Manager / Local Indexer).
        _genericRoute(
          name: "nfileHome",
          child: nfile_home.HomeScreen(toggleTheme: () {}),
        ),
        // Accueil was removed; keep the old deep links working by landing on
        // the cross-type library instead of resurrecting the page.
        GoRoute(
          path: '/WatchtowerHome',
          redirect: (_, _) => '/Library',
        ),
        _genericRoute<String?>(
          name: "trackerLibrary",
          allowNullExtra:
              true, // opened from the dock / home header without extra
          builder: (id) => TrackerLibraryScreen(presetInput: id),
        ),
        _genericRoute(name: "history", child: const HistoryScreen()),
        _genericRoute(name: "updates", child: const UpdatesScreen()),
        _genericRoute(
          name: "notifications",
          child: const NotificationsScreen(),
        ),
        // Full-screen Cloudflare resolver opened by the "Battre le challenge"
        // notification action. It takes the refused URL as `extra` so it works
        // for a media CDN too, where no extension home would show the panel.
        _genericRoute<(String, int?)>(
          name: "cloudflareChallenge",
          builder: (data) => CloudflareChallengeScreen(
            url: data.$1,
            sourceId: data.$2,
          ),
        ),
        _genericRoute(name: "browse", child: const BrowseScreen()),
        _genericRoute<ItemType?>(
          name: "marketplace",
          allowNullExtra: true,
          builder: (itemType) =>
              MarketplaceScreen(initialItemType: itemType),
        ),
        _genericRoute(
          name: "marketplacePlugins",
          path: "/marketplace/plugins",
          child: const MarketplaceScreen(
            initialSection: MarketplaceSection.plugins,
          ),
        ),
        _genericRoute(
          name: "marketplaceSearch",
          path: "/marketplace/search",
          child: const MarketplaceScreen(
            initialSection: MarketplaceSection.search,
          ),
        ),
        _genericRoute(
          name: "downloadQueue",
          child: const DownloadQueueScreen(),
        ),
        _genericRoute(name: "discover", child: const WatchtowerDiscoverScreen()),
        // Inside the shell so the floating dock is present: the page had no
        // way back when it lived at the top level.
        _genericRoute(name: "schedule", child: const ScheduleScreen()),
        _genericRoute(name: "liveTv", child: const LiveTvScreen()),
        // Telegram channels as a source: the same local server that streams
        // torrents proxies the account's files, so playback and download reuse
        // the existing player and downloader untouched.
        _genericRoute(name: "telegram", child: const TelegramScreen()),
      ],
    ),
    _genericRoute<(Source?, bool)>(
      name: "mangaHome",
      builder: (id) {
        final source = id.$1!;
        // A video extension (itemType 1) belongs on the watch home even when it
        // declares no `uiLayout`: `providesHome` is false for those, and the
        // old fallback sent them to `MangaHomeScreen`, which renders a manga
        // listing — the "extension home" button looked dead because it landed
        // on an empty screen. `WatchExtensionHomeScreen` renders the built-in
        // watch layout for exactly that case.
        if (source.itemType == ItemType.anime) {
          return WatchExtensionHomeScreen(source: source);
        }
        // A short-drama extension owns its own home: sending it here used to
        // land on the manga listing (or the watch home when it declares a
        // layout), which rendered the wrong catalogue for vertical shorts.
        if (source.itemType == ItemType.short) {
          return ShortHomeScreen(source: source);
        }
        return source.providesHome
            ? WatchExtensionHomeScreen(source: source)
            : MangaHomeScreen(source: source, isLatest: id.$2);
      },
    ),
    _genericRoute<Source>(
      name: "shortHome",
      builder: (source) => ShortHomeScreen(source: source),
    ),
    _genericRoute<Source>(
      name: "watchExtensionHome",
      // The extension decides: a source declaring "renderer": "reel" opens the
      // vertical shell, the others keep their section-based home.
      builder: (source) => ReelHostScreen(
        source: source,
        listId: '',
        fallback: WatchExtensionHomeScreen(source: source),
      ),
    ),
    // All works of one author/designer inside one extension. Opens the same
    // catalogue page as the extension's "Tout" tab, pre-filtered with the name,
    // so the user gets the usual filters/sort instead of a bare search screen.
    _genericRoute<(Source, String)>(
      name: "extensionPersonWorks",
      builder: (data) => TmdbMoviesListScreen.extension(
        title: data.$2,
        source: data.$1,
        sectionId: 'latest',
        initialSearchQuery: data.$2,
      ),
    ),
    _genericRoute<ItemType>(
      name: "localWatchHome",
      builder: (itemType) =>
          WatchExtensionHomeScreen.localLibrary(itemType: itemType),
    ),
    _genericRoute<Map<String, dynamic>>(
      name: "reel",
      builder: (data) => ReelHostScreen(
        source: data['source'] as Source,
        listId: data['listId'] as String,
        startGifId: data['startGifId'] as String?,
      ),
    ),
    _genericRoute<Map<String, dynamic>>(
      name: "creatorProfile",
      builder: (data) => CreatorProfileScreen(
        source: data['source'] as Source,
        creator: data['creator'] as String,
        creatorAvatar: (data['creatorAvatar'] ?? '') as String,
        verified: (data['verified'] ?? false) as bool,
        followers: (data['followers'] ?? 0) as int,
        bio: (data['bio'] ?? '') as String,
      ),
    ),
    _genericRoute<(Source?, bool)>(
      name: "novelHome",
      builder: (id) {
        final source = id.$1!;
        return source.providesHome
            ? WatchExtensionHomeScreen(source: source)
            : NovelHomeScreen(source: source, isLatest: id.$2);
      },
    ),
    GoRoute(
      path: "/manga-reader/detail",
      name: "mangaReaderDetail",
      builder: (context, state) {
        final extra = state.extra;
        if (extra is MangaDetailArgs) {
          return MangaReaderDetail(
            mangaId: extra.mangaId,
            resumeChapterId: extra.resumeChapterId,
            resumePosition: extra.resumePosition,
          );
        }
        if (extra is int) return MangaReaderDetail(mangaId: extra);
        return const SizedBox.shrink();
      },
    ),
    _genericRoute<int>(
      name: "shortReel",
      path: "/short/reel",
      builder: (mangaId) => ShortReelPage(mangaId: mangaId),
    ),
    _genericRoute<(Source, String)>(
      name: "shortSearch",
      path: "/short/search",
      builder: (data) => ShortHomeScreen(
        source: data.$1,
        initialSearchQuery: data.$2,
      ),
    ),
    _genericRoute<int>(
      name: "mangaReaderView",
      builder: (id) => MangaReaderView(chapterId: id),
    ),
    _genericRoute<int>(
      name: "animePlayerView",
      builder: (id) => AnimePlayerView(episodeId: id),
    ),
    // Direct playback of a hub item: the route *is* the player, and the
    // extension search runs behind the artwork while it opens.
    _genericRoute<(AnilistMedia, AniZipEpisode)>(
      name: "animeInstantPlayer",
      builder: (request) => MediaInstantPlayerScreen(
        request: animeEpisodeRequest(media: request.$1, episode: request.$2),
      ),
    ),
    _genericRoute<MediaStreamRequest>(
      name: "mediaInstantPlayer",
      builder: (request) => MediaInstantPlayerScreen(request: request),
    ),
    _genericRoute<int>(
      name: "novelReaderView",
      builder: (id) => NovelReaderView(chapterId: id),
    ),
    _genericRoute<ItemType>(
      name: "ExtensionLang",
      builder: (itemType) => ExtensionsLang(itemType: itemType),
    ),
    _genericRoute(name: "profile", child: const ProfileScreen()),
    _genericRoute(
      name: "changePassword",
      path: "/account/password",
      child: const ChangePasswordScreen(),
    ),
    _genericRoute(name: "settings", child: const SettingsScreen()),
    _genericRoute(name: "appearance", child: const AppearanceScreen()),
    _genericRoute(name: "appLanguage", child: const AppLanguageScreen()),
    _genericRoute(
      name: "librarySettings",
      child: const LibrarySettingsScreen(),
    ),
    _genericRoute(name: "uiSettings", child: const UiSettingsScreen()),
    _genericRoute<Source>(
      name: "extension_detail",
      builder: (source) => ExtensionDetail(source: source),
    ),
    _genericRoute<ItemType>(
      name: "extensionDiagnostic",
      builder: (itemType) => ExtensionDiagnosticScreen(itemType: itemType),
    ),
    _genericRoute<(String?, ItemType)?>(
      name: "globalSearch",
      allowNullExtra: true, // opened without extra from the home search bar
      builder: (data) => GlobalSearchScreen(
        search: data?.$1,
        itemType: data?.$2 ?? ItemType.manga,
      ),
    ),
    _genericRoute<(AnilistMedia, AniZipEpisode)>(
      name: "animeEpisodeSources",
      builder: (data) => AnimeEpisodeSourceSearchScreen(
        media: data.$1,
        episode: data.$2,
      ),
    ),
    _genericRoute<AnilistMedia>(
      name: "anilistDetail",
      builder: (media) => AnilistDetailScreen(media: media),
    ),
    _genericRoute<(AnilistBrowseFilter, String)>(
      name: "anilistBrowse",
      builder: (data) => TmdbMoviesListScreen.anilist(
        title: data.$2,
        filter: data.$1,
      ),
    ),
    _genericRoute<AnimeDirectoryKind>(
      name: "animeDirectory",
      builder: (kind) => AnimeDirectoryScreen(kind: kind),
    ),
    _genericRoute(name: "about", child: const AboutScreen()),
    _genericRoute(name: "logViewer", child: const LogViewerScreen()),
    _genericRoute(name: "track", child: const TrackScreen()),
    _genericRoute(name: "sync", child: const SyncScreen()),
    _genericRoute<Map<String, dynamic>>(
      name: "mangawebview",
      builder: (data) => MangaWebView(
        url: data["url"]!,
        title: data['title']!,
        sourceId: int.tryParse(data['sourceId']?.toString() ?? ''),
        initialFraction: (data['initialFraction'] as double?) ?? 1.0,
        initialHeaders: data['initialHeaders'] is Map
            ? (data['initialHeaders'] as Map).map(
                (key, value) => MapEntry(key.toString(), value.toString()),
              )
            : const {},
        userAgent: data['userAgent']?.toString(),
        runWebViewMode: data['runWebViewMode'] == true,
        waitForNavigation: data['waitForNavigation'] != false,
        captureSession: data['captureSession'] != false,
      ),
    ),
    _genericRoute<(bool, int)>(
      name: "categories",
      builder: (data) => CategoriesScreen(data: data),
    ),
    _genericRoute(name: "statistics", child: const StatisticsScreen()),
    _genericRoute(name: "general", child: const GeneralScreen()),
    _genericRoute(
      name: "recommendations",
      child: const RecommendationsScreen(),
    ),
    _genericRoute(
      name: "extension-cookies",
      child: const ExtensionCookieManagerScreen(),
    ),
    _genericRoute(name: "readerMode", child: const ReaderScreen()),
    _genericRoute(name: "browseS", child: const BrowseSScreen()),
    _genericRoute<ItemType>(
      name: "SourceRepositories",
      builder: (itemType) => SourceRepositories(itemType: itemType),
    ),
    _genericRoute(name: "downloads", child: const DownloadsScreen()),
    _genericRoute(name: "dataAndStorage", child: const DataAndStorage()),
    _genericRoute(
      name: "autoBackup",
      child: const AutoBackupSettingsScreen(),
    ),
    _genericRoute(
      name: "restoreProgress",
      child: const RestoreProgressScreen(),
    ),
    _genericRoute(name: "security", child: const SecurityScreen()),
    _genericRoute(name: "advanced", child: const AdvancedScreen()),
    _genericRoute(name: "manageTrackers", child: const ManageTrackersScreen()),
    _genericRoute<TrackPreference>(
      name: "trackingDetail",
      builder: (trackerPref) => TrackingDetail(trackerPref: trackerPref),
    ),
    _genericRoute(name: "playerOverview", child: const PlayerOverviewScreen()),
    _genericRoute(name: "playerMode", child: const PlayerScreen()),
    _genericRoute<int>(
      name: "codeEditor",
      builder: (sourceId) => CodeEditorPage(sourceId: sourceId),
    ),
    _genericRoute(name: "createExtension", child: const CreateExtension()),
    _genericRoute(name: "createBackup", child: const CreateBackup()),
    _genericRoute(
      name: "customNavigationSettings",
      child: const CustomNavigationSettings(),
    ),
    _genericRoute(
      name: "customButtonScreen",
      child: const CustomButtonScreen(),
    ),
    _genericRoute(
      name: "playerDecoderScreen",
      child: const PlayerDecoderScreen(),
    ),
    _genericRoute(name: "playerAudioScreen", child: const PlayerAudioScreen()),
    _genericRoute(
      name: "playerAdvancedScreen",
      child: const PlayerAdvancedScreen(),
    ),
    _genericRoute(
      name: "playerGestureScreen",
      child: const PlayerGestureScreen(),
    ),
    _genericRoute(
      name: "playerSubtitleScreen",
      child: const PlayerSubtitleScreen(),
    ),
    _genericRoute(
      name: "playerScriptEditor",
      child: const PlayerScriptEditorScreen(),
    ),
    _genericRoute(
      name: "playerTorrentScreen",
      child: const PlayerTorrentScreen(),
    ),
    _genericRoute<ItemType?>(
      name: "calendarScreen",
      allowNullExtra: true, // opened without extra from the More menu
      builder: (itemType) => CalendarScreen(itemType: itemType),
    ),
    _genericRoute<Manga>(
      name: "migrate",
      builder: (manga) => MigrationScreen(manga: manga),
    ),
    _genericRoute<Manga>(
      name: "massMigration",
      builder: (manga) =>
          MassMigrationSourceSelectionScreen(initialManga: manga),
    ),
    _genericRoute<(Manga, TrackSearch)>(
      name: "migrate/tracker",
      builder: (data) => MigrationScreen(manga: data.$1, trackSearch: data.$2),
    ),
    _genericRoute<(String, ItemType, AlgorithmWeights)>(
      name: "recommendationDetail",
      builder: (data) => RecommendationScreen(
        name: data.$1,
        itemType: data.$2,
        algorithmWeights: data.$3,
      ),
    ),
    _genericRoute<(String, Track?)>(
      name: "watchOrder",
      builder: (data) => WatchOrderScreen(name: data.$1, track: data.$2),
    ),
    _genericRoute(name: "onboarding", child: const OnboardingScreen()),
    _genericRoute(
      name: "migrationImport",
      child: const MigrationImportScreen(),
    ),
    _genericRoute<ItemType?>(
      name: "localSources",
      allowNullExtra: true, // opened from Settings without an ItemType
      builder: (itemType) =>
          LocalBrowserPage(itemType: itemType ?? ItemType.manga),
    ),
    _genericRoute<ItemType?>(
      name: "smartLibrary",
      allowNullExtra: true, // opened from the marketplace without a pinned type
      builder: (itemType) => SmartLibraryScreen(itemType: itemType),
    ),
    _genericRoute(
      name: "watchtowerSearch",
      child: const WatchtowerSearchScreen(),
    ),
    _genericRoute<FlixSearchPayload?>(
      name: "flixSearch",
      allowNullExtra: true,
      builder: (payload) => TmdbSearchScreen(
        initialQuery: payload?.initialQuery,
        hub: payload?.hub,
      ),
    ),
    GoRoute(
      name: "flixMediaDetail",
      path: "/flixMediaDetail",
      pageBuilder: (context, state) {
        final extra = state.extra;
        final request = extra is TmdbMediaDetailRoute
            ? extra
            : TmdbMediaDetailRoute(
                media: extra as TmdbMedia,
                heroTag: tmdbHeroTag(extra),
              );
        return CustomTransitionPage<void>(
          key: state.pageKey,
          transitionDuration: const Duration(milliseconds: 380),
          reverseTransitionDuration: const Duration(milliseconds: 300),
          child: TmdbMediaDetailScreen(
            media: request.media,
            heroTag: request.heroTag,
          ),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            final curved = CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeInCubic,
            );
            return FadeTransition(
              opacity: curved,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, .035),
                  end: Offset.zero,
                ).animate(curved),
                child: child,
              ),
            );
          },
        );
      },
    ),
    _genericRoute<TmdbMedia>(
      name: "flixCastCrew",
      builder: (media) => TmdbCastCrewScreen(media: media),
    ),
    _genericRoute<List<String>>(
      name: "flixWallpapers",
      builder: (paths) => TmdbWallpaperGalleryScreen(paths: paths),
    ),
    _genericRoute<TmdbPersonRef>(
      name: "flixPerson",
      builder: (person) => TmdbPersonScreen(person: person),
    ),
    _genericRoute(name: "transfer", child: const TransferScreen()),
    _genericRoute<ItemType>(
      name: "localHowTo",
      builder: (itemType) => LocalHowToScreen(itemType: itemType),
    ),
    _genericRoute(name: "remoteMode", child: const RemoteModeScreen()),
    _genericRoute(name: "remoteSetup", child: const RemoteSetupScreen()),
    _genericRoute(
      name: "remoteControls",
      child: const RemoteControlsScreen(),
    ),
  ];

  GoRoute _genericRoute<T>({
    String? name,
    String? path,
    Widget Function(T extra)? builder,
    Widget? child,
    // Routes whose type T is nullable and which are legitimately opened
    // WITHOUT extra (e.g. dock tabs like /Library, /trackerLibrary,
    // /globalSearch, /calendarScreen) must receive `null` so their builders
    // run with their default state. Without this, the null guard below
    // returns SizedBox.shrink() and the tab renders as a black/empty page.
    bool allowNullExtra = false,
  }) {
    const instantNavigationRoutes = {
      'Library',
      'MangaLibrary',
      'AnimeLibrary',
      'MoviesLibrary',
      'SeriesLibrary',
      'NovelLibrary',
      'MusicLibrary',
      'MusicSearch',
      'MusicLibraryPage',
      'MusicHubSettings',
      'GameLibrary',
      'ShortLibrary',
      'shortHome',
      'shortReel',
      'shortSearch',
    };
    // Crash-safe builder: state.extra can be null if a route is opened via
    // context.go('/routeName') without passing extra. The unchecked cast
    // `state.extra as T` throws TypeError for non-nullable T (int, Source, …).
    // We guard against null-extra (unless the route opts in via
    // allowNullExtra) and render [MissingRouteExtraFallback], which pops back
    // instead of leaving an empty black page.
    Widget buildRoute(BuildContext context, GoRouterState state) {
      if (builder != null) {
        final extra = state.extra;
        if (extra == null && !allowNullExtra) {
          // Non-nullable T receives null → the screen cannot be built. Returning
          // an empty box here left the app on a black page with no way out
          // (restored location, deep link, stale session snapshot); pop back to
          // the tab underneath instead so the user always lands on a usable
          // screen.
          return MissingRouteExtraFallback(routeName: name);
        }
        return builder(extra as T);
      } else {
        return child!;
      }
    }

    // Settings pages use Bare Browser's slide-from-the-right transition, so the
    // settings list shifts left and dims under each subpage. iOS and macOS keep
    // their native page, whose push already looks the same and which carries the
    // swipe-back gesture.
    final bool useBareSettingsTransition =
        bareSettingsRoutes.contains(name) &&
        (kIsWeb || !(Platform.isIOS || Platform.isMacOS));

    // Top-level destinations opened from the menu/dock cross-fade, whatever
    // their own page builder would otherwise do (including the settings slide):
    // the menu closes and the destination fades in, so entering and coming back
    // feel the same and nothing appears to be pushed.
    final bool useMenuFade = menuFadeRoutes.contains(name);
    final bool useFastFade =
        fastFadeRoutes.contains(name) &&
        (kIsWeb || !(Platform.isIOS || Platform.isMacOS));

    return GoRoute(
      path: path ?? (name != null ? "/$name" : "/"),
      name: name,
      builder: buildRoute,
      pageBuilder: instantNavigationRoutes.contains(name)
          ? (context, state) => CustomTransitionPage<void>(
              key: state.pageKey,
              transitionDuration: Duration.zero,
              reverseTransitionDuration: Duration.zero,
              child: buildRoute(context, state),
              transitionsBuilder: (context, animation, secondaryAnimation, child) =>
                  child,
            )
          : useMenuFade
          ? (context, state) => menuFadePage(
              key: state.pageKey,
              child: buildRoute(context, state),
            )
          : useFastFade
          ? (context, state) => fastFadePage(
              key: state.pageKey,
              child: buildRoute(context, state),
            )
          : useBareSettingsTransition
          ? (context, state) => bareSettingsPage(
              key: state.pageKey,
              child: buildRoute(context, state),
            )
          : (!kIsWeb && (Platform.isIOS || Platform.isMacOS))
          ? (context, state) {
              final pageChild = buildRoute(context, state);
              return transitionPage(key: state.pageKey, child: pageChild);
            }
          : null,
    );
  }
}

Page transitionPage({required LocalKey key, required child}) {
  return CupertinoPage(key: key, child: child);
}

/// Duration of the top-level menu cross-fade.
const Duration menuFadeDuration = Duration(milliseconds: 180);

/// Detail pages open with a short fade instead of the heavier platform push;
/// video titles need to reach the player without a visible transition hitch.
const Set<String> fastFadeRoutes = {'mangaReaderDetail'};

/// Top-level destinations reached from the menu overlay (dock menu, overflow
/// entries and the static routes it lists). They are siblings rather than a
/// stack, so they cross-fade instead of sliding/zooming like a real push.
const Set<String> menuFadeRoutes = {
  'componentGallery',
  'browse',
  'marketplace',
  'marketplacePlugins',
  'marketplaceSearch',
  'downloadQueue',
  'schedule',
  'liveTv',
  'discover',
  'history',
  'updates',
  'notifications',
  'statistics',
  'settings',
  'trackerLibrary',
};

/// A short fade used for detail pages that lead straight into the player.
CustomTransitionPage<void> fastFadePage({
  required LocalKey key,
  required Widget child,
}) {
  return CustomTransitionPage<void>(
    key: key,
    transitionDuration: const Duration(milliseconds: 170),
    reverseTransitionDuration: const Duration(milliseconds: 150),
    child: child,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(opacity: curved, child: child);
    },
  );
}

/// A quick cross-fade for top-level destinations reached from the menu/dock.
///
/// Those pages are siblings, not a stack: a slide or a zoom reads as a push
/// that never happened and makes entering (and returning from) the menu feel
/// heavy. A short fade keeps the switch calm and fluid, and the reverse uses
/// the same fade.
CustomTransitionPage<void> menuFadePage({
  required LocalKey key,
  required Widget child,
}) {
  return CustomTransitionPage<void>(
    key: key,
    transitionDuration: menuFadeDuration,
    reverseTransitionDuration: menuFadeDuration,
    child: child,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOut,
        reverseCurve: Curves.easeIn,
      );
      return FadeTransition(opacity: curved, child: child);
    },
  );
}

Route createRoute({required Widget page}) {
  return (!kIsWeb && (Platform.isIOS || Platform.isMacOS))
      ? CupertinoPageRoute(builder: (context) => page)
      : MaterialPageRoute(builder: (context) => page);
}

/// Placeholder for a route opened without the `extra` its builder needs.
///
/// A route that carries its argument through `extra` (reader, player, detail)
/// cannot be rebuilt from its location alone, so a restored location, a deep
/// link or a stale session snapshot reaches it with `extra == null`. Rendering
/// nothing there left the app on a black page: no app bar, no back affordance,
/// and the same state came back on every launch. This pops to the tab that is
/// still underneath as soon as the frame is up, and offers a way out if there
/// is nothing to pop.
class MissingRouteExtraFallback extends StatefulWidget {
  const MissingRouteExtraFallback({super.key, this.routeName});

  final String? routeName;

  @override
  State<MissingRouteExtraFallback> createState() =>
      _MissingRouteExtraFallbackState();
}

class _MissingRouteExtraFallbackState extends State<MissingRouteExtraFallback> {
  bool _popped = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final navigator = Navigator.maybeOf(context);
      if (navigator != null && navigator.canPop()) {
        _popped = true;
        navigator.pop();
      } else if (mounted) {
        setState(() {});
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_popped) return const SizedBox.shrink();
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(title: const Text('')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator.adaptive(),
              const SizedBox(height: 16),
              const Text(
                'Cette page ne peut pas être rouverte.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () {
                  final router = GoRouter.maybeOf(context);
                  if (router != null) {
                    router.go('/Library');
                  } else {
                    Navigator.maybeOf(context)?.maybePop();
                  }
                },
                child: const Text('Retour à l’accueil'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
