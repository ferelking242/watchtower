import 'dart:async';
import 'dart:convert';
import 'dart:io' if (dart.library.js_interop) 'utils/io_stub.dart';
import 'package:app_links/app_links.dart';
import 'package:collection/collection.dart';
import 'package:desktop_webview_window/desktop_webview_window.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:watchtower/modules/more/settings/appearance/providers/ui_prefs_provider.dart';
import 'package:watchtower/modules/more/settings/advanced/providers/ui_scale_provider.dart';
import 'package:watchtower/ui/widgets/desktop_zoom.dart';
import 'package:watchtower/modules/home/services/home_prewarm.dart';
import 'package:watchtower/local_indexer/providers/local_indexer_provider.dart';
import 'package:watchtower/modules/manga/download/providers/download_provider.dart';
import 'package:watchtower/services/downloads_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:watchtower/services/settings_store.dart';
import 'package:watchtower/utils/constant.dart';
import 'package:watchtower/utils/download_series.dart';
import 'package:watchtower/services/auto_backup_service.dart';
import 'package:watchtower/services/restore_notification_service.dart';
import 'package:watchtower/modules/more/data_and_storage/providers/restore_progress.dart';
import 'package:watchtower/services/diagnostics/diagnostics_service.dart';
import 'package:watchtower/services/diagnostics/diagnostics_uploader.dart';
import 'package:watchtower/services/diagnostics/session_marker.dart';
import 'package:watchtower/services/cache_storage_manager.dart';
import 'package:hive_flutter/adapters.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:isar_community/isar.dart';
import 'package:watchtower/utils/mock_isar.dart';
import 'package:watchtower/remote/remote_web_sync.dart'
    if (dart.library.io) 'package:watchtower/remote/remote_web_sync_stub.dart';
import 'package:watchtower/eval/model/m_bridge.dart';
import 'package:watchtower/models/custom_button.dart';
import 'package:watchtower/models/download.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/models/settings.dart';
import 'package:watchtower/models/source.dart';
import 'package:watchtower/models/track.dart' as track;
import 'package:watchtower/models/track_preference.dart';
import 'package:watchtower/models/track_search.dart';
import 'package:watchtower/modules/manga/detail/providers/track_state_providers.dart';
import 'package:watchtower/modules/manga/reader/providers/crop_borders_provider.dart';
import 'package:watchtower/modules/more/settings/reader/providers/reader_state_provider.dart';
import 'package:watchtower/modules/more/data_and_storage/providers/storage_usage.dart';
import 'package:watchtower/modules/more/settings/browse/providers/browse_state_provider.dart';
import 'package:watchtower/modules/more/settings/general/providers/general_state_provider.dart';
import 'package:watchtower/providers/connectivity_provider.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:watchtower/providers/storage_provider.dart';
import 'package:watchtower/router/back_navigation.dart';
import 'package:watchtower/router/router.dart';
import 'package:watchtower/modules/more/settings/appearance/providers/theme_mode_state_provider.dart';
import 'package:watchtower/l10n/generated/app_localizations.dart';
import 'package:watchtower/services/http/m_client.dart';
import 'package:watchtower/services/extension_worker_count.dart';
import 'package:watchtower/services/isolate_service.dart';
import 'package:watchtower/services/startup_breadcrumb.dart';
import 'package:watchtower/services/session_restore.dart';
import 'package:watchtower/services/fetch_item_sources.dart';
import 'package:watchtower/services/fetch_sources_list.dart'
    show hasPendingExtensionUpdate, installExtensionUpdate;
import 'package:watchtower/services/download_manager/download_isolate_pool.dart';
import 'package:watchtower/src/rust/frb_generated.dart';
import 'package:watchtower/utils/discord_rpc.dart';
import 'package:watchtower/utils/log/logger.dart';
import 'package:watchtower/utils/concurrency.dart';
import 'package:watchtower/utils/url_protocol/api.dart';
import 'package:watchtower/modules/more/settings/appearance/providers/theme_provider.dart';
import 'package:watchtower/modules/more/settings/appearance/providers/display_prefs_provider.dart';
import 'package:watchtower/modules/library/providers/file_scanner.dart';
import 'package:watchtower/modules/more/settings/security/providers/security_state_provider.dart';
import 'package:watchtower/modules/more/settings/security/app_lock_screen.dart';
import 'package:media_kit/media_kit.dart'
    if (dart.library.js_interop) 'utils/media_kit_stub.dart';
import 'package:path_provider/path_provider.dart';
import 'package:window_manager/window_manager.dart';
import 'package:path/path.dart' as p;
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:watchtower/modules/onboarding/onboarding_screen.dart';
import 'package:watchtower/modules/onboarding/onboarding_state.dart';
import 'package:watchtower/core/auth/auth_service.dart';
import 'package:watchtower/modules/profile/account_store.dart';
import 'package:watchtower/utils/window_geometry.dart';
import 'package:watchtower/services/anti_bot/browser_bridge.dart';
import 'package:watchtower/services/anti_bot/bypass_notification_service.dart';
import 'package:watchtower/services/anti_bot/cloudflare_challenge_bus.dart';
import 'package:watchtower/services/mpv_config_service.dart';
import 'package:watchtower/modules/media/widgets/bulk_enqueue_controller.dart';
import 'package:watchtower/services/update_notification_service.dart';
import 'package:watchtower/services/device_capabilities.dart';
import 'package:watchtower/ui/widgets/desktop_shortcuts.dart';
import 'package:watchtower/tv/tv_key_router.dart';
import 'package:watchtower/tv/tv_ten_foot.dart';
import 'package:watchtower/ui/widgets/friendly_error_view.dart';
import 'package:watchtower/ui/widgets/launch_recovery_view.dart';
import 'package:watchtower/utils/tv.dart';
import 'cli/watchtower_cli.dart'
    if (dart.library.js_interop) 'cli/watchtower_cli_stub.dart';
import 'package:watchtower/modules/music/services/kv_store/kv_store.dart';
import 'package:watchtower/modules/music/services/kv_store/encrypted_kv_store.dart';
// --- NFile integration ---
import 'package:provider/provider.dart';
import 'package:watchtower/modules/plugin/nfile/providers/file_manager_provider.dart'
    as nfile_fm;
import 'package:watchtower/modules/plugin/nfile/providers/media_provider.dart'
    as nfile_media;
import 'package:watchtower/modules/plugin/nfile/services/preferences_service.dart'
    as nfile_prefs;
import 'package:watchtower/modules/plugin/nfile/services/pin_service.dart'
    as nfile_pin;
import 'package:watchtower/modules/plugin/nfile/services/network_connections_service.dart'
    as nfile_network;
import 'package:watchtower/modules/plugin/nfile/services/recycle_bin_service.dart'
    as nfile_recycle;
import 'package:watchtower/modules/music/l10n/generated/app_localizations.dart'
    as music_l10n;
import 'package:watchtower/modules/manga/reader/tv/tv_reader_prefs.dart';
import 'package:watchtower/modules/music/models/database/database.dart'
    show CloseBehavior;
import 'package:watchtower/modules/music/provider/tray_manager/tray_manager.dart';
import 'package:watchtower/modules/music/provider/user_preferences/user_preferences_provider.dart';

late Isar isar;
DiscordRPC? discordRpc;
WebViewEnvironment? webViewEnvironment;
String? customDns;

Source? _findSourceForCloudflareUrl(String url) {
  final host = Uri.tryParse(url)?.host.toLowerCase();
  if (host == null || host.isEmpty) return null;
  final normalizedHost = host.startsWith('www.') ? host.substring(4) : host;

  Source? match;
  var matchedHostLength = -1;
  try {
    for (final source in isar.sources.where().findAllSync()) {
      final sourceHost = Uri.tryParse(source.baseUrl ?? '')?.host.toLowerCase();
      if (sourceHost == null || sourceHost.isEmpty) continue;
      final normalizedSourceHost = sourceHost.startsWith('www.')
          ? sourceHost.substring(4)
          : sourceHost;
      if (normalizedHost != normalizedSourceHost &&
          !normalizedHost.endsWith('.$normalizedSourceHost')) {
        continue;
      }
      if (normalizedSourceHost.length > matchedHostLength) {
        match = source;
        matchedHostLength = normalizedSourceHost.length;
      }
    }
  } catch (_) {
    return null;
  }
  return match;
}

void _writeCliDiagnostic(String? message, {int? wrapWidth}) {
  if (message != null && message.isNotEmpty) {
    stderr.writeln(message);
  }
}

/// Wall clock the whole pre-first-frame sequence may spend.
///
/// Every stage has a fallback, so once the budget is gone the optional ones are
/// skipped instead of stacking their own caps: the sum used to reach three
/// minutes, and a television left on the logo that long is exactly the "the app
/// does not open, it does nothing" report. The stages the app cannot build a
/// single screen without (the database, the Hive boxes) are marked required and
/// keep their own cap.
const Duration _kLaunchBudget = Duration(seconds: 8);

/// Whether `runApp` has been reached. A launch that dies before this point
/// leaves the native splash on screen with nothing behind it, so the zone
/// handler paints [LaunchRecoveryView] instead.
bool _launchHandedOff = false;

final Stopwatch _launchClock = Stopwatch();

