// Walks the real app and captures one PNG per screen, per device tier.
//
// Driven by `.github/workflows/ui-screenshots.yml`, which resizes a single
// emulator between passes (`wm size` / `wm density`) so the same code renders
// the phone, desktop and TV tiers (the breakpoints live in `AppUI.device`).
//
// Run locally with:
//   flutter drive --driver=test_driver/screenshots.dart \
//     --target=integration_test/ui_tour_test.dart -d <device> \
//     --dart-define=WT_PROFILE=phone
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:watchtower/main.dart' as app;
import 'package:watchtower/router/router.dart';

const String _profile = String.fromEnvironment(
  'WT_PROFILE',
  defaultValue: 'phone',
);
const bool _skipOnboarding = bool.fromEnvironment(
  'WT_SKIP_ONBOARDING',
  defaultValue: true,
);
const bool _onboardingOnly = bool.fromEnvironment(
  'WT_ONBOARDING_ONLY',
  defaultValue: false,
);

/// 0 captures every screen; the workflow sets a small number for smoke runs.
const int _maxScreens = int.fromEnvironment('WT_MAX_SCREENS', defaultValue: 0);

/// Screens captured in every pass. Order is the order they appear in the
/// gallery; parameterised routes are left out because they need live data.
const List<List<String>> _screens = <List<String>>[
  <String>['Library', 'library'],
  <String>['Browse', 'browse'],
  <String>['marketplace', 'marketplace'],
  <String>['marketplacePlugins', 'marketplace-plugins'],
  <String>['discover', 'discover'],
  <String>['history', 'history'],
  <String>['updates', 'updates'],
  <String>['notifications', 'notifications'],
  <String>['downloadQueue', 'download-queue'],
  <String>['downloads', 'settings-downloads'],
  <String>['dataAndStorage', 'settings-data-and-storage'],
  <String>['settings', 'settings'],
  <String>['general', 'settings-general'],
  <String>['appearance', 'settings-appearance'],
  <String>['appLanguage', 'settings-language'],
  <String>['uiSettings', 'settings-ui'],
  <String>['customNavigationSettings', 'settings-navigation'],
  <String>['browseS', 'settings-browse'],
  <String>['SourceRepositories', 'settings-source-repositories'],
  <String>['ExtensionLang', 'settings-extension-languages'],
  <String>['readerMode', 'settings-reader'],
  <String>['playerMode', 'settings-player'],
  <String>['playerOverview', 'settings-player-overview'],
  <String>['playerAudioScreen', 'settings-player-audio'],
  <String>['playerDecoderScreen', 'settings-player-decoder'],
  <String>['playerGestureScreen', 'settings-player-gestures'],
  <String>['playerSubtitleScreen', 'settings-player-subtitles'],
  <String>['playerAdvancedScreen', 'settings-player-advanced'],
  <String>['playerScriptEditor', 'settings-player-script'],
  <String>['playerTorrentScreen', 'settings-player-torrent'],
  <String>['security', 'settings-security'],
  <String>['advanced', 'settings-advanced'],
  <String>['sync', 'settings-sync'],
  <String>['track', 'settings-tracking'],
  <String>['manageTrackers', 'settings-manage-trackers'],
  <String>['autoBackup', 'settings-auto-backup'],
  <String>['createBackup', 'settings-create-backup'],
  <String>['transfer', 'transfer'],
  <String>['massMigration', 'mass-migration'],
  // smartLibrary / localSources / localHowTo are left out: opening them asks
  // the OS for media access, and the permission sheet stops the frame
  // pipeline, which stalls the whole pass.
  <String>['statistics', 'statistics'],
  <String>['categories', 'categories'],
  <String>['schedule', 'schedule'],
  <String>['calendarScreen', 'calendar'],
  <String>['liveTv', 'live-tv'],
  <String>['telegram', 'telegram'],
  <String>['trackerLibrary', 'tracker-library'],
  <String>['GameLibrary', 'games'],
  <String>['MusicSearch', 'music-search'],
  <String>['componentGallery', 'component-gallery'],
  <String>['about', 'settings-about'],
  <String>['logViewer', 'settings-logs'],
  <String>['remoteSetup', 'remote-setup'],
  <String>['remoteMode', 'remote-mode'],
];

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  // A clipped layout only surfaces as a hazard stripe in the screenshot, and
  // `takeException` throws the text away. Keep it in the log, with the widget
  // that owns the overflowing RenderFlex, so the culprit can be found.
  final void Function(FlutterErrorDetails)? upstreamOnError =
      FlutterError.onError;
  FlutterError.onError = (FlutterErrorDetails details) {
    final String text = details.exceptionAsString();
    if (text.contains('overflowed')) {
      debugPrint('TOUR_OVERFLOW $text');
      final List<DiagnosticsNode>? info = details.informationCollector?.call()
          .toList();
      if (info != null && info.isNotEmpty) {
        debugPrint(
          'TOUR_OVERFLOW_AT ${info.map((n) => n.toString()).join(' | ')}',
        );
      }
    }
    upstreamOnError?.call(details);
  };

  testWidgets('capture the $_profile pass', (tester) async {
    await _prepareAppSupport();
    app.main(const <String>[]);
    await _waitForFirstFrame(tester);

    await binding.convertFlutterSurfaceToImage();
    await tester.pump();

    if (_onboardingOnly) {
      await _captureOnboarding(tester, binding);
      return;
    }

    final GoRouter router = _router(tester);

    final int limit = _maxScreens <= 0
        ? _screens.length
        : (_maxScreens < _screens.length ? _maxScreens : _screens.length);
    debugPrint('TOUR_PASS_START $_profile screens=$limit');

    for (final List<String> screen in _screens.take(limit)) {
      final String route = screen[0];
      final String slug = screen[1];
      final Stopwatch clock = Stopwatch()..start();
      try {
        router.go('/$route');
        // A screen that blocks the frame pipeline would otherwise freeze the
        // whole pass: every later `pump` waits for a frame that never comes.
        await _settle(tester).timeout(const Duration(seconds: 45));
        await _shot(binding, tester, slug);
        debugPrint('TOUR_STEP $slug ${clock.elapsedMilliseconds}ms');
      } catch (error) {
        debugPrint('TOUR_SKIP $route: $error');
      } finally {
        final Object? overflow = tester.takeException();
        if (overflow != null) {
          debugPrint('TOUR_ERROR $slug: $overflow');
        }
      }
    }
    debugPrint('TOUR_PASS_DONE $_profile');

    await _captureOverlays(tester, binding, router);
  });
}

