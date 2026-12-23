import 'dart:async';
import 'package:collection/collection.dart';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:isar_community/isar.dart';
import 'package:watchtower/eval/model/m_bridge.dart';
import 'package:watchtower/main.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/models/chapter.dart';
import 'package:watchtower/models/update.dart';
import 'package:watchtower/models/source.dart';
import 'package:watchtower/modules/more/providers/downloaded_only_state_provider.dart';
import 'package:watchtower/modules/more/settings/reader/providers/reader_state_provider.dart';
import 'package:watchtower/modules/more/settings/sync/providers/sync_providers.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/more/about/providers/check_for_update.dart';
import 'package:watchtower/modules/more/about/providers/logs_state.dart';
import 'package:watchtower/modules/more/data_and_storage/providers/auto_backup.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:watchtower/router/back_navigation.dart';
import 'package:watchtower/router/router.dart';
import 'package:watchtower/services/fetch_sources_list.dart';
import 'package:watchtower/services/app_updater/app_update_service.dart'
    if (dart.library.js_interop) 'package:watchtower/services/app_updater/app_update_service_web.dart';
import 'package:watchtower/services/library_auto_updater.dart';
import 'package:watchtower/services/sync_server.dart';
import 'package:watchtower/modules/manga/detail/providers/state_providers.dart';
import 'package:watchtower/modules/more/providers/incognito_mode_state_provider.dart';
import 'package:watchtower/modules/more/settings/appearance/providers/nav_display_state_provider.dart';
import 'package:watchtower/modules/home/widgets/home_header.dart'
    show showAccountSheet;
import 'package:watchtower/modules/more/settings/library/providers/library_settings_provider.dart';
import 'package:watchtower/utils/log/logger.dart';
import 'package:watchtower/utils/isar_batch.dart';
import 'package:watchtower/ui/responsive/breakpoints.dart';
import 'package:watchtower/utils/log/log_overlay.dart';
import 'package:watchtower/modules/main_view/widgets/watchtower_menu_overlay.dart';
import 'package:watchtower/modules/main_view/providers/side_drawer_provider.dart';
import 'package:watchtower/modules/music/widgets/music_mini_player.dart';
import 'package:watchtower/modules/music/provider/audio_player/audio_player.dart';
import 'package:watchtower/tv/remote_action.dart';
import 'package:watchtower/tv/tv_key_router.dart';
import 'package:watchtower/tv/tv_dock_shortcuts.dart';
import 'package:watchtower/tv/tv_focus_guard.dart';
import 'package:watchtower/utils/tv.dart';

final libLocationRegex = RegExp(
  r"^/(Manga|Anime|Novel|Music|Game|Movies|Series)Library$",
);

/// Whether the floating dock should be hidden because the user is scrolling
/// down. Pages can opt-in to driving this by wrapping their scrollables in a
/// `NotificationListener<UserScrollNotification>` that updates this provider.
class _DockHiddenNotifier extends Notifier<bool> {
  @override
  bool build() => false;
  void set(bool v) => state = v;
}

final dockHiddenProvider = NotifierProvider<_DockHiddenNotifier, bool>(
  _DockHiddenNotifier.new,
);

class _MenuOpenNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void open() => state = true;
}

final menuOpenProvider = NotifierProvider<_MenuOpenNotifier, bool>(
  _MenuOpenNotifier.new,
);

class MainScreen extends ConsumerStatefulWidget {
  const MainScreen({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends ConsumerState<MainScreen> {
  Timer? _backupTimer;
  Timer? _syncTimer;

  late final String _defaultLocation;
  late final List<String> _navigationOrder;
  late final int _autoSyncFrequency;

  static final Map<String, String> _hyphenatedLabelsCache = {};

  final Map<String, List<NavigationRailDestination>> _desktopDestinationsCache =
      {};
  final Map<String, List<Widget>> _mobileDestinationsCache = {};
  void _clearCache() {
    _hyphenatedLabelsCache.clear();
    _desktopDestinationsCache.clear();
    _mobileDestinationsCache.clear();
  }

  /// Destination for a back press inside the shell.
  ///
  /// Returns `null` when the press should leave the app (the user is on the
  /// default tab with nothing before it). Otherwise returns the previously
  /// visited top-level location so back retraces the visit order instead of
  /// always landing on the default tab.
  String? _backTargetFor(String? current) {
    final dispatcher = WatchtowerBackDispatcher.active;
    if (dispatcher != null) return dispatcher.backTargetFor(current);
    // No dispatcher (tests, an unusual boot): keep the old, safe behaviour.
    if (current == null || current == _defaultLocation) return null;
    return _defaultLocation;
  }

  String getHyphenatedUpdatesLabel(String languageCode, String defaultLabel) {
    final cacheKey = '$languageCode:$defaultLabel';
    return _hyphenatedLabelsCache.putIfAbsent(cacheKey, () {
      switch (languageCode) {
        case 'de':
          return "Aktuali-\nsierungen";
        case 'es':
        case 'es_419':
          return "Actuali-\nzaciones";
        case 'it':
          return "Aggiorna-\nmenti";
        case 'tr':
          return "Güncel-\nlemeler";
        default:
          return defaultLabel;
      }
    });
  }

  @override
  void initState() {
    super.initState();

    _navigationOrder = ref.read(navigationOrderStateProvider);
    _autoSyncFrequency = ref
        .read(synchingProvider(syncId: 1))
        .autoSyncFrequency;
    final hiddenItems = ref.read(hideItemsStateProvider);

    _defaultLocation =
        _navigationOrder.where((e) => !hiddenItems.contains(e)).firstOrNull ??
        '/Library';

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        // Only steer to the default tab when the router has no real location
        // yet. The shell is rebuilt whenever a page that lives outside it
        // (settings, statistics) is closed, and forcing the default tab there
        // sent the user to the hub instead of the page they came from.
        final location = ref.read(routerCurrentLocationStateProvider);
        if (location == null || location == '/' || location == '/onboarding') {
          context.go(_defaultLocation);
        }
        _initializeTimers();
        _initializeProviders();
      }
    });

    discordRpc?.connect(ref);
  }

  void _initializeTimers() {
    _backupTimer = Timer.periodic(
      const Duration(minutes: 5),
      _onBackupTimerTick,
    );

    if (_autoSyncFrequency != 0) {
      _syncTimer = Timer.periodic(
        Duration(seconds: _autoSyncFrequency),
        _onSyncTimerTick,
      );
    }

    // Library automatic updates (Mihon "Mises à jour" settings). The scheduler
    // honours the user interval plus the Wi-Fi/charging restrictions.
    LibraryAutoUpdater.instance.start(
      ProviderScope.containerOf(context, listen: false),
    );
  }