/// Runs one startup stage behind its own error boundary and timer.
///
/// Everything before `runApp` used to be a hard dependency of the launch. One
/// failing service — a Hive box left corrupt by a kill-during-write, a
/// keychain read that throws on a cold boot, a platform channel that never
/// answers — propagated out of `main()` and left the native splash on screen
/// forever, which users experience as "the app crashes at launch" or "it just
/// sits there". A stage failure is now logged and skipped; the app still
/// reaches its first frame and the failure stays visible in the session log.
Future<void> _startupStage(
  String name,
  Future<void> Function() body, {
  Duration timeout = const Duration(seconds: 20),
  bool required = false,
}) async {
  final remaining = _kLaunchBudget - _launchClock.elapsed;
  if (!required && remaining <= Duration.zero) {
    debugPrint('[startup] "$name" skipped — the launch budget was spent');
    AppLogger.log(
      'startup stage "$name" skipped: launch budget spent',
      logLevel: LogLevel.warning,
    );
    return;
  }
  final cap = required || remaining > timeout ? timeout : remaining;
  final sw = Stopwatch()..start();
  // Written before the step runs: a native abort inside it leaves this phase
  // on disk for the next launch to report.
  await StartupBreadcrumb.mark(name);
  try {
    await body().timeout(cap);
  } catch (e, st) {
    debugPrint(
      '[startup] "$name" failed after ${sw.elapsedMilliseconds} ms: $e',
    );
    AppLogger.log(
      'startup stage "$name" failed: $e',
      logLevel: LogLevel.error,
      error: e,
      stackTrace: st,
    );
  } finally {
    final ms = sw.elapsedMilliseconds;
    // Worth keeping: a stage that eats more than a couple of frames is the
    // first thing to look at when someone reports a slow launch.
    if (ms >= 40) {
      debugPrint('[startup] $name → ${ms}ms');
      AppLogger.log('[startup] $name → ${ms}ms', logLevel: LogLevel.debug);
    }
  }
}

/// An in-memory database seeded with the default repositories.
///
/// The web build has no Isar and runs on this; a native launch whose database
/// cannot be opened falls back to it rather than starting with no database at
/// all, because every screen reads one. Nothing written to it is persisted.
MockIsar buildMemoryIsar() {
  const wtBase =
      'https://raw.githubusercontent.com/ferelking242/watchtower-extensions/main';
  return MockIsar()
    ..seed<Settings>(
      227,
      Settings(
        mangaExtensionsRepo: [
          Repo(
            jsonUrl: '$wtBase/index/manga.json',
            name: 'Watchtower – Manga',
            website: 'https://github.com/ferelking242/watchtower-extensions',
          ),
        ],
        animeExtensionsRepo: [
          Repo(
            jsonUrl: '$wtBase/index/watch.json',
            name: 'Watchtower – Watch',
            website: 'https://github.com/ferelking242/watchtower-extensions',
          ),
        ],
        novelExtensionsRepo: [
          Repo(
            jsonUrl: '$wtBase/index/novel.json',
            name: 'Watchtower – Novels',
            website: 'https://github.com/ferelking242/watchtower-extensions',
          ),
        ],
      ),
    );
}

/// Opens a Hive box, recovering from the corruption a kill-during-write leaves
/// behind: Hive then throws on open, and that used to abort the whole launch.
Future<void> _openHiveBoxSafely(String name) async {
  try {
    await Hive.openBox(name);
    return;
  } catch (e, st) {
    debugPrint('[startup] Hive box "$name" failed to open: $e');
    AppLogger.log(
      'Hive box "$name" failed to open — recreating it',
      logLevel: LogLevel.error,
      error: e,
      stackTrace: st,
    );
  }
  try {
    await Hive.deleteBoxFromDisk(name);
    await Hive.openBox(name);
    AppLogger.log(
      'Hive box "$name" recreated after a corrupt open',
      logLevel: LogLevel.info,
    );
  } catch (e, st) {
    debugPrint('[startup] Hive box "$name" unrecoverable: $e');
    AppLogger.log(
      'Hive box "$name" unrecoverable: $e',
      logLevel: LogLevel.error,
      error: e,
      stackTrace: st,
    );
  }
}

/// One-time flip of the "Logs" switch for installs that predate
/// diagnostics-by-default: their stored record still says `false`, which would
/// leave the automatic crash report with an empty trail. The marker is written
/// on the first launch whatever the value, so a user who later turns logging
/// off keeps it off.
Future<bool> _migrateLogsDefault(Isar isar, bool current) async {
  const flag = 'diag_logs_default_on_v1';
  try {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(flag) == true) return current;
    await prefs.setBool(flag, true);
    if (current) return true;
    final settings = isar.settings.getSync(kSettingsId);
    if (settings == null) return true;
    settings.enableLogs = true;
    await isar.writeTxn(() => isar.settings.put(settings));
    AppLogger.log(
      'Logs re-enabled: diagnostics are on by default',
      logLevel: LogLevel.info,
    );
    return true;
  } catch (error) {
    debugPrint('[startup] log default migration failed: $error');
    return current;
  }
}

