import 'package:watchtower/utils/log/logger.dart';
import 'package:watchtower/modules/profile/account_store.dart';
import 'dart:async';
import 'dart:io' if (dart.library.js_interop) 'package:watchtower/utils/io_stub.dart';
import 'package:watchtower/modules/manga/reader/services/volume_key_channel.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:extended_image/extended_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:watchtower/services/session_restore.dart';
import 'package:watchtower/main.dart';
import 'package:watchtower/models/chapter.dart';
import 'package:watchtower/models/settings.dart';
import 'package:watchtower/utils/window/desktop_fullscreen.dart';
import 'package:watchtower/modules/manga/reader/manga_spread_layout.dart';
import 'package:watchtower/modules/manga/reader/mixins/reader_gestures.dart';
import 'package:watchtower/modules/manga/reader/providers/crop_borders_provider.dart';
import 'package:watchtower/modules/manga/reader/services/page_navigation_service.dart';
import 'package:watchtower/modules/manga/reader/mixins/reader_memory_management.dart';
import 'package:watchtower/modules/manga/reader/tv/tv_panel_view.dart';
import 'package:watchtower/modules/manga/reader/tv/tv_reader_mode.dart';
import 'package:watchtower/tv/remote_action.dart';
import 'package:watchtower/tv/tv_key_router.dart';
import 'package:watchtower/modules/manga/reader/tv/tv_reader_prefs.dart';
import 'package:watchtower/modules/manga/reader/tv/tv_reader_settings.dart';
import 'package:watchtower/modules/manga/reader/tv/tv_spread_layout.dart';
import 'package:watchtower/modules/manga/reader/tv/tv_spread_view.dart';
import 'package:watchtower/modules/manga/reader/u_chap_data_preload.dart';
import 'package:watchtower/modules/manga/reader/widgets/double_page_view.dart';
import 'package:watchtower/modules/manga/reader/widgets/chapter_sheet.dart';
import 'package:watchtower/modules/manga/reader/widgets/reader_app_bar.dart';
import 'package:watchtower/modules/manga/reader/widgets/reader_lock_overlay.dart';
import 'package:watchtower/modules/manga/reader/widgets/reader_bottom_bar.dart';
import 'package:watchtower/modules/manga/reader/widgets/reader_tv_quick_rail.dart';
import 'package:watchtower/modules/manga/reader/widgets/reader_tv_side_rail.dart';
import 'package:watchtower/modules/manga/reader/widgets/reader_gesture_handler.dart';
import 'package:watchtower/modules/manga/reader/widgets/reader_settings_modal.dart';
import 'package:watchtower/modules/manga/reader/widgets/auto_scroll_button.dart';
import 'package:watchtower/modules/manga/reader/widgets/page_indicator.dart';
import 'package:watchtower/modules/manga/reader/widgets/image_actions_dialog.dart';
import 'package:watchtower/modules/more/settings/reader/providers/reader_prefs_provider.dart';
import 'package:watchtower/modules/more/settings/reader/providers/reader_state_provider.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:watchtower/modules/manga/reader/providers/push_router.dart';
import 'package:watchtower/services/get_chapter_pages.dart';
import 'package:watchtower/utils/chapter_link.dart';
import 'package:watchtower/utils/extensions/build_context_extensions.dart';
import 'package:watchtower/modules/manga/reader/image_view_paged.dart';
import 'package:watchtower/modules/manga/reader/providers/reader_controller_provider.dart';
import 'package:watchtower/modules/manga/reader/widgets/circular_progress_indicator_animate_rotate.dart';
import 'package:watchtower/modules/manga/reader/widgets/transition_view_paged.dart';
import 'package:watchtower/modules/more/settings/reader/reader_screen.dart';
import 'package:watchtower/modules/manga/reader/providers/manga_reader_provider.dart';
import 'package:watchtower/modules/manga/reader/image_view_webtoon.dart';
import 'package:watchtower/modules/widgets/progress_center.dart';
import 'package:watchtower/modules/widgets/offline_content_state.dart';
import 'package:photo_view/photo_view.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:window_manager/window_manager.dart';
import 'package:watchtower/utils/constant.dart';
import 'package:watchtower/utils/tv.dart';

typedef DoubleClickAnimationListener = void Function();

/// Helper Notifier for the per-instance reader-mode provider.
/// Used instead of the removed StateProvider<ReaderMode?> from Riverpod 3.x.
class _ReaderModeNotifier extends Notifier<ReaderMode?> {
  @override
  ReaderMode? build() => null;

  /// Riverpod keeps `state` protected, so writes from the reader view go
  /// through this method instead of touching `notifier).state` directly.
  void setMode(ReaderMode? mode) => state = mode;
}

class MangaReaderView extends ConsumerStatefulWidget {
  final int chapterId;
  const MangaReaderView({super.key, required this.chapterId});

  @override
  ConsumerState<MangaReaderView> createState() => _MangaReaderViewState();
}

class _MangaReaderViewState extends ConsumerState<MangaReaderView> {
  @override
  void initState() {
    super.initState();
    SessionRestore.instance.noteScreen('mangaReader', {
      'chapterId': widget.chapterId,
    });
    AccountStore.instance.recordChapterOpened();
    // Refresh a provider that already holds this chapter's pages (a prior
    // reader session, a preload). Done *before* the first `build` watches it:
    // a post-frame callback ran after that first watch had already started the
    // fetch, so every open invalidated the in-flight request and fired a second
    // `getChapterPages` for the same chapter — two extension calls, two CDN
    // round-trips, and the duplicate API hit that rate-limited MKissa. When the
    // provider does not exist yet this is a no-op, so a fresh open fetches once.
    ref.invalidate(mangaReaderProvider(widget.chapterId));
  }

  @override
  Widget build(BuildContext context) {
    final chapterData = ref.watch(mangaReaderProvider(widget.chapterId));

    return chapterData.when(
      loading: () => scaffoldWith(context, const ProgressCenter()),
      error: (error, _) => scaffoldWith(
        context,
        isOfflineContentError(error)
            ? const OfflineContentState()
            : Center(child: Text(error.toString())),
        restoreUi: isOfflineContentError(error),
      ),
      data: (data) {
        final chapter = data.chapter;
        final model = data.pages;
        // ── Reader session log ──────────────────────────────────────
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final mangaName = chapter.manga.value?.name ?? 'inconnu';
          final chapName = chapter.name ?? 'inconnu';
          AppLogger.log(
            'Ouvre: "$mangaName" — ch. $chapName (${model.pageUrls.length} pages)',
            tag: LogTag.reader,
          );
        });

        if (model.pageUrls.isEmpty &&
            !(chapter.manga.value?.isLocalArchive ?? false)) {
          return scaffoldWith(
            context,
            const OfflineContentState(),
            restoreUi: true,
          );
        }

        return MangaChapterPageGallery(
          chapter: chapter,
          chapterUrlModel: model,
        );
      },
    );
  }

  Widget scaffoldWith(
    BuildContext context,
    Widget body, {
    bool restoreUi = false,
  }) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text(''),
        leading: BackButton(
          onPressed: () {
            if (restoreUi) {
              SystemChrome.setEnabledSystemUIMode(
                SystemUiMode.manual,
                overlays: SystemUiOverlay.values,
              );
            }
            Navigator.of(context).pop();
          },
        ),
      ),
      body: body,
    );
  }
}

class MangaChapterPageGalleryState {
  static void setNavigatingToChapter() {
    _MangaChapterPageGalleryState._isNavigatingToChapter = true;
  }
}

class MangaChapterPageGallery extends ConsumerStatefulWidget {
  const MangaChapterPageGallery({
    super.key,
    required this.chapter,
    required this.chapterUrlModel,
  });
  final GetChapterPagesModel chapterUrlModel;

  final Chapter chapter;

  @override
  ConsumerState createState() {
    return _MangaChapterPageGalleryState();
  }
}