  void _initializeProviders() {
    Future.microtask(() {
      if (mounted) {
        ref.read(checkForUpdateProvider(context: context));
        // Opt-in: checks, downloads and posts the "Installer" notification
        // when the user enabled automatic updates in About.
        if (!kIsWeb) {
          unawaited(AppUpdateService.instance.checkOnLaunch());
        }
        // Browse reads the installed sources directly from Isar. Do not
        // fetch every configured repository at app startup: that made each
        // Browse tab show a loading skeleton and could flood the network
        // before the user had opened the Marketplace.
        // Only show the diagnostic handle when logging is enabled (À propos >
        // Développeur). When the switch is off the box must never appear.
        final logsEnabled = ref.read(logsStateProvider);
        AppLogger.setLoggingEnabled(logsEnabled);
        LogOverlayController.instance.setEnabled(logsEnabled);
        if (logsEnabled) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => LogOverlayController.instance.show(),
          );
        }
      }
    });
  }

  void _onBackupTimerTick(Timer timer) {
    if (!mounted) {
      timer.cancel();
      return;
    }
    // `checkAndBackup` keeps itself alive, so a plain read returned the same
    // completed future forever and the five-minute tick never backed anything
    // up after the launch check. Invalidating re-runs the due-date test.
    ref.invalidate(checkAndBackupProvider);
    ref.read(checkAndBackupProvider);
  }

  void _onSyncTimerTick(Timer timer) {
    if (!mounted) {
      timer.cancel();
      return;
    }
    try {
      final l10n = l10nLocalizations(context)!;
      ref.read(syncServerProvider(syncId: 1).notifier).startSync(l10n, true);
    } catch (e) {
      botToast(
        "Failed to sync! Maybe the sync server is down. "
        "Restart the app to resume auto sync.",
      );
      timer.cancel();
    }
  }

  @override
  void dispose() {
    _backupTimer?.cancel();
    _syncTimer?.cancel();
    LibraryAutoUpdater.instance.stop();
    discordRpc?.disconnect();
    super.dispose();
  }

  int currentIndex = 0;
  bool isLibSwitch = false;
  @override
  Widget build(BuildContext context) {
    ref.listen<Locale>(l10nLocaleStateProvider, (previous, next) {
      _clearCache();
      setState(() {});
    });
    // Invalidate destination caches whenever nav display settings change so
    // the classic dock and desktop rail pick up the new values immediately.
    ref.listen<bool>(navShowLabelsProvider, (_, _) => _clearCache());
    ref.listen<double>(navIconSizeProvider, (_, _) => _clearCache());
    ref.listen<double>(navItemSpacingProvider, (_, _) => _clearCache());
    ref.listen<String>(navDockStyleProvider, (_, _) => _clearCache());
    // Reset dock visibility whenever the route changes so pages with little
    // content (e.g. /plugins) never get stuck with a hidden dock.
    ref.listen<String?>(routerCurrentLocationStateProvider, (prev, next) {
      if (prev != next) {
        ref.read(dockHiddenProvider.notifier).set(false);
      }
    });
    // The floating log box and the logger itself follow the "Logs" switch in
    // À propos > Développeur. Toggling it must tear the box down immediately
    // instead of leaving it pinned on top of every screen.
    ref.listen<bool>(logsStateProvider, (_, enabled) {
      AppLogger.setLoggingEnabled(enabled);
      LogOverlayController.instance.setEnabled(enabled);
      if (enabled) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => LogOverlayController.instance.show(),
        );
      }
    });

    final l10n = context.l10n;
    final route = GoRouter.of(context);
    final navigationOrder = ref.watch(navigationOrderStateProvider);
    final hideItems = ref.watch(hideItemsStateProvider);
    final mergeLibraryNavMobile = ref.watch(mergeLibraryNavMobileStateProvider);
    final mergeLibraryDock = ref.watch(mergeLibraryOnDockProvider);
    final dockStyle = ref.watch(navDockStyleProvider);
    final location = ref.watch(routerCurrentLocationStateProvider);

    return Consumer(
      builder: (context, ref, child) {
        final isReadingScreen = _isReadingScreen(location);
        bool uniqueSwitch = false;
        // Guard isLibSwitch with mergeLibraryNavMobile so that disabling
        // the Hub toggle instantly collapses back to the normal item list.
        List<String> dest;
        if (isLibSwitch && mergeLibraryNavMobile) {
          final libItems = navigationOrder
              .where((nav) => libLocationRegex.hasMatch(nav))
              .toList();
          dest = [
            "_disableLibSwitch",
            ...libItems,
          ].where((nav) => !hideItems.contains(nav)).toList();
          // Always expose Music in the Hub sub-dock even if the user
          // hasn't added it to their navigation order. It opens the music
          // library page (playlists / artists / albums / local), matching
          // Spotube's own library.
          final hasMusicInDest = dest.any(
            (n) =>
                n == '/MusicLibraryPage' ||
                n == '/MusicLibrary' ||
                n == '/MusicSearch',
          );
          if (!hasMusicInDest && !hideItems.contains('/MusicLibraryPage')) {
            dest.add('/MusicLibraryPage');
          }
          // Reset dock-hidden state so the sub-dock is always visible.
          Future.microtask(
            () => ref.read(dockHiddenProvider.notifier).set(false),
          );
        } else {
          dest = navigationOrder
              .where((nav) => !hideItems.contains(nav))
              .toList();
        }

        if (mergeLibraryNavMobile && !isLibSwitch) {
          dest = dest
              .map((nav) {
                if ([
                  "/MangaLibrary",
                  "/AnimeLibrary",
                  "/NovelLibrary",
                  "/MoviesLibrary",
                  "/SeriesLibrary",
                ].contains(nav)) {
                  if (uniqueSwitch) return null;
                  uniqueSwitch = true;
                  return "_enableLibSwitch";
                }
                // Music & Game are accessible via Hub expansion — hide
                // them from the main dock row when Hub is enabled.
                if (nav == "/MusicLibrary" ||
                    nav == "/MusicLibraryPage" ||
                    nav == "/GameLibrary") {
                  return null;
                }
                return nav;
              })
              .nonNulls
              .toList();
        }

        // Insert /Library on dock when Library toggle is ON
        if (mergeLibraryDock && !isLibSwitch) {
          // Always filter out individual library items when merge is ON,
          // regardless of whether hideItems was explicitly updated.
          const _individualLibs = [
            '/MangaLibrary',
            '/AnimeLibrary',
            '/NovelLibrary',
            '/MoviesLibrary',
            '/SeriesLibrary',
            '/MusicLibrary',
            '/GameLibrary',
          ];
          dest = dest.where((e) => !_individualLibs.contains(e)).toList();

          if (!dest.contains('/Library')) {
            final insertIdx = dest.indexWhere(
              (e) => e != '_enableLibSwitch' && !libLocationRegex.hasMatch(e),
            );
            if (insertIdx == -1) {
              dest.add('/Library');
            } else {
              dest.insert(insertIdx, '/Library');
            }
          }
        }

        if (isLibSwitch &&
            (currentIndex >= dest.length ||
                !libLocationRegex.hasMatch(location ?? ""))) {
          currentIndex = 0;
        } else {
          String? libLocation;
          if (mergeLibraryNavMobile && !isLibSwitch) {
            libLocation = location?.replaceAll(
              libLocationRegex,
              "_enableLibSwitch",
            );
          }
          int currentIdx = dest.indexOf(
            libLocation ?? location ?? _defaultLocation,
          );
          if (currentIdx != -1) {
            currentIndex = currentIdx;
          }
        }

        // ── NFile sub-dock: show back button when inside nfile routes ─
        if (location?.startsWith('/nfile') == true) {
          dest = ['_nfileBack', ...dest];
        }

        // ── 5-item dock cap ───────────────────────────────────────────
        // Marketplace is menu-only: the Marketplace page now carries its own
        // Plugins tab, so it no longer injects a Store / Plugins / Search
        // sub-dock over the normal navigation.
        final _dockDest = dest.where((nav) => nav != '/marketplace').toList();
        final effectiveLocation = location ?? _defaultLocation;
        final dockIndex = _dockDest.indexOf(effectiveLocation);
        if (dockIndex >= 0) {
          currentIndex = dockIndex;
        } else if (libLocationRegex.hasMatch(effectiveLocation) &&
            _dockDest.contains('_enableLibSwitch')) {
          // The Hub entry stands in for every individual library route on
          // the classic dock / tablet rail, which select by index. Without
          // this the highlighted item stayed on the previous tab (Hub was
          // left uncoloured when a library page was open).
          currentIndex = _dockDest.indexOf('_enableLibSwitch');
        }
        final _cappedDest = _dockDest.take(5).toList();
        final _overflowRoutes = <String>[
          '/marketplace',
          if (_dockDest.length > 5) ..._dockDest.sublist(5),
        ];
        if (currentIndex >= _cappedDest.length) {
          currentIndex = _cappedDest.isEmpty ? 0 : _cappedDest.length - 1;
        }

        final menuOpen = ref.watch(menuOpenProvider);
        final incognitoMode = ref.watch(incognitoModeStateProvider);
        final downloadedOnly = ref.watch(downloadedOnlyStateProvider);
        final isLongPressed = ref.watch(isLongPressedStateProvider);

        // ── PC sidebar mode (also auto-activates on Android TV / Smart TV) ──
        // The native Leanback flag is authoritative. Width alone is not
        // enough: a 720p TV reports ~640dp and used to fall back to the phone
        // dock, which is where the bottom settings bar came from.
        final _isTV = isTvUi(context);
        if ((dockStyle == 'pc_sidebar' || _isTV) &&
            !isReadingScreen &&
            (MediaQuery.sizeOf(context).width >= 600 || _isTV)) {
          return PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, _) {
              if (didPop) return;
              final current = ref.read(routerCurrentLocationStateProvider);
              ref.read(menuOpenProvider.notifier).state = false;
              // Retrace the visit order rather than always jumping to the
              // default tab: the dock/menu destinations are siblings, so a page
              // opened from another one must return to it.
              final target = _backTargetFor(current);
              if (target == null) {
                SystemNavigator.pop();
                return;
              }
              route.go(target);
            },
            child: _TabletLayout(
              isLongPressed: isLongPressed,
              location: location,
              dest: _dockDest,
              currentIndex: currentIndex,
              route: route,
              child: widget.child,
              ref: ref,
              buildNavigationWidgetsDesktop: _buildNavigationWidgetsDesktop,
            ),
          );
        }

        return PopScope(
          // On web, leave the browser's own back handling alone. On mobile,
          // when the user is on a non-root tab (settings, history, …) the
          // system back button must return to the page they came from rather
          // than letting the shell pop itself and close the app.
          canPop: kIsWeb,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            final current = ref.read(routerCurrentLocationStateProvider);
            ref.read(menuOpenProvider.notifier).state = false;
            final target = _backTargetFor(current);
            // No previous page: the platform closes the app.
            if (target == null) {
              SystemNavigator.pop();
              return;
            }
            route.go(target);
          },
          child: Column(
          children: [
            Flexible(
              child: Stack(
                children: [
                  Scaffold(
                    extendBody: true,
                    // The dock is now always persistent — it no longer
                    // auto-hides on scroll/inactivity nor when the drawer
                    // is swiped open. See _isVisible() in _FloatingDockState.
                    body: widget.child,
                    bottomNavigationBar: dockStyle == 'classic'
                        ? _RoundedOrClassicDock(
                            isRounded: false,
                            dest: _cappedDest,
                            currentIndex: currentIndex,
                            buildDestinations: _buildNavigationWidgetsMobile,
                            ref: ref,
                            onDestinationSelected: (idx) {
                              if (idx >= _cappedDest.length) {
                                ref.read(menuOpenProvider.notifier).state = !ref
                                    .read(menuOpenProvider);
                                return;
                              }
                              final destination = _cappedDest[idx];
                              AppLogger.log(
                                'Nav -> $destination',
                                logLevel: LogLevel.debug,
                                tag: LogTag.ui,
                              );
                              ref.read(dockHiddenProvider.notifier).set(false);
                              if (destination == "_enableLibSwitch") {
                                setState(() => isLibSwitch = true);
                              } else if (destination == "_disableLibSwitch") {
                                setState(() => isLibSwitch = false);
                              } else if (destination ==
                                  "_disableMarketplaceSwitch") {
                                route.go('/browse');
                              } else if (destination == "_nfileBack") {
                                route.go('/marketplace');
                              } else {
                                route.go(destination);
                              }
                            },
                          )
                        : _FloatingDock(
                            isLongPressed: isLongPressed,
                            location: location,
                            dest: _dockDest,
                            ref: ref,
                            showPill: true,
                            onDestinationSelected: (destination) {
                              AppLogger.log(
                                'Nav -> $destination',
                                logLevel: LogLevel.debug,
                                tag: LogTag.ui,
                              );
                              ref.read(dockHiddenProvider.notifier).set(false);
                              if (destination == "_enableLibSwitch") {
                                setState(() => isLibSwitch = true);
                              } else if (destination == "_disableLibSwitch") {
                                setState(() => isLibSwitch = false);
                              } else if (destination == "_watchtower_menu") {
                                ref.read(menuOpenProvider.notifier).state = !ref
                                    .read(menuOpenProvider);
                              } else if (destination ==
                                  "_disableMarketplaceSwitch") {
                                route.go('/browse');
                              } else if (destination == "_nfileBack") {
                                route.go('/marketplace');
                              } else {
                                route.go(destination);
                              }
                            },
                          ),
                  ),
                  if (!isReadingScreen && (downloadedOnly || incognitoMode))
                    _SideBanners(
                      downloadedOnly: downloadedOnly,
                      incognitoMode: incognitoMode,
                      l10n: l10n,
                    ),
                  // Music mini-player — shown on ALL pages above the dock when
                  // music is playing, except inside the music module itself
                  // where the music module's BottomPlayer/PlayerOverlay already
                  // shows (all three entry routes embed MusicDiscoveryScreen).
                  if (!isReadingScreen &&
                      !const {
                        '/MusicLibrary',
                        '/MusicLibraryPage',
                        '/MusicSearch',
                      }.contains(location))
                    Consumer(
                      builder: (ctx, r, _) {
                        final hasMusicTrack = r.watch(
                          audioPlayerProvider.select(
                            (s) => s.activeTrack != null,
                          ),
                        );
                        if (!hasMusicTrack) {
                          return const SizedBox.shrink();
                        }
                        final bottomInset = MediaQuery.of(ctx).padding.bottom;
                        // Floating dock height
                        final dockHeight = dockStyle == 'classic' ? 56.0 : 72.0;
                        return Positioned(
                          bottom: dockHeight + bottomInset,
                          left: 0,
                          right: 0,
                          child: const MusicMiniPlayer(),
                        );
                      },
                    ),
                  // Menu overlay — triggered by the dock Menu button
                  if (!isReadingScreen && menuOpen && dockStyle != 'pc_sidebar')
                    Positioned.fill(
                      child: WatchtowerMenuOverlay(
                        overflowRoutes: _overflowRoutes,
                        onClose: () =>
                            ref.read(menuOpenProvider.notifier).state = false,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        );
      },
    );
  }

  static bool _isReadingScreen(String? location) {
    return location == '/mangaReaderView' ||
        location == '/animePlayerView' ||
        location == '/novelReaderView';
  }

  /// Hub keeps its own label but borrows the icon of the library page it is
  /// currently parked on, so leaving the Hub sub-dock on Anime still reads
  /// "Hub" with the Anime glyph instead of a generic grid.
  ({IconData icon, IconData selected}) _hubDockIcons(String? location) {
    final loc = location ?? '';
    if (loc.startsWith('/MoviesLibrary')) {
      return (icon: Broken.video_horizontal, selected: Broken.video);
    }
    if (loc.startsWith('/SeriesLibrary')) {
      return (icon: Broken.monitor_mobbile, selected: Broken.monitor);
    }
    if (loc.startsWith('/AnimeLibrary')) {
      return (icon: Broken.video_octagon, selected: Broken.video_square);
    }
    if (loc.startsWith('/MangaLibrary')) {
      return (icon: Broken.book_1, selected: Broken.book_square);
    }
    if (loc.startsWith('/NovelLibrary')) {
      return (icon: Broken.text, selected: Broken.note_text);
    }
    if (loc.startsWith('/MusicLibrary')) {
      return (icon: Broken.music_playlist, selected: Broken.music_circle);
    }
    if (loc.startsWith('/GameLibrary')) {
      return (icon: Broken.gameboy, selected: Broken.gameboy);
    }
    return (icon: Broken.category_2, selected: Broken.category);
  }

  List<NavigationRailDestination> _buildNavigationWidgetsDesktop(
    WidgetRef ref,
    List<String> dest,
    BuildContext context,
  ) {
    final liveLocation = ref.watch(routerCurrentLocationStateProvider);
    final cacheKey = '${dest.join(',')}|$liveLocation';
    if (_desktopDestinationsCache.containsKey(cacheKey)) {
      return _desktopDestinationsCache[cacheKey]!;
    }

    final l10n = context.l10n;
    final destinations = List<NavigationRailDestination?>.filled(
      dest.length,
      null,
    );
    final hubIcons = _hubDockIcons(liveLocation);

    if (dest.contains('_enableLibSwitch')) {
      destinations[dest.indexOf('_enableLibSwitch')] =
          NavigationRailDestination(
            selectedIcon: Icon(hubIcons.selected),
            icon: Icon(hubIcons.icon),
            label: Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(l10n.nav_hub),
            ),
          );
    }
    if (dest.contains("/Library")) {
      destinations[dest.indexOf("/Library")] = NavigationRailDestination(
        selectedIcon: const Icon(Broken.book_saved),
        icon: const Icon(Broken.book_1),
        label: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(l10n.library),
        ),
      );
    }
    if (dest.contains("/MangaLibrary")) {
      destinations[dest.indexOf("/MangaLibrary")] = NavigationRailDestination(
        selectedIcon: const Icon(Broken.book_square),
        icon: const Icon(Broken.book_1),
        label: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(l10n.manga),
        ),
      );
    }
    if (dest.contains("/AnimeLibrary")) {
      destinations[dest.indexOf("/AnimeLibrary")] = NavigationRailDestination(
        selectedIcon: const Icon(Broken.video_square),
        icon: const Icon(Broken.video_octagon),
        label: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(l10n.home_tab_anime),
        ),
      );
    }
    if (dest.contains("/MoviesLibrary")) {
      destinations[dest.indexOf(
        "/MoviesLibrary",
      )] = NavigationRailDestination(
        selectedIcon: const Icon(Broken.video),
        icon: const Icon(Broken.video_horizontal),
        label: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(l10n.nav_movies),
        ),
      );
    }
    if (dest.contains("/SeriesLibrary")) {
      destinations[dest.indexOf(
        "/SeriesLibrary",
      )] = NavigationRailDestination(
        selectedIcon: const Icon(Broken.monitor),
        icon: const Icon(Broken.monitor_mobbile),
        label: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(l10n.nav_series),
        ),
      );
    }
    if (dest.contains("/NovelLibrary")) {
      destinations[dest.indexOf("/NovelLibrary")] = NavigationRailDestination(
        selectedIcon: const Icon(Broken.note_text),
        icon: const Icon(Broken.text),
        label: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(l10n.novel),
        ),
      );
    }
    if (dest.contains("/MusicLibrary")) {
      destinations[dest.indexOf("/MusicLibrary")] = NavigationRailDestination(
        selectedIcon: const Icon(Broken.music_circle),
        icon: const Icon(Broken.music_playlist),
        label: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(l10n.nav_music),
        ),
      );
    }
    if (dest.contains("/GameLibrary")) {
      destinations[dest.indexOf("/GameLibrary")] = NavigationRailDestination(
        selectedIcon: const Icon(Broken.gameboy),
        icon: const Icon(Broken.gameboy),
        label: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(l10n.nav_games),
        ),
      );
    }
    if (dest.contains("/updates")) {
      destinations[dest.indexOf("/updates")] = NavigationRailDestination(
        selectedIcon: _UpdatesBadgeWidget(
          icon: const Icon(Broken.notification_bing),
          ref: ref,
        ),
        icon: _UpdatesBadgeWidget(
          icon: const Icon(Broken.notification),
          ref: ref,
        ),
        label: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(
            getHyphenatedUpdatesLabel(
              ref.watch(l10nLocaleStateProvider).languageCode,
              l10n.updates,
            ),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    if (dest.contains("/history")) {
      destinations[dest.indexOf("/history")] = NavigationRailDestination(
        selectedIcon: const Icon(Broken.clock),
        icon: const Icon(Broken.clock_1),
        label: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(l10n.history),
        ),
      );
    }
    if (dest.contains("/browse")) {
      destinations[dest.indexOf("/browse")] = NavigationRailDestination(
        selectedIcon: _ExtensionBadgeWidget(
          icon: const Icon(Broken.global),
          ref: ref,
        ),
        icon: _ExtensionBadgeWidget(
          icon: const Icon(Broken.global_search),
          ref: ref,
        ),
        label: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(l10n.browse),
        ),
      );
    }
    if (dest.contains('_disableMarketplaceSwitch')) {
      destinations[dest.indexOf(
        '_disableMarketplaceSwitch',
      )] = NavigationRailDestination(
        selectedIcon: const Icon(Broken.arrow_left_2),
        icon: const Icon(Broken.arrow_left_2),
        label: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(l10n.go_back),
        ),
      );
    }
    if (dest.contains('/marketplace')) {
      destinations[dest.indexOf(
        '/marketplace',
      )] = NavigationRailDestination(
        selectedIcon: const Icon(Broken.element_3),
        icon: const Icon(Broken.element_4),
        label: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(l10n.extensions),
        ),
      );
    }
    if (dest.contains('/marketplace/plugins')) {
      destinations[dest.indexOf(
        '/marketplace/plugins',
      )] = NavigationRailDestination(
        selectedIcon: const Icon(Broken.element_3),
        icon: const Icon(Broken.element_4),
        label: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(l10n.nav_plugin),
        ),
      );
    }
    if (dest.contains('/marketplace/search')) {
      destinations[dest.indexOf(
        '/marketplace/search',
      )] = NavigationRailDestination(
        selectedIcon: const Icon(Broken.search_normal_1),
        icon: const Icon(Broken.search_normal_1),
        label: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(l10n.nav_search),
        ),
      );
    }
    if (dest.contains("/settings")) {
      destinations[dest.indexOf("/settings")] = NavigationRailDestination(
        selectedIcon: const Icon(Broken.setting),
        icon: const Icon(Broken.setting_2),
        label: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(l10n.more),
        ),
      );
    }
    if (dest.contains("/trackerLibrary")) {
      destinations[dest.indexOf("/trackerLibrary")] = NavigationRailDestination(
        selectedIcon: const Icon(Broken.chart_21),
        icon: const Icon(Broken.presention_chart),
        label: Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Text(l10n.tracking),
        ),
      );
    }

    final result = destinations.nonNulls.toList();
    _desktopDestinationsCache[cacheKey] = result;
    return result;
  }

  List<Widget> _buildNavigationWidgetsMobile(
    WidgetRef ref,
    List<String> dest,
    BuildContext context,
  ) {
    final liveLocation = ref.watch(routerCurrentLocationStateProvider);
    final cacheKey = '${dest.join(',')}|$liveLocation';
    if (_mobileDestinationsCache.containsKey(cacheKey)) {
      return _mobileDestinationsCache[cacheKey]!;
    }

    final l10n = context.l10n;

    // Build a map so unrecognised routes are silently dropped (no SizedBox.shrink placeholders)
    final destMap = <String, NavigationDestination>{};

    if (dest.contains('_disableLibSwitch')) {
      destMap['_disableLibSwitch'] = NavigationDestination(
        selectedIcon: const Icon(Broken.arrow_left_2),
        icon: const Icon(Broken.arrow_left_2),
        label: l10n.go_back,
      );
    }
    if (dest.contains('_nfileBack')) {
      destMap['_nfileBack'] = NavigationDestination(
        selectedIcon: const Icon(Broken.arrow_left_2),
        icon: const Icon(Broken.arrow_left_2),
        label: l10n.go_back,
      );
    }
    if (dest.contains('_disableMarketplaceSwitch')) {
      destMap['_disableMarketplaceSwitch'] = NavigationDestination(
        selectedIcon: const Icon(Broken.arrow_left_2),
        icon: const Icon(Broken.arrow_left_2),
        label: l10n.go_back,
      );
    }
    if (dest.contains('_enableLibSwitch')) {
      final hubIcons = _hubDockIcons(liveLocation);
      destMap['_enableLibSwitch'] = NavigationDestination(
        selectedIcon: Icon(hubIcons.selected),
        icon: Icon(hubIcons.icon),
        label: l10n.nav_hub,
      );
    }
    if (dest.contains('/Library')) {
      destMap['/Library'] = NavigationDestination(
        selectedIcon: const Icon(Broken.book_square),
        icon: const Icon(Broken.book_1),
        label: l10n.library,
      );
    }
    if (dest.contains('/MangaLibrary')) {
      destMap['/MangaLibrary'] = NavigationDestination(
        selectedIcon: const Icon(Broken.book_square),
        icon: const Icon(Broken.book_1),
        label: l10n.manga,
      );
    }
    if (dest.contains('/AnimeLibrary')) {
      destMap['/AnimeLibrary'] = NavigationDestination(
        selectedIcon: const Icon(Broken.video_square),
        icon: const Icon(Broken.video_octagon),
        label: l10n.home_tab_anime,
      );
    }
    if (dest.contains('/MoviesLibrary')) {
      destMap['/MoviesLibrary'] = NavigationDestination(
        selectedIcon: const Icon(Broken.video),
        icon: const Icon(Broken.video_horizontal),
        label: l10n.nav_movies,
      );
    }
    if (dest.contains('/SeriesLibrary')) {
      destMap['/SeriesLibrary'] = NavigationDestination(
        selectedIcon: const Icon(Broken.monitor),
        icon: const Icon(Broken.monitor_mobbile),
        label: l10n.nav_series,
      );
    }
    if (dest.contains('/NovelLibrary')) {
      destMap['/NovelLibrary'] = NavigationDestination(
        selectedIcon: const Icon(Broken.note_text),
        icon: const Icon(Broken.text),
        label: l10n.novel,
      );
    }
    if (dest.contains('/MusicLibrary')) {
      destMap['/MusicLibrary'] = NavigationDestination(
        selectedIcon: const Icon(Broken.music_circle),
        icon: const Icon(Broken.music_playlist),
        label: l10n.nav_music,
      );
    }
    if (dest.contains('/MusicLibraryPage')) {
      destMap['/MusicLibraryPage'] = NavigationDestination(
        selectedIcon: const Icon(Broken.music_circle),
        icon: const Icon(Broken.music_playlist),
        label: l10n.nav_music,
      );
    }
    if (dest.contains('/GameLibrary')) {
      destMap['/GameLibrary'] = NavigationDestination(
        selectedIcon: const Icon(Broken.gameboy),
        icon: const Icon(Broken.gameboy),
        label: l10n.nav_games,
      );
    }
    if (dest.contains('/updates')) {
      destMap['/updates'] = NavigationDestination(
        selectedIcon: _UpdatesBadgeWidget(
          icon: const Icon(Broken.notification_bing),
          ref: ref,
        ),
        icon: _UpdatesBadgeWidget(
          icon: const Icon(Broken.notification),
          ref: ref,
        ),
        label: l10n.updates,
      );
    }
    if (dest.contains('/history')) {
      destMap['/history'] = NavigationDestination(
        selectedIcon: const Icon(Broken.clock),
        icon: const Icon(Broken.clock_1),
        label: l10n.history,
      );
    }
    if (dest.contains('/browse')) {
      destMap['/browse'] = NavigationDestination(
        selectedIcon: _ExtensionBadgeWidget(
          icon: const Icon(Broken.global),
          ref: ref,
        ),
        icon: _ExtensionBadgeWidget(
          icon: const Icon(Broken.global_search),
          ref: ref,
        ),
        label: l10n.browse,
      );
    }
    if (dest.contains('/settings')) {
      destMap['/settings'] = NavigationDestination(
        selectedIcon: const Icon(Broken.setting),
        icon: const Icon(Broken.setting_2),
        label: l10n.more,
      );
    }
    if (dest.contains('/trackerLibrary')) {
      destMap['/trackerLibrary'] = NavigationDestination(
        selectedIcon: const Icon(Broken.chart_21),
        icon: const Icon(Broken.presention_chart),
        label: l10n.tracking,
      );
    }
    if (dest.contains('/marketplace')) {
      destMap['/marketplace'] = NavigationDestination(
        selectedIcon: const Icon(Broken.element_3),
        icon: const Icon(Broken.element_4),
        label: l10n.extensions,
      );
    }
    if (dest.contains('/marketplace/plugins')) {
      destMap['/marketplace/plugins'] = NavigationDestination(
        selectedIcon: const Icon(Broken.element_3),
        icon: const Icon(Broken.element_4),
        label: l10n.nav_plugin,
      );
    }
    if (dest.contains('/marketplace/search')) {
      destMap['/marketplace/search'] = NavigationDestination(
        selectedIcon: const Icon(Broken.search_normal_1),
        icon: const Icon(Broken.search_normal_1),
        label: l10n.nav_search,
      );
    }
    if (dest.contains('/schedule')) {
      destMap['/schedule'] = NavigationDestination(
        selectedIcon: const Icon(Broken.calendar_tick),
        icon: const Icon(Broken.calendar_2),
        label: l10n.nav_schedule,
      );
    }
    // ── Routes absents du destMap → dock classique n'affichait que 2 éléments ─
    if (dest.contains('/discover')) {
      destMap['/discover'] = NavigationDestination(
        selectedIcon: const Icon(Broken.discover),
        icon: const Icon(Broken.discover_1),
        label: l10n.nav_discover,
      );
    }
    // Reconstruct in the original order, dropping any unrecognised routes
    final result = dest
        .where(destMap.containsKey)
        .map((r) => destMap[r]! as Widget)
        .toList();

    _mobileDestinationsCache[cacheKey] = result;
    return [
      ...result,
      NavigationDestination(
        selectedIcon: const Icon(Broken.close_circle),
        icon: const Icon(Broken.menu_1),
        label: l10n.nav_menu,
      ),
    ];
  }
}