void main(List<String> args) async {
  final isCliInvocation = !kIsWeb && args.isNotEmpty && args.first == '--cli';

  // Zone-level catch-all for anything that slips through both layers
  runZonedGuarded(
    () async {
      if (isCliInvocation) {
        // The Linux runner has already started Flutter before Dart main runs.
        // Initialize only the Dart bindings needed by platform channels and
        // extension worker isolates; never start the application's widget tree.
        // Flutter diagnostics are not part of the CLI's machine-readable
        // stdout stream.
        debugPrint = _writeCliDiagnostic;
        WidgetsFlutterBinding.ensureInitialized();
        final exitCode = await runWatchtowerCli(args.skip(1).toList());
        exitCode == 0 ? exit(0) : exit(exitCode);
      }
      final widgetsBinding = WidgetsFlutterBinding.ensureInitialized();
      final splashClock = Stopwatch()..start();
      _launchClock.start();
      // Read the previous launch's phase before the first `_startupStage`
      // overwrites it; otherwise every launch reports the phase it is
      // currently in as a crash from the previous one.
      final previousPhase = await StartupBreadcrumb.takeUncleanPhase();
      // flutter_native_splash only has a generated native/web splash bridge
      // when its generator has run. This project ships a custom Flutter web
      // shell, so preserve/remove are only valid on native platforms.
      if (!kIsWeb) {
        try {
          FlutterNativeSplash.preserve(widgetsBinding: widgetsBinding);
        } catch (e) {
          // A missing splash bridge must not cost the launch: the native
          // LaunchTheme already paints the logo.
          debugPrint('[main] FlutterNativeSplash.preserve failed: $e');
        }
      }
      // Detect real device RAM and apply adaptive image-cache limits.
      // Must run before any other init so the cache is sized correctly from
      // the very first image load. It is a single fast platform-channel call,
      // but it is still the first reply the platform thread owes us: if a
      // plugin's attach hook blocks that thread (the TTS engine used to do
      // exactly that), the await never returns and the splash never goes away.
      await _startupStage(
        'device capabilities',
        DeviceCapabilities.initialize,
        timeout: const Duration(seconds: 3),
      );
      if (!kIsWeb && Platform.isLinux && runWebViewTitleBarWidget(args)) return;

      // Widget-layer errors (build / layout / paint)
      FlutterError.onError = (FlutterErrorDetails details) {
        final msg = details.exceptionAsString();
        // Suppress broken image/asset loading errors (e.g. extension icons 404)
        if (AppLogger.shouldSuppressImageError(msg)) return;
        // Defensive: a tooltip overlay can throw a null-check during a rapid
        // hover/teardown race (overlay removed while the tooltip paints). It is
        // a harmless transient on desktop hover and not actionable for the user.
        final stack = details.stack?.toString() ?? '';
        if (msg.contains('Null check operator') &&
            stack.contains('tooltip.dart')) {
          return;
        }
        // Always print to browser console on web so we can diagnose issues
        debugPrint('[FlutterError] $msg\n${details.stack}');
        FlutterError.presentError(details);
        AppLogger.log(
          'FlutterError: $msg\n${details.stack}',
          logLevel: LogLevel.error,
        );
        DiagnosticsService.instance.noteError('FlutterError', details.exception);
        DiagnosticsUploader.instance.noteError('FlutterError', details.exception);
        SessionRestore.instance.noteBrokenRestoredScreen();
      };

      // In release, a widget that throws during build renders as an empty grey
      // box with no text and no way back — indistinguishable from a frozen
      // app. Keep the diagnostics in debug and show a readable, escapable view
      // in production so one broken widget costs one screen.
      if (kReleaseMode) {
        ErrorWidget.builder = (FlutterErrorDetails details) {
          SessionRestore.instance.noteBrokenRestoredScreen();
          return FriendlyErrorView(
            message: details.exceptionAsString(),
          );
        };
      }

      // Async errors that escape the Flutter framework (PlatformDispatcher)
      PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
        final msg = error.toString();
        // Suppress image loading errors from polluting logs
        if (AppLogger.shouldSuppressImageError(msg)) return true;
        // Always print to browser console on web so we can diagnose issues
        debugPrint('[PlatformDispatcher] $msg\n$stack');
        AppLogger.log(
          'PlatformDispatcher error: $msg\n$stack',
          logLevel: LogLevel.error,
        );
        DiagnosticsService.instance.noteError('PlatformDispatcher', error);
        DiagnosticsUploader.instance.noteError('PlatformDispatcher', error);
        SessionRestore.instance.noteBrokenRestoredScreen();
        return true; // handled — prevent app termination
      };

      try {
        MediaKit.ensureInitialized();
      } catch (e, st) {
        // A missing/broken native media library must not stop the launch;
        // playback screens can surface their own error later.
        debugPrint('[main] MediaKit.ensureInitialized() failed: $e\n$st');
        AppLogger.log(
          'MediaKit.ensureInitialized failed: $e\n$st',
          logLevel: LogLevel.error,
        );
      }
      if (!kIsWeb) {
        // Wrap each native-library init in its own try-catch.
        // Without this, an UnsatisfiedLinkError (e.g. missing .so in the APK,
        // wrong ABI, or a cargokit compile failure) propagates up through the
        // async function and halts execution BEFORE runApp() is ever called —
        // the app stays frozen on the native splash screen with zero Flutter
        // output and no crash report visible to the user.
        try {
          await RustLib.init();
        } catch (e, st) {
          debugPrint(
            '[main] RustLib.init() failed — app will run without Rust FFI: $e\n$st',
          );
          AppLogger.log(
            'RustLib.init failed: $e\n$st',
            logLevel: LogLevel.error,
          );
        }
        // imgCropIsolate is started lazily in _postLaunchInit(): its
        // `process()` awaits `start()` on first use, so nothing before the
        // first frame needs the isolate. Spawning it here only added an
        // isolate start (plus a second RustLib.init) to the splash.
        // getIsolateService.start() is intentionally called AFTER initDB below.
        // Both the main isolate and the background isolate call StorageProvider().initDB().
        // If a stale DB (schema mismatch from an old build) is on disk, calling them
        // concurrently causes both to race on the delete+retry path, leaving isar
        // uninitialized and crashing every provider that reads isar.settings.
        // Starting the isolate only after the main isolate has successfully opened the DB
        // guarantees the background isolate always sees a clean, valid database.
      }
      if (!kIsWeb && !(Platform.isAndroid || Platform.isIOS)) {
        await windowManager.ensureInitialized();
        // A PC layout needs room: below this the desktop shell would collapse
        // into the phone layout and look broken. 800×600 keeps the sidebar and
        // a two-column grid usable.
        await windowManager.setMinimumSize(const Size(800, 600));
        // Hide the window immediately so it doesn't flash a blank white frame
        // while Flutter is still building the first widget tree.
        // It is shown again in addPostFrameCallback below, after the first frame.
        await windowManager.hide();
        await WindowGeometry.restore();
      }
      if (!kIsWeb && Platform.isWindows) {
        registerProtocolHandler("watchtower");
      }
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
        final availableVersion = await WebViewEnvironment.getAvailableVersion();
        if (availableVersion != null) {
          final document = await getApplicationDocumentsDirectory();
          webViewEnvironment = await WebViewEnvironment.create(
            settings: WebViewEnvironmentSettings(
              userDataFolder: p.join(document.path, 'flutter_inappwebview'),
            ),
          );
        }
      }
      final storage = StorageProvider();
      if (kIsWeb) {
        final mockIsar = buildMemoryIsar();
        // Sync real data from remote server (if configured).
        // seedMockWebData removed — no fake demo data on production web build.
        await syncRemoteDataToMockIsar(mockIsar);
        isar = mockIsar;
      } else {
        // Fresh install (no live database) — restore the automatic snapshot
        // left by a previous installation before opening Isar, so the library,
        // settings, extensions and caches come back intact. See
        // AutoBackupService for the snapshot layout.
        await _startupStage('auto-backup fresh-install restore', () async {
          await AutoBackupService.restoreOnFreshInstall();
        }, timeout: const Duration(seconds: 20), required: true);
        var dbReady = false;
        await _startupStage('database open', () async {
          try {
            isar = await storage.initDB(
              null,
              inspector: false,
              restoreBackup: () =>
                  AutoBackupService.restoreFromBackup(force: true),
            );
            dbReady = true;
          } catch (e, st) {
            // initDB retries the same database and then restores the automatic
            // snapshot. If it still cannot open, staying on the splash helps
            // nobody: log it, start the app, and let the user reach Settings →
            // Data & storage. The database files are left untouched.
            debugPrint('[startup] initDB failed: $e');
            AppLogger.log(
              'initDB failed — starting without a database: $e',
              logLevel: LogLevel.error,
              error: e,
              stackTrace: st,
            );
            // …but starting *without* a database is not an option either: every
            // provider that touches `isar` throws, so the first screen dies and
            // the app opens on the dark error page. A clean restart re-enters
            // the same state because nothing on disk changed, which is exactly
            // the "opens on a black page and the volume gesture does nothing"
            // loop. Move the unopenable files aside and build a fresh database;
            // the originals stay on disk as `*.quarantined-<timestamp>`.
            try {
              final moved = await storage.quarantineDatabase();
              AppLogger.log(
                'initDB failed — quarantined $moved database file(s) and '
                'reopened on a fresh database',
                logLevel: LogLevel.warning,
              );
              isar = await storage.initDB(null, inspector: false);
              dbReady = true;
            } catch (e2, st2) {
              AppLogger.log(
                'initDB failed again on a fresh database: $e2',
                logLevel: LogLevel.error,
                error: e2,
                stackTrace: st2,
              );
            }
          }
        }, timeout: const Duration(seconds: 30), required: true);
        if (!dbReady) {
          // Last resort: every screen reads the database, so starting without
          // one is not an option — it opens on the dark error page and the same
          // thing happens on the next launch. An in-memory database seeded with
          // the default repositories at least gives a working app the user can
          // reach Settings and export from; nothing written to it is persisted,
          // which the log states plainly.
          isar = buildMemoryIsar();
          AppLogger.log(
            'initDB failed twice — running on an in-memory database for this '
            'session, nothing will be saved',
            logLevel: LogLevel.error,
          );
        }
        // Auto-réparation du record `Settings` : un record corrompu (ex. cache
        // de pages embarqué dont les préfixes de taille dépassent les octets
        // présents → `RangeError (length)` à la désérialisation) rendait
        // TOUTE lecture de settings fautive dans toute l'app, dont le
        // démarrage des téléchargements. On lit+répare dès l'ouverture de la
        // base, avant le moindre écran / scheduler.
        // `isar` is a `late` global: touching it after a failed open throws a
        // LateInitializationError out of `main()`, which is the very freeze
        // this block is here to prevent.
        if (dbReady) {
          // Bounded: these are repairs, not migrations the app waits on. An
          // Isar write wedged behind a full disk used to hold the splash.
          await _startupStage('database healing', () async {
            healSettingsRecord(isar: isar);
            await migrateReaderDefaults(isar: isar);
            // Same idea for the queue: one unreadable Download row made every
            // queue read throw, and rows queued before the series snapshot
            // existed kept showing under "Autre" with a placeholder cover.
            // Both run in the background so a large queue never delays the
            // first frame.
            healDownloadsCollection(isar: isar);
            unawaited(repairDownloadSnapshots(isar));
          }, timeout: const Duration(seconds: 5), required: true);
        }
        // _ensureLocalSources() is intentionally deferred to _postLaunchInit().
        // Running it here (before runApp) triggers Isar Rust FFI string_to_bytes
        // malloc on the main thread while memory is tight on iPhone 7 (2 GB).
        // iOS frees background-app RAM only after the foreground app becomes
        // visible — deferring past runApp() gives the system time to do that.
      }
      // The extension worker pool is no longer started here. Spawning up to
      // four isolates — each with its own QuickJS runtime and a second
      // RustLib.init — while the first frame is being built is the largest
      // avoidable CPU/memory spike of the launch, and on a 3–4 GB phone it is
      // exactly what pushes the process into kswapd thrash (input-dispatch
      // ANRs a few seconds after start). `GetIsolateService.get()` awaits
      // `start()`, which is memoized, so the pool is kicked off from the
      // post-frame callback below and any extension call that comes earlier
      // simply waits for it.

      // Init Hive BEFORE runApp so nav_display providers read persisted values
      // on the very first build instead of falling back to defaults.
      final hivePath = (!kIsWeb && (Platform.isIOS || Platform.isMacOS))
          ? "databases"
          : p.join("Watchtower", "databases");
      await _startupStage(
        'hive init',
        () => Hive.initFlutter(
          kIsWeb ? null : ((!kIsWeb && Platform.isAndroid) ? "" : hivePath),
        ),
        timeout: const Duration(seconds: 5),
        required: true,
      );
      try {
        Hive.registerAdapter(TrackSearchAdapter());
      } catch (e) {
        // Already registered (a second entry into main()); not a launch error.
        debugPrint('[main] TrackSearchAdapter registration skipped: $e');
      }
      // Independent boxes, opened concurrently: serially they would be one
      // file open after another on the splash path.
      await _startupStage(
        'tv reader preferences',
        TvReaderPrefs.instance.load,
        timeout: const Duration(seconds: 3),
      );
      await _startupStage('hive boxes', () async {
        await Future.wait(
          const [
            'nav_display',
            'ui_prefs',
            'library_settings',
            'reader_prefs',
            'player_prefs',
            'live_tv_providers',
            'live_tv_epg',
            'live_tv_favorites',
            'remote_controls',
          ].map(_openHiveBoxSafely),
        );
      }, timeout: const Duration(seconds: 8), required: true);
      // Fresh install: put the snapshotted preference boxes back before any
      // provider reads them. No-op on a normal launch.
      await _startupStage(
        'hive restore',
        AutoBackupService.restoreHiveBoxes,
        timeout: const Duration(seconds: 10),
        required: true,
      );

      // --- Music module init ---
      // Both carry their own fallback (see EncryptedKvStoreService.initialize),
      // and the timeout keeps a wedged keychain/keystore from holding the
      // splash hostage on a cold boot.
      await _startupStage(
        'music KV store',
        KVStoreService.initialize,
        timeout: const Duration(seconds: 6),
      );
      if (!kIsWeb) {
        await _startupStage(
          'encrypted KV store',
          EncryptedKvStoreService.initialize,
          timeout: const Duration(seconds: 5),
        );
      }

      // --- NFile service initialisation ---
      await _startupStage('nfile services', () async {
        await nfile_prefs.PreferencesService.init();
        await nfile_pin.PinService.init();
        await nfile_network.NetworkConnectionsService.init();
        await nfile_recycle.RecycleBinService.init();
      }, timeout: const Duration(seconds: 5));

      await _startupStage(
        'supabase auth',
        AuthService.instance.initialize,
        timeout: const Duration(seconds: 12),
      );

      await _startupStage(
        'account profile',
        AccountStore.instance.load,
        timeout: const Duration(seconds: 4),
      );
      var onboardingDone = false;
      await _startupStage('onboarding state', () async {
        onboardingDone = await onboardingIsComplete();
      }, timeout: const Duration(seconds: 3));
      needsOnboarding = !onboardingDone;
      // Read the screen the previous run ended on before the router exists, so
      // the shell can open on the tab the user left instead of the first one.
      await _startupStage(
        'session restore',
        SessionRestore.instance.load,
        timeout: const Duration(seconds: 3),
      );
      _launchHandedOff = true;
      runApp(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(
              create: (_) => nfile_fm.FileManagerProvider(),
            ),
            ChangeNotifierProvider(create: (_) => nfile_media.MediaProvider()),
          ],
          child: ProviderScope(
            child: MyApp(),
            retry: (retryCount, error) => null,
          ),
        ),
      );
      if (!kIsWeb) {
        // Keep one branded native splash for a short, stable hand-off. Android
        // 12+ owns the system splash; flutter_native_splash keeps it until
        // Flutter has rendered its first frame.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          // The first frame is up: a later kill (backgrounding, swipe-away)
          // must not be reported as a startup abort by the next launch.
          unawaited(StartupBreadcrumb.mark(StartupBreadcrumb.cleanPhase));
          // Per-stage logs only fire above 40 ms, so a slow launch made of
          // twenty small stages is invisible in them. This is the total.
          final launchMs = splashClock.elapsedMilliseconds;
          debugPrint('[startup] first frame in ${launchMs}ms');
          AppLogger.log(
            '[startup] first frame in ${launchMs}ms',
            logLevel: LogLevel.info,
          );
          // Fetch + decode the hero artwork while the splash is still up so
          // the home carousel shows posters on its first frame instead of
          // colour blocks. Fire-and-forget: it must never delay the splash
          // removal or block the first frame.
          unawaited(prewarmHomeHeroImages().catchError((_) {}));
          // Spawn the extension workers once the first frame is on screen and
          // the shell has settled. Starting them any earlier competes with the
          // launch for CPU and RAM (see the note in main()); starting them here
          // still means the first extension call finds a warm pool.
          unawaited(
            Future<void>.delayed(const Duration(seconds: 2), () async {
              // Diagnostic switch for the screenshot tour: the pool spawns one
              // isolate per worker, each with its own QuickJS runtime, and it
              // is the prime suspect for the native heap aborts seen at launch.
              if (const bool.fromEnvironment('WT_SKIP_EXTENSION_POOL')) {
                debugPrint('[startup] extension pool skipped (diagnostic)');
                return;
              }
              // A television box — and any low-RAM phone — does not get a
              // pre-started pool. Two isolates, each with a QuickJS runtime,
              // its own Rust handle and its own intl data, spawned on top of
              // the largest memory event of the session is what the native
              // heap aborts at launch come from. `getIsolateService.get()`
              // awaits the memoised `start()`, so the first extension call
              // still finds a pool — it is simply built when the user asks for
              // a source instead of while the shell is still settling.
              if (isTvBuild || DeviceCapabilities.ramTier == 'low') {
                debugPrint('[startup] extension pool left lazy for this device');
                return;
              }
              await StartupBreadcrumb.mark('extension pool');
              try {
                await getIsolateService.start();
              } finally {
                await StartupBreadcrumb.mark(StartupBreadcrumb.cleanPhase);
              }
            }).then((_) {
              debugPrint(
                '[startup] extension workers ready '
                '(${getIsolateService.workerCount})',
              );
            }).catchError((Object e) {
              debugPrint('[startup] extension workers failed: $e');
            }),
          );
          final remaining =
              const Duration(milliseconds: 600) - splashClock.elapsed;
          Future<void>.delayed(
            remaining.isNegative ? Duration.zero : remaining,
            FlutterNativeSplash.remove,
          );
        });
      }
      unawaited(
        _postLaunchInit(storage, previousPhase).catchError((
          Object e,
          StackTrace st,
        ) {
          // Post-launch work must never surface as an unhandled async error:
          // that is what used to take the whole zone down after the app was
          // already visible.
          debugPrint('[startup] post-launch init failed: $e');
          AppLogger.log(
            'post-launch init failed: $e',
            logLevel: LogLevel.error,
            error: e,
            stackTrace: st,
          );
        }),
      );
    },
    (Object error, StackTrace stack) {
      final msg = error.toString();
      if (AppLogger.shouldSuppressImageError(msg)) return;
      // Always print to browser console on web so we can diagnose issues
      debugPrint('[runZonedGuarded] $msg\n$stack');
      AppLogger.log(
        'runZonedGuarded error: $msg\n$stack',
        logLevel: LogLevel.error,
      );
      if (_launchHandedOff) return;
      // The launch died before `runApp`. Left alone, the native splash is the
      // last thing the user ever sees: no message, no button, "it does
      // nothing". Paint a readable screen instead, and take the hand-off flag
      // so a second error cannot stack another root.
      _launchHandedOff = true;
      try {
        runApp(LaunchRecoveryView(detail: '$msg\n\n$stack'.trim()));
      } catch (e) {
        debugPrint('[runZonedGuarded] recovery view failed: $e');
      }
    },
    // Dart print() bypasses debugPrint and writes directly to stdout otherwise.
    zoneSpecification: isCliInvocation
        ? ZoneSpecification(
            print: (self, parent, zone, line) {
              stderr.writeln(line);
            },
          )
        : null,
  );
}