/// First run has no onboarding marker, so the app opens on the showcase. Each
/// primary button press advances a page; whatever page is on screen is kept.
Future<void> _captureOnboarding(
  WidgetTester tester,
  IntegrationTestWidgetsFlutterBinding binding,
) async {
  for (int page = 1; page <= 6; page++) {
    await _shot(binding, tester, 'onboarding-$page');
    final bool advanced = await _tapPrimaryAction(tester);
    if (!advanced) break;
    await _settle(tester);
  }
}

/// Bottom sheets and dialogs, opened from the screens that own them.
Future<void> _captureOverlays(
  WidgetTester tester,
  IntegrationTestWidgetsFlutterBinding binding,
  GoRouter router,
) async {
  final List<List<Object>> flows = <List<Object>>[
    <Object>[
      'Library',
      'sheet-library-filters',
      <IconData>[Icons.tune, Icons.filter_list],
    ],
    <Object>[
      'history',
      'sheet-history-filters',
      <IconData>[Icons.tune, Icons.filter_list],
    ],
    <Object>[
      'marketplace',
      'sheet-marketplace-filters',
      <IconData>[Icons.tune, Icons.filter_list],
    ],
    <Object>[
      'settings',
      'dialog-settings-search',
      <IconData>[Icons.search],
    ],
    <Object>[
      'Library',
      'dialog-library-menu',
      <IconData>[Icons.more_vert, Icons.more_horiz],
    ],
  ];

  for (final List<Object> flow in flows) {
    final String route = flow[0] as String;
    final String slug = flow[1] as String;
    final List<IconData> icons = flow[2] as List<IconData>;
    try {
      router.go('/$route');
      await _settle(tester);
      bool tapped = false;
      for (final IconData icon in icons) {
        if (await _tapIcon(tester, icon)) {
          tapped = true;
          break;
        }
      }
      if (!tapped) {
        debugPrint('TOUR_SKIP $slug: no trigger icon');
        continue;
      }
      await _settle(tester);
      await _shot(binding, tester, slug);
      // Dismiss whatever the sheet/dialog left open before the next flow.
      await tester.tapAt(const Offset(4, 4));
      await _settle(tester, rounds: 4);
    } catch (error) {
      debugPrint('TOUR_SKIP $slug: $error');
    } finally {
      tester.takeException();
    }
  }
}