class _SideBanners extends StatelessWidget {
  const _SideBanners({
    required this.downloadedOnly,
    required this.incognitoMode,
    required this.l10n,
  });

  final bool downloadedOnly;
  final bool incognitoMode;
  final dynamic l10n;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Positioned.fill(
      child: IgnorePointer(
        child: Stack(
          children: [
            if (downloadedOnly)
              Positioned(
                left: 0,
                top: 80,
                bottom: 80,
                child: Center(
                  child: RotatedBox(
                    quarterTurns: 3,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: cs.secondary.withValues(alpha: 0.88),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Broken.tick_circle,
                            size: 11,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            l10n.downloaded_only,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                              fontFamily: GoogleFonts.aBeeZee().fontFamily,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (incognitoMode)
              Positioned(
                right: 0,
                top: 80,
                bottom: 80,
                child: Center(
                  child: RotatedBox(
                    quarterTurns: 1,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: cs.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: cs.primary.withValues(alpha: 0.45),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Broken.eye_slash, size: 11, color: cs.primary),
                          const SizedBox(width: 4),
                          Text(
                            l10n.incognito_mode,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: cs.primary,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TabletLayout extends StatefulWidget {
  const _TabletLayout({
    required this.isLongPressed,
    required this.location,
    required this.dest,
    required this.currentIndex,
    required this.route,
    required this.child,
    required this.ref,
    required this.buildNavigationWidgetsDesktop,
  });

  final bool isLongPressed;
  final String? location;
  final List<String> dest;
  final int currentIndex;
  final GoRouter route;
  final Widget child;
  final WidgetRef ref;
  final List<NavigationRailDestination> Function(
    WidgetRef,
    List<String>,
    BuildContext,
  )
  buildNavigationWidgetsDesktop;

  @override
  State<_TabletLayout> createState() => _TabletLayoutState();
}

class _TabletLayoutState extends State<_TabletLayout> {
  late final bool Function() _menuShortcut = _openMenu;

  @override
  void initState() {
    super.initState();
    // The floating dock also registers this singleton; whichever layout is
    // mounted owns the remote shortcuts. Without this, Menu did nothing on the
    // TV rail because only the phone dock had a callback.
    TvDockShortcuts.instance.onMenu = _menuShortcut;
  }

  @override
  void dispose() {
    if (TvDockShortcuts.instance.onMenu == _menuShortcut) {
      TvDockShortcuts.instance.onMenu = null;
    }
    super.dispose();
  }

  bool _openMenu() {
    if (!mounted) return false;
    widget.ref.read(menuOpenProvider.notifier).state = true;
    return true;
  }

  static const _validLocations = {
    '/Library',
    '/MangaLibrary',
    '/AnimeLibrary',
    '/MoviesLibrary',
    '/SeriesLibrary',
    '/NovelLibrary',
    '/MusicLibrary',
    '/GameLibrary',
    '/WatchtowerHome',
    '/history',
    '/updates',
    '/browse',
    '/settings',
    '/trackerLibrary',
    '/globalSearch',
    '/marketplace',
    '/marketplace/plugins',
    '/marketplace/search',
    '/discover',
    '/schedule',
    '/nfileHome',
  };

  List<({String route, IconData icon, IconData activeIcon, String tooltip})>
      _mainItems(BuildContext context) => [
    (
      route: '/MoviesLibrary',
      icon: Broken.video_square,
      activeIcon: Broken.video_square,
      tooltip: context.l10n.nav_movies,
    ),
    (
      route: '/discover',
      icon: Broken.discover_1,
      activeIcon: Broken.discover,
      tooltip: context.l10n.nav_discover,
    ),
    (
      route: '/WatchtowerHome',
      icon: Broken.home_1,
      activeIcon: Broken.home_2,
      tooltip: context.l10n.nav_home,
    ),
    (
      route: '/AnimeLibrary',
      icon: Broken.video_octagon,
      activeIcon: Broken.video_square,
      tooltip: context.l10n.home_tab_anime,
    ),
    (
      route: '/SeriesLibrary',
      icon: Broken.video_square,
      activeIcon: Broken.video_square,
      tooltip: context.l10n.nav_series,
    ),
    (
      route: '/MangaLibrary',
      icon: Broken.book_1,
      activeIcon: Broken.book_square,
      tooltip: context.l10n.manga,
    ),
    (
      route: '/NovelLibrary',
      icon: Broken.text,
      activeIcon: Broken.note_text,
      tooltip: context.l10n.novel,
    ),
    (
      route: '/MusicLibrary',
      icon: Broken.music_playlist,
      activeIcon: Broken.music_circle,
      tooltip: context.l10n.nav_music,
    ),
    (
      route: '/GameLibrary',
      icon: Broken.gameboy,
      activeIcon: Broken.gameboy,
      tooltip: context.l10n.nav_games,
    ),
    (
      route: '/Library',
      icon: Broken.book_1,
      activeIcon: Broken.book_square,
      tooltip: context.l10n.library,
    ),
    (
      route: '/globalSearch',
      icon: Broken.search_normal_1,
      activeIcon: Broken.search_normal,
      tooltip: context.l10n.nav_search,
    ),
    (
      route: '/browse',
      icon: Broken.global_search,
      activeIcon: Broken.global,
      tooltip: context.l10n.browse,
    ),
    (
      route: '/marketplace',
      icon: Broken.shopping_cart,
      activeIcon: Broken.shop,
      tooltip: context.l10n.nav_marketplace,
    ),
  ];

  List<({String route, IconData icon, IconData activeIcon, String tooltip})>
      _footerItems(BuildContext context) => [
    (
      route: '/settings',
      icon: Broken.setting_2,
      activeIcon: Broken.setting,
      tooltip: context.l10n.settings,
    ),
  ];

  double _railWidth(double sidebarWidth) {
    if (widget.isLongPressed) return 0;
    final loc = widget.location;
    if (loc != null && !_validLocations.contains(loc)) return 0;
    return sidebarWidth;
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final sizeClass = windowSizeClassFor(screenWidth);
    final isTv = isTvUi(context);
    // A 1080p TV reports ~960dp: labels are mandatory at ten feet even though
    // the same width on a tablet is often icon-only. The old 1240 threshold
    // left every common TV with unlabelled icons.
    final showLabels = isTv || screenWidth >= 1240;
    final sidebarWidth = showLabels
        ? (isTv
              ? (screenWidth * 0.24).clamp(196.0, 280.0).toDouble()
              : (screenWidth * 0.18).clamp(232.0, 320.0).toDouble())
        : (screenWidth * 0.10).clamp(88.0, 120.0).toDouble();
    final railWidth = _railWidth(sidebarWidth);
    final iconSize = isTv
        ? 28.0
        : switch (sizeClass) {
            WindowSizeClass.extraLarge => 30.0,
            WindowSizeClass.large => 29.0,
            WindowSizeClass.expanded => 27.0,
            _ => 25.0,
          };
    final itemHeight = showLabels ? (isTv ? 58.0 : 62.0) : 70.0;
    final labelFontSize = showLabels ? (isTv ? 15.0 : 15.5) : 13.0;
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final location = widget.location;
    // Which side the PC rail sits on. A right-handed mouse never has to cross
    // the screen when the menu is on the right; the setting is a no-op on the
    // narrow layouts, which never build this widget.
    final sidebarOnRight =
        widget.ref.watch(navSidebarPositionProvider) == 'right';

    final sidebar = AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeInOutCubic,
      width: railWidth,
          child: railWidth == 0
              ? const SizedBox.shrink()
              : ClipRect(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                    child: Container(
                      width: sidebarWidth,
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.black.withValues(alpha: 0.30)
                            : Colors.white.withValues(alpha: 0.25),
                        border: Border(
                          right: BorderSide(
                            color: cs.outlineVariant.withValues(alpha: 0.18),
                            width: 0.5,
                          ),
                        ),
                      ),
                      child: Column(
                        children: [
                          // ── App icon ────────────────────────────────
                          SafeArea(
                            bottom: false,
                            child: Padding(
                              padding: const EdgeInsets.only(
                                top: 16,
                                bottom: 12,
                              ),
                              child: SizedBox(
                                width: showLabels ? 54 : 46,
                                height: showLabels ? 54 : 46,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(13),
                                  child: Image.asset(
                                    'assets/app_icons/icon.png',
                                    fit: BoxFit.cover,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          // ── Main nav items ──────────────────────────
                          Expanded(
                            child: ListView(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              children: _mainItems(context)
                                  .map(
                                    (item) => Tooltip(
                                      message: item.tooltip,
                                      preferBelow: false,
                                      child: _SidebarItem(
                                        icon: location == item.route
                                            ? Icon(item.activeIcon)
                                            : Icon(item.icon),
                                        label: showLabels ? item.tooltip : null,
                                        active: location == item.route,
                                        cs: cs,
                                        iconSize: iconSize,
                                        verticalPadding: 14,
                                        horizontalPadding: 16,
                                        minHeight: itemHeight,
                                        labelFontSize: labelFontSize,
                                        onTap: () =>
                                            widget.route.go(item.route),
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                          ),
                          // ── Divider ───────────────────────────────────
                          Divider(
                            height: 1,
                            thickness: 0.5,
                            color: cs.outlineVariant.withValues(alpha: 0.30),
                            indent: 12,
                            endIndent: 12,
                          ),
                          const SizedBox(height: 4),
                          // ── Footer: More & Settings ─────────────────
                          ..._footerItems(context).map(
                            (item) => Tooltip(
                              message: item.tooltip,
                              child: _SidebarItem(
                                icon: location == item.route
                                    ? Icon(item.activeIcon)
                                    : Icon(item.icon),
                                label: showLabels ? item.tooltip : null,
                                active: location == item.route,
                                cs: cs,
                                iconSize: iconSize,
                                verticalPadding: 14,
                                horizontalPadding: 16,
                                minHeight: itemHeight,
                                labelFontSize: labelFontSize,
                                onTap: () => widget.route.go(item.route),
                              ),
                            ),
                          ),
                          // ── Account ─────────────────────────────────
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Tooltip(
                              message: 'Compte',
                              child: InkWell(
                                onTap: () => showAccountSheet(context),
                                borderRadius: BorderRadius.circular(24),
                                child: Container(
                                  width: showLabels ? 52 : 44,
                                  height: showLabels ? 52 : 44,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: [
                                        cs.primary.withValues(alpha: 0.85),
                                        cs.tertiary.withValues(alpha: 0.80),
                                      ],
                                    ),
                                  ),
                                  child: const Icon(
                                    Broken.user,
                                    color: Colors.white,
                                    size: 22,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                      ),
                    ),
                  ),
                ),
        );

    // Sidebar on the left (default) or right, with the content taking the
    // rest. `stretch` keeps the content full-height so pages with their own
    // background fill the whole area.
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: sidebarOnRight
          ? [Expanded(child: widget.child), sidebar]
          : [sidebar, Expanded(child: widget.child)],
    );
  }
}

// ── Toggle button ─────────────────────────────────────────────────────────────

class _SidebarToggle extends StatelessWidget {
  final bool collapsed;
  final ColorScheme cs;
  final VoidCallback onTap;

  const _SidebarToggle({
    required this.collapsed,
    required this.cs,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: collapsed
          ? context.l10n.nav_expand_menu
          : context.l10n.nav_collapse_menu,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: cs.onSurface.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: cs.outlineVariant.withValues(alpha: 0.25),
              width: 0.8,
            ),
          ),
          child: Center(
            child: AnimatedRotation(
              turns: collapsed ? 0.0 : 0.5,
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeInOutCubic,
              child: Icon(
                Broken.arrow_right_3,
                size: 20,
                color: cs.onSurface.withValues(alpha: 0.65),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Collapsed rail (icon-only) ────────────────────────────────────────────────

class _CollapsedRail extends StatelessWidget {
  final List<NavigationRailDestination> destinations;
  final int selectedIndex;
  final List<String> dest;
  final GoRouter route;
  final ColorScheme cs;

  const _CollapsedRail({
    required this.destinations,
    required this.selectedIndex,
    required this.dest,
    required this.route,
    required this.cs,
  });

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 4),
      itemCount: destinations.length,
      itemBuilder: (context, i) {
        final active = selectedIndex == i;
        final d = destinations[i];
        return Tooltip(
          message: _extractLabel(d),
          preferBelow: false,
          child: _SidebarItem(
            icon: active ? d.selectedIcon : d.icon,
            label: null,
            active: active,
            cs: cs,
            onTap: () => route.go(dest[i]),
          ),
        );
      },
    );
  }

  String _extractLabel(NavigationRailDestination d) {
    final w = d.label;
    if (w is Padding) {
      final child = w.child;
      if (child is Text) return child.data ?? '';
    }
    if (w is Text) return w.data ?? '';
    return '';
  }
}

// ── Expanded rail (icon + label) ──────────────────────────────────────────────

class _ExpandedRail extends StatelessWidget {
  final List<NavigationRailDestination> destinations;
  final int selectedIndex;
  final List<String> dest;
  final GoRouter route;
  final ColorScheme cs;
  final double railWidth;

  const _ExpandedRail({
    required this.destinations,
    required this.selectedIndex,
    required this.dest,
    required this.route,
    required this.cs,
    required this.railWidth,
  });

  String _extractLabel(NavigationRailDestination d) {
    final w = d.label;
    if (w is Padding) {
      final child = w.child;
      if (child is Text) return child.data ?? '';
    }
    if (w is Text) return w.data ?? '';
    return '';
  }

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 10),
      itemCount: destinations.length,
      itemBuilder: (context, i) {
        final active = selectedIndex == i;
        final d = destinations[i];
        return _SidebarItem(
          icon: active ? d.selectedIcon : d.icon,
          label: _extractLabel(d),
          active: active,
          cs: cs,
          onTap: () => route.go(dest[i]),
        );
      },
    );
  }
}

// ── Single sidebar item ───────────────────────────────────────────────────────

class _SidebarItem extends StatefulWidget {
  final Widget icon;
  final String? label;
  final bool active;
  final ColorScheme cs;
  final VoidCallback onTap;
  final int badge;
  final double iconSize;
  final double verticalPadding;
  final double horizontalPadding;
  final double minHeight;
  final double labelFontSize;

  const _SidebarItem({
    required this.icon,
    required this.label,
    required this.active,
    required this.cs,
    required this.onTap,
    this.badge = 0,
    this.iconSize = 22,
    this.verticalPadding = 10,
    this.horizontalPadding = 12,
    this.minHeight = 0,
    this.labelFontSize = 13,
  });

  @override
  State<_SidebarItem> createState() => _SidebarItemState();
}

class _SidebarItemState extends State<_SidebarItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final cs = widget.cs;
    final active = widget.active;
    final label = widget.label;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: MouseRegion(
        // A pointing cursor is the most basic "this is clickable" signal a PC
        // user expects, and a hover wash tells them which row they are on.
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onTap,
            focusColor: const Color(0xFFFFC857).withValues(alpha: 0.22),
            borderRadius: BorderRadius.circular(12),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: label != null
                  ? EdgeInsets.symmetric(
                      horizontal: widget.horizontalPadding,
                      vertical: widget.verticalPadding,
                    )
                  : EdgeInsets.symmetric(vertical: widget.verticalPadding),
              constraints: BoxConstraints(minHeight: widget.minHeight),
              decoration: BoxDecoration(
                color: active
                    ? cs.primary.withValues(alpha: isDark ? 0.18 : 0.12)
                    : _hovered
                    ? cs.onSurface.withValues(alpha: isDark ? 0.08 : 0.06)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
                border: active
                    ? Border.all(
                        color: cs.primary.withValues(alpha: 0.25),
                        width: 0.8,
                      )
                    : null,
              ),
              child: Row(
                mainAxisAlignment: label != null
                    ? MainAxisAlignment.start
                    : MainAxisAlignment.center,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      IconTheme(
                        data: IconThemeData(
                          color: active
                              ? cs.primary
                              : cs.onSurface.withValues(alpha: 0.55),
                          size: widget.iconSize,
                        ),
                        child: widget.icon,
                      ),
                      if (widget.badge > 0)
                        Positioned(
                          top: -4,
                          right: -4,
                          child: Container(
                            constraints: const BoxConstraints(
                              minWidth: 15,
                              minHeight: 15,
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            decoration: BoxDecoration(
                              color: Colors.red.shade600,
                              borderRadius: BorderRadius.circular(99),
                              border: Border.all(color: cs.surface, width: 1.2),
                            ),
                            child: Center(
                              child: Text(
                                widget.badge > 99 ? '99+' : '${widget.badge}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w800,
                                  height: 1.0,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (label != null) ...[
                    const SizedBox(width: 12),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: widget.labelFontSize,
                          fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                          color: active
                              ? cs.primary
                              : cs.onSurface.withValues(alpha: 0.70),
                        ),
                      ),
                    ),
                    if (active) ...[
                      const Spacer(),
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: cs.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Sidebar footer ────────────────────────────────────────────────────────────

class _SidebarFooter extends StatelessWidget {
  final ColorScheme cs;
  final bool collapsed;

  const _SidebarFooter({required this.cs, required this.collapsed});

  @override
  Widget build(BuildContext context) {
    if (collapsed) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                cs.primary.withValues(alpha: 0.80),
                cs.tertiary.withValues(alpha: 0.75),
              ],
            ),
          ),
          child: const Icon(Broken.user, color: Colors.white, size: 18),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 0),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  cs.primary.withValues(alpha: 0.85),
                  cs.tertiary.withValues(alpha: 0.80),
                ],
              ),
              boxShadow: [
                BoxShadow(
                  color: cs.primary.withValues(alpha: 0.28),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: const Icon(Broken.user, color: Colors.white, size: 17),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Mon profil',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: cs.onSurface.withValues(alpha: 0.80),
              ),
            ),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => context.go('/settings'),
            child: Padding(
              padding: const EdgeInsets.all(5),
              child: Icon(
                Broken.setting_4,
                size: 16,
                color: cs.onSurface.withValues(alpha: 0.45),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// Legacy static helper kept for reference (no longer called directly)
double _getNavigationRailWidthLegacy(bool isLongPressed, String? location) {
  if (isLongPressed) return 0;
  const validLocations = {
    '/Library',
    '/MangaLibrary',
    '/AnimeLibrary',
    '/MoviesLibrary',
    '/SeriesLibrary',
    '/NovelLibrary',
    '/MusicLibrary',
    '/GameLibrary',
    '/WatchtowerHome',
    '/history',
    '/updates',
    '/browse',
    '/settings',
    '/trackerLibrary',
  };
  return (location == null || validLocations.contains(location)) ? 200 : 0;
}

// ─────────────────────────────────────────────────────────────────────────────
// Floating Glass Dock (replaces classic NavigationBar)
// ─────────────────────────────────────────────────────────────────────────────

class _DockItemData {
  final String route;
  final String label;
  final IconData icon;
  final IconData activeIcon;

  const _DockItemData({
    required this.route,
    required this.label,
    required this.icon,
    required this.activeIcon,
  });
}

class _FloatingDock extends StatefulWidget {
  const _FloatingDock({
    required this.isLongPressed,
    required this.location,
    required this.dest,
    required this.ref,
    required this.onDestinationSelected,
    this.showPill = true,
  });

  final bool isLongPressed;
  final String? location;
  final List<String> dest;
  final WidgetRef ref;
  final void Function(String) onDestinationSelected;
  final bool showPill;

  @override
  State<_FloatingDock> createState() => _FloatingDockState();
}

({IconData icon, IconData selected}) _hubDockIconsFor(String? location) {
  final loc = location ?? '';
  if (loc.startsWith('/MoviesLibrary')) {
    return (icon: Broken.video_horizontal, selected: Broken.video);
  }
  if (loc.startsWith('/SeriesLibrary')) {
    return (icon: Broken.monitor_mobbile, selected: Broken.monitor);
  }
  if (loc.startsWith('/AnimeLibrary')) {
    return (icon: Broken.video_octagon, selected: Broken.video_square);
  }
  if (loc.startsWith('/MangaLibrary')) {
    return (icon: Broken.book_1, selected: Broken.book_square);
  }
  if (loc.startsWith('/NovelLibrary')) {
    return (icon: Broken.text, selected: Broken.note_text);
  }
  if (loc.startsWith('/MusicLibrary')) {
    return (icon: Broken.music_playlist, selected: Broken.music_circle);
  }
  if (loc.startsWith('/GameLibrary')) {
    return (icon: Broken.gameboy, selected: Broken.gameboy);
  }
  return (icon: Broken.category_2, selected: Broken.category);
}

double _floatingDockScale(double screenWidth) {
  if (screenWidth >= 1600) return 1.30;
  if (screenWidth >= 1200) return 1.22;
  if (screenWidth >= 700) return 1.16;
  return 1.0;
}

class _FloatingDockState extends State<_FloatingDock> {
  final PageController _pageController = PageController();
  final FocusNode _dockFocus = FocusNode(
    debugLabel: 'floating-dock',
    canRequestFocus: false,
    skipTraversal: true,
  );
  late final bool Function(RemoteAction) _dockActionHandler =
      _handleDockAction;
  late final bool Function(int) _slotShortcut = _handleDockSlot;
  late final bool Function() _menuShortcut = _handleMenu;
  late final bool Function() _focusShortcut = _focusDock;
  List<_DockItemData> _currentItems = const [];
  bool _inSubDock = false;
  bool _menuOpen = false;

  static const double _baseItemWidth = 52.0;
  static const double _baseDockHeight = 56.0;
  static const double _dockBottomPad = 10.0;
  static const double _pillHPad = 6.0;
  static const int _maxInlineItems = 5;

  static const _validLocations = {
    '/Library',
    '/MangaLibrary',
    '/AnimeLibrary',
    '/MoviesLibrary',
    '/SeriesLibrary',
    '/NovelLibrary',
    '/MusicLibrary',
    '/MusicLibraryPage',
    '/MusicSearch',
    '/GameLibrary',
    '/WatchtowerHome',
    '/history',
    '/updates',
    '/browse',
    '/settings',
    '/trackerLibrary',
    '/marketplace',
    '/marketplace/plugins',
    '/marketplace/search',
    '/schedule',
    '/discover',
    '/nfileHome',
  };

  @override
  void initState() {
    super.initState();
    TvActionDispatcher.instance.push(_dockActionHandler);
    TvDockShortcuts.instance.onSlot = _slotShortcut;
    TvDockShortcuts.instance.onMenu = _menuShortcut;
    TvDockShortcuts.instance.focusDock = _focusShortcut;
  }

  @override
  void dispose() {
    TvActionDispatcher.instance.remove(_dockActionHandler);
    if (TvDockShortcuts.instance.onSlot == _slotShortcut) {
      TvDockShortcuts.instance.onSlot = null;
    }
    if (TvDockShortcuts.instance.onMenu == _menuShortcut) {
      TvDockShortcuts.instance.onMenu = null;
    }
    if (TvDockShortcuts.instance.focusDock == _focusShortcut) {
      TvDockShortcuts.instance.focusDock = null;
    }
    _dockFocus.dispose();
    _pageController.dispose();
    super.dispose();
  }

  bool _handleMenu() {
    if (!_isVisible()) return false;
    HapticFeedback.selectionClick();
    widget.ref.read(menuOpenProvider.notifier).state =
        !widget.ref.read(menuOpenProvider);
    return true;
  }

  bool _handleDockAction(RemoteAction action) {
    if (!_isVisible()) return false;
    switch (action) {
      case RemoteAction.menu:
        return _handleMenu();
      case RemoteAction.back:
        if (_menuOpen) {
          widget.ref.read(menuOpenProvider.notifier).state = false;
          return true;
        }
        if (_inSubDock && _currentItems.isNotEmpty) {
          HapticFeedback.selectionClick();
          widget.onDestinationSelected(_currentItems.first.route);
          return true;
        }
        return false;
      default:
        return false;
    }
  }

  List<_DockItemData> get _numberTargets {
    if (_inSubDock && _currentItems.length >= 3) {
      return _currentItems.sublist(1, _currentItems.length - 1);
    }
    return _currentItems
        .where((item) => item.route != '_watchtower_menu')
        .toList();
  }

  bool _handleDockSlot(int slot) {
    if (!_isVisible() || _menuOpen) return false;
    final targets = _numberTargets;
    if (slot < 1 || slot > targets.length) return false;
    HapticFeedback.selectionClick();
    widget.onDestinationSelected(targets[slot - 1].route);
    return true;
  }

  bool _focusDock() {
    if (!_isVisible()) return false;
    final from = FocusManager.instance.primaryFocus;
    final dockContext = _dockFocus.context;
    if (from == null ||
        from is FocusScopeNode ||
        from.context == null ||
        dockContext == null) {
      return false;
    }
    if (ModalRoute.of(from.context!) != ModalRoute.of(dockContext)) {
      return false;
    }
    return TvFocusMover.focusFirstWithin(_dockFocus);
  }

  bool _isVisible() {
    if (widget.isLongPressed) return false;
    final loc = widget.location;
    if (loc != null && !_validLocations.contains(loc)) return false;
    // Persistent dock: it no longer hides on scroll, inactivity, or while
    // the drawer is being swiped open — it stays on the page at all times.
    return true;
  }

  bool _isActive(String route) {
    if (route == '_watchtower_menu') return _menuOpen;
    final loc = widget.location;
    // The Hub entry replaces every individual library destination on the dock,
    // so it must read as selected whenever the current route is one of those
    // libraries. Comparing the raw route left Hub unhighlighted at launch.
    if (route == '_enableLibSwitch') {
      return loc != null && libLocationRegex.hasMatch(loc);
    }
    return loc == route;
  }


  // The pill has to fit what _DockItemWidget stacks — icon, label and active
  // dot — at the current text scale. A fixed height cut the labels off and
  // painted the overflow stripes over the dock on a 411 dp phone.
  double _dockHeight(BuildContext context, double dockScale) {
    final double iconSize = (widget.ref.watch(navIconSizeProvider) * dockScale)
        .clamp(16.0, 36.0)
        .toDouble();
    final bool showLabels = widget.ref.watch(navShowLabelsProvider);
    final bool editMode = widget.ref.watch(navEditModeProvider);
    final double labelHeight = showLabels
        ? MediaQuery.textScalerOf(context).scale(10.5 * dockScale)
        : 0.0;
    // Active dot (3 + 4) or, in edit mode, the drag handle (3 + 12).
    final double tailHeight = editMode ? 15 * dockScale : 7 * dockScale;
    final double itemHeight =
        8.0 +
        iconSize +
        (showLabels ? 3 * dockScale + labelHeight : 0.0) +
        tailHeight;
    const double pillPadding = 10.0;
    final double base =
        _baseDockHeight * dockScale + (dockScale > 1.0 ? 6.0 : 0.0);
    return math.max(base, itemHeight + pillPadding + 2.0);
  }

  List<_DockItemData> _buildItems(BuildContext context) {
    final l10n = context.l10n;
    final d = widget.dest;
    final items = <_DockItemData>[];

    // ── Respect the user-configured navigation order from dest ──────────────
    // dest already carries the correct order (from navigationOrderStateProvider)
    // including any _enableLibSwitch / _disableLibSwitch replacements.
    // Iterate it directly so the floating dock matches the classic dock and rail.
    for (final route in d) {
      switch (route) {
        case '/WatchtowerHome':
          items.add(
            _DockItemData(
              route: '/WatchtowerHome',
              label: l10n.nav_home,
              icon: Broken.home_1,
              activeIcon: Broken.home_2,
            ),
          );
        case '/AnimeLibrary':
          items.add(
            _DockItemData(
              route: '/AnimeLibrary',
              label: l10n.home_tab_anime,
              icon: Broken.video_octagon,
              activeIcon: Broken.video_square,
            ),
          );
        case '/MoviesLibrary':
          items.add(
            _DockItemData(
              route: '/MoviesLibrary',
              label: l10n.nav_movies,
              icon: Broken.video_square,
              activeIcon: Broken.video_square,
            ),
          );
        case '/SeriesLibrary':
          items.add(
            _DockItemData(
              route: '/SeriesLibrary',
              label: l10n.nav_series,
              icon: Broken.video_square,
              activeIcon: Broken.video_square,
            ),
          );
        case '/MangaLibrary':
          items.add(
            _DockItemData(
              route: '/MangaLibrary',
              label: l10n.manga,
              icon: Broken.book_1,
              activeIcon: Broken.book_square,
            ),
          );
        case '/NovelLibrary':
          items.add(
            _DockItemData(
              route: '/NovelLibrary',
              label: l10n.novel,
              icon: Broken.text,
              activeIcon: Broken.note_text,
            ),
          );
        case '/MusicLibrary':
          items.add(
            _DockItemData(
              route: '/MusicLibrary',
              label: l10n.nav_music,
              icon: Broken.music_playlist,
              activeIcon: Broken.music_circle,
            ),
          );
        case '/MusicLibraryPage':
          items.add(
            _DockItemData(
              route: '/MusicLibraryPage',
              label: l10n.nav_music,
              icon: Broken.music_playlist,
              activeIcon: Broken.music_circle,
            ),
          );
        case '/GameLibrary':
          items.add(
            _DockItemData(
              route: '/GameLibrary',
              label: l10n.nav_games,
              icon: Broken.gameboy,
              activeIcon: Broken.gameboy,
            ),
          );
        case '/Library':
          items.add(
            _DockItemData(
              route: '/Library',
              label: l10n.library,
              icon: Broken.book_1,
              activeIcon: Broken.book_square,
            ),
          );
        case '/browse':
          items.add(
            _DockItemData(
              route: '/browse',
              label: l10n.browse,
              icon: Broken.global_search,
              activeIcon: Broken.global,
            ),
          );
        case '/history':
          items.add(
            _DockItemData(
              route: '/history',
              label: l10n.history,
              icon: Broken.clock_1,
              activeIcon: Broken.clock,
            ),
          );
        case '/settings':
          items.add(
            _DockItemData(
              route: '/settings',
              label: l10n.more,
              icon: Broken.setting_2,
              activeIcon: Broken.setting,
            ),
          );
        case '/updates':
          items.add(
            _DockItemData(
              route: '/updates',
              label: l10n.updates,
              icon: Broken.notification,
              activeIcon: Broken.notification_bing,
            ),
          );
        case '/trackerLibrary':
          items.add(
            _DockItemData(
              route: '/trackerLibrary',
              label: l10n.tracking,
              icon: Broken.presention_chart,
              activeIcon: Broken.chart_21,
            ),
          );
        case '/discover':
          items.add(
            _DockItemData(
              route: '/discover',
              label: l10n.nav_discover,
              icon: Broken.discover_1,
              activeIcon: Broken.discover,
            ),
          );
        case '/marketplace':
          items.add(
            _DockItemData(
              route: '/marketplace',
              label: l10n.extensions,
              icon: Broken.element_4,
              activeIcon: Broken.element_3,
            ),
          );
        case '/marketplace/plugins':
          items.add(
            _DockItemData(
              route: '/marketplace/plugins',
              label: l10n.nav_plugin,
              icon: Broken.element_4,
              activeIcon: Broken.element_3,
            ),
          );
        case '/marketplace/search':
          items.add(
            _DockItemData(
              route: '/marketplace/search',
              label: l10n.nav_search,
              icon: Broken.search_normal_1,
              activeIcon: Broken.search_normal_1,
            ),
          );
        case '_enableLibSwitch':
          final hubIcons = _hubDockIconsFor(widget.location);
          items.add(
            _DockItemData(
              route: '_enableLibSwitch',
              label: l10n.nav_hub,
              icon: hubIcons.icon,
              activeIcon: hubIcons.selected,
            ),
          );
        case '_disableLibSwitch':
          items.add(
            _DockItemData(
              route: '_disableLibSwitch',
              label: l10n.go_back,
              icon: Broken.arrow_left_2,
              activeIcon: Broken.arrow_left_2,
            ),
          );
        case '_disableMarketplaceSwitch':
          items.add(
            _DockItemData(
              route: '_disableMarketplaceSwitch',
              label: l10n.go_back,
              icon: Broken.arrow_left_2,
              activeIcon: Broken.arrow_left_2,
            ),
          );
        case '_nfileBack':
          items.add(
            _DockItemData(
              route: '_nfileBack',
              label: l10n.go_back,
              icon: Broken.arrow_left_2,
              activeIcon: Broken.arrow_left_2,
            ),
          );
        case '/MusicSearch':
          items.add(
            _DockItemData(
              route: '/MusicSearch',
              label: l10n.nav_music,
              icon: Broken.music_playlist,
              activeIcon: Broken.music_circle,
            ),
          );
      }
    }

    // Every destination is kept: the dock pages them 5 at a time (swipe), so
    // nothing is silently pushed into the overflow menu. The pinned Menu slot
    // is appended after this list.
    items.add(
      _DockItemData(
        route: '_watchtower_menu',
        label: l10n.nav_menu,
        icon: Broken.menu_1,
        activeIcon: Broken.close_circle,
      ),
    );

    return items;
  }

  // Persist a dock reorder. `items` is the visible dock order (destinations
  // first, the pinned Menu slot last), so the moved destination is mapped back
  // onto the full navigation order by position.
  void _reorderDock(int oldIdx, int newIdx, List<_DockItemData> items) {
    final visible = items
        .where((e) => !e.route.startsWith('_'))
        .map((e) => e.route)
        .toList();
    _reorderRoutes(visible, oldIdx, newIdx);
  }

  // Rewrite the positions the given visible routes occupied in the navigation
  // order, keeping every hidden route where it was.
  void _reorderRoutes(List<String> visible, int oldIdx, int newIdx) {
    final order = List<String>.from(
      widget.ref.read(navigationOrderStateProvider),
    );
    if (oldIdx < 0 ||
        oldIdx >= visible.length ||
        newIdx < 0 ||
        newIdx >= visible.length) {
      return;
    }
    final reordered = List<String>.from(visible);
    final moved = reordered.removeAt(oldIdx);
    reordered.insert(newIdx, moved);

    var cursor = 0;
    for (var i = 0; i < order.length && cursor < reordered.length; i++) {
      if (visible.contains(order[i])) {
        order[i] = reordered[cursor++];
      }
    }
    widget.ref.read(navigationOrderStateProvider.notifier).set(order);
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _dockFocus,
      canRequestFocus: false,
      skipTraversal: true,
      child: _buildDock(context),
    );
  }

  Widget _buildDock(BuildContext context) {
    // Rebuild whenever scroll-direction-driven visibility changes.
    widget.ref.watch(dockHiddenProvider);
    _menuOpen = widget.ref.watch(menuOpenProvider);
    // Respect the user-chosen animation speed from advanced nav settings.
    final animSpeed = widget.ref.watch(navAnimSpeedProvider);
    final dockAnimMs = animSpeed == 0
        ? 0
        : animSpeed == 2
        ? 100
        : 220;

    final screenWidth = MediaQuery.sizeOf(context).width;
    final dockScale = _floatingDockScale(screenWidth);
    final itemWidth = _baseItemWidth * dockScale;
    final dockHeight = _dockHeight(context, dockScale);
    final visible = _isVisible();
    final items = visible ? _buildItems(context) : <_DockItemData>[];
    final bottomPad = MediaQuery.of(context).padding.bottom;
    // The pill is placed by this container, so the container has to be tall
    // enough for the pill plus both of its pads. It used to add only the
    // bottom pad and the bottom inset, which left the pill four pixels short
    // whenever the system inset was zero: the SizedBox was squeezed, and the
    // icon/label stack inside each destination was clipped at the bottom.
    const double dockTopPad = 4;
    final double dockBottomPad = _dockBottomPad + bottomPad * 0.5;
    final double totalHeight = visible
        ? dockHeight + dockTopPad + dockBottomPad
        : 0.0;

    final isGlass = widget.ref.read(navDockStyleProvider) == 'immersive';
    final editMode = widget.ref.watch(navEditModeProvider);
    final sideDrawerOpen = widget.ref.watch(sideDrawerOpenProvider);

    // In expanded Hub / Marketplace navigation, detach Back and Menu into
    // their own mini pills flanking the content pill.
    final inSubDock =
        items.length >= 3 &&
        (items.first.route == '_disableLibSwitch' ||
            items.first.route == '_disableMarketplaceSwitch' ||
            items.first.route == '_nfileBack');
    _currentItems = items;
    _inSubDock = inSubDock;

    if ((_menuOpen || sideDrawerOpen) && !inSubDock) {
      // The side menu is open: fold the floating dock into a single round
      // back chip pinned to the bottom-left, clear of the menu sheet.
      final size = 52.0 * dockScale;
      return AnimatedContainer(
        duration: Duration(milliseconds: dockAnimMs),
        curve: Curves.easeInOut,
        height: totalHeight,
        alignment: Alignment.centerLeft,
        padding: EdgeInsets.only(
          left: 16,
          bottom: dockBottomPad,
          top: dockTopPad,
        ),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.55, end: 1),
          duration: Duration(milliseconds: dockAnimMs + 120),
          curve: Curves.easeOutBack,
          builder: (_, value, child) =>
              Transform.scale(scale: value, child: child),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () {
                HapticFeedback.lightImpact();
                widget.ref.read(menuOpenProvider.notifier).state = false;
                widget.ref.read(sideDrawerCloseProvider)?.call();
                widget.ref.read(sideDrawerOpenProvider.notifier).set(false);
              },
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Theme.of(context).colorScheme.surfaceContainerHigh,
                  border: Border.all(
                    color: Theme.of(
                      context,
                    ).colorScheme.primary.withValues(alpha: 0.45),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.18),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Icon(
                  Broken.arrow_left_2,
                  size: 22 * dockScale,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
          ),
        ),
      );
    }

    if (inSubDock) {
      // ONE unified pill: [‹ | content items... | menu]
      // Back is a compact 28px chevron — de-emphasised, not a full slot.
      final backItem = items.first;
      final menuItem = items.last;
      final contentItems = items.sublist(1, items.length - 1);
      // The content zone pages 5 destinations at a time (swipe) so the pill
      // never grows wider than the screen; the back chevron and Menu slot stay
      // pinned. Shrink the item width if needed to fit a full page.
      const _perPage = 5;
      final needsPaging = contentItems.length > _perPage;
      // Guard against narrow/transient layouts where screenWidth - 32 < 80,
      // which would make clamp's upper bound smaller than its lower bound
      // and throw "Invalid argument(s): 80.0".
      final maxPillW = math.max(80.0, screenWidth - 32.0);
      // Fixed chrome: back(32) + sep(9) + sep(9) + menu(itemWidth) + pads(10).
      final chrome = 32.0 + 9 + 9 + itemWidth + 10.0;
      final subItemWidth = needsPaging
          ? math.min(itemWidth, (maxPillW - chrome) / _perPage)
          : itemWidth;
      final rawW = chrome + contentItems.length * subItemWidth;
      final pillWidth = needsPaging
          ? (chrome + _perPage * subItemWidth).clamp(80.0, maxPillW)
          : rawW.clamp(80.0, maxPillW);

      return AnimatedContainer(
        duration: Duration(milliseconds: dockAnimMs),
        curve: Curves.easeInOut,
        height: totalHeight,
        color: Colors.transparent,
        alignment: Alignment.center,
        child: visible
            ? Padding(
                padding: EdgeInsets.only(
                  bottom: dockBottomPad,
                  top: dockTopPad,
                ),
                child: SizedBox(
                  width: pillWidth,
                  height: dockHeight,
                  child: _UnifiedSubDockPill(
                    backItem: backItem,
                    contentItems: contentItems,
                    menuItem: menuItem,
                    itemWidth: subItemWidth,
                    perPage: _perPage,
                    pageController: _pageController,
                    isActive: _isActive,
                    ref: widget.ref,
                    isGlass: isGlass,
                    editMode: editMode,
                    onReorder: (oldIdx, newIdx) => _reorderRoutes(
                      contentItems.map((e) => e.route).toList(),
                      oldIdx,
                      newIdx,
                    ),
                    onTap: (route) {
                      HapticFeedback.lightImpact();
                      widget.onDestinationSelected(route);
                    },
                  ),
                ),
              )
            : const SizedBox.shrink(),
      );
    }

    // Normal mode — single pill.
    // `items` always ends with the pinned Menu slot, so the number of real
    // destinations is `items.length - 1`. More than 5 of them → the dock pages
    // 5 at a time (swipe left/right) with the Menu slot pinned on the right.
    final menuPinned = items.isNotEmpty && items.last.route == '_watchtower_menu';
    final destinationCount = items.length - (menuPinned ? 1 : 0);
    final needsScroll = destinationCount > 5;
    final rawWidth = items.length * itemWidth + _pillHPad * 2;
    // Same guard as above: keep the upper bound >= 80 so clamp never throws
    // on narrow/transient screen widths.
    final maxPillWidth = math.max(80.0, screenWidth - 32.0);
    // Shrink the item width if needed so a full page (5 destinations + Menu)
    // always fits on screen.
    const _perPage = 5;
    final pagedItemWidth = needsScroll
        ? math.min(itemWidth, (maxPillWidth - _pillHPad * 2) / (_perPage + 1))
        : itemWidth;
    final pillWidth = needsScroll
        ? (_perPage + 1) * pagedItemWidth + _pillHPad * 2
        : rawWidth.clamp(80.0, maxPillWidth);

    return AnimatedContainer(
      duration: Duration(milliseconds: dockAnimMs),
      curve: Curves.easeInOut,
      height: totalHeight,
      color: Colors.transparent,
      alignment: Alignment.center,
      child: visible
          ? Padding(
              padding: EdgeInsets.only(
                bottom: dockBottomPad,
                top: dockTopPad,
              ),
              child: SizedBox(
                width: pillWidth,
                height: dockHeight,
                child: _DockPill(
                  items: items,
                  itemWidth: needsScroll ? pagedItemWidth : itemWidth,
                  pageController: _pageController,
                  perPage: _perPage,
                  isActive: _isActive,
                  ref: widget.ref,
                  needsScroll: needsScroll,
                  isGlass: isGlass,
                  editMode: editMode,
                  onReorder: (oldIdx, newIdx) =>
                      _reorderDock(oldIdx, newIdx, items),
                  onTap: (route) {
                    HapticFeedback.lightImpact();
                    widget.onDestinationSelected(route);
                  },
                ),
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}

class _DockPill extends StatelessWidget {
  const _DockPill({
    required this.items,
    required this.itemWidth,
    required this.pageController,
    required this.perPage,
    required this.isActive,
    required this.ref,
    required this.needsScroll,
    required this.isGlass,
    required this.editMode,
    required this.onReorder,
    required this.onTap,
  });

  final List<_DockItemData> items;
  final double itemWidth;
  final PageController pageController;
  final int perPage;
  final bool Function(String) isActive;
  final WidgetRef ref;
  final bool needsScroll;
  final bool isGlass;
  final bool editMode;
  final void Function(int oldIdx, int newIdx) onReorder;
  final void Function(String) onTap;

  int _activeIndex() {
    for (int i = 0; i < items.length; i++) {
      if (isActive(items[i].route)) return i;
    }
    return -1;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;

    Widget buildItem(int index) {
      final item = items[index];
      final active = isActive(item.route);
      return _DockItemWidget(
        item: item,
        active: active,
        ref: ref,
        editMode: editMode,
        onTap: () => onTap(item.route),
      );
    }

    // Edit mode: the real destinations become draggable in place. The Menu
    // slot is pinned outside the reorderable list so it can never be moved.
    final bool menuPinned =
        items.isNotEmpty && items.last.route == '_watchtower_menu';
    final List<_DockItemData> reorderable = menuPinned
        ? items.sublist(0, items.length - 1)
        : items;
    final bool canReorder = editMode && reorderable.length > 1;

    // Paged mode: the pinned Menu slot sits outside the pager, the remaining
    // destinations are split into pages of `perPage` and swiped horizontally.
    final bool menuPinned2 =
        items.isNotEmpty && items.last.route == '_watchtower_menu';
    final List<_DockItemData> paged = menuPinned2
        ? items.sublist(0, items.length - 1)
        : items;
    final int pageCount = (paged.length / perPage).ceil();
    // Jump the pager to the page holding the active destination so the
    // highlighted item is always visible after a route change.
    final int activeIdx = _activeIndex();
    final int activePage = activeIdx < 0
        ? 0
        : (activeIdx / perPage).floor().clamp(0, pageCount - 1);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (pageController.hasClients &&
          pageController.page?.round() != activePage) {
        pageController.jumpToPage(activePage);
      }
    });

    final Widget pagedWidget = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: PageView.builder(
            controller: pageController,
            itemCount: pageCount,
            physics: const ClampingScrollPhysics(),
            itemBuilder: (context, page) {
              final start = page * perPage;
              final end = math.min(start + perPage, paged.length);
              final pageItems = paged.sublist(start, end);
              return Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  for (final item in pageItems)
                    SizedBox(
                      width: itemWidth,
                      child: _DockItemWidget(
                        item: item,
                        active: isActive(item.route),
                        ref: ref,
                        editMode: false,
                        onTap: () => onTap(item.route),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        if (menuPinned2)
          SizedBox(
            width: itemWidth,
            child: _DockItemWidget(
              item: items.last,
              active: isActive(items.last.route),
              ref: ref,
              editMode: false,
              onTap: () => onTap(items.last.route),
            ),
          ),
      ],
    );

    final Widget itemsWidget = canReorder
        ? Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: ReorderableListView.builder(
                  scrollDirection: Axis.horizontal,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  buildDefaultDragHandles: true,
                  itemExtent: itemWidth,
                  onReorderItem: (oldIdx, newIdx) {
                    HapticFeedback.selectionClick();
                    onReorder(oldIdx, newIdx);
                  },
                  itemCount: reorderable.length,
                  itemBuilder: (context, index) => SizedBox(
                    key: ValueKey(reorderable[index].route),
                    width: itemWidth,
                    child: _DockItemWidget(
                      item: reorderable[index],
                      active: isActive(reorderable[index].route),
                      ref: ref,
                      editMode: true,
                      onTap: () => onTap(reorderable[index].route),
                    ),
                  ),
                ),
              ),
              if (menuPinned)
                SizedBox(
                  width: itemWidth,
                  child: _DockItemWidget(
                    item: items.last,
                    active: isActive(items.last.route),
                    ref: ref,
                    editMode: false,
                    onTap: () => onTap(items.last.route),
                  ),
                ),
            ],
          )
        : needsScroll
        ? pagedWidget
        : Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: List.generate(
              items.length,
              (index) => SizedBox(width: itemWidth, child: buildItem(index)),
            ),
          );

    final decoration = BoxDecoration(
      // Floating pill is TRANSPARENT in dark mode — only a subtle border +
      // shadow + blur. In light mode a transparent bar over light content is
      // unreadable, so it keeps a solid surface fill and a stronger border.
      color: isGlass
          ? (isDark ? Colors.transparent : cs.surface.withValues(alpha: 0.92))
          : cs.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(26),
      border: Border.all(
        color: isDark
            ? Colors.white.withValues(alpha: isGlass ? 0.14 : 0.09)
            : Colors.black.withValues(alpha: 0.14),
        width: 1.0,
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: isDark ? 0.55 : 0.16),
          blurRadius: 28,
          spreadRadius: -4,
          offset: const Offset(0, 8),
        ),
        BoxShadow(
          color: Colors.black.withValues(alpha: isDark ? 0.20 : 0.06),
          blurRadius: 6,
          spreadRadius: 0,
          offset: const Offset(0, 2),
        ),
      ],
    );

    Widget pill = Container(
      decoration: decoration,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: itemsWidget,
      ),
    );

    if (isGlass) {
      pill = ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: pill,
        ),
      );
    }

    return pill;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Unified sub-dock pill: back chevron | content items | menu — ONE pill only.
// ─────────────────────────────────────────────────────────────────────────────

class _UnifiedSubDockPill extends StatelessWidget {
  const _UnifiedSubDockPill({
    required this.backItem,
    required this.contentItems,
    required this.menuItem,
    required this.itemWidth,
    required this.perPage,
    required this.pageController,
    required this.isActive,
    required this.ref,
    required this.isGlass,
    required this.editMode,
    required this.onReorder,
    required this.onTap,
  });

  final _DockItemData backItem;
  final List<_DockItemData> contentItems;
  final _DockItemData menuItem;
  final double itemWidth;
  final int perPage;
  final PageController pageController;
  final bool Function(String) isActive;
  final WidgetRef ref;
  final bool isGlass;
  final bool editMode;
  final void Function(int, int) onReorder;
  final void Function(String) onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;

    final decoration = BoxDecoration(
      // Solid in light mode (readability over light content), transparent in
      // dark mode where the blur alone is enough.
      color: isGlass
          ? (isDark ? Colors.transparent : cs.surface.withValues(alpha: 0.92))
          : cs.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(26),
      border: Border.all(
        color: isDark
            ? Colors.white.withValues(alpha: isGlass ? 0.14 : 0.09)
            : Colors.black.withValues(alpha: 0.14),
        width: 1.0,
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: isDark ? 0.55 : 0.16),
          blurRadius: 28,
          spreadRadius: -4,
          offset: const Offset(0, 8),
        ),
        BoxShadow(
          color: Colors.black.withValues(alpha: isDark ? 0.20 : 0.06),
          blurRadius: 6,
          spreadRadius: 0,
          offset: const Offset(0, 2),
        ),
      ],
    );

    // Thin vertical divider between zones
    Widget divider() => Container(
      width: 0.5,
      height: 26,
      margin: const EdgeInsets.symmetric(horizontal: 4),
      color: isDark
          ? Colors.white.withValues(alpha: 0.13)
          : Colors.black.withValues(alpha: 0.10),
    );

    // Compact back — 32px slot, icon right-of-center so it's close to divider.
    final backBtn = GestureDetector(
      onTap: () => onTap(backItem.route),
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 32,
        height: double.infinity,
        child: Center(
          child: Icon(
            Broken.arrow_left_3,
            size: 22,
            color: isDark
                ? Colors.white.withValues(alpha: 0.42)
                : Colors.black.withValues(alpha: 0.36),
          ),
        ),
      ),
    );

    // Content items — reorderable while edit mode is on, paged (5 per page)
    // when there are more than a page's worth.
    final needsPaging = contentItems.length > perPage;
    final int pageCount = (contentItems.length / perPage).ceil();
    final int activeIdx = contentItems.indexWhere((e) => isActive(e.route));
    final int activePage = activeIdx < 0
        ? 0
        : (activeIdx / perPage).floor().clamp(0, math.max(0, pageCount - 1));
    if (needsPaging) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (pageController.hasClients &&
            pageController.page?.round() != activePage) {
          pageController.jumpToPage(activePage);
        }
      });
    }

    final Widget contentWidget = editMode && contentItems.length > 1
        ? ReorderableListView.builder(
            scrollDirection: Axis.horizontal,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: true,
            itemExtent: itemWidth,
            onReorderItem: (oldIdx, newIdx) {
              HapticFeedback.selectionClick();
              onReorder(oldIdx, newIdx);
            },
            itemCount: contentItems.length,
            itemBuilder: (context, index) => SizedBox(
              key: ValueKey(contentItems[index].route),
              width: itemWidth,
              child: _DockItemWidget(
                item: contentItems[index],
                active: isActive(contentItems[index].route),
                ref: ref,
                editMode: true,
                onTap: () => onTap(contentItems[index].route),
              ),
            ),
          )
        : needsPaging
        ? PageView.builder(
            controller: pageController,
            itemCount: pageCount,
            physics: const ClampingScrollPhysics(),
            itemBuilder: (context, page) {
              final start = page * perPage;
              final end = math.min(start + perPage, contentItems.length);
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final item in contentItems.sublist(start, end))
                    SizedBox(
                      width: itemWidth,
                      child: _DockItemWidget(
                        item: item,
                        active: isActive(item.route),
                        ref: ref,
                        onTap: () => onTap(item.route),
                      ),
                    ),
                ],
              );
            },
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: contentItems
                .map(
                  (item) => SizedBox(
                    width: itemWidth,
                    child: _DockItemWidget(
                      item: item,
                      active: isActive(item.route),
                      ref: ref,
                      onTap: () => onTap(item.route),
                    ),
                  ),
                )
                .toList(),
          );

    Widget pill = Container(
      decoration: decoration,
      // Tight left pad (4) so chevron hugs the edge; slightly more right pad (6).
      padding: const EdgeInsets.only(left: 4, right: 6, top: 4, bottom: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          backBtn,
          divider(),
          Expanded(child: contentWidget),
          divider(),
          SizedBox(
            width: itemWidth,
            child: _DockItemWidget(
              item: menuItem,
              active: isActive(menuItem.route),
              ref: ref,
              onTap: () => onTap(menuItem.route),
            ),
          ),
        ],
      ),
    );

    if (isGlass) {
      pill = ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: pill,
        ),
      );
    }

    return pill;
  }
}

// ── Classic NavigationBar dock ────────────────────────────────────────────────

class _ClassicDock extends StatelessWidget {
  const _ClassicDock({
    required this.dest,
    required this.currentIndex,
    required this.buildDestinations,
    required this.ref,
    required this.onDestinationSelected,
  });