void _ensureLocalSources() {
  const itemTypes = [ItemType.manga, ItemType.anime, ItemType.novel];
  isar.writeTxnSync(() {
    for (final type in itemTypes) {
      final existing = isar.sources
          .filter()
          .nameEqualTo('local')
          .and()
          .langEqualTo('')
          .and()
          .itemTypeEqualTo(type)
          .findFirstSync();
      if (existing == null) {
        isar.sources.putSync(
          Source()
            ..name = 'local'
            ..lang = ''
            ..isAdded = true
            ..isActive = true
            ..isPinned = false
            ..lastUsed = false
            ..itemType = type,
        );
      } else if (!(existing.isAdded ?? false) ||
          !(existing.isActive ?? false)) {
        isar.sources.putSync(
          existing
            ..isAdded = true
            ..isActive = true,
        );
      }
    }
  });
}

/// Restores `ItemType.short` on Short sources persisted while the generated
/// Isar enum map did not know that member.
///
/// Such a row is stored as `6` but deserialised as `ItemType.manga`, so Browse
/// → Short hid it. Any screen that wrote the row back (pin, enable, refresh)
/// persisted the wrong type too. The owning index URL is the durable marker:
/// a source registered from `index/short.json` is a Short source regardless of
/// what the stale enum map said.
void _repairShortSourceTypes() {
  final broken = <Source>[];
  for (final source in isar.sources.where().findAllSync()) {
    if (source.itemType == ItemType.short) continue;
    final jsonUrl = source.repo?.jsonUrl?.toLowerCase() ?? '';
    final codeUrl = source.sourceCodeUrl?.toLowerCase() ?? '';
    // The repo index is the primary marker, but installs made from the main
    // `repo.json` (or before the repo link was persisted) carry no
    // `/short.json` URL. Short extensions live under `src/watch/multi/`, a
    // path no Watch source uses, so it is a durable second marker.
    final isShort =
        jsonUrl.endsWith('/short.json') ||
        jsonUrl.endsWith('/index/short.json') ||
        codeUrl.contains('/src/watch/multi/');
    if (!isShort) continue;
    source
      ..itemType = ItemType.short
      ..updatedAt = DateTime.now().millisecondsSinceEpoch;
    broken.add(source);
  }
  if (broken.isEmpty) return;
  isar.writeTxnSync(() => isar.sources.putAllSync(broken));
  AppLogger.log(
    'Repaired ${broken.length} Short source type(s)',
    tag: LogTag.extension_,
  );
}