Future<bool> _tapIcon(WidgetTester tester, IconData icon) async {
  final Finder finder = find.byIcon(icon);
  if (finder.evaluate().isEmpty) return false;
  await tester.tap(finder.first, warnIfMissed: false);
  return true;
}

Future<bool> _tapPrimaryAction(WidgetTester tester) async {
  for (final Type type in <Type>[FilledButton, ElevatedButton, TextButton]) {
    final Finder finder = find.byType(type);
    if (finder.evaluate().isEmpty) continue;
    await tester.tap(finder.last, warnIfMissed: false);
    return true;
  }
  return false;
}

GoRouter _router(WidgetTester tester) {
  final BuildContext context = tester.element(find.byType(MaterialApp).first);
  return ProviderScope.containerOf(context, listen: false).read(routerProvider);
}

Future<void> _shot(
  IntegrationTestWidgetsFlutterBinding binding,
  WidgetTester tester,
  String slug,
) async {
  await tester.pump();
  try {
    await binding.takeScreenshot('${_profile}__$slug');
  } catch (error) {
    debugPrint('TOUR_SHOT_FAILED $slug: $error');
  }
}

/// Boots through the splash: the app opens Isar, the Rust bridge and the
/// extension runtime before `MaterialApp` exists, which takes far longer on an
/// emulator than on a phone.
Future<void> _waitForFirstFrame(WidgetTester tester) async {
  for (int attempt = 0; attempt < 120; attempt++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await tester.pump(const Duration(milliseconds: 100));
    if (find.byType(MaterialApp).evaluate().isNotEmpty) break;
  }
  await _settle(tester, rounds: 20);
}

/// Gives the frame pipeline real time to run: network images and AniList/TMDB
/// responses arrive asynchronously, and `pumpAndSettle` cannot wait for them.
Future<void> _settle(WidgetTester tester, {int rounds = 10}) async {
  for (int i = 0; i < rounds; i++) {
    await tester.pump(const Duration(milliseconds: 120));
  }
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 400)),
  );
  for (int i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 120));
  }
  tester.takeException();
}

/// The tour runs against a freshly installed app, so the first pass has to be
/// told whether to walk the onboarding showcase or skip it.
Future<void> _prepareAppSupport() async {
  try {
    final Directory dir = await getApplicationSupportDirectory();
    final File marker = File('${dir.path}/.onboarding_complete');
    if (_skipOnboarding) {
      if (!marker.parent.existsSync()) {
        marker.parent.createSync(recursive: true);
      }
      marker.writeAsStringSync('done');
    } else if (marker.existsSync()) {
      marker.deleteSync();
    }
  } catch (error) {
    debugPrint('TOUR_PREP_FAILED $error');
  }
}