  final List<String> dest;
  final int currentIndex;
  final List<Widget> Function(WidgetRef, List<String>, BuildContext)
  buildDestinations;
  final WidgetRef ref;
  final void Function(int) onDestinationSelected;

  @override
  Widget build(BuildContext context) {
    final destinations = buildDestinations(ref, dest, context);
    if (destinations.isEmpty) return const SizedBox.shrink();
    final safeIdx = currentIndex.clamp(0, destinations.length - 1);
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return NavigationBarTheme(
      data: NavigationBarThemeData(
        backgroundColor: isDark
            ? cs.surface.withValues(alpha: 0.88)
            : cs.surface.withValues(alpha: 0.92),
        indicatorColor: cs.primary.withValues(alpha: 0.14),
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 56,
        shadowColor: Colors.transparent,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle>((states) {
          final sel = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 10.5,
            fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
            color: sel
                ? cs.primary
                : (isDark
                      ? Colors.white.withValues(alpha: 0.58)
                      : Colors.black.withValues(alpha: 0.52)),
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith<IconThemeData>((states) {
          final sel = states.contains(WidgetState.selected);
          return IconThemeData(
            color: sel
                ? cs.primary
                : (isDark
                      ? Colors.white.withValues(alpha: 0.62)
                      : Colors.black.withValues(alpha: 0.55)),
            size: 22,
          );
        }),
      ),
      child: NavigationBar(
        // Default 500 ms makes the indicator slide diagonally when items change;
        // 150 ms keeps it snappy without feeling instant.
        animationDuration: const Duration(milliseconds: 150),
        selectedIndex: safeIdx,
        onDestinationSelected: onDestinationSelected,
        destinations: destinations,
      ),
    );
  }
}

// ─── Rounded variant wrapper for _ClassicDock ────────────────────────────────
/// When [isRounded] is true, clips the [NavigationBar] with large top-corner
/// radii to produce the "Rounded Full" style.
class _RoundedOrClassicDock extends StatelessWidget {
  const _RoundedOrClassicDock({
    required this.isRounded,
    required this.dest,
    required this.currentIndex,
    required this.buildDestinations,
    required this.ref,
    required this.onDestinationSelected,
  });

  final bool isRounded;
  final List<String> dest;
  final int currentIndex;
  final List<Widget> Function(WidgetRef, List<String>, BuildContext)
  buildDestinations;
  final WidgetRef ref;
  final void Function(int) onDestinationSelected;

  @override
  Widget build(BuildContext context) {
    final base = _ClassicDock(
      dest: dest,
      currentIndex: currentIndex,
      buildDestinations: buildDestinations,
      ref: ref,
      onDestinationSelected: onDestinationSelected,
    );
    final Widget shaped = isRounded
        ? ClipRRect(
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(22),
              topRight: Radius.circular(22),
            ),
            child: base,
          )
        : base;
    final menuOpen =
        ref.watch(menuOpenProvider) || ref.watch(sideDrawerOpenProvider);
    // Blur + semi-transparent background (background opacity set in _ClassicDock)
    return AnimatedSlide(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      offset: menuOpen ? const Offset(0.47, 0) : Offset.zero,
      child: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: shaped,
        ),
      ),
    );
  }
}