/// New installs used to be persisted without `isAdded`, so a freshly installed
/// extension opened from the Marketplace but stayed invisible in Browse. Any
/// row that already carries source code is an installed extension; repair the
/// flag once so those installs do not need to be repeated.
void _repairInstalledSourceFlags() {
  final broken = <Source>[];
  for (final source in isar.sources.where().findAllSync()) {
    final code = source.sourceCode;
    if (code == null || code.isEmpty) continue;
    if (source.isAdded == true) continue;
    source
      ..isAdded = true
      ..isActive = source.isActive ?? true;
    broken.add(source);
  }
  if (broken.isEmpty) return;
  isar.writeTxnSync(() => isar.sources.putAllSync(broken));
  AppLogger.log(
    'Repaired ${broken.length} installed source flag(s)',
    tag: LogTag.extension_,
  );
}

Future<void> _postLaunchInit(
  StorageProvider storage,
  String? previousPhase,
) async {
  // Deferred from main() — see comment there. Runs after runApp() so iOS has
  // freed background-app memory before the first Isar Rust FFI string alloc.
  //
  // Deferred again, on a timer: this body runs before the first frame, and the
  // two repairs below scan every installed source with its code blob in
  // synchronous Isar transactions. On a television that is the opening stutter
  // — the app appears and ignores the remote while the scan runs. None of the
  // three is a prerequisite for painting the home screen.
  if (!kIsWeb) {
    unawaited(
      Future<void>.delayed(const Duration(seconds: 2), () async {
        // Each repair opens its own sync write transaction, and Isar refuses
        // one while an async write is in flight on the same isolate — the
        // device reports carried "An async write transaction is already in
        // progress in this isolate" as a startup ERROR. Retry instead: the
        // async transaction clears within milliseconds.
        for (final repair in <(String, void Function())>[
          ('local sources', _ensureLocalSources),
          ('short source types', _repairShortSourceTypes),
          ('installed source flags', _repairInstalledSourceFlags),
        ]) {
          for (var attempt = 0; attempt < 3; attempt++) {
            try {
              repair.$2();
              break;
            } catch (e, st) {
              if (attempt == 2) {
                AppLogger.log(
                  'startup source maintenance (${repair.$1}) failed: $e',
                  logLevel: LogLevel.warning,
                  error: e,
                  stackTrace: st,
                );
              } else {
                await Future<void>.delayed(
                  const Duration(milliseconds: 400),
                );
              }
            }
          }
        }
      }),
    );
  }
  // Daily-visit XP is a SharedPreferences write and nothing on the first
  // screen depends on it; it used to sit on the splash path.
  unawaited(
    AccountStore.instance.registerDailyVisit().catchError((Object e) {
      debugPrint('[startup] daily visit failed: $e');
    }),
  );
  // NFile's expired-trash sweep deletes whole trees; it runs here so a full
  // recycle bin can never delay the first frame (see RecycleBinService.init).
  unawaited(
    nfile_recycle.RecycleBinService.autoCleanupExpired().catchError((Object e) {
      debugPrint('[startup] recycle bin sweep failed: $e');
    }),
  );
  // The floating log box and file logging follow the "Logs" switch in
  // À propos > Développeur. Read it here so [AppLogger.init] can skip the
  // whole file sink when logging is off, and so the overlay starts hidden.
  // Guarded: when initDB failed the global is unset and touching it throws.
  var logsEnabled = true;
  try {
    logsEnabled = readSettingsSafely(isar: isar).enableLogs ?? true;
  } catch (_) {}
  logsEnabled = await _migrateLogsDefault(isar, logsEnabled);
  AppLogger.setLoggingEnabled(logsEnabled);
  // A logger that fails to open its file must not take the rest of the
  // post-launch chain with it — the uploader below is the only way out.
  try {
    await AppLogger.init();
  } catch (error) {
    debugPrint('[startup] AppLogger.init failed: $error');
  }
  final diedIn = previousPhase;
  if (diedIn != null) {
    // `extension pool` is marked from the post-frame callback, so the app
    // already showed its first frame; a kill there is not a startup abort.
    final afterFirstFrame = diedIn == 'extension pool';
    AppLogger.log(
      afterFirstFrame
          ? 'previous launch ended while starting the extension workers — '
                'a native abort or a kill, not a Dart exception'
          : 'previous launch ended during "$diedIn" before the first frame — '
                'a native abort or a kill, not a Dart exception',
      logLevel: afterFirstFrame ? LogLevel.info : LogLevel.warning,
    );
  }
  // Session marker, crash classification and the UI-stall watchdog. Runs even
  // when the user turned file logging off: it writes one small JSON file and
  // is what makes the next launch able to say whether this one died.
  try {
    await DiagnosticsService.instance.start();
  } catch (error) {
    debugPrint('[startup] diagnostics start failed: $error');
  }
  // Automatic crash delivery: one report per launch plus one per uncaught
  // error, committed to a private repository. Inert unless the build was given
  // WT_DIAG_TOKEN, and never awaited — it runs after the first frame.
  unawaited(DiagnosticsUploader.instance.start());
  // Start the automatic snapshot of the database, Hive boxes and preferences
  // into <storage root>/.backup, so a reinstall can restore everything.
  if (!kIsWeb) unawaited(AutoBackupService.startAutoBackup());
  // The restore notification carries the only "Redémarrer" affordance after a
  // backup is applied, and tapping it can be what launched the process, so its
  // response handler has to exist from the first frame.
  if (!kIsWeb) unawaited(RestoreNotificationService.instance.init());
  if (!kIsWeb) {
    // The pool size is also the number of chapters that may download at once,
    // and every worker is a full isolate with its own HTTP client and Rust
    // handle. Sizing it from the core count (2x cores, clamped to [8, 32]) put
    // sixteen isolates and sixteen concurrent chapter downloads on a phone
    // whose storage manages 0.1 MB/s: the device logs showed load 28 on eight
    // cores, kswapd on another, and repeated 2-17 s UI stalls (the ANRs).
    // Each chapter already parallelises its own pages through
    // [MangaConnections], so a handful of chapters is all the link can carry.
    final cores = Platform.numberOfProcessors;
    final poolSize = recommendedDownloadPoolSize();
    debugPrint(
      '[main] device has $cores CPU cores → download pool size = $poolSize',
    );
    // Lazy init: configure the pool size now but defer isolate creation to
    // the first actual download.  The pool's submit methods already call
    // initialize() on first use — this avoids spawning 8–32 isolates at
    // startup when the user may not download anything in this session.
    DownloadIsolatePool.configure(poolSize: poolSize);
    // The reader's border-crop isolate is not needed before the first frame:
    // `ImageCropIsolate.process()` awaits `start()` on first use. Warm it late
    // and never on a 1 GB television — a second RustLib.init on a low-RAM set
    // is the kind of native abort that leaves no Dart trace and takes the
    // process down seconds after the first frame (the `last heartbeat: none`
    // crash loop in the diagnostics reports).
    if (DeviceCapabilities.ramTier != 'low') {
      unawaited(
        Future<void>.delayed(const Duration(seconds: 6), () {
          imgCropIsolate.start().catchError((Object e) {
            debugPrint('[startup] crop isolate start failed: $e');
          });
          return null;
        }),
      );
    }
  }
  // Hive is already initialized + nav_display opened in main() before runApp.
  // Nothing more to do here for Hive setup.
  // Trim the on-disk image caches down to the user's ceiling once per launch.
  // It runs here (not before runApp) because the walk touches every cache file
  // and must not delay the first frame — and it starts a few seconds later
  // still, because the same walk competes with the home screen's first image
  // loads on a slow device.
  if (!kIsWeb) {
    unawaited(
      Future<void>.delayed(const Duration(seconds: 8), () async {
        try {
          await CacheStorageManager.instance.enforceLimit(force: true);
        } catch (e) {
          debugPrint('[startup] cache trim failed: $e');
        }
      }),
    );
  }
  if (!kIsWeb && (Platform.isMacOS || Platform.isLinux || Platform.isWindows)) {
    discordRpc = DiscordRPC(applicationId: "1395040506677039157");
    await discordRpc?.initialize();
  }
  if (!kIsWeb) {
    // Fire and forget: deleting the torrent scratch directory is a recursive
    // IO walk and the notification init below does not need it.
    unawaited(
      storage.deleteBtDirectory().catchError((Object e) {
        debugPrint('[startup] deleteBtDirectory failed: $e');
      }),
    );
    // iOS: pre-create the download directory tree at launch so the folders
    // appear in the Files app without needing to trigger a download first.
    // Storage may be temporarily unmounted; a failure here must not skip the
    // notification service initialisation below.
    if (Platform.isIOS) {
      try {
        final baseDir = await storage.getDirectory();
        if (baseDir != null) {
          await storage.createDirectorySafely('${baseDir.path}/download');
        }
      } catch (error) {
        debugPrint('[startup] could not pre-create download folder: $error');
      }
    }
    // Ensure Watchtower/local folder exists for local media source.
    // Goes through storage.getDirectory() (not a hardcoded /storage/emulated/0/...
    // path) so it correctly falls back to the app-scoped folder when
    // MANAGE_EXTERNAL_STORAGE hasn't been granted, instead of silently
    // failing and leaving the local source permanently empty.
    try {
      final baseDir = await storage.getDirectory();
      if (baseDir != null) {
        final localDir = Directory(p.join(baseDir.path, 'local'));
        if (!await localDir.exists()) {
          await localDir.create(recursive: true);
        }
      }
    } catch (_) {}
    // Only init notification service AFTER onboarding is complete.
    // During onboarding the user grants notification permission manually.
    // Calling init() here on first launch would trigger the system dialog
    // immediately without user interaction.
    if (!needsOnboarding) {
      WatchtowerNotificationService.instance.registerExtensionUpdateInstaller(
        _installPendingExtensionsFromNotification,
      );
      unawaited(
        BypassNotificationService.instance.init(
          sourceResolver: _findSourceForCloudflareUrl,
        ),
      );
      unawaited(
        WatchtowerNotificationService.instance.init().then((_) {
          unawaited(
            WatchtowerNotificationService.instance.scheduleWeeklyReminder(),
          );
          unawaited(
            WatchtowerNotificationService.instance.checkForUpdateAndNotify(),
          );
        }),
      );
    }
  }
}