class _MangaChapterPageGalleryState
    extends ConsumerState<MangaChapterPageGallery>
    with
        TickerProviderStateMixin,
        WidgetsBindingObserver,
        ReaderMemoryManagement,
        PageNavigationMixin {
  late AnimationController _scaleAnimationController;
  late Animation<double> _animation;

  late ReaderController _readerController = ref.read(
    readerControllerProvider(chapter: chapter).notifier,
  );

  bool isDesktop = !kIsWeb && (Platform.isMacOS || Platform.isLinux || Platform.isWindows);

  final Stopwatch _readingStopwatch = Stopwatch();

  /// "Animer les transitions de page" preference, mirrored from the settings
  /// record read in [build]. Cached so continuous-mode navigation (which runs
  /// on every volume key / tap) does not re-deserialize the whole settings
  /// record each time.
  bool _animateTransitions = true;

  /// Visible viewport size, captured in [build]. Continuous-mode navigation
  /// scrolls by a fraction of this (Mihon's `smoothScrollBy`).
  Size _viewportSize = Size.zero;

  /// True when the platform reports a D-pad / remote as the primary input.
  bool _isTv = false;

  final GlobalKey<TvSpreadViewState> _tvSpreadKey = GlobalKey();
  final GlobalKey<TvPanelViewState> _tvPanelKey = GlobalKey();
  Timer? _tvAutoScrollTimer;
  Timer? _pageEntryTimer;
  String _pageEntry = '';
  double _tvZoomFactor = 1.0;
  List<List<int>>? _tvPairsCache;
  List<UChapDataPreload>? _tvPairsSource;

  /// Axis the continuous list scrolls along, captured in [build]. A page step
  /// moves by the viewport's width when horizontal, its height otherwise.
  Axis _continuousScrollAxis = Axis.vertical;

  // ── Android TV ──────────────────────────────────────────────────────────
  bool _firstPageSolo = false;
  double _tvPageZoom = 1.0;

  /// Focus target used when the TV rail appears: the settings button.
  final FocusNode _tvSettingsFocusNode = FocusNode(
    debugLabel: 'tv-reader-settings',
  );

  // ── Volume-button navigation ───────────────────────────────────────────
  bool _volumeListenerActive = false;
  int _volumeEnableGeneration = 0;

  /// Ownership token returned by [VolumeKeyChannel.enable], handed back on
  /// dispose so a chapter change cannot have the old reader cancel the new
  /// reader's subscription.
  Object? _volumeToken;

  /// The reader's key handler, kept in a field because
  /// `HardwareKeyboard.removeHandler` matches on identity.
  ReaderKeyboardHandler? _keyboardHandler;

  /// Set while the handler is registered on `HardwareKeyboard`.
  bool _keyboardHandlerRegistered = false;

  /// Single tear-off of [_claimVolumeKey].
  ///
  /// `HardwareKeyboard.removeHandler` matches with `identical`, so the same
  /// closure object must be used for both add and remove. Recreating the
  /// tear-off per call risks leaving the handler registered after dispose.
  late final bool Function(KeyEvent) _volumeKeyCallback = _claimVolumeKey;

  /// Flag to prevent fullscreen from being disabled when navigating between
  /// chapters via pushReplacement. The old widget's dispose runs after the new
  /// widget is created, which would clobber the new reader's fullscreen state.
  static bool _isNavigatingToChapter = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tv =
        MediaQuery.maybeOf(context)?.navigationMode ==
        NavigationMode.directional;
    if (tv != _isTv) {
      _isTv = tv;
      _tvPairsCache = null;
      _tvPairsSource = null;
    }
  }

  @override
  void dispose() {
    TvReaderPrefs.instance.removeListener(_onTvPrefsChanged);
    _tvAutoScrollTimer?.cancel();
    _tvChromeTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _readingStopwatch.stop();
    _readerController.setMangaHistoryUpdate(
      readingTimeSeconds: _readingStopwatch.elapsed.inSeconds,
    );
    _rebuildDetail.close();
    _doubleClickAnimationController.dispose();
    _scaleAnimationController.dispose();
    _failedToLoadImage.dispose();
    _autoScroll.value = false;
    _autoScroll.dispose();
    _autoScrollPage.dispose();
    _itemPositionsListener.itemPositions.removeListener(_readProgressListener);
    _photoViewController.dispose();
    _photoViewScaleStateController.dispose();
    _extendedController.dispose();
    _keyboardFocusNode.dispose();
    _tvSettingsFocusNode.dispose();
    if (_keyboardHandlerRegistered) {
      HardwareKeyboard.instance.removeHandler(_volumeKeyCallback);
      _keyboardHandlerRegistered = false;
      _keyboardHandler = null;
      debugPrint(
        '[ReaderVolumeKeys] event=flutter_handler_removed reason=reader_disposed',
      );
    }
    clearGestureDetailsCache();
    if (_isNavigatingToChapter) {
      _isNavigatingToChapter = false;
    } else if (isDesktop) {
      setFullScreen(value: false);
    } else {
      SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.manual,
        overlays: SystemUiOverlay.values,
      );
    }
    // Tear down volume listener and restore system volume UI
    _volumeEnableGeneration++;
    if (_volumeListenerActive) {
      _volumeListenerActive = false;
      unawaited(VolumeKeyChannel.disable(_volumeToken));
      _volumeToken = null;
    }
    _connectivitySub?.cancel();
    _tapZonesOverlayTimer?.cancel();
    _einkFlashTimer?.cancel();
    _pageEntryTimer?.cancel();
    _restoreRotation();
    discordRpc?.showIdleText();
    final actualIdx = _isContinuousReaderMode(ref.read(_currentReaderMode))
        ? (_currentIndex ?? 0)
        : _pageViewToActualIndex(_currentIndex ?? 0);
    final index = pages[actualIdx].index;
    if (index != null) {
      _readerController.setPageIndex(
        _isDoublePageActive ? index : _geCurrentIndex(index),
        true,
        totalPages: _chapterUrlModel.pageUrls.length,
      );
    }
    disposePreloadManager();
    _readerController.close();
    WakelockPlus.disable();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _readingStopwatch.stop();
      final actualIdx = _isContinuousReaderMode(ref.read(_currentReaderMode))
          ? (_currentIndex ?? 0)
          : _pageViewToActualIndex(_currentIndex ?? 0);
      final index = pages[actualIdx].index;
      if (index != null) {
        _readerController.setPageIndex(
          _isDoublePageActive ? index : _geCurrentIndex(index),
          true,
          totalPages: _chapterUrlModel.pageUrls.length,
        );
      }
    } else if (state == AppLifecycleState.resumed) {
      _readingStopwatch.start();
    }
  }

  late final _autoScroll = ValueNotifier(
    _readerController.autoScrollValues().$1,
  );
  late final _autoScrollPage = ValueNotifier(_autoScroll.value);
  late GetChapterPagesModel _chapterUrlModel = widget.chapterUrlModel;

  late Chapter chapter = attachChapterManga(widget.chapter);

  final _failedToLoadImage = ValueNotifier<bool>(false);

  late int? _currentIndex = _readerController.getPageIndex();

  late final ItemScrollController _itemScrollController =
      ItemScrollController();
  final ScrollOffsetController _pageOffsetController = ScrollOffsetController();
  final ItemPositionsListener _itemPositionsListener =
      ItemPositionsListener.create();

  late AnimationController _doubleClickAnimationController;

  Animation<double>? _doubleClickAnimation;
  late DoubleClickAnimationListener _doubleClickAnimationListener;
  List<double> doubleTapScales = <double>[1.0, 2.0];
  final StreamController<double> _rebuildDetail =
      StreamController<double>.broadcast();
  @override
  void initState() {
    super.initState();
    _readingStopwatch.start();
    _doubleClickAnimationController = AnimationController(
      duration: _doubleTapAnimationDuration(),
      vsync: this,
    );
    _scaleAnimationController = AnimationController(
      duration: _doubleTapAnimationDuration(),
      vsync: this,
    );
    _animation = Tween(begin: 1.0, end: 2.0).animate(
      CurvedAnimation(curve: Curves.ease, parent: _scaleAnimationController),
    );
    _animation.addListener(() => _photoViewController.scale = _animation.value);
    _itemPositionsListener.itemPositions.addListener(_readProgressListener);
    initPageNavigation(
      itemScrollController: _itemScrollController,
      scrollOffsetController: _pageOffsetController,
      extendedController: _extendedController,
      viewportSize: () => _viewportSize,
      scrollAxis: () => _continuousScrollAxis,
    );
    // Seed the reader mode before the first build: `_initCurrentIndex` only
    // publishes it after an `await`, and the gallery reads the provider with
    // `ref.watch(...)!`. Every reader open therefore threw a null check on its
    // first frame and painted the error box over the pages.
    ref
        .read(_currentReaderMode.notifier)
        .setMode(_readerController.getReaderMode());
    _initCurrentIndex();
    discordRpc?.showChapterDetails(ref, chapter);
    WidgetsBinding.instance.addObserver(this);
    _initWakelock();
    _initVolumeButtonNavigation();
    // Size-detected TVs (no Leanback flag and no TV_BUILD_SHA) do not know
    // they are TVs until the first frame. Retry there so volume zoom works
    // even when the generic page-volume setting is off.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (isTvUi(context)) _initVolumeButtonNavigation();
    });
    _applyReaderRotation();
    _initConnectivity();
    _initReaderPrefs();
    TvReaderPrefs.instance.addListener(_onTvPrefsChanged);
  }

  void _onTvPrefsChanged() {
    if (!mounted || !_isTv) return;
    _tvPairsCache = null;
    setState(() {});
    // The volume listener is normally enabled from initState, before the TV
    // preference has been read. TV volume keys are always scroll now.
    _initVolumeButtonNavigation();
  }

  // ── Reader preference effects ────────────────────────────────────────────

  /// Wires the reader preferences that have a visible effect: the tap-zone
  /// overlay shown at open, the E-ink page-change flash, and the reading-mode
  /// picker. Values are cached so the hot page-change path does not read the
  /// Hive box on every page.
  void _initReaderPrefs() {
    _einkFlash = ref.read(einkFlashOnPageChangeProvider);
    if (ref.read(showTapZonesOverlayProvider)) {
      _showTapZonesOverlay = true;
      _tapZonesOverlayTimer = Timer(const Duration(milliseconds: 1600), () {
        if (mounted) setState(() => _showTapZonesOverlay = false);
      });
    }
  }

  /// Briefly paints the screen white so e-ink panels clear their ghosting.
  void _flashForEink() {
    if (!_einkFlash || !mounted) return;
    _einkFlashTimer?.cancel();
    setState(() => _flashEinkNow = true);
    _einkFlashTimer = Timer(const Duration(milliseconds: 60), () {
      if (mounted) setState(() => _flashEinkNow = false);
    });
  }

  bool _flashEinkNow = false;

  // ── Rotation / cutout ────────────────────────────────────────────────────

  /// Applies the "Rotation par défaut" reader preference. Only the non-free
  /// options touch the platform; "Libre" leaves orientation untouched.
  Future<void> _applyReaderRotation() async {
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return;
    final rotation = ref.read(readerRotationProvider);
    switch (rotation) {
      case 'portrait':
        await SystemChrome.setPreferredOrientations(
          [DeviceOrientation.portraitUp, DeviceOrientation.portraitDown],
        );
      case 'landscape':
        await SystemChrome.setPreferredOrientations(
          [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight],
        );
      default: // free
        await SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    }
  }

  /// Gives orientation control back to the rest of the app on exit, otherwise
  /// a portrait-locked reader would keep the whole app in portrait.
  void _restoreRotation() {
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return;
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
  }

  // ── Wi-Fi-only preloading ────────────────────────────────────────────────

  List<ConnectivityResult> _connectivity = const [];
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;

  void _initConnectivity() {
    if (!ref.read(loadAheadOnlyOnWifiProvider)) return;
    final connectivity = Connectivity();
    connectivity.checkConnectivity().then((r) {
      if (mounted) _connectivity = r;
    });
    _connectivitySub = connectivity.onConnectivityChanged.listen((r) {
      _connectivity = r;
    });
  }

  /// False when the "Précharger uniquement en Wi-Fi" option is on and the
  /// device is currently on mobile data. Prefetching is skipped so the reader
  /// does not burn the user's data plan.
  bool get _mayPreloadAhead {
    if (!ref.read(loadAheadOnlyOnWifiProvider)) return true;
    final c = _connectivity;
    if (c.isEmpty) return true; // not resolved yet — don't block reading
    return c.contains(ConnectivityResult.wifi) ||
        c.contains(ConnectivityResult.ethernet);
  }

  /// Resolves the chapter the "next chapter" action should open, honouring the
  /// "Passer les chapitres marqués comme lus" and "Ignorer les chapitres en
  /// double" preferences. Walks the chapter list from the current one towards
  /// the end (chapter lists are stored newest-first, so a *higher* index is an
  /// older chapter, which is what "next" means while reading).
  Chapter? _resolveNextChapter() {
    // "Passer les chapitres filtrés" → walk only the chapters the user's
    // filter settings leave visible.
    final skipFiltered = ref.read(skipFilteredChaptersProvider);
    final chapters = skipFiltered
        ? _readerController.getManga().getFilteredChapterList()
        : _readerController.getManga().getAllChapterList();
    var start = -1;
    for (var i = 0; i < chapters.length; i++) {
      if (chapters[i].id == _readerController.chapter.id) {
        start = i;
        break;
      }
    }
    if (start < 0) return _readerController.getNextChapter();

    final skipRead = ref.read(skipReadChaptersProvider);
    final skipDup = ref.read(skipDuplicateChaptersProvider);
    final seenNumbers = <String>{};
    for (var i = 0; i <= start; i++) {
      final n = chapters[i].name?.trim().toLowerCase();
      if (n != null && n.isNotEmpty) seenNumbers.add(n);
    }

    for (var i = start + 1; i < chapters.length; i++) {
      final c = chapters[i];
      if (skipRead && (c.isRead ?? false)) continue;
      final n = c.name?.trim().toLowerCase();
      if (skipDup && n != null && n.isNotEmpty && seenNumbers.contains(n)) {
        continue;
      }
      return c;
    }
    return _readerController.getNextChapter();
  }

  /// Keeps the global hardware-key handler in step with the reader.
  ///
  /// The volume keys are claimed through `HardwareKeyboard.instance`, not
  /// through the focus tree: a focus node only receives keys while it holds
  /// focus, and Flutter redispatches an unclaimed key to the platform, which
  /// is exactly how a volume press ended up raising the system volume instead
  /// of turning the page. Registering globally means the reader claims the key
  /// wherever focus happens to be.
  void _syncKeyboardHandler(
    ReaderKeyboardHandler handler, {
    required bool volumeNavEnabled,
  }) {
    if (!volumeNavEnabled) {
      if (_keyboardHandlerRegistered) {
        HardwareKeyboard.instance.removeHandler(_volumeKeyCallback);
        _keyboardHandlerRegistered = false;
        debugPrint(
          '[ReaderVolumeKeys] event=flutter_handler_removed reason=preference_disabled',
        );
      }
      _keyboardHandler = null;
      return;
    }
    // The handler is rebuilt on every build and captures the current
    // callbacks. `_volumeKeyCallback` is the registered listener and reads this
    // field, so swapping the field is enough — registering again would leave
    // duplicate listeners behind.
    _keyboardHandler = handler;
    if (!_keyboardHandlerRegistered) {
      HardwareKeyboard.instance.addHandler(_volumeKeyCallback);
      _keyboardHandlerRegistered = true;
      debugPrint(
        '[ReaderVolumeKeys] event=flutter_handler_registered enabled=true',
      );
    }
  }

  /// Adapts [HardwareKeyboard]'s `bool` handler signature to the reader's
  /// handler.
  ///
  /// While the screen is locked the key is still claimed but does nothing:
  /// letting it through would raise the system volume, which is exactly the
  /// behaviour the lock is there to prevent.
  bool _claimVolumeKey(KeyEvent event) {
    final handler = _keyboardHandler;
    if (handler == null) return false;
    final claimed = _isLocked
        ? handler.claimsVolumeKey(event)
        : handler.claimVolumeKeyEvent(event);
    if (claimed && event is KeyDownEvent) {
      debugPrint(
        '[ReaderVolumeKeys] event=flutter_key_claimed key=${event.logicalKey.keyLabel} locked=$_isLocked',
      );
    }
    return claimed;
  }

  /// Wires hardware volume keys to page navigation.
  ///
  /// Direction: Vol↑ = previous page, Vol↓ = next page (inverted when the
  /// "Inverser les boutons de volume" setting is on). Keys are intercepted by
  /// the host activity, so the system volume never changes.
  Future<void> _initVolumeButtonNavigation() async {
    if (_volumeListenerActive) return;
    final generation = ++_volumeEnableGeneration;
    final tvVolumeKeys = isTvBuild || _isTv;
    final volumeNavEnabled =
        ref.read(volumeButtonNavigationStateProvider) || tvVolumeKeys;
    if (!volumeNavEnabled) {
      debugPrint(
        '[ReaderVolumeKeys] event=enable_skipped preference=false',
      );
      return;
    }

    final token = await VolumeKeyChannel.enable(
      (direction) => _handleVolumeKey(
        direction,
        source: 'android_event_channel',
      ),
    );
    if (token == null) {
      debugPrint(
        '[ReaderVolumeKeys] event=native_bridge_unavailable preference=true',
      );
      return;
    }
    if (!mounted ||
        generation != _volumeEnableGeneration ||
        !ref.read(volumeButtonNavigationStateProvider)) {
      debugPrint(
        '[ReaderVolumeKeys] event=native_bridge_disabled reason=reader_replaced_or_preference_off',
      );
      await VolumeKeyChannel.disable(token);
      return;
    }
    _volumeToken = token;
    _volumeListenerActive = true;
    debugPrint(
      '[ReaderVolumeKeys] event=native_bridge_ready generation=$generation',
    );
  }

  /// Turns a volume-key direction into a page step.
  ///
  /// Fed by two mutually exclusive sources: the native host (which swallows the
  /// key, so Flutter never sees it) and the keyboard fallback in
  /// [ReaderKeyboardHandler] (which only fires when the host did not swallow
  /// it). Exactly one of them runs per press, so this must not depend on which
  /// one did.
  void _handleVolumeKey(int direction, {required String source}) {
    final directionLabel = direction > 0 ? 'up' : 'down';
    if (!mounted) {
      debugPrint(
        '[ReaderVolumeKeys] event=navigation_ignored source=$source direction=$directionLabel reason=reader_unmounted',
      );
      return;
    }
    if (_isLocked) {
      debugPrint(
        '[ReaderVolumeKeys] event=navigation_ignored source=$source direction=$directionLabel reason=reader_locked',
      );
      return;
    }

    if (_isTv) {
      // Fixed TV mapping: volume up scrolls up, volume down scrolls down.
      _handleChannelScroll(-direction);
      return;
    }

    final invert = ref.read(invertVolumeButtonNavigationStateProvider);
    final readerMode = ref.read(_currentReaderMode);
    if (readerMode == null) {
      debugPrint(
        '[ReaderVolumeKeys] event=navigation_ignored source=$source direction=$directionLabel reason=reader_mode_unresolved',
      );
      return;
    }
    final index = _currentIndex;
    if (!PageNavigationService.canNavigateWithVolumeKey(
      readerMode: readerMode,
      currentIndex: index,
    )) {
      debugPrint(
        '[ReaderVolumeKeys] event=navigation_ignored source=$source direction=$directionLabel reason=page_not_ready mode=$readerMode index=$index',
      );
      return;
    }

    final goNext = VolumeKeyChannel.volumeKeyGoesToNextPage(
      direction: direction,
      invert: invert,
    );
    debugPrint(
      '[ReaderVolumeKeys] event=navigation source=$source direction=$directionLabel mode=$readerMode index=$index goNext=$goNext',
    );

    if (PageNavigationService.isContinuousMode(readerMode)) {
      // Continuous readers scroll by a fraction of the viewport and must always
      // move, even while the first/last visible item has not changed yet (the
      // index guards in [nextPage]/[previousPage] would swallow the key).
      if (goNext) {
        navigationService.scrollForward(animated: _animateTransitions);
      } else {
        navigationService.scrollBackward(animated: _animateTransitions);
      }
      return;
    }

    if (index == null) return;
    if (goNext) {
      navigationService.nextPage(
        readerMode: readerMode,
        currentIndex: index,
        maxPages: _pageViewPageCount,
        animate: _animateTransitions,
      );
    } else {
      navigationService.previousPage(
        readerMode: readerMode,
        currentIndex: index,
        animate: _animateTransitions,
      );
    }
  }

  void _initWakelock() {
    final keepOn = (isar.settings.getSync(kSettingsId) ?? Settings()).keepScreenOnReader ?? true;
    if (keepOn) {
      WakelockPlus.enable();
    }
  }

  // final double _horizontalScaleValue = 1.0;
  bool _isNextChapterPreloading = false;
  bool _isPrevChapterPreloading = false;

  /// Guard flag: suppresses [_readProgressListener] during scroll position
  /// adjustment after prepending previous-chapter pages.
  bool _isAdjustingScroll = false;

  late int pagePreloadAmount = ref.read(pagePreloadAmountStateProvider);
  late bool _isBookmarked = _readerController.getChapterBookmarked();

  bool _isLastPageTransition = false;
  final _currentReaderMode =
      NotifierProvider<_ReaderModeNotifier, ReaderMode?>(_ReaderModeNotifier.new);
  PageMode? _pageMode;
  bool _isView = false;

  /// Screen lock: while on, every tap zone and hardware key that turns a page
  /// is ignored, so a stray touch or a volume press cannot lose the reader's
  /// place. Locking also hides the bars, so the only thing left on screen is
  /// the floating padlock, which is the way out.
  bool _isLocked = false;

  Alignment _scalePosition = Alignment.center;

  // ── Preferences with a visible effect at open / on page change ──────────
  /// Tap-zone overlay shown briefly when the reader opens.
  bool _showTapZonesOverlay = false;
  Timer? _tapZonesOverlayTimer;
  /// Auto-hide of the TV chrome (app bar + rail). Reset on every interaction.
  Timer? _tvChromeTimer;
  bool _tvSettingsOpen = false;
  /// E-ink flash: a short white frame drawn on every page change.
  bool _einkFlash = false;
  Timer? _einkFlashTimer;
  /// Last scroll offset used by the continuous-mode auto-hide of the menu.
  double _lastMenuHideOffset = 0;
  /// Reading-mode picker shown at open when the preference is on.
  bool _readingModePickerShown = false;
  final PhotoViewController _photoViewController = PhotoViewController();
  final PhotoViewScaleStateController _photoViewScaleStateController =
      PhotoViewScaleStateController();

  /// Pages whose crop has already been requested (tracked by identity, not
  /// index: prepending a previous chapter shifts every index).
  final Set<UChapDataPreload> _cropBorderCheckList = <UChapDataPreload>{};

  /// Owns the reader's keyboard focus. Created once and disposed with the
  /// state: building a fresh `FocusNode` on every frame leaked a node per
  /// rebuild and let the focus drift off the reader (arrow keys, F11 and the
  /// volume keys then went to whatever grabbed focus next).
  final FocusNode _keyboardFocusNode = FocusNode(
    debugLabel: 'manga-reader-keyboard',
  );

  void _onScaleEnd(
    BuildContext context,
    ScaleEndDetails details,
    PhotoViewControllerValue controllerValue,
  ) {
    if (controllerValue.scale! < 1) {
      _photoViewScaleStateController.reset();
    }
  }

  late final _extendedController = ExtendedPageController(
    initialPage: _currentIndex!,
  );

  double get pixelRatio => View.of(context).devicePixelRatio;

  Size get size => View.of(context).physicalSize / pixelRatio;
  Alignment _computeAlignmentByTapOffset(Offset offset) {
    return Alignment(
      (offset.dx - size.width / 2) / (size.width / 2),
      (offset.dy - size.height / 2) / (size.height / 2),
    );
  }

  Axis _scrollDirection = Axis.vertical;
  bool _isReverseHorizontal = false;

  Color _backgroundColor(BuildContext context) =>
      Theme.of(context).scaffoldBackgroundColor.withValues(alpha: 0.9);

  void _setFullScreen({bool? value}) async {
    if (isDesktop) {
      value = await windowManager.isFullScreen();
      setFullScreen(value: !value);
    }
    ref.read(fullScreenReaderStateProvider.notifier).set(!value!);
  }

  @override
  Widget build(BuildContext context) {
    // React to the volume-key toggle immediately: flipping it in the reader
    // settings sheet must start/stop the hardware listener without reopening
    // the chapter.
    ref.listen<bool>(volumeButtonNavigationStateProvider, (_, enabled) {
      if (!mounted) return;
      if (enabled) {
        _initVolumeButtonNavigation();
      } else {
        // Invalidate a pending native handshake too, not just an already-live
        // listener, so a late EventChannel acknowledgement cannot re-enable it.
        _volumeEnableGeneration++;
        if (_volumeListenerActive) {
          _volumeListenerActive = false;
          unawaited(VolumeKeyChannel.disable(_volumeToken));
          _volumeToken = null;
        }
      }
    });
    final backgroundColor = ref.watch(backgroundColorStateProvider);
    final fullScreenReader = ref.watch(fullScreenReaderStateProvider);
    final cropBorders = ref.watch(cropBordersStateProvider);
    final readerMode = ref.watch(_currentReaderMode);
    _animateTransitions = ref.watch(animatePageTransitionsStateProvider);
    _viewportSize = MediaQuery.sizeOf(context);
    final isTv = isTvUi(context);
    final tvScale = isTv
        ? ref.watch(tvTextScaleProvider).clamp(1.0, 1.75).toDouble()
        : 1.0;
    final tvSideRail = isTv ? ref.watch(tvSideRailProvider) : 'off';
    _isTv = isTv;
    _firstPageSolo = isTv && ref.watch(tvFirstPageSoloProvider);
    final tvRailEnabled = isTv && tvSideRail != 'off';
    final tvActionRailWidth = ReaderTvActionRail.widthFor(tvScale) + 16;
    final tvQuickRailWidth = ReaderTvQuickRail.widthFor(tvScale) + 8;
    // Both margins carry controls: the action rail on one side and the compact
    // mode/text strip on the other. Content is offset by the real widths so a
    // hidden rail never reflows the page.
    final tvLeftRailWidth = !tvRailEnabled
        ? 0.0
        : tvSideRail == 'right'
        ? tvQuickRailWidth
        : tvActionRailWidth;
    final tvRightRailWidth = !tvRailEnabled
        ? 0.0
        : tvSideRail == 'right'
        ? tvActionRailWidth
        : tvQuickRailWidth;
    final tvChapterPosition = _readerController.getChapterIndex();
    final tvChapterCount = _readerController.getChaptersLength(
      tvChapterPosition.$2,
    );
    final bool isHorizontalContinuaous =
        readerMode == ReaderMode.horizontalContinuous ||
        readerMode == ReaderMode.horizontalContinuousRTL;
    _continuousScrollAxis = isHorizontalContinuaous
        ? Axis.horizontal
        : Axis.vertical;
    // TV cinema is a strip too, even when the saved mode is paged. Cropping
    // there changes page heights after layout and makes the strip reflow, so
    // it must follow the same no-crop rule as every continuous reader.
    if (cropBorders && !_isContinuousMode() && !_tvCinemaActive) {
      // Pass a flat [pages] index: the paged view counts double-page spreads
      // (one index = two pages), the continuous list counts pages.
      final flatCenter = _isContinuousMode()
          ? (_currentIndex ?? 0)
          : _pageViewToActualIndex(_currentIndex ?? 0);
      _processCropBorders(center: flatCenter);
    }

    final l10n = l10nLocalizations(context)!;
    // Safety net for the volume keys. When the host swallows them Flutter never
    // sees a key event, so these callbacks stay silent; when it does not (the
    // sink arrived late, an OEM activity intercepts first, a non-Android
    // build), the keys reach the framework and are consumed here instead of
    // moving the system volume.
    final tvVolumeKeys = _isTv;
    final volumeNavEnabled =
        ref.watch(volumeButtonNavigationStateProvider) || tvVolumeKeys;
    final handler = ReaderKeyboardHandler(
      onVolumeUp: volumeNavEnabled
          ? () => _handleVolumeKey(1, source: 'flutter_hardware_keyboard')
          : null,
      onVolumeDown: volumeNavEnabled
          ? () => _handleVolumeKey(-1, source: 'flutter_hardware_keyboard')
          : null,
      onDigit: _isTv ? _handlePageDigit : null,
      onPreviousPage: () {
        if (_isLocked) return;
        if (_tvPanelActive) {
          _tvPanelKey.currentState?.previous();
          return;
        }
        if (_tvSingleActive || _tvSpreadActive) {
          _tvSpreadKey.currentState?.previous();
          return;
        }
        if (_tvCinemaActive || _tvHorizontalActive) {
          _tvContinuousStep(-1);
          return;
        }
        navigationService.previousPage(
          readerMode: readerMode!,
          currentIndex: _currentIndex!,
          animate: _animateTransitions,
        );
      },
      onNextPage: () {
        if (_isLocked) return;
        if (_tvPanelActive) {
          _tvPanelKey.currentState?.next();
          return;
        }
        if (_tvSingleActive || _tvSpreadActive) {
          _tvSpreadKey.currentState?.next();
          return;
        }
        if (_tvCinemaActive || _tvHorizontalActive) {
          _tvContinuousStep(1);
          return;
        }
        navigationService.nextPage(
          readerMode: readerMode!,
          currentIndex: _currentIndex!,
          maxPages: _pageViewPageCount,
          animate: _animateTransitions,
        );
      },
      onScrollUp: _isTv ? () => _handleChannelScroll(-1) : null,
      onScrollDown: _isTv ? () => _handleChannelScroll(1) : null,
      onToggleAutoScroll: _tvCinemaActive ? _toggleTvAutoScroll : null,
      onToggleControls: _isViewFunction,
      onEscape: () {
        if (_isLocked) {
          _toggleScreenLock();
          return;
        }
        if (_isView) {
          _hideTvChrome();
          return;
        }
        _goBack(context);
      },
      onToggleUi: () {
        if (_isLocked) {
          _toggleScreenLock();
          return;
        }
        _isViewFunction();
      },
      onZoomIn: _tvZoomIn,
      onZoomOut: _tvZoomOut,
      onZoomReset: _tvZoomReset,
      uiVisible: _isView,
      tvMode: _isTv,
      onFullScreen: () => _setFullScreen(),
      onNextChapter: () {
        if (_isLocked) return;
        bool hasNextChapter = _readerController.getChapterIndex().$1 != 0;
        if (hasNextChapter) {
          _isNavigatingToChapter = true;
          pushReplacementMangaReaderView(
            context: context,
            chapter:
                _resolveNextChapter() ?? _readerController.getNextChapter(),
          );
        }
      },
      onPreviousChapter: () {
        if (_isLocked) return;
        bool hasPrevChapter =
            _readerController.getChapterIndex().$1 + 1 !=
            _readerController.getChaptersLength(
              _readerController.getChapterIndex().$2,
            );
        if (hasPrevChapter) {
          _isNavigatingToChapter = true;
          pushReplacementMangaReaderView(
            context: context,
            chapter: _readerController.getPrevChapter(),
          );
        }
      },
    );
    _syncKeyboardHandler(handler, volumeNavEnabled: volumeNavEnabled);
    return TvActionRegion(
      onAction: _handleTvReaderAction,
      activate: () {
        if (_isLocked) {
          _toggleScreenLock();
          return;
        }
        _isViewFunction();
      },
      child: handler.wrapWithKeyboardListener(
      isReverseHorizontal: _tvReverse,
      focusNode: _keyboardFocusNode,
      child: NotificationListener<UserScrollNotification>(
        onNotification: (notification) {
          if (notification.direction == ScrollDirection.idle) {
            // On TV the chrome has its own auto-hide timer; reacting to a
            // settle notification would hide it as soon as it appears.
            if (_isView && !_isTv) {
              _isViewFunction();
            }
          }
          // "Sensibilité pour masquer le menu lors du défilement" — continuous
          // modes only. Scrolling down past the sensitivity threshold hides the
          // menu, scrolling back up brings it back.
          if (_isContinuousMode()) {
            final offset = notification.metrics.pixels;
            final delta = offset - _lastMenuHideOffset;
            _lastMenuHideOffset = offset;
            final sensitivity = ref.read(continuousMenuHideSensitivityProvider);
            final threshold = switch (sensitivity) {
              0 => 240.0,
              1 => 120.0,
              _ => 48.0,
            };
            if (delta > threshold && _isView) {
              _isViewFunction();
            } else if (delta < -threshold && !_isView) {
              _isViewFunction();
            }
          }

          return true;
        },
        child: Material(
          child: SafeArea(
            top: !fullScreenReader,
            bottom: false,
            // "Utiliser la zone de l'encoche" off → keep content out of the
            // cutout by forcing padding on the sides.
            left: !ref.watch(readerCutoutProvider),
            right: !ref.watch(readerCutoutProvider),
            child: ValueListenableBuilder(
              valueListenable: _failedToLoadImage,
              builder: (context, failedToLoadImage, child) {
                return Stack(
                  children: [
                    Positioned.fill(
                      // Keep the panel and the page in separate columns. The
                      // gutter is driven by the rail being enabled (not by its
                      // visibility) so the page does not resize when the
                      // chrome auto-hides.
                      left: tvLeftRailWidth,
                      right: tvRightRailWidth,
                      child: ClipRect(
                        child: Transform.scale(
                          scale: _tvPageZoom,
                          child: _tvSingleActive
                          ? TvSpreadView(
                              key: _tvSpreadKey,
                              pages: pages,
                              pairs: _tvSinglePairs,
                              currentPage: _currentIndex ?? 0,
                              reverse: _tvReverse,
                              backgroundColor: backgroundColor,
                              onPageChanged: _onPageChanged,
                              onPageSized: _onTvPageSized,
                            )
                          : _tvPanelActive
                          ? TvPanelView(
                              key: _tvPanelKey,
                              pages: pages,
                              pageIndex: _currentIndex ?? 0,
                              rtl: _tvReverse,
                              backgroundColor: backgroundColor,
                              onPageChanged: _onPageChanged,
                              zoom: _tvZoomFactor,
                              totalPages: _currentChapterPageCount,
                            )
                          : _tvSpreadActive
                          ? TvSpreadView(
                              key: _tvSpreadKey,
                              pages: pages,
                              pairs: _tvPairs,
                              currentPage: _currentIndex ?? 0,
                              reverse: _tvReverse,
                              backgroundColor: backgroundColor,
                              onPageChanged: _onPageChanged,
                              onPageSized: _onTvPageSized,
                              zoom: _tvZoomFactor,
                            )
                          : (_isContinuousMode() ||
                                _tvCinemaActive ||
                                _tvHorizontalActive)
                        ? ImageViewWebtoon(
                            pages: pages,
                            itemScrollController: _itemScrollController,
                            scrollOffsetController: _pageOffsetController,
                            itemPositionsListener: _itemPositionsListener,
                            scrollDirection:
                                _tvCinemaActive || !_tvHorizontalActive
                                ? Axis.vertical
                                : Axis.horizontal,
                            // "Nombre de pages à précharger" drives *how early*
                            // the next/previous chapter is fetched, not how much
                            // decoded bitmap the viewport keeps resident. Using
                            // the raw value here meant 20 preloaded pages = 20
                            // screen-heights of live images, which is what made
                            // the reader lag and crash at high preload counts.
                            // The cache window is capped to a few screens; the
                            // pages beyond it are fetched and evicted normally.
                            minCacheExtent: pagePreloadAmount.clamp(1, 4) *
                                context.height(1),
                            initialScrollIndex: _readerController
                                .getPageIndex(),
                            physics: const ClampingScrollPhysics(),
                            onLongPressData: (data) {
                              if (!ref.read(longPressActionsProvider)) return;
                              final manga = widget.chapter.manga.value;
                              if (manga == null) return;
                              ImageActionsDialog.show(
                                context: context,
                                data: data,
                                manga: manga,
                                chapterName: widget.chapter.name ?? '',
                              );
                            },
                            onFailedToLoadImage: (value) {
                              // // Handle failed image loading
                              // if (_failedToLoadImage.value != value &&
                              //     context.mounted) {
                              //   _failedToLoadImage.value = value;
                              // }
                            },
                            backgroundColor: backgroundColor,
                            isDoublePageMode:
                                !_tvCinemaActive &&
                                _pageMode == PageMode.doublePage &&
                                !isHorizontalContinuaous,
                            isHorizontalContinuous:
                                !_tvCinemaActive &&
                                (isHorizontalContinuaous ||
                                    _tvHorizontalActive),
                            readerMode:
                                ref.watch(_currentReaderMode) ??
                                ReaderMode.vertical,
                            photoViewController: _photoViewController,
                            photoViewScaleStateController:
                                _photoViewScaleStateController,
                            scalePosition: _scalePosition,
                            onScaleEnd: (details) => _onScaleEnd(
                              context,
                              details,
                              _photoViewController.value,
                            ),
                            onDoubleTapDown: (offset) => _toggleScale(offset),
                            onDoubleTap: () {},
                            webtoonSidePadding: _tvCinemaActive
                                ? 0
                                : ref.watch(
                                    webtoonSidePaddingStateProvider,
                                  ),
                            showPageGaps: _tvCinemaActive
                                ? false
                                : ref.watch(showPageGapsStateProvider),
                            forceFitWidth: _tvCinemaActive,
                            reverse: _tvCinemaActive
                                ? false
                                : _isReverseHorizontal,
                            tvMode: _isTv,
                            ambient:
                                _tvCinemaActive &&
                                TvReaderPrefs.instance.ambient,
                            currentPageIndex: _currentIndex ?? 0,
                            viewportWidth:
                                _viewportSize.width -
                                tvLeftRailWidth -
                                tvRightRailWidth,
                            zoom: _tvZoomFactor,
                            onPageSized: _onTvPageSized,
                          )
                        : Material(
                            color: getBackgroundColor(backgroundColor),
                            shadowColor: getBackgroundColor(backgroundColor),
                            child:
                                (_pageMode == PageMode.doublePage &&
                                    !isHorizontalContinuaous)
                                ? ExtendedImageGesturePageView.builder(
                                    controller: _extendedController,
                                    scrollDirection: _scrollDirection,
                                    reverse: _isReverseHorizontal,
                                    physics: const ClampingScrollPhysics(),
                                    canScrollPage: (_) {
                                      return true;
                                    },
                                    itemBuilder: (context, index) {
                                      final spread = mangaSpreadForView(
                                        index,
                                        pages.length,
                                        firstPageSolo: _firstPageSolo,
                                        rightToLeft: _isReverseHorizontal,
                                      );
                                      final pageList = [
                                        spread.leftPage == null
                                            ? null
                                            : pages[spread.leftPage!],
                                        spread.rightPage == null
                                            ? null
                                            : pages[spread.rightPage!],
                                      ];
                                      return DoublePageView.paged(
                                        pages: pageList,
                                        backgroundColor: backgroundColor,
                                        zoomStart: ref.watch(
                                          zoomStartPositionProvider,
                                        ),
                                        doubleTapZoomOut: ref.watch(
                                          doubleTapZoomOutProvider,
                                        ),
                                        onFailedToLoadImage: (val) {
                                          if (_failedToLoadImage.value != val &&
                                              mounted) {
                                            _failedToLoadImage.value = val;
                                          }
                                        },
                                        onLongPressData: (datas) {
                                          ImageActionsDialog.show(
                                            context: context,
                                            data: datas,
                                            manga: widget.chapter.manga.value!,
                                            chapterName: widget.chapter.name!,
                                          );
                                        },
                                      );
                                    },
                                    itemCount: mangaSpreadViewCount(
                                      pages.length,
                                      firstPageSolo: _firstPageSolo,
                                    ),
                                    onPageChanged: _onPageChanged,
                                  )
                                : ExtendedImageGesturePageView.builder(
                                    controller: _extendedController,
                                    scrollDirection: _scrollDirection,
                                    reverse: _isReverseHorizontal,
                                    physics: const ClampingScrollPhysics(),
                                    canScrollPage: (gestureDetails) {
                                      return true;
                                    },
                                    itemBuilder: (BuildContext context, int index) {
                                      if (pages[index].isTransitionPage) {
                                        return TransitionViewPaged(
                                          data: pages[index],
                                        );
                                      }

                                      return ImageViewPaged(
                                        data: pages[index],
                                        loadStateChanged: (state) {
                                          if (state.extendedImageLoadState ==
                                              LoadState.loading) {
                                            final ImageChunkEvent?
                                            loadingProgress =
                                                state.loadingProgress;
                                            final double progress =
                                                loadingProgress
                                                        ?.expectedTotalBytes !=
                                                    null
                                                ? loadingProgress!
                                                          .cumulativeBytesLoaded /
                                                      loadingProgress
                                                          .expectedTotalBytes!
                                                : 0;
                                            return Container(
                                              color: getBackgroundColor(
                                                backgroundColor,
                                              ),
                                              height: context.height(0.8),
                                              child:
                                                  CircularProgressIndicatorAnimateRotate(
                                                    progress: progress,
                                                  ),
                                            );
                                          }
                                          if (state.extendedImageLoadState ==
                                              LoadState.completed) {
                                            if (_failedToLoadImage.value ==
                                                true) {
                                              Future.delayed(
                                                const Duration(
                                                  milliseconds: 10,
                                                ),
                                              ).then(
                                                (value) =>
                                                    _failedToLoadImage.value =
                                                        false,
                                              );
                                            }
                                            return ExtendedImageGesture(
                                              state,
                                              canScaleImage: (_) => true,
                                              imageBuilder:
                                                  (
                                                    Widget image, {
                                                    ExtendedImageGestureState?
                                                    imageGestureState,
                                                  }) {
                                                    return image;
                                                  },
                                            );
                                          }
                                          if (state.extendedImageLoadState ==
                                              LoadState.failed) {
                                            if (_failedToLoadImage.value ==
                                                false) {
                                              Future.delayed(
                                                const Duration(
                                                  milliseconds: 10,
                                                ),
                                              ).then(
                                                (value) =>
                                                    _failedToLoadImage.value =
                                                        true,
                                              );
                                            }
                                            return Container(
                                              color: getBackgroundColor(
                                                backgroundColor,
                                              ),
                                              height: context.height(0.8),
                                              child: Column(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  Text(
                                                    l10n.image_loading_error,
                                                    style: TextStyle(
                                                      color: Colors.white
                                                          .withValues(
                                                            alpha: 0.7,
                                                          ),
                                                    ),
                                                  ),
                                                  Padding(
                                                    padding:
                                                        const EdgeInsets.all(
                                                          8.0,
                                                        ),
                                                    child: GestureDetector(
                                                      onLongPress: () {
                                                        state.reLoadImage();
                                                        _failedToLoadImage
                                                                .value =
                                                            false;
                                                      },
                                                      onTap: () {
                                                        state.reLoadImage();
                                                        _failedToLoadImage
                                                                .value =
                                                            false;
                                                      },
                                                      child: Container(
                                                        decoration: BoxDecoration(
                                                          color: context
                                                              .primaryColor,
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                30,
                                                              ),
                                                        ),
                                                        child: Padding(
                                                          padding:
                                                              const EdgeInsets.symmetric(
                                                                vertical: 8,
                                                                horizontal: 16,
                                                              ),
                                                          child: Text(
                                                            l10n.retry,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            );
                                          }
                                          return const SizedBox.shrink();
                                        },
                                        initGestureConfigHandler: (state) {
                                          return GestureConfig(
                                            inertialSpeed: 200,
                                            inPageView: true,
                                            maxScale: 8,
                                            animationMaxScale: 8,
                                            cacheGesture: true,
                                            hitTestBehavior:
                                                HitTestBehavior.translucent,
                                          );
                                        },
                                        onDoubleTap: (state) {
                                          final Offset? pointerDownPosition =
                                              state.pointerDownPosition;
                                          final double? begin =
                                              state.gestureDetails!.totalScale;
                                          double end;

                                          //remove old
                                          _doubleClickAnimation?.removeListener(
                                            _doubleClickAnimationListener,
                                          );

                                          //stop pre
                                          _doubleClickAnimationController
                                              .stop();

                                          //reset to use
                                          _doubleClickAnimationController
                                              .reset();

                                          if (begin == doubleTapScales[0]) {
                                            end = doubleTapScales[1];
                                          } else {
                                            end = doubleTapScales[0];
                                          }

                                          _doubleClickAnimationListener = () {
                                            state.handleDoubleTap(
                                              scale:
                                                  _doubleClickAnimation!.value,
                                              doubleTapPosition:
                                                  pointerDownPosition,
                                            );
                                          };

                                          _doubleClickAnimation =
                                              Tween(
                                                begin: begin,
                                                end: end,
                                              ).animate(
                                                CurvedAnimation(
                                                  curve: Curves.ease,
                                                  parent:
                                                      _doubleClickAnimationController,
                                                ),
                                              );

                                          _doubleClickAnimation!.addListener(
                                            _doubleClickAnimationListener,
                                          );

                                          _doubleClickAnimationController
                                              .forward();
                                        },
                                        onLongPressData: (datas) {
                                          ImageActionsDialog.show(
                                            context: context,
                                            data: datas,
                                            manga: widget.chapter.manga.value!,
                                            chapterName: widget.chapter.name!,
                                          );
                                        },
                                      );
                                    },
                                    itemCount: pages.length,
                                    onPageChanged: _onPageChanged,
                                  ),
                          ),
                        ),
                      ),
                    ),
                    Consumer(
                      builder: (context, ref, child) {
                        final usePageTapZones = ref.watch(
                          usePageTapZonesStateProvider,
                        );
                        final navigationLayout = ref.watch(
                          readerNavigationLayoutStateProvider,
                        );
                        // A locked screen has no active zone at all: dropping
                        // the gesture layer is stronger than relying on the
                        // overlay alone, and keeps page turns unreachable even
                        // for a tap that slips past it.
                        if (_isLocked) return const SizedBox.shrink();
                        return ReaderGestureHandler(
                          usePageTapZones: usePageTapZones,
                          invertTapZones: ref.watch(invertPageTapZonesProvider),
                          navigationLayout: navigationLayout,
                          isRTL: _isReverseHorizontal,
                          hasImageError: failedToLoadImage,
                          isContinuousMode: _isContinuousMode(),
                          onToggleUI: _isViewFunction,
                          onPreviousPage: () => navigationService.previousPage(
                            readerMode: readerMode!,
                            currentIndex: _currentIndex!,
                            animate: _animateTransitions,
                          ),
                          onNextPage: () => navigationService.nextPage(
                            readerMode: readerMode!,
                            currentIndex: _currentIndex!,
                            maxPages: _pageViewPageCount,
                            animate: _animateTransitions,
                          ),
                          onDoubleTapDown: (position) => _toggleScale(position),
                          onDoubleTap: () {},
                          onSecondaryTapDown: (position) =>
                              _toggleScale(position),
                          onSecondaryTap: () {},
                        );
                      },
                    ),
                    if (!isTv)
                      ReaderAppBar(
                        chapter: chapter,
                        mangaName: _readerController.getMangaName(),
                        chapterTitle: _readerController.getChapterTitle(),
                        isVisible: _isView,
                        isBookmarked: _isBookmarked,
                        isLocked: _isLocked,
                        onLockPressed: _toggleScreenLock,
                        backgroundColor: _backgroundColor,
                        onBackPressed: () => Navigator.pop(context),
                        onBookmarkPressed: () {
                          _readerController.setChapterBookmarked();
                          setState(() {
                            _isBookmarked = !_isBookmarked;
                          });
                        },
                        onWebViewPressed:
                            (chapter.manga.value!.isLocalArchive ?? false) ==
                                false
                            ? () {
                                final data = buildWebViewData(chapter);
                                if (data != null) {
                                  context.push("/mangawebview", extra: data);
                                }
                              }
                            : null,
                      ),
                    if (!tvRailEnabled)
                      ReaderBottomBar(
                      chapter: chapter,
                      isVisible: _isView,
                      hasPreviousChapter:
                          _readerController.getChapterIndex().$1 + 1 !=
                          _readerController.getChaptersLength(
                            _readerController.getChapterIndex().$2,
                          ),
                      hasNextChapter:
                          _readerController.getChapterIndex().$1 != 0,
                      onPreviousChapter: () {
                        _isNavigatingToChapter = true;
                        pushReplacementMangaReaderView(
                          context: context,
                          chapter: _readerController.getPrevChapter(),
                        );
                      },
                      onNextChapter: () {
                        _isNavigatingToChapter = true;
                        pushReplacementMangaReaderView(
                          context: context,
                          chapter:
                              _resolveNextChapter() ??
                              _readerController.getNextChapter(),
                        );
                      },
                      onSliderChanged: (value, ref) {
                        ref
                            .read(currentIndexProvider(chapter).notifier)
                            .setCurrentIndex(value);
                      },
                      onSliderChangeEnd: (value) {
                        try {
                          final page = pages.firstWhere(
                            (element) =>
                                element.chapter == chapter &&
                                element.index == value,
                          );
                          int jumpIndex = page.pageIndex!;
                          // In double page mode, convert array index to page view index
                          if (_isDoublePageActive) {
                            jumpIndex = _actualToPageViewIndex(jumpIndex);
                          }
                          navigationService.jumpToPage(
                            index: jumpIndex,
                            readerMode: ref.read(_currentReaderMode)!,
                          );
                        } catch (_) {}
                      },
                      onReaderModeChanged: (mode, ref) {
                        ref.read(_currentReaderMode.notifier).setMode(mode);
                        _setReaderMode(mode, ref);
                      },
                      onPageModeToggle: _togglePageMode,
                      onSettingsPressed: _openReaderSettings,
                      currentReaderModeProvider: _currentReaderMode,
                      currentIndexProvider: currentIndexProvider,
                      currentPageMode: _pageMode,
                      isReverseHorizontal: _isReverseHorizontal,
                      totalPages: _readerController.getPageLength(
                        _chapterUrlModel.pageUrls,
                      ),
                      currentIndexLabel: _currentIndexLabel,
                      backgroundColor: _backgroundColor,
                    ),
                    if (tvRailEnabled)
                      Positioned(
                        top: 8,
                        bottom: 8,
                        left: tvSideRail == 'right' ? null : 8,
                        right: tvSideRail == 'right' ? 8 : null,
                        child: ReaderTvActionRail(
                          visible: _isView,
                          scale: tvScale,
                          settingsFocusNode: _tvSettingsFocusNode,
                          mangaName: _readerController.getMangaName(),
                          chapterTitle: _readerController.getChapterTitle(),
                          manga: chapter.manga.value,
                          coverUrl:
                              chapter.thumbnailUrl ??
                              chapter.manga.value?.imageUrl,
                          customCover: chapter.manga.value?.customCoverImage,
                          pageLabel: _currentIndexLabel(
                            _tvActualPageIndex(),
                          ),
                          totalPages: _currentChapterPageCount,
                          modeLabel: _tvModeLabel,
                          isBookmarked: _isBookmarked,
                          isLocked: _isLocked,
                          hasPreviousChapter: tvChapterPosition.$1 > 0,
                          hasNextChapter:
                              tvChapterPosition.$1 + 1 < tvChapterCount,
                          hasWebView:
                              (chapter.manga.value?.isLocalArchive ?? false) ==
                              false,
                          onBackPressed: () => Navigator.pop(context),
                          onChaptersPressed: _openTvChapterSheet,
                          onBookmarkPressed: () {
                            _readerController.setChapterBookmarked();
                            setState(() => _isBookmarked = !_isBookmarked);
                          },
                          onLockPressed: _toggleScreenLock,
                          onWebViewPressed: () {
                            final data = buildWebViewData(chapter);
                            if (data != null) {
                              context.push("/mangawebview", extra: data);
                            }
                          },
                          onPreviousChapter: () {
                            _isNavigatingToChapter = true;
                            pushReplacementMangaReaderView(
                              context: context,
                              chapter: _readerController.getPrevChapter(),
                            );
                          },
                          onNextChapter: () {
                            _isNavigatingToChapter = true;
                            pushReplacementMangaReaderView(
                              context: context,
                              chapter:
                                  _resolveNextChapter() ??
                                  _readerController.getNextChapter(),
                            );
                          },
                          onModePressed: _openTvSettings,
                          onSettingsPressed: _openTvSettings,
                          onHide: _hideTvChrome,
                          onInteraction: _scheduleTvChromeHide,
                        ),
                      ),
                    if (tvRailEnabled)
                      Positioned(
                        top: 8,
                        bottom: 8,
                        left: tvSideRail == 'right' ? 8 : null,
                        right: tvSideRail == 'right' ? null : 8,
                        child: ReaderTvQuickRail(
                          visible: _isView,
                          scale: tvScale,
                          mode: _resolvedTvMode,
                          textScale: tvScale,
                          onMode: _setTvQuickMode,
                          onTextScaleDown: () => _changeTvTextScale(-0.1),
                          onTextScaleUp: () => _changeTvTextScale(0.1),
                          onSettings: _openTvSettings,
                          onHide: _hideTvChrome,
                          onInteraction: _scheduleTvChromeHide,
                        ),
                      ),
                    if (_isTv && _pageEntry.isNotEmpty)
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 52),
                          child: Material(
                            color: Theme.of(context)
                                .colorScheme
                                .surface
                                .withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(14),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 10,
                              ),
                              child: Text(
                                'Page $_pageEntry',
                                textScaler: TextScaler.linear(tvScale),
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onSurface,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (!tvRailEnabled || isTv)
                      MediaQuery(
                        data: MediaQuery.of(context).copyWith(
                          textScaler: TextScaler.linear(tvScale),
                        ),
                        child: PageIndicator(
                          chapter: chapter,
                          isUiVisible: _isView,
                          totalPages: _currentChapterPageCount,
                          formatCurrentIndex: _currentIndexLabel,
                          alignment: _isTv
                              ? _tvPageIndicatorAlignment
                              : Alignment.bottomCenter,
                        ),
                      ),
                    if (!isTv)
                      ReaderAutoScrollButton(
                        isContinuousMode: _isContinuousMode(),
                      isUiVisible: _isView,
                      autoScrollPage: _autoScrollPage,
                      autoScroll: _autoScroll,
                      onToggle: () {
                        if (_tvCinemaActive) {
                          _toggleTvAutoScroll();
                          return;
                        }
                        _autoPagescroll();
                        _autoScroll.value = !_autoScroll.value;
                      },
                    ),
                    if (_isTv && _isView && !tvRailEnabled)
                      Positioned(
                        bottom: 92,
                        right: 16,
                        child: SafeArea(
                          child: Material(
                            color: const Color.fromRGBO(0, 0, 0, 0.62),
                            shape: const StadiumBorder(),
                            child: IconButton(
                              tooltip: 'Lecteur TV',
                              icon: const Icon(Icons.tv, color: Colors.white),
                              onPressed: _openTvSettings,
                            ),
                          ),
                        ),
                      ),
                    // "Afficher les zones tactiles (superposition)": brief
                    // overlay drawn when the reader opens so the user sees
                    // where each tap zone is.
                    if (_showTapZonesOverlay)
                      _ReaderTapZonesOverlay(
                        invert: ref.watch(invertPageTapZonesProvider),
                      ),
                    // "Flash lors du changement de page" (e-ink).
                    if (_flashEinkNow)
                      const Positioned.fill(
                        child: IgnorePointer(child: ColoredBox(color: Colors.white)),
                      ),
                    // "Navigateur vertical de chapitres" — continuous modes.
                    if (_isContinuousMode() &&
                        ref.watch(verticalChapterNavigatorProvider) != 'none')
                      _VerticalChapterNavigator(
                        chapters: _readerController.getManga().getAllChapterList(),
                        currentChapterId: chapter.id,
                        side: ref.watch(verticalChapterNavigatorProvider),
                        onSelected: (c) {
                          _isNavigatingToChapter = true;
                          pushReplacementMangaReaderView(
                            context: context,
                            chapter: c,
                          );
                        },
                      ),
                    // Last child on purpose: the lock has to sit above the app
                    // bar, the bottom bar, the page indicator and the chapter
                    // navigator, otherwise those stay tappable while locked.
                    if (_isLocked)
                      ReaderLockOverlay(
                        onUnlock: _toggleScreenLock,
                        tooltip: l10n.reader_unlock_screen,
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
        ),
      );
  }

  Duration? _doubleTapAnimationDuration() {
    int doubleTapAnimationValue = (isar.settings.getSync(kSettingsId) ?? Settings()).doubleTapAnimationSpeed ?? 0;
    if (doubleTapAnimationValue == 0) {
      return const Duration(milliseconds: 10);
    } else if (doubleTapAnimationValue == 1) {
      return const Duration(milliseconds: 800);
    }
    return const Duration(milliseconds: 200);
  }

  void _readProgressListener() async {
    if (_isAdjustingScroll) return;
    final itemPositions = _itemPositionsListener.itemPositions.value;
    if (itemPositions.isNotEmpty) {
      // Continuous mode reports a new position on every scroll tick while the
      // first visible item stays the same. Everything below only depends on
      // that index, so bail out unless it actually changed — otherwise the
      // reader re-ran the chapter lookup, the preload triggers and the Isar
      // page-index read dozens of times per second for nothing.
      if (itemPositions.first.index == _currentIndex) return;
      _currentIndex = itemPositions.first.index;
      // This listener only runs for the continuous list, whose positions are
      // flat indices into [pages] — even in double-page mode (each list item
      // holds two pages, so the count is never halved here). Using the halved
      // paged count made the guard below skip the whole back half of a chapter,
      // so the page index stopped tracking and the reader appeared to jump.
      int pagesLength = pages.length;
      if (_currentIndex! >= 0 && _currentIndex! < pagesLength) {
        if (_readerController.chapter.id != pages[_currentIndex!].chapter!.id) {
          if (mounted) {
            setState(() {
              _readerController = ref.read(
                readerControllerProvider(
                  chapter: pages[_currentIndex!].chapter!,
                ).notifier,
              );

              chapter = pages[_currentIndex!].chapter!;
              final chapterUrlModel = pages[_currentIndex!].chapterUrlModel;

              if (chapterUrlModel != null) {
                _chapterUrlModel = chapterUrlModel;
              }

              _isBookmarked = _readerController.getChapterBookmarked();
            });
          }
        }

        // ── Next-chapter preloading: trigger when near the end ──
        final distToEnd = pagesLength - 1 - itemPositions.last.index;
        if (distToEnd <= pagePreloadAmount && !_isLastPageTransition) {
          _triggerNextChapterPreload();
        }

        // ── Previous-chapter preloading: trigger when near the start ──
        if (itemPositions.first.index <= pagePreloadAmount) {
          _triggerPrevChapterPreload();
        }

        // Mihon's webtoon/long-strip reader does not crop borders: cropping
        // changes a page's height after it is laid out, so the strip reflows
        // and the pages stop lining up. Paged modes still crop onPageChanged.

        final idx = pages[_currentIndex!].index;
        if (idx != null) {
          _readerController.setPageIndex(
            _isDoublePageActive ? idx : _geCurrentIndex(idx),
            false,
            totalPages: _chapterUrlModel.pageUrls.length,
          );
          ref.read(currentIndexProvider(chapter).notifier).setCurrentIndex(idx);
        }
      }
    }
  }

  /// "Toujours afficher la transition entre les chapitres" off → jump past the
  /// transition page that was just reached so the next chapter starts directly.
  void _skipTransitionPage(int transitionIndex) {
    final next = pages[transitionIndex].nextChapter;
    if (next == null) return;
    final nextIndex = transitionIndex + 1;
    if (nextIndex >= pages.length) return;
    _isAdjustingScroll = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final pageViewIndex = _actualToPageViewIndex(nextIndex);
      if (_isContinuousMode()) {
        _itemScrollController.jumpTo(index: nextIndex);
      } else if (_extendedController.hasClients) {
        _extendedController.jumpToPage(pageViewIndex);
      }
      _isAdjustingScroll = false;
    });
  }

  void _addLastPageTransition(Chapter chap) {
    if (_isLastPageTransition) return;
    try {
      if (!mounted || pageCount == 0) return;
      if (pages.last.isLastChapter ?? false) return;

      final added = addLastChapterTransition(chap);
      if (added && mounted) {
        setState(() {
          _isLastPageTransition = true;
        });
      }
    } catch (_) {}
  }

  void _preloadNextChapter(GetChapterPagesModel chapterData, Chapter chap) {
    try {
      if (chapterData.uChapDataPreload.isEmpty || !mounted) return;

      final firstChapter = chapterData.uChapDataPreload.first.chapter;
      if (firstChapter == null) return;

      // Use mixin's method for memory-bounded preloading with auto-eviction
      preloadNextChapter(chapterData, chap).then((success) {
        if (success && mounted) {
          setState(() {});
        }
      });
    } catch (_) {}
  }

  // bidirectional proactive chapter preloading ──

  /// Proactively starts loading both adjacent chapters at reader init.
  void _proactivePreload() {
    _triggerNextChapterPreload();
    _triggerPrevChapterPreload();
  }

  /// Fires off next-chapter page fetching if not already in progress.
  void _triggerNextChapterPreload() async {
    if (_isNextChapterPreloading || _isLastPageTransition) return;
    if (!_mayPreloadAhead) return;
    _isNextChapterPreloading = true;
    try {
      if (!mounted) return;
      final nextChapter = _readerController.getNextChapter();
      if (isChapterLoaded(nextChapter)) {
        _isNextChapterPreloading = false;
        return;
      }
      final value = await ref.read(
        getChapterPagesProvider(chapter: nextChapter).future,
      );
      if (mounted) {
        _preloadNextChapter(value, chapter);
      }
      _isNextChapterPreloading = false;
    } on RangeError {
      _isNextChapterPreloading = false;
      _addLastPageTransition(chapter);
    } catch (_) {
      _isNextChapterPreloading = false;
    }
  }

  /// Fires off previous-chapter page fetching and prepends pages.
  void _triggerPrevChapterPreload() async {
    if (_isPrevChapterPreloading) return;
    _isPrevChapterPreloading = true;
    try {
      if (!mounted) return;
      final prevChapter = _readerController.getPrevChapter();
      if (isChapterLoaded(prevChapter)) {
        _isPrevChapterPreloading = false;
        return;
      }
      final value = await ref.read(
        getChapterPagesProvider(chapter: prevChapter).future,
      );
      if (mounted) {
        _handlePrevChapterPrepended(value, chapter);
      }
    } on RangeError {
      // No previous chapter — nothing to prepend
    } catch (_) {}
    _isPrevChapterPreloading = false;
  }

  /// Prepends previous-chapter pages and adjusts scroll position to avoid jump.
  void _handlePrevChapterPrepended(
    GetChapterPagesModel chapterData,
    Chapter chap,
  ) {
    try {
      if (chapterData.uChapDataPreload.isEmpty || !mounted) return;
      preloadPreviousChapter(chapterData, chap).then((prependCount) {
        if (prependCount > 0 && mounted) {
          _isAdjustingScroll = true;
          // In double page mode, _currentIndex stores the page view index,
          // so convert the prepended page count to page view units.
          if (_isDoublePageActive) {
            // Recompute the page view index from the new actual index.
            final oldActual = _pageViewToActualIndex(_currentIndex!);
            final newActual = oldActual + prependCount;
            _currentIndex = _actualToPageViewIndex(newActual);
          } else {
            _currentIndex = _currentIndex! + prependCount;
          }
          setState(() {});
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              if (_isContinuousMode()) {
                _itemScrollController.jumpTo(index: _currentIndex!);
              } else if (_extendedController.hasClients) {
                _extendedController.jumpToPage(_currentIndex!);
              }
              _isAdjustingScroll = false;
            }
          });
        }
      });
    } catch (_) {}
  }

  void _initCurrentIndex() async {
    final readerMode = _readerController.getReaderMode();

    // Initialize the preload manager with bounded memory (from ReaderMemoryManagement mixin)
    initializePreloadManager(
      _chapterUrlModel,
      startIndex: _currentIndex ?? 0,
      onPagesUpdated: () {
        if (mounted) setState(() {});
      },
    );

    // proactively start loading adjacent chapters in background
    _proactivePreload();

    _readerController.setMangaHistoryUpdate();
    // Use post-frame callback instead of Future.delayed(1ms) timing hack
    await Future(() {});
    final fullScreenReader = ref.watch(fullScreenReaderStateProvider);
    if (fullScreenReader) {
      if (isDesktop) {
        setFullScreen(value: true);
      } else {
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersive);
      }
    }
    // Android TV defaults apply only when this manga has no explicit
    // per-title choice; toggling a control later still persists normally.
    var effectiveReaderMode = readerMode;
    if (_isTv) {
      final tvMode = ref.read(tvDefaultReaderModeProvider);
      if (tvMode != 'inherit' && !_readerController.hasPersonalReaderMode()) {
        effectiveReaderMode = switch (tvMode) {
          'vertical' => ReaderMode.vertical,
          'ltr' => ReaderMode.ltr,
          'rtl' => ReaderMode.rtl,
          _ => readerMode,
        };
      }
    }
    ref.read(_currentReaderMode.notifier).setMode(effectiveReaderMode);
    if (mounted) {
      setState(() {
        _pageMode = _readerController.getPageMode();
      });
    }
    if (_isTv && !_readerController.hasPersonalPageMode()) {
      final tvPageMode = ref.read(tvDefaultPageModeProvider);
      final target = switch (tvPageMode) {
        'never' => PageMode.onePage,
        // A TV is landscape, so "auto" means spreads.
        _ => PageMode.doublePage,
      };
      if (mounted) setState(() => _pageMode = target);
    }
    // History stores a flat page index; the paged view counts spreads.
    if (!_isContinuousReaderMode(effectiveReaderMode)) {
      _currentIndex = _actualToPageViewIndex(_currentIndex ?? 0);
    }
    _setReaderMode(effectiveReaderMode, ref, persist: !_isTv);
    _restorePageViewIndex();
    // if (pageCount > 0 && _currentIndex != null && _currentIndex! < pageCount) {
    //   ref
    //       .read(currentIndexProvider(chapter).notifier)
    //       .setCurrentIndex(pages[_currentIndex!].index!);
    // }

    if (effectiveReaderMode != ReaderMode.verticalContinuous &&
        effectiveReaderMode != ReaderMode.webtoon) {
      _autoScroll.value = false;
    }
    _autoPagescroll();
    if (_readerController.getPageLength(_chapterUrlModel.pageUrls) == 1 &&
        (effectiveReaderMode == ReaderMode.ltr ||
            effectiveReaderMode == ReaderMode.rtl ||
            effectiveReaderMode == ReaderMode.vertical)) {
      _onPageChanged(0);
    }
    _maybeShowReadingModePicker();
  }

  /// "Afficher le mode de lecture": lists the reading modes on first open so
  /// the user can switch without opening the settings sheet.
  ///
  /// Rendered as a compact panel anchored just above the bottom bar (where the
  /// reading-mode button lives) instead of a centred dialog, so the choice sits
  /// next to the control it belongs to.
  void _maybeShowReadingModePicker() {
    if (_readingModePickerShown) return;
    if (!ref.read(showReadingModeProvider)) return;
    _readingModePickerShown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final current = ref.read(_currentReaderMode);
      showDialog<void>(
        context: context,
        barrierColor: Colors.black26,
        builder: (ctx) => Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).padding.bottom + 96,
              left: 12,
              right: 12,
            ),
            child: Material(
              type: MaterialType.transparency,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: Container(
                  decoration: BoxDecoration(
                    color: Theme.of(ctx).colorScheme.surface,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final mode in ReaderMode.values)
                        ListTile(
                          dense: true,
                          leading: Icon(
                            mode == current
                                ? Broken.record_circle
                                : Broken.record,
                          ),
                          title: Text(getReaderModeName(mode, ctx)),
                          onTap: () {
                            Navigator.pop(ctx);
                            ref.read(_currentReaderMode.notifier).setMode(mode);
                            _setReaderMode(mode, ref);
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    });
  }

  Future<void> _onPageChanged(int index) async {
    // In non-continuous double page mode, convert page view index to actual
    // pages array index for correct lookups.
    final int actualIndex = _pageViewToActualIndex(index);
    final int prevActualIndex = _pageViewToActualIndex(_currentIndex!);

    // E-ink "Flash lors du changement de page": a 60 ms white frame.
    if (actualIndex != prevActualIndex) _flashForEink();

    final cropBorders = ref.watch(cropBordersStateProvider);
    if (cropBorders) {
      _processCropBordersByIndex(index);
    }
    final idx = pages[prevActualIndex].index;
    if (idx != null) {
      _readerController.setPageIndex(
        _isDoublePageActive ? idx : _geCurrentIndex(idx),
        false,
        totalPages: _chapterUrlModel.pageUrls.length,
      );
    }
    if (_readerController.chapter.id != pages[actualIndex].chapter!.id) {
      if (mounted) {
        setState(() {
          _readerController = ref.read(
            readerControllerProvider(
              chapter: pages[actualIndex].chapter!,
            ).notifier,
          );
          chapter = pages[actualIndex].chapter!;
          final chapterUrlModel = pages[actualIndex].chapterUrlModel;
          if (chapterUrlModel != null) {
            _chapterUrlModel = chapterUrlModel;
          }
          _isBookmarked = _readerController.getChapterBookmarked();
        });
      }
    }
    // Reset zoom of the previous page so user can swipe back freely (#443).
    clearGestureDetailsCache();
    _currentIndex = index;
    if (pages[actualIndex].index != null) {
      ref
          .read(currentIndexProvider(chapter).notifier)
          .setCurrentIndex(pages[actualIndex].index!);
    }

    // "Toujours afficher la transition entre les chapitres" off → skip the
    // inter-chapter transition page as soon as it becomes visible.
    if (pages[actualIndex].isTransitionPage &&
        !ref.read(alwaysShowChapterTransitionProvider)) {
      _skipTransitionPage(actualIndex);
    }

    // ── Next-chapter preloading: trigger when near the end ──
    final distToEnd = pages.length - 1 - actualIndex;
    if (distToEnd <= pagePreloadAmount && !_isLastPageTransition) {
      _triggerNextChapterPreload();
    }

    // ── Previous-chapter preloading: trigger when near the start ──
    if (actualIndex <= pagePreloadAmount) {
      _triggerPrevChapterPreload();
    }

    // TV spread and panel views receive the page as a widget property, so the
    // parent must rebuild when a page changes. Phone paged views own their
    // controller and do not depend on this.
    if (mounted && (_tvSpreadActive || _tvPanelActive)) setState(() {});
  }

  late final _pageOffset = ValueNotifier(
    _readerController.autoScrollValues().$2,
  );

  void _autoPagescroll() async {
    if (_isContinuousMode()) {
      for (int i = 0; i < 1; i++) {
        await Future.delayed(const Duration(milliseconds: 100));
        if (!_autoScroll.value) {
          return;
        }
        _pageOffsetController.animateScroll(
          offset: _pageOffset.value,
          duration: const Duration(milliseconds: 100),
        );
      }
      _autoPagescroll();
    }
  }

  void _toggleScale(Offset tapPosition) {
    if (mounted) {
      setState(() {
        if (_scaleAnimationController.isAnimating) {
          return;
        }

        if (_photoViewController.scale == 1.0) {
          _scalePosition = _zoomAlignment(tapPosition);

          if (_scaleAnimationController.isCompleted) {
            _scaleAnimationController.reset();
          }

          _scaleAnimationController.forward();
          return;
        }

        if (_photoViewController.scale == 2.0) {
          // "Désactiver le zoom arrière" off → double tap never zooms back out.
          if (!ref.read(doubleTapZoomOutProvider)) return;
          _scaleAnimationController.reverse();
          return;
        }

        _photoViewScaleStateController.reset();
      });
    }
  }

  /// Resolves the alignment used when zooming in, honouring the "Position du
  /// zoom initial" preference (auto = follow the tap, otherwise a fixed edge).
  Alignment _zoomAlignment(Offset tapPosition) {
    return switch (ref.read(zoomStartPositionProvider)) {
      'left' => Alignment.centerLeft,
      'right' => Alignment.centerRight,
      'center' => Alignment.center,
      _ => _computeAlignmentByTapOffset(tapPosition),
    };
  }

  void _setReaderMode(ReaderMode value, WidgetRef ref, {bool persist = true}) async {
    if (value != ReaderMode.verticalContinuous && value != ReaderMode.webtoon) {
      _autoScroll.value = false;
    } else {
      if (_autoScrollPage.value) {
        _autoPagescroll();
        _autoScroll.value = true;
      }
    }

    _failedToLoadImage.value = false;
    if (persist) _readerController.setReaderMode(value);

    final int index = _isContinuousReaderMode(value)
        ? (_currentIndex ?? 0)
        : _pageViewToActualIndex(_currentIndex ?? 0);
    ref.read(_currentReaderMode.notifier).setMode(value);
    if (value == ReaderMode.vertical) {
      if (mounted) {
        setState(() {
          _scrollDirection = Axis.vertical;
          _isReverseHorizontal = false;
        });
        // Wait for the next frame so the PageView rebuilds with new direction
        await WidgetsBinding.instance.endOfFrame;

        _extendedController.jumpToPage(_actualToPageViewIndex(index));
      }
    } else if (value == ReaderMode.ltr || value == ReaderMode.rtl) {
      if (mounted) {
        setState(() {
          if (value == ReaderMode.rtl) {
            _isReverseHorizontal = true;
          } else {
            _isReverseHorizontal = false;
          }

          _scrollDirection = Axis.horizontal;
        });
        // Wait for the next frame so the PageView rebuilds with new direction
        await WidgetsBinding.instance.endOfFrame;

        _extendedController.jumpToPage(_actualToPageViewIndex(index));
      }
    } else {
      if (mounted) {
        setState(() {
          _isReverseHorizontal = value == ReaderMode.horizontalContinuousRTL;
        });
        // Wait for the next frame so the scroll view rebuilds
        await WidgetsBinding.instance.endOfFrame;
        _itemScrollController.scrollTo(
          index: index,
          duration: const Duration(milliseconds: 1),
          curve: Curves.ease,
        );
      }
    }
  }

  void _processCropBordersByIndex(int index) {
    _processCropBordersAt(_pageViewToActualIndex(index));
  }

  /// Crops one page by its index in the flat [pages] list.
  ///
  /// Continuous modes report positions as flat list indices, so they must not
  /// go through the page-view→actual conversion [processCropBordersByIndex]
  /// applies for double-page layouts.
  void _processCropBordersAt(int actual) async {
    if (actual < 0 || actual >= pages.length) return;
    final page = pages[actual];
    if (!_cropBorderCheckList.add(page)) return; // already requested
    if (!mounted) return;
    try {
      final value = await ref.read(
        cropBordersProvider(data: page, cropBorder: true).future,
      );
      if (mounted) updatePageCropImageFor(page, value);
      // A null result means the crop failed (isolate timeout/crash). Drop the
      // marker so the next window pass retries instead of leaving the page
      // with its flat margins forever.
      if (value == null) _cropBorderCheckList.remove(page);
    } catch (_) {
      // A crop failure (isolate unavailable, undecodable page) must not take
      // the reader down: the page simply renders uncropped.
      _cropBorderCheckList.remove(page);
    }
  }

  /// Crops a bounded window around [center] instead of the whole chapter.
  ///
  /// [center] is a flat index into [pages]. The previous version walked *every*
  /// page and awaited each crop in turn. On a 100-page chapter that meant 100
  /// full-resolution images decoded, run through the Rust isolate and
  /// re-uploaded to the UI isolate, which is what made the reader stutter and
  /// run out of memory. Only the pages the user can actually reach soon are
  /// worth cropping; the rest are cropped on demand by
  /// [_processCropBordersAt] as they scroll into view.
  void _processCropBorders({int? center}) {
    if (pages.isEmpty) return;
    final int middle = (center ?? _currentIndex ?? 0).clamp(0, pages.length - 1);
    final int radius = pagePreloadAmount.clamp(2, 6);
    final int from = (middle - radius).clamp(0, pages.length - 1);
    final int to = (middle + radius).clamp(0, pages.length - 1);
    // Crop the page on screen first: the window runs without awaiting, so
    // starting at `from` would leave the visible page last.
    _processCropBordersAt(middle);
    for (var i = from; i <= to; i++) {
      if (i != middle) _processCropBordersAt(i);
    }
  }

  void _goBack(BuildContext context) {
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: SystemUiOverlay.values,
    );
    Navigator.pop(context);
  }

  /// Toggles the screen lock. Locking also hides the bars, so the only control
  /// left on screen is the floating padlock that unlocks again.
  void _toggleScreenLock() {
    setState(() {
      _isLocked = !_isLocked;
      if (_isLocked) _isView = false;
    });
    if (_isLocked) HapticFeedback.selectionClick();
  }

  void _isViewFunction() {
    final fullScreenReader = ref.watch(fullScreenReaderStateProvider);
    if (context.mounted) {
      setState(() {
        _isView = !_isView;
      });
    }
    if (fullScreenReader) {
      if (_isView) {
        SystemChrome.setEnabledSystemUIMode(
          SystemUiMode.manual,
          overlays: SystemUiOverlay.values,
        );
      } else {
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersive);
      }
    }
    if (_isTv) {
      _tvChromeTimer?.cancel();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (_isView && ref.read(tvSideRailProvider) != 'off') {
          _tvSettingsFocusNode.requestFocus();
        } else {
          _keyboardFocusNode.requestFocus();
        }
      });
      if (_isView) _scheduleTvChromeHide();
    }
  }

  void _scheduleTvChromeHide() {
    _tvChromeTimer?.cancel();
    if (!_isTv || !_isView || _tvSettingsOpen) return;
    _tvChromeTimer = Timer(const Duration(seconds: 8), _hideTvChrome);
  }

  void _hideTvChrome() {
    _tvChromeTimer?.cancel();
    if (!mounted || !_isView) return;
    setState(() => _isView = false);
    if (_isTv) _keyboardFocusNode.requestFocus();
  }

  /// Re-applies the saved page after the single/double page mode is known.
  ///
  /// The page controller is created with the flat page index before
  /// `_pageMode` loads, so a chapter opened in double-page mode used to land on
  /// the wrong spread (or a blank page).
  void _restorePageViewIndex() {
    if (_isContinuousReaderMode(ref.read(_currentReaderMode))) return;
    final viewIndex = _currentIndex ?? 0;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_extendedController.hasClients) return;
      if (_extendedController.page?.round() == viewIndex) return;
      _extendedController.jumpToPage(viewIndex);
      _currentIndex = viewIndex;
    });
  }

  /// Flat page index currently displayed, used by the TV page rail.
  int _tvActualPageIndex() {
    final index = _currentIndex ?? 0;
    if (_tvSingleActive) return index;
    if (_isContinuousReaderMode(ref.read(_currentReaderMode)) ||
        _tvCinemaActive ||
        _tvHorizontalActive) {
      return index;
    }
    return _isDoublePageActive ? _pageViewToActualIndex(index) : index;
  }

  void _tvZoomReset() {
    if (_isContinuousMode() || _tvCinemaActive || _tvHorizontalActive) {
      _photoViewController.scale = 1.0;
    }
    if (_tvZoomFactor != 1.0 || _tvPageZoom != 1.0) {
      setState(() {
        _tvZoomFactor = 1.0;
        _tvPageZoom = 1.0;
      });
    }
  }

  bool _handleTvReaderAction(RemoteAction action) {
    if (!_isTv) return false;
    switch (action) {
      case RemoteAction.pageUp:
        _handleChannelScroll(-1);
        return true;
      case RemoteAction.pageDown:
        _handleChannelScroll(1);
        return true;
      case RemoteAction.volumeUp:
        _handleVolumeKey(1, source: 'tv_action_router');
        return true;
      case RemoteAction.volumeDown:
        _handleVolumeKey(-1, source: 'tv_action_router');
        return true;
      case RemoteAction.zoomIn:
        _tvZoomIn();
        return true;
      case RemoteAction.zoomOut:
        _tvZoomOut();
        return true;
      case RemoteAction.focusUp:
        if (_isView) return false;
        _handleChannelScroll(-1);
        return true;
      case RemoteAction.focusDown:
        if (_isView) return false;
        _handleChannelScroll(1);
        return true;
      case RemoteAction.menu:
        _isViewFunction();
        return true;
      default:
        return false;
    }
  }

  /// Single/double page toggle shared by the bottom bar and the TV rail.
  Future<void> _togglePageMode() async {
    final readerMode = ref.read(_currentReaderMode);
    if (readerMode == ReaderMode.horizontalContinuous ||
        readerMode == ReaderMode.horizontalContinuousRTL) {
      return;
    }
    final continuous = _isContinuousReaderMode(readerMode);
    final actualIdx = continuous
        ? (_currentIndex ?? 0)
        : _pageViewToActualIndex(_currentIndex ?? 0);
    final newPageMode = _pageMode == PageMode.onePage
        ? PageMode.doublePage
        : PageMode.onePage;
    // Compute the target with the *new* mode; using the old mode's divisor is
    // what made the reader jump to a neighbouring spread. The continuous list
    // counts flat pages, so its index does not change with the page mode.
    final targetIndex =
        newPageMode == PageMode.doublePage && !continuous
        ? mangaSpreadViewIndexForPage(
            actualIdx,
            firstPageSolo: _firstPageSolo,
          )
        : actualIdx;
    _readerController.setPageMode(newPageMode);
    if (mounted) setState(() => _pageMode = newPageMode);
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    navigationService.jumpToPage(
      index: targetIndex,
      readerMode: ref.read(_currentReaderMode)!,
    );
  }

  /// Opens the reader settings. On TV the modal itself picks the wide panel.
  void _openReaderSettings() {
    ReaderSettingsModal.show(
      context: context,
      vsync: this,
      currentReaderModeProvider: _currentReaderMode,
      autoScroll: _autoScroll,
      autoScrollPage: _autoScrollPage,
      pageOffset: _pageOffset,
      onAutoPageScroll: _autoPagescroll,
      onReaderModeChanged: (mode, widgetRef) {
        widgetRef.read(_currentReaderMode.notifier).setMode(mode);
        _setReaderMode(mode, widgetRef);
      },
      onAutoScrollSave: (enabled, offset) {
        _readerController.setAutoScroll(enabled, offset);
      },
      onFullScreenToggle: () {
        final fullScreen = ref.read(fullScreenReaderStateProvider);
        _setFullScreen(value: !fullScreen);
      },
    );
  }

  String get _tvModeLabel => switch (_resolvedTvMode) {
    TvReaderMode.inherit => 'Téléphone',
    TvReaderMode.single => 'Page',
    TvReaderMode.spread => 'Manga',
    TvReaderMode.cinema => 'Webtoon',
    TvReaderMode.horizontal => 'Horizontal',
    TvReaderMode.panel => 'Panneaux',
    TvReaderMode.auto => 'Auto',
  };

  /// TV scroll step. A webtoon image can be many viewport heights tall, so a
  /// fixed 240 px step made ten presses look like the reader was stuck on the
  /// first panel. One and a quarter screens per press, with a short animation,
  /// keeps D-pad and volume scrolling responsive without skipping panels.
  void _scrollTvCinema(int direction) {
    final extent = _viewportSize.height;
    if (!extent.isFinite || extent <= 0) return;
    _pageOffsetController.animateScroll(
      offset: direction * extent * 1.25,
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOutCubic,
    );
  }

  /// Page turn inside the TV cinema/horizontal strip.
  ///
  /// Those modes render an [ImageViewWebtoon] list, not the paged controller,
  /// so the phone navigation service cannot move them.
  void _tvContinuousStep(int delta) {
    if (pages.isEmpty || !_itemScrollController.isAttached) return;
    final current = (_currentIndex ?? 0).clamp(0, pages.length - 1);
    final target = (current + delta).clamp(0, pages.length - 1);
    if (target == current) return;
    _itemScrollController.scrollTo(
      index: target,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
    );
  }

  void _handleChannelScroll(int direction) {
    if (_isLocked) return;
    final inverted = TvReaderPrefs.instance.invertChannel
        ? -direction
        : direction;
    if (_tvCinemaActive || _isContinuousMode()) {
      if (_tvHorizontalActive) {
        _tvContinuousStep(inverted);
      } else {
        _scrollTvCinema(inverted);
      }
      return;
    }
    if (_tvPanelActive) {
      if (inverted > 0) {
        _tvPanelKey.currentState?.next();
      } else {
        _tvPanelKey.currentState?.previous();
      }
      return;
    }
    if (_tvSingleActive || _tvSpreadActive) {
      if (inverted > 0) {
        _tvSpreadKey.currentState?.next();
      } else {
        _tvSpreadKey.currentState?.previous();
      }
      return;
    }
    if (inverted > 0) {
      onNextPageForTv();
    } else {
      onPreviousPageForTv();
    }
  }

  void onNextPageForTv() {
    final mode = ref.read(_currentReaderMode);
    if (mode == null) return;
    navigationService.nextPage(
      readerMode: mode,
      currentIndex: _currentIndex ?? 0,
      maxPages: _pageViewPageCount,
      animate: _animateTransitions,
    );
  }

  void onPreviousPageForTv() {
    final mode = ref.read(_currentReaderMode);
    if (mode == null) return;
    navigationService.previousPage(
      readerMode: mode,
      currentIndex: _currentIndex ?? 0,
      animate: _animateTransitions,
    );
  }

  void _tvZoomIn() {
    if (!_isTv) return;
    setState(() {
      _tvZoomFactor = (_tvZoomFactor + 0.15).clamp(1.0, 3.0);
    });
  }

  void _tvZoomOut() {
    if (!_isTv) return;
    setState(() {
      _tvZoomFactor = (_tvZoomFactor - 0.15).clamp(1.0, 3.0);
    });
  }

  void _handlePageDigit(int digit) {
    if (!_isTv || _isLocked) return;
    _pageEntryTimer?.cancel();
    _pageEntry = '$_pageEntry$digit';
    if (_pageEntry.length > 4) {
      _pageEntry = _pageEntry.substring(_pageEntry.length - 4);
    }
    setState(() {});
    _pageEntryTimer = Timer(
      const Duration(milliseconds: 650),
      _commitPageEntry,
    );
  }

  void _commitPageEntry() {
    final requested = int.tryParse(_pageEntry);
    _pageEntry = '';
    _pageEntryTimer = null;
    if (!mounted) return;
    setState(() {});
    if (requested == null || pages.isEmpty) return;
    final pageNumber = requested.clamp(1, pages.length);
    final target = pageNumber - 1;
    final mode = ref.read(_currentReaderMode);
    if (mode == null) return;
    if (_tvPanelActive) {
      _tvPanelKey.currentState?.jumpToPage(target);
      return;
    }
    if (_tvSingleActive || _tvSpreadActive) {
      _tvSpreadKey.currentState?.jumpToPage(target);
      return;
    }
    final index = _isContinuousReaderMode(mode)
        ? target
        : _actualToPageViewIndex(target);
    navigationService.jumpToPage(index: index, readerMode: mode);
  }
  void _stopTvAutoScroll() {
    _tvAutoScrollTimer?.cancel();
    _tvAutoScrollTimer = null;
    _autoScroll.value = false;
    if (mounted) setState(() {});
  }

  void _toggleTvAutoScroll() {
    if (_tvAutoScrollTimer != null) {
      _stopTvAutoScroll();
      return;
    }
    final speed = TvReaderPrefs.instance.autoScrollPxPerSecond;
    _tvAutoScrollTimer = Timer.periodic(
      const Duration(milliseconds: 100),
      (_) {
        if (!mounted || !_tvCinemaActive) {
          _stopTvAutoScroll();
          return;
        }
        final positions = _itemPositionsListener.itemPositions.value;
        if (positions.isNotEmpty) {
          final last = positions.reduce(
            (a, b) => a.index > b.index ? a : b,
          );
          if (last.index >= pages.length - 1 &&
              last.itemTrailingEdge <= _viewportSize.height) {
            _stopTvAutoScroll();
            return;
          }
        }
        _pageOffsetController.animateScroll(
          offset: speed / 10,
          duration: const Duration(milliseconds: 100),
        );
      },
    );
    _autoScroll.value = true;
    setState(() {});
  }

  void _onTvPageSized() {
    if (!mounted || !_isTv) return;
    setState(() {
      _tvPairsCache = null;
      _tvPairsSource = null;
    });
  }

  /// One-tap layout switch from the right margin. It keeps the current page
  /// and jumps the continuous views to it after the new list is mounted.
  void _setTvQuickMode(TvReaderMode mode) {
    if (TvReaderPrefs.instance.mode == mode) return;
    unawaited(TvReaderPrefs.instance.setMode(mode));
    setState(() {
      _tvPairsCache = null;
      _tvPairsSource = null;
    });
    if (mode == TvReaderMode.horizontal || mode == TvReaderMode.cinema) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_itemScrollController.isAttached) return;
        final index = (_currentIndex ?? 0)
            .clamp(0, pages.isEmpty ? 0 : pages.length - 1)
            .toInt();
        _itemScrollController.jumpTo(index: index);
      });
    }
    _scheduleTvChromeHide();
  }

  void _changeTvTextScale(double delta) {
    final current = ref.read(tvTextScaleProvider).clamp(1.0, 1.75);
    final next = (current + delta).clamp(1.0, 1.75).toDouble();
    if (next == current) return;
    ref.read(tvTextScaleProvider.notifier).set(next);
    _scheduleTvChromeHide();
  }

  void _openTvChapterSheet() {
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.black.withValues(alpha: 0.62),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (dialogContext, _, _) => ChapterSheet(
        chapter: chapter,
        title: l10nLocalizations(dialogContext)!.chapters,
        centered: true,
      ),
      transitionBuilder: (context, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  Future<void> _openTvSettings() async {
    _tvSettingsOpen = true;
    _tvChromeTimer?.cancel();
    _keyboardFocusNode.unfocus();
    await showTvReaderSettings(context);
    _tvSettingsOpen = false;
    if (!mounted) return;
    setState(() {
      _tvPairsCache = null;
      _tvPairsSource = null;
    });
    if (_isView && ref.read(tvSideRailProvider) != 'off') {
      _tvSettingsFocusNode.requestFocus();
    } else {
      _keyboardFocusNode.requestFocus();
    }
    if (_isView) _scheduleTvChromeHide();
  }

  /// Page count of the chapter currently displayed, excluding pages that
  /// adjacent-chapter preloading has appended to [pages].
  ///
  /// The TV rail used [pages].length directly, so it showed a different total
  /// from the centre indicator as soon as the next chapter was preloaded.
  int get _currentChapterPageCount {
    final fromModel = _chapterUrlModel.pageUrls.length;
    if (fromModel > 0) return fromModel;
    final fromController = _readerController.getPageLength(const []);
    if (fromController > 0) return fromController;
    final fromPages = pages
        .where((page) => page.chapter?.id == chapter.id)
        .length;
    return fromPages;
  }

  String _currentIndexLabel(int index) {
    if (_tvSingleActive) return '${index + 1}';
    if (_tvSpreadActive) {
      final pairs = _tvPairs;
      if (pairs.isEmpty) return "${index + 1}";
      final pair = pairs[_tvSpreadIndex(index)];
      return pair.length > 1
          ? "${pair.first + 1}-${pair.last + 1}"
          : "${pair.first + 1}";
    }
    if (!_isDoublePageActive) return '${index + 1}';
    return mangaSpreadPageLabel(
      index,
      _currentChapterPageCount,
      firstPageSolo: _firstPageSolo,
      rightToLeft: _isReverseHorizontal,
    );
  }

  int _geCurrentIndex(int index) {
    return index;
  }

  /// Whether double page mode is active (continuous or paged).
  /// Horizontal continuous mode does NOT use double page layout.
  bool get _isDoublePageActive =>
      !_isTv &&
      _pageMode == PageMode.doublePage &&
      ref.read(_currentReaderMode) != ReaderMode.horizontalContinuous &&
      ref.read(_currentReaderMode) != ReaderMode.horizontalContinuousRTL;

  // ── TV layout ──────────────────────────────────────────────────────────
  //
  // The TV reader keeps `_currentIndex` as the *actual* page index in every
  // mode. The spread view owns its own PageController and maps a spread index
  // to the first page of the pair, which is why the phone double-page mapping
  // below is bypassed when [_tvSpreadActive] is true.

  TvReaderMode get _resolvedTvMode {
    final preference = TvReaderPrefs.instance.mode;
    if (preference == TvReaderMode.inherit) {
      final mode = ref.read(_currentReaderMode);
      if (mode == ReaderMode.horizontalContinuous ||
          mode == ReaderMode.horizontalContinuousRTL) {
        return TvReaderMode.horizontal;
      }
      if (_isContinuousReaderMode(mode)) return TvReaderMode.cinema;
      return _pageMode == PageMode.doublePage
          ? TvReaderMode.spread
          : TvReaderMode.single;
    }
    if (preference != TvReaderMode.auto) return preference;
    // A webtoon is a long vertical strip: cinema is the only layout where a
    // single column keeps its native resolution. Anything page-shaped reads
    // better as a two-page spread on a TV.
    final currentPages = pages
        .where(
          (page) =>
              !page.isTransitionPage &&
              page.chapter?.id == chapter.id &&
              page.loadedWidth != null &&
              page.loadedHeight != null,
        )
        .take(12)
        .toList(growable: false);
    final aspects = currentPages.map(
      (page) => page.loadedHeight! / page.loadedWidth!,
    );
    return detectTvReaderMode(
      pageCount: _currentChapterPageCount,
      pageAspects: aspects,
    );
  }

  bool get _tvSingleActive =>
      _isTv && _resolvedTvMode == TvReaderMode.single;

  bool get _tvSpreadActive =>
      _isTv && _resolvedTvMode == TvReaderMode.spread;

  bool get _tvCinemaActive =>
      _isTv && _resolvedTvMode == TvReaderMode.cinema;

  bool get _tvHorizontalActive =>
      _isTv && _resolvedTvMode == TvReaderMode.horizontal;

  Alignment get _tvPageIndicatorAlignment {
    return switch (TvReaderPrefs.instance.pageIndicator) {
      TvPageIndicatorPosition.left => Alignment.bottomLeft,
      TvPageIndicatorPosition.right => Alignment.bottomRight,
      TvPageIndicatorPosition.center => Alignment.bottomCenter,
    };
  }

  bool get _tvPanelActive => _isTv && _resolvedTvMode == TvReaderMode.panel;

  bool get _tvReverse {
    final direction = TvReaderPrefs.instance.direction;
    if (direction == TvReaderDirection.rtl) return true;
    if (direction == TvReaderDirection.ltr) return false;
    return _isReverseHorizontal;
  }

  List<List<int>> get _tvPairs {
    if (!_tvSpreadActive) return const [];
    if (_tvPairsCache == null || !identical(_tvPairsSource, pages)) {
      _tvPairsSource = pages;
      _tvPairsCache = buildTvSpreadPairs(
        pages,
        coverAlone: TvReaderPrefs.instance.coverAlone,
        wideAlone: TvReaderPrefs.instance.wideAlone,
      );
    }
    return _tvPairsCache!;
  }

  List<List<int>> get _tvSinglePairs =>
      [for (var i = 0; i < pages.length; i++) [i]];

  int _tvSpreadIndex(int actualPage) {
    if (_tvSingleActive) {
      return actualPage.clamp(0, pages.length - 1).toInt();
    }
    final pairs = _tvPairs;
    if (pairs.isEmpty) return 0;
    return tvSpreadIndexForPage(pairs, actualPage);
  }

  /// Converts a page view index (from ExtendedPageController) to the actual
  /// index in the [pages] array for double page mode.
  ///
  /// In double page mode:
  ///   PV 0 → pages[0] (first page shown solo)
  ///   PV n (n>0) → pages[2n-1] (first page of the pair)
  int _pageViewToActualIndex(int pageViewIndex) {
    if (_tvSingleActive) return pageViewIndex;
    if (_tvSpreadActive) return pageViewIndex;
    if (!_isDoublePageActive || pages.isEmpty) return pageViewIndex;
    return mangaSpreadFirstPage(
      pageViewIndex,
      firstPageSolo: _firstPageSolo,
    ).clamp(0, pages.length - 1).toInt();
  }

  /// Converts an actual [pages] array index to a page view index
  /// for double page mode.
  int _actualToPageViewIndex(int actualIndex) {
    if (_tvSingleActive) return actualIndex;
    if (_tvSpreadActive) return _tvSpreadIndex(actualIndex);
    if (!_isDoublePageActive) return actualIndex;
    return mangaSpreadViewIndexForPage(
      actualIndex,
      firstPageSolo: _firstPageSolo,
    );
  }

  /// Total page count as seen by the page view controller.
  /// In double page mode, each PV page shows 2 actual pages.
  int get _pageViewPageCount {
    if (_tvSingleActive) return pages.length;
    if (_tvSpreadActive) return _tvPairs.length;
    return _isDoublePageActive
        ? mangaSpreadViewCount(pages.length, firstPageSolo: _firstPageSolo)
        : pages.length;
  }

  bool _isContinuousMode() {
    return _isContinuousReaderMode(ref.watch(_currentReaderMode));
  }

  bool _isContinuousReaderMode(ReaderMode? mode) =>
      mode == ReaderMode.verticalContinuous ||
      mode == ReaderMode.webtoon ||
      mode == ReaderMode.horizontalContinuous ||
      mode == ReaderMode.horizontalContinuousRTL;
}

/// Translucent hint drawn when "Afficher les zones tactiles (superposition)"
/// is enabled: three columns (previous / menu / next) laid over the page.
class _ReaderTapZonesOverlay extends StatelessWidget {
  final bool invert;

  const _ReaderTapZonesOverlay({required this.invert});

  @override
  Widget build(BuildContext context) {
    final left = invert ? 'Suivant' : 'Précédent';
    final right = invert ? 'Précédent' : 'Suivant';
    return Positioned.fill(
      child: IgnorePointer(
        child: Row(
          children: [
            _zone(context, left),
            _zone(context, 'Menu'),
            _zone(context, right),
          ],
        ),
      ),
    );
  }

  Widget _zone(BuildContext context, String label) {
    return Expanded(
      child: Container(
        alignment: Alignment.center,
        margin: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: Theme.of(
            context,
          ).colorScheme.primary.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

/// Vertical chapter rail shown on the left/right edge in continuous modes
/// ("Navigateur vertical de chapitres"). Tapping a marker opens that chapter.
class _VerticalChapterNavigator extends StatelessWidget {
  final List<Chapter> chapters;
  final int? currentChapterId;
  final String side;
  final ValueChanged<Chapter> onSelected;

  const _VerticalChapterNavigator({
    required this.chapters,
    required this.currentChapterId,
    required this.side,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final alignLeft = side == 'left' || side == 'both';
    final alignRight = side == 'right' || side == 'both';
    return Positioned.fill(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          if (alignLeft) _rail(context),
          if (alignRight) _rail(context),
        ],
      ),
    );
  }

  Widget _rail(BuildContext context) {
    return Container(
      width: 34,
      margin: const EdgeInsets.symmetric(vertical: 64),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(17),
      ),
      child: ListView.builder(
        shrinkWrap: true,
        itemCount: chapters.length,
        itemBuilder: (context, index) {
          final c = chapters[index];
          final isCurrent = c.id == currentChapterId;
          return GestureDetector(
            onTap: () => onSelected(c),
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 3, horizontal: 6),
              height: isCurrent ? 18 : 10,
              decoration: BoxDecoration(
                color: isCurrent
                    ? Theme.of(context).colorScheme.primary
                    : Colors.white.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(5),
              ),
            ),
          );
        },
      ),
    );
  }
}