class _DockItemWidget extends StatelessWidget {
  const _DockItemWidget({
    required this.item,
    required this.active,
    required this.ref,
    required this.onTap,
    this.editMode = false,
  });

  final _DockItemData item;
  final bool active;
  final WidgetRef ref;
  final VoidCallback onTap;
  final bool editMode;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = cs.primary;
    final inactiveColor = isDark
        ? Colors.white.withValues(alpha: 0.45)
        : Colors.black.withValues(alpha: 0.52);

    final iconColor = active ? accent : inactiveColor;
    final labelColor = active ? accent : inactiveColor;
    final showLabels = ref.watch(navShowLabelsProvider);
    final dockScale = _floatingDockScale(MediaQuery.sizeOf(context).width);
    final iconSize = (ref.watch(navIconSizeProvider) * dockScale)
        .clamp(16.0, 36.0)
        .toDouble();

    Widget iconWidget = Icon(
      active ? item.activeIcon : item.icon,
      color: iconColor,
      size: iconSize,
    );

    if (item.route == '/updates') {
      iconWidget = _UpdatesBadgeWidget(icon: iconWidget, ref: ref);
    } else if (item.route == '/browse') {
      iconWidget = _ExtensionBadgeWidget(icon: iconWidget, ref: ref);
    }

    final spacing = ref.watch(navItemSpacingProvider);
    final haptic = ref.watch(navHapticProvider);
    final animSpeed = ref.watch(navAnimSpeedProvider);
    final itemAnimMs = animSpeed == 0
        ? 0
        : animSpeed == 2
        ? 80
        : 180;
    final l10n = context.l10n;
    final _descriptions = {
      '_enableLibSwitch': l10n.nav_desc_hub,
      '_disableLibSwitch': l10n.nav_desc_hub_back,
      '/Library': l10n.nav_desc_library,
      '/AnimeLibrary': l10n.nav_desc_watch,
      '/MoviesLibrary': l10n.nav_desc_movies,
      '/SeriesLibrary': l10n.nav_desc_series,
      '/MangaLibrary': l10n.nav_desc_manga,
      '/NovelLibrary': l10n.nav_desc_novel,
      '/MusicLibrary': l10n.nav_desc_music,
      '/GameLibrary': l10n.nav_desc_games,
      '/WatchtowerHome': l10n.nav_desc_home,
      '/browse': l10n.nav_desc_browse,
      '/history': l10n.nav_desc_history,
      '/settings': l10n.nav_desc_settings,
      '/updates': l10n.nav_desc_updates,
      '/trackerLibrary': l10n.nav_desc_tracking,
      '_watchtower_menu': l10n.nav_desc_menu,
    };

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        focusColor: const Color(0xFFFFC857).withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(14),
        onLongPress: editMode
          ? null
          : () {
              if (haptic) HapticFeedback.mediumImpact();
              final desc = _descriptions[item.route] ?? item.label;
              botToast(desc);
            },
        child: AnimatedContainer(
        duration: Duration(milliseconds: itemAnimMs),
        curve: Curves.easeOutCubic,
        margin: EdgeInsets.symmetric(horizontal: spacing / 2),
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedScale(
              scale: active ? 1.12 : 1.0,
              duration: Duration(milliseconds: itemAnimMs),
              curve: Curves.easeOutCubic,
              child: iconWidget,
            ),
            if (showLabels) ...[
              SizedBox(height: 3 * dockScale),
              Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 10.5 * dockScale,
                  height: 1.0,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  color: labelColor,
                  letterSpacing: 0.1,
                ),
              ),
            ],
            // Active indicator dot — bottom of item. In edit mode it is
            // replaced by a drag affordance so the reorder target is obvious.
            if (editMode)
              Padding(
                padding: EdgeInsets.only(top: 3 * dockScale),
                child: Icon(
                  Broken.menu_1,
                  size: 12 * dockScale,
                  color: cs.onSurface.withValues(alpha: 0.55),
                ),
              )
            else
              AnimatedContainer(
                duration: Duration(milliseconds: itemAnimMs),
                width: active ? 4 * dockScale : 0,
                height: active ? 4 * dockScale : 0,
                margin: EdgeInsets.only(top: active ? 3 * dockScale : 0),
                decoration: BoxDecoration(
                  color: active ? accent : Colors.transparent,
                  shape: BoxShape.circle,
                ),
              ),
          ],
        ),
      ),
      ),
    );
  }
}