Future<String?> _installPendingExtensionsFromNotification() async {
  final sources = await isar.sources.buildQuery<Source>().findAll();
  final updates =
      sources
          .where(
            (source) =>
                source.isAdded == true &&
                source.isLocal != true &&
                source.sourceCodeLanguage != SourceCodeLanguage.dart &&
                hasPendingExtensionUpdate(source),
          )
          .toList()
        ..sort((a, b) => (a.name ?? '').compareTo(b.name ?? ''));

  if (updates.isEmpty) return 'Aucune mise à jour d’extension en attente.';

  var installedCount = 0;
  final failedNames = <String>[];
  // Each extension downloads from its own repo; install them with a bounded
  // pool instead of one after another.
  await forEachParallel<Source>(updates, kNetworkConcurrency, (source) async {
    try {
      await installExtensionUpdate(source);
      installedCount++;
    } catch (error, stackTrace) {
      failedNames.add(source.name ?? 'Extension');
      AppLogger.log(
        'Notification extension update failed for ${source.name}: $error\n$stackTrace',
        logLevel: LogLevel.warning,
        tag: LogTag.network,
      );
    }
  }, propagateErrors: false);

  if (failedNames.isEmpty) {
    return '$installedCount extension${installedCount == 1 ? '' : 's'} mise'
        '${installedCount == 1 ? '' : 's'} à jour.';
  }
  return '$installedCount installée${installedCount == 1 ? '' : 's'} · '
      '${failedNames.length} échec${failedNames.length == 1 ? '' : 's'} : '
      '${failedNames.join(', ')}';
}

class MyApp extends ConsumerStatefulWidget {
  const MyApp({super.key});

  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp>
    with WidgetsBindingObserver, WindowListener {
  late AppLinks _appLinks;
  StreamSubscription<Uri>? _linkSubscription;
  Uri? lastUri;
  bool _extensionRefreshInFlight = false;
  bool _downloadResumeInFlight = false;

  /// Gives top-level pages a back destination when the router has nothing to
  /// pop, so a system back press never closes the app from a settings or
  /// download page reached with `go()`.
  WatchtowerBackDispatcher? _backDispatcher;

  bool _restoreReopenScheduled = false;
  DateTime? _lastRestoreReopen;

  /// Puts the restore page back when a rebuild dropped it mid-run.
  ///
  /// The page disables its own back gesture while the job runs, so losing it is
  /// never deliberate. Throttled: a location that cannot hold the page must not
  /// turn every progress tick into a push.
  void _reopenRestorePage(GoRouter router) {
    if (_restoreReopenScheduled) return;
    final last = _lastRestoreReopen;
    if (last != null &&
        DateTime.now().difference(last) < const Duration(seconds: 2)) {
      return;
    }
    _restoreReopenScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _restoreReopenScheduled = false;
      if (!mounted) return;
      const route = RestoreNotificationService.progressRoute;
      if (router.routerDelegate.currentConfiguration.uri.toString() == route) {
        return;
      }
      _lastRestoreReopen = DateTime.now();
      router.push(route);
    });
  }

  String _defaultTabLocation() {
    final hiddenItems = ref.read(hideItemsStateProvider);
    return ref
            .read(navigationOrderStateProvider)
            .where((e) => !hiddenItems.contains(e))
            .firstOrNull ??
        '/Library';
  }

  @override
  void initState() {
    super.initState();
    WatchtowerNotificationService.instance.registerMediaDownloadActionHandler(
      (chapterId, action) =>
          handleMediaDownloadNotificationAction(ref, chapterId, action),
    );
    // The series card's retry is a headless action: it can arrive from the
    // notification engine's background isolate, so the request is replayed here
    // where the download queue actually lives.
    WatchtowerNotificationService.instance.registerMediaSeriesActionHandler(
      (seriesKey, chapterIds) => handleMediaSeriesRetryFromContainer(
        ProviderScope.containerOf(context, listen: false),
        seriesKey,
        chapterIds,
      ),
    );
    unawaited(
      WatchtowerNotificationService.instance.drainPendingRetries(),
    );
    // A Cloudflare refusal first seen while replaying a request from an
    // extension/download worker is reported to the root isolate (the only one
    // that can raise a notification) through the browser bridge.
    BrowserBridge.onBrowserUnavailable = (url, sourceId) {
      // Publish to the in-app bus first: the player/detail screen shows the
      // inline bypass panel where the user is looking.
      CloudflareChallengeBus.instance.publish(url, sourceId: sourceId);
      unawaited(
        BypassNotificationService.instance.notifyChallengeDetected(
          url: url,
          sourceId: sourceId,
        ),
      );
    };
    WatchtowerNotificationService.instance.registerDownloadQueueActionHandler(
      BulkEnqueueController.handleNotificationAction,
    );
    WidgetsBinding.instance.addObserver(this);
    // One app-wide connectivity listener, started as early as possible so the
    // hub, downloads and error surfaces all agree on the online state.
    ref.read(connectivityServiceProvider).start();
    if (!kIsWeb && !(Platform.isAndroid || Platform.isIOS)) {
      windowManager.addListener(this);
      // Keep the shared system-tray provider alive for the whole app lifetime.
      // It owns the tray icon (Réglages → Bureau → "Afficher l'icône dans la
      // barre système") and its playback menu, and it reacts to the preference
      // itself; without an active listener it would never be created.
      ref.listenManual(trayManagerProvider, (_, _) {});
      // Close-to-tray is a window-manager concern owned by main.dart, so mirror
      // the preference here instead of relying on the (previously unused)
      // Spotube window-close listener.
      ref.listenManual(
        userPreferencesProvider.select((s) => s.closeBehavior),
        (previous, next) => _applyCloseBehavior(next),
        fireImmediately: true,
      );
      ref.listenManual(
        userPreferencesProvider.select((s) => s.showSystemTrayIcon),
        (previous, next) =>
            _applyCloseBehavior(ref.read(userPreferencesProvider).closeBehavior),
      );
    }
    initializeDateFormatting();
    customDns = ref.read(customDnsStateProvider);
    if (!kIsWeb) _checkTrackerRefresh();
    if (!kIsWeb) _initDeepLinks();
    if (!kIsWeb) _setupMpvConfig().catchError((_) {});
    unawaited(ref.read(scanLocalLibraryProvider.future));

    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Show desktop window after the first real Flutter frame to avoid the
      // blank white-screen caused by window_manager hiding the window during
      // initialization without an explicit show() call.
      if (!kIsWeb && !(Platform.isAndroid || Platform.isIOS)) {
        unawaited(windowManager.show());
        unawaited(windowManager.focus());
      }
      // Reopen the screen the previous run ended on. Android (and the OEM
      // launchers that mimic it) kills a backgrounded process without warning,
      // which used to bring the user back on the first tab.
      unawaited(_restoreSessionScreen());
      // Refresh installed extension repositories once after the first frame.
      // This is the source of truth for both the in-app notification centre
      // and the actionable native notification.
      unawaited(_refreshInstalledExtensionUpdates());
      // Resume persisted queue work even when the user opens another section
      // first. The queue screen also kicks this provider, but downloads should
      // not depend on visiting that screen after an app restart.
      unawaited(ref.read(processDownloadsProvider().future));
      if (ref.read(clearChapterCacheOnAppLaunchStateProvider)) {
        // Watch before calling clearcache to keep it alive, so that _getTotalDiskSpace completes safely
        ref.watch(totalChapterCacheSizeStateProvider);
        ref
            .read(totalChapterCacheSizeStateProvider.notifier)
            .clearCache(showToast: false);
      }
    });
  }

  /// The OS is telling us memory is tight (iOS memory warning, Android
  /// onTrimMemory/lowMemory). [DeviceCapabilities.onLowMemory] clears the
  /// decoded-image cache plus the raw byte caches it does not own; the disk
  /// caches are deliberately left alone.
  @override
  void didHaveMemoryPressure() {
    super.didHaveMemoryPressure();
    DeviceCapabilities.onLowMemory();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      if (!kIsWeb) {
        unawaited(ref.read(localIndexerScanProvider.notifier).resume());
        unawaited(_refreshInstalledExtensionUpdates(throttled: true));
        unawaited(
          WatchtowerNotificationService.instance.checkForUpdateAndNotify(),
        );
        // Re-run mpv setup in case the user just granted storage permission
        // from the onboarding screen or the system Settings app.
        // The function checks permission internally and is idempotent.
        _setupMpvConfig().catchError((_) {});
      }
      // A queue that was running when the app went to background has no
      // scheduler left if the OS killed the process: the rows are persisted but
      // nothing dispatches them, so the batch looks dead until the user opens
      // the queue screen. Kick the scheduler again whenever work is pending.
      if (!kIsWeb) unawaited(_resumePendingDownloads());
      // Replay any retry requested from a notification while the app was away.
      if (!kIsWeb) {
        unawaited(WatchtowerNotificationService.instance.drainPendingRetries());
      }
    }
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (!kIsWeb) {
        unawaited(ref.read(localIndexerScanProvider.notifier).pause());
      }
      // Snapshot everything before the process can be killed, so the most
      // recent state survives an uninstall/reinstall.
      unawaited(SessionRestore.instance.flush());
      if (!kIsWeb) unawaited(AutoBackupService.backupNow());
      if (!kIsWeb && Platform.isLinux) {
        return;
      }
      // Lock the app when going to background (if lock is enabled)
      final lockEnabled = isar.settings.getSync(227)?.appLockEnabled ?? false;
      if (lockEnabled) {
        ref.read(appUnlockedStateProvider.notifier).lock();
      }
    }
  }

  /// Reopens the screen recorded by the previous run, if any.
  Future<void> _restoreSessionScreen() async {
    if (needsOnboarding) return;
    // The classification below is only meaningful once the marker file has been
    // read. `_postLaunchInit` starts the service concurrently, and its previous
    // implementation returned immediately on a second call, so this read could
    // see `unknown` / streak 0 and reopen the very screen that killed the last
    // process — the crash loop the guard exists to break.
    try {
      await DiagnosticsService.instance.start();
    } catch (_) {}
    // A screen that killed the process once (or keeps ending sessions
    // uncleanly) must not be reopened on the next launch: that is exactly how
    // a black page became permanent until the user cleared the app data.
    final previousExit = DiagnosticsService.instance.previousExit;
    if (previousExit == SessionEndKind.foregroundCrash ||
        DiagnosticsService.instance.uncleanStreak >= 3) {
      SessionRestore.instance.clear();
      await SessionRestore.instance.flush();
      AppLogger.log(
        'Session restore skipped after ${previousExit.name} '
        '(streak ${DiagnosticsService.instance.uncleanStreak})',
        logLevel: LogLevel.warning,
      );
      return;
    }
    try {
      await WidgetsBinding.instance.endOfFrame;
      final route = await SessionRestore.instance.restore(
        ref.read(routerProvider),
      );
      if (route != null) {
        debugPrint('[startup] session restored on "$route"');
      }
    } catch (error) {
      AppLogger.log(
        'Session restore failed',
        logLevel: LogLevel.debug,
        error: error,
      );
    }
  }

  /// Restarts the download queue after the app returns to the foreground.
  ///
  /// The scheduler lives in an auto-disposed provider that only runs while a
  /// screen keeps it alive. If Android or iOS killed the process mid-batch, the
  /// persisted rows come back but nothing drives them; the queue then sits at
  /// whatever percentage it reached until the user opens the queue screen.
  Future<void> _resumePendingDownloads() async {
    if (_downloadResumeInFlight) return;
    _downloadResumeInFlight = true;
    try {
      final pending = isar.downloads
          .filter()
          .isStartDownloadEqualTo(true)
          .findFirstSync();
      if (pending == null || pending.isDownload == true) return;
      // The scheduler keeps itself alive (`ref.keepAlive()`), so reading it is
      // enough to start it; the returned future only completes when the queue
      // drains.
      unawaited(ref.read(processDownloadsProvider().future));
    } catch (_) {
      // Never let a queue restart break the resume path.
    } finally {
      _downloadResumeInFlight = false;
    }
  }

  /// A resume happens after every notification shade pull, screen-off and
  /// app switch: refreshing every installed source each time kept the network
  /// and the CPU busy while the user was reading.
  static const Duration _extensionRefreshMinGap = Duration(minutes: 15);
  DateTime? _lastExtensionRefreshAt;

  Future<void> _refreshInstalledExtensionUpdates({
    bool throttled = false,
  }) async {
    if (kIsWeb || _extensionRefreshInFlight) return;
    if (throttled) {
      final last = _lastExtensionRefreshAt;
      if (last != null &&
          DateTime.now().difference(last) < _extensionRefreshMinGap) {
        return;
      }
    }
    _extensionRefreshInFlight = true;
    _lastExtensionRefreshAt = DateTime.now();
    try {
      final types = (await isar.sources.buildQuery<Source>().findAll())
          .where(
            (source) =>
                source.isAdded == true &&
                source.isLocal != true &&
                source.sourceCodeLanguage != SourceCodeLanguage.dart,
          )
          .map((source) => source.itemType)
          .toSet();
      for (final type in types) {
        try {
          await ref.read(
            fetchItemSourcesListProvider(
              id: null,
              reFresh: true,
              itemType: type,
            ).future,
          );
        } catch (error, stack) {
          AppLogger.log(
            'Startup extension update check failed for $type',
            logLevel: LogLevel.warning,
            tag: LogTag.repo,
            error: error,
            stackTrace: stack,
          );
        }
      }
    } finally {
      _extensionRefreshInFlight = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final followSystem = ref.watch(followSystemThemeStateProvider);
    final forcedDark = ref.watch(themeModeStateProvider);
    final themeMode = followSystem
        ? ThemeMode.system
        : (forcedDark ? ThemeMode.dark : ThemeMode.light);
    final locale = ref.watch(l10nLocaleStateProvider);
    final router = ref.watch(routerProvider);
    // A running restore owns its page: the notification mirrors the job, but
    // the page is the only place its report can be read. Any rebuild that
    // drops the page (a restored setting invalidating the shell, a location
    // change) must not leave the job running with no way back to it.
    ref.listen<RestoreProgressState>(restoreProgressProvider, (_, next) {
      // Finished counts too: the page is where the report is read, and losing
      // it on the last tick would hide the result of the whole run.
      if (next.isRunning || next.isFinished) _reopenRestorePage(router);
    });
    final pageTransStyle = ref.watch(pageTransitionStyleProvider);
    final backDispatcher =
        _backDispatcher ??= WatchtowerBackDispatcher(
          router: () => ref.read(routerProvider),
          defaultLocation: _defaultTabLocation,
        );
    backDispatcher.ensureAttached();

    return MaterialApp.router(
      backButtonDispatcher: backDispatcher,
      // Android 13+ (predictive back) only routes a back press to the framework
      // while the engine believes the framework can handle it. MaterialApp's
      // default handler derives that from the *top-most* Navigator: for a page
      // that lives outside the shell (settings, statistics, download queue) the
      // shell Navigator is no longer on top, so it reports "cannot pop" and the
      // OS closes the app before WatchtowerBackDispatcher can navigate back.
      // Watchtower always wants the back press (the dispatcher decides between
      // navigating and SystemNavigator.pop), so keep the framework in charge.
      onNavigationNotification: onWatchtowerNavigationNotification,
      theme: ref
          .watch(lightThemeProvider)
          .copyWith(
            pageTransitionsTheme: _buildPageTransitionsTheme(pageTransStyle),
          ),
      darkTheme: ref
          .watch(darkThemeProvider)
          .copyWith(
            pageTransitionsTheme: _buildPageTransitionsTheme(pageTransStyle),
          ),
      themeMode: themeMode,
      debugShowCheckedModeBanner: false,
      locale: locale,
      localizationsDelegates: [
        ...AppLocalizations.localizationsDelegates,
        music_l10n.AppLocalizations.delegate,
      ],
      supportedLocales: {
        ...AppLocalizations.supportedLocales,
        ...music_l10n.AppLocalizations.supportedLocales,
      }.toList(),
      builder: (context, child) {
        // Rebuild the whole tree when the tablet-mode preference changes so
        // `context.isTablet` (and every layout branching on it) re-evaluates.
        ref.watch(tabletModeProvider);
        if (!kIsWeb && !Platform.isLinux) {
          final isUnlocked = ref.watch(appUnlockedStateProvider);
          final lockEnabled = ref.watch(appLockEnabledStateProvider);
          if (lockEnabled && !isUnlocked) {
            return const AppLockScreen();
          }
        }
        final isMobile = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
        // The mouse back button is a desktop-only affordance: on web the
        // browser already owns Back, so wiring it here would double-navigate.
        if (!kIsWeb && !isMobile) {
          child = _MouseBackButtonHandler(
            router: router,
            child: child ?? const SizedBox.shrink(),
          );
        }
        // Desktop and web get global keyboard shortcuts (sections, search,
        // settings, back/forward, zoom) so the app answers to a keyboard the
        // way a PC user expects.
        if (DesktopShortcuts.isEnabled) {
          child = DesktopShortcuts(router: router, child: child!);
        }
        // Every platform gets the remote layer: it only reacts to keys the
        // focused widget ignored, and it makes the D-pad impossible to get
        // stuck on (see TvFocusGuard). On Android TV this is the whole input
        // story; on desktop it is free.
        child = TvRemoteRouter(router: router, child: child!);
        // Ctrl/Cmd + wheel zooms the interface (live, no restart needed).
        child = DesktopZoom(child: child!);
        // Apply the UI scale from Advanced Settings / the zoom gesture. This is
        // watched as a provider so the tree rebuilds the moment it changes.
        child = UiScaleScope(child: child);
        // Ten-foot sizing for the boxes the app opens above a page (dialogs,
        // bottom sheets, popup menus). No-op outside a television.
        child = TvTenFootTheme(child: child);
        return child;
      },
      routeInformationParser: router.routeInformationParser,
      routerDelegate: router.routerDelegate,
      routeInformationProvider: router.routeInformationProvider,
      title: 'Watchtower',
      scrollBehavior: AllowScrollBehavior(),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (!kIsWeb && !(Platform.isAndroid || Platform.isIOS)) {
      windowManager.removeListener(this);
      WindowGeometry.save();
    }
    _linkSubscription?.cancel();
    discordRpc?.destroy();
    // Desktop closes through this path; on Android the service also marks the
    // session clean when it receives `detached`. Either way the next launch
    // must not report a crash.
    unawaited(DiagnosticsService.instance.markCleanShutdown());
    AppLogger.dispose();
    super.dispose();
  }

  @override
  void onWindowResized() => WindowGeometry.save();

  @override
  void onWindowMoved() => WindowGeometry.save();

  /// Applies the "Fermeture" preference (Réglages → Bureau) to the native
  /// window: `minimizeToTray` keeps the process alive and hides the window,
  /// `close` lets the window close for real. Minimising to tray only makes
  /// sense with a tray icon, so a disabled tray forces a real close.
  Future<void> _applyCloseBehavior(CloseBehavior behavior) async {
    if (kIsWeb || Platform.isAndroid || Platform.isIOS) return;
    final prefs = ref.read(userPreferencesProvider);
    final toTray =
        behavior == CloseBehavior.minimizeToTray && prefs.showSystemTrayIcon;
    await windowManager.setPreventClose(toTray);
  }

  @override
  void onWindowClose() {
    WindowGeometry.save();
    if (!kIsWeb && !(Platform.isAndroid || Platform.isIOS)) {
      final prefs = ref.read(userPreferencesProvider);
      if (prefs.closeBehavior == CloseBehavior.minimizeToTray &&
          prefs.showSystemTrayIcon) {
        unawaited(windowManager.hide());
        return;
      }
    }
    // Workaround for libepoxy error when closing app; caused by media-kit
    if (!kIsWeb && Platform.isLinux) exit(0);
  }

  Future<void> _initDeepLinks() async {
    _appLinks = AppLinks();
    _linkSubscription = _appLinks.uriLinkStream.listen((uri) async {
      if (uri == lastUri) return; // Debouncing Deep Links
      lastUri = uri;
      switch (uri.host) {
        case "add-repo":
          final repoName = uri.queryParameters["repo_name"];
          final repoUrl = uri.queryParameters["repo_url"];
          final mangaRepoUrls = uri.queryParametersAll["manga_url"];
          final animeRepoUrls = uri.queryParametersAll["anime_url"];
          final novelRepoUrls = uri.queryParametersAll["novel_url"];
          final context = navigatorKey.currentContext;
          if (context == null || !context.mounted) return;
          final l10n = context.l10n;
          showDialog(
            context: navigatorKey.currentContext!,
            builder: (BuildContext context) {
              return AlertDialog(
                title: Text(l10n.add_repo),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("${l10n.name}: ${repoName ?? 'Unknown'}"),
                    const SizedBox(height: 8),
                    Text("URL: ${repoUrl ?? 'Unknown'}"),
                  ],
                ),
                actions: [
                  TextButton(
                    child: Text(l10n.cancel),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  FilledButton(
                    child: Text(l10n.add),
                    onPressed: () async {
                      if (context.mounted) Navigator.of(context).pop();

                      final validUrls = await _checkValidUrls([
                        ...mangaRepoUrls ?? [],
                        ...animeRepoUrls ?? [],
                        ...novelRepoUrls ?? [],
                      ]);

                      if (!validUrls) {
                        botToast(l10n.unsupported_repo);
                        return;
                      }

                      void addRepos(ItemType type, List<String>? urls) {
                        if (urls == null) return;
                        final current = ref.read(
                          extensionsRepoStateProvider(type),
                        );
                        final updated = [
                          ...current,
                          ...urls.map(
                            (e) => Repo(
                              name: repoName,
                              jsonUrl: e,
                              website: repoUrl,
                            ),
                          ),
                        ];
                        ref
                            .read(extensionsRepoStateProvider(type).notifier)
                            .set(updated);
                      }

                      addRepos(ItemType.manga, mangaRepoUrls);
                      addRepos(ItemType.anime, animeRepoUrls);
                      addRepos(ItemType.novel, novelRepoUrls);
                      botToast(l10n.repo_added);
                    },
                  ),
                ],
              );
            },
          );
          break;
        case "add-button":
          final buttonDataRaw = uri.queryParametersAll["button"];
          final context = navigatorKey.currentContext;
          if (context == null || !context.mounted || buttonDataRaw == null) {
            return;
          }
          final l10n = context.l10n;
          for (final buttonRaw in buttonDataRaw) {
            final buttonData = jsonDecode(
              utf8.decode(base64.decode(buttonRaw)),
            );
            if (buttonData is Map<String, dynamic>) {
              final customButton = CustomButton.fromJson(buttonData);
              await showDialog(
                context: navigatorKey.currentContext!,
                builder: (BuildContext context) {
                  return AlertDialog(
                    title: Text(l10n.custom_buttons_add),
                    content: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "${l10n.name}: ${customButton.title ?? 'Unknown'}",
                        ),
                      ],
                    ),
                    actions: [
                      TextButton(
                        child: Text(l10n.cancel),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                      FilledButton(
                        child: Text(l10n.add),
                        onPressed: () async {
                          if (context.mounted) Navigator.of(context).pop();
                          await isar.writeTxn(() async {
                            await isar.customButtons.put(
                              customButton
                                ..pos = await isar.customButtons.count()
                                ..isFavourite = false
                                ..id = null
                                ..updatedAt =
                                    DateTime.now().millisecondsSinceEpoch,
                            );
                          });
                          botToast(l10n.custom_buttons_added);
                        },
                      ),
                    ],
                  );
                },
              );
            }
          }
          break;
        default:
      }
    });
  }

  Future<bool> _checkValidUrls(List<String> urls) async {
    if (urls.isEmpty) return true;
    final http = MClient.init(reqcopyWith: {'useDartHttpClient': true});
    // Each URL is an independent host; probing them one at a time made adding
    // several repos wait for the sum of every round-trip.
    final results = await mapParallel<String, bool>(
      urls,
      kNetworkConcurrency,
      (url) async {
        final req = await http.get(Uri.parse(url));
        final sourceList = (jsonDecode(req.body) as List).map(
          (e) => Source.fromJson(e),
        );
        return sourceList.firstOrNull?.name != null;
      },
      propagateErrors: false,
    );
    return results.every((ok) => ok == true);
  }

  Future<void> _setupMpvConfig() async {
    if (kIsWeb) return;
    // Wait for storage permission before touching external storage.
    // On first launch (onboarding not yet complete) the permission is not
    // granted yet — creating directories would throw Permission denied.
    if (!kIsWeb && Platform.isAndroid) {
      final hasPermission = await StorageProvider().requestPermission(
        requestIfNeeded: false,
      );
      if (!hasPermission) {
        debugPrint(
          '_setupMpvConfig: skipped — storage permission not granted yet',
        );
        return;
      }
    }
    final provider = StorageProvider();
    final dir = await provider.getMpvDirectory();
    if (dir == null) return;
    try {
      await MpvConfigService.ensureInstalled(dir);
    } catch (e) {
      debugPrint('_setupMpvConfig: deferred download failed: $e');
    }
  }

  Future<void> _checkTrackerRefresh() async {
    final prefs = await isar.trackPreferences
        .filter()
        .syncIdIsNotNull()
        .findAll();
    for (final pref in prefs) {
      final temp = track.Track(
        syncId: pref.syncId,
        status: track.TrackStatus.completed,
      );
      ref
          .read(
            trackStateProvider(
              track: temp,
              itemType: null,
              widgetRef: ref,
            ).notifier,
          )
          .checkRefresh();
    }
  }
}