class _ExtensionBadgeWidget extends ConsumerWidget {
  const _ExtensionBadgeWidget({required this.icon, required this.ref});

  final Widget icon;
  final WidgetRef ref;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hideItems = ref.watch(hideItemsStateProvider);
    // The badge is opt-out: "Afficher le nombre de chapitres non lus sur
    // l'icône des mises à jour".
    if (!ref.watch(libraryUnreadBadgeProvider)) return icon;

    return StreamBuilder(
      stream: isar.sources
          .filter()
          .isActiveEqualTo(true)
          .optional(
            hideItems.contains("/MangaLibrary"),
            (q) => q.not().itemTypeEqualTo(ItemType.manga),
          )
          .optional(
            hideItems.contains("/AnimeLibrary"),
            (q) => q.not().itemTypeEqualTo(ItemType.anime),
          )
          .optional(
            hideItems.contains("/NovelLibrary"),
            (q) => q.not().itemTypeEqualTo(ItemType.novel),
          )
          .optional(
            hideItems.contains("/MusicLibrary"),
            (q) => q.not().itemTypeEqualTo(ItemType.music),
          )
          .optional(
            hideItems.contains("/GameLibrary"),
            (q) => q.not().itemTypeEqualTo(ItemType.game),
          )
          .watch(fireImmediately: true),
      builder: (context, snapshot) {
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return icon;
        }

        final entries = snapshot.data!
            .where(
              (element) =>
                  compareVersions(element.version!, element.versionLast!) < 0,
            )
            .toList();

        if (entries.isEmpty) {
          return icon;
        }

        return Badge(label: Text("${entries.length}"), child: icon);
      },
    );
  }
}