class _MouseBackButtonHandler extends StatelessWidget {
  final GoRouter router;
  final Widget child;

  const _MouseBackButtonHandler({required this.router, required this.child});

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (event) {
        if (event.buttons & kBackMouseButton != 0) {
          if (router.canPop()) router.pop();
        }
      },
      child: child,
    );
  }
}

class AllowScrollBehavior extends MaterialScrollBehavior {
  // This allows the scrollable widgets to be scrolled with touch, mouse, stylus,
  // inverted stylus, trackpad, and unknown pointer devices.
  @override
  Set<PointerDeviceKind> get dragDevices => {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.stylus,
    PointerDeviceKind.invertedStylus,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.unknown,
  };
}

// ── Page transition theme helper ─────────────────────────────────────────────

PageTransitionsTheme _buildPageTransitionsTheme(int style) {
  PageTransitionsBuilder builder;
  switch (style) {
    case 1:
      builder =
          const ZoomPageTransitionsBuilder(); // CupertinoPageTransitionsBuilder removed in Flutter 3.32
    case 2:
      builder = const ZoomPageTransitionsBuilder();
    case 3:
      builder = const _NoTransitionBuilder();
    default:
      builder = const FadeUpwardsPageTransitionsBuilder();
  }
  return PageTransitionsTheme(
    builders: {for (final p in TargetPlatform.values) p: builder},
  );
}

class _NoTransitionBuilder extends PageTransitionsBuilder {
  const _NoTransitionBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => child;
}