class _UpdatesBadgeWidget extends ConsumerWidget {
  const _UpdatesBadgeWidget({required this.icon, required this.ref});

  final Widget icon;
  final WidgetRef ref;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hideItems = ref.watch(hideItemsStateProvider);
    // Opt-out: "Afficher le nombre de chapitres non lus sur l'icône des
    // mises à jour". When off, the icon renders without its counter badge.
    if (!ref.watch(libraryUnreadBadgeProvider)) return icon;

    return StreamBuilder(
      // Stream the collection unfiltered: a `chapter(...)` link filter on the
      // nullable `Chapter.isRead` is rejected at runtime by isar_community
      // (same reason `downloadedChapterIds` reads without a filter). The real
      // cost was not the row count but the `chapter.loadSync()` +
      // `manga.loadSync()` pair the old builder ran per row, on the UI thread,
      // on every collection change — this badge sits on the always-visible
      // dock, so that N+1 was felt on every tap.
      stream: isar.updates.where().watch(fireImmediately: true),
      builder: (context, snapshot) {
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return icon;
        }

        // Resolve item types and read flags with two batched queries instead
        // of walking the `Update.chapter` / `Chapter.manga` links per row
        // (each is a synchronous Isar query on the UI thread).
        final rows = snapshot.data!;
        final mangasById = loadMangasByIds(rows.map((e) => e.mangaId));
        final chaptersByManga = loadChaptersByMangaIds(
          rows.map((e) => e.mangaId),
        );
        var count = 0;
        for (final element in rows) {
          final itemType = mangasById[element.mangaId]?.itemType;
          final hidden =
              (itemType == ItemType.manga &&
                  hideItems.contains("/MangaLibrary")) ||
              (itemType == ItemType.anime &&
                  hideItems.contains("/AnimeLibrary")) ||
              (itemType == ItemType.novel &&
                  hideItems.contains("/NovelLibrary"));
          if (hidden) continue;
          final chapter = (chaptersByManga[element.mangaId] ?? const <Chapter>[])
              .where((c) => c.name == element.chapterName)
              .firstOrNull;
          if (!(chapter?.isRead ?? false)) count++;
        }

        if (count == 0) {
          return icon;
        }

        return Badge(label: Text("$count"), child: icon);
      },
    );
  }
}
