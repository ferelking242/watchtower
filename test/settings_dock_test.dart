import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/l10n/generated/app_localizations.dart';
import 'package:watchtower/modules/more/about/about_screen.dart';
import 'package:watchtower/modules/more/settings/downloads/local_source_import_page.dart';
import 'package:watchtower/modules/more/settings/settings_dock_screen.dart';
import 'package:watchtower/modules/more/settings/settings_hub_items.dart';
import 'package:watchtower/modules/more/settings/tv/remote_mockup.dart';
import 'package:watchtower/modules/music/music_discovery_screen.dart';
import 'package:watchtower/remote/remote_mode_screen.dart';
import 'package:watchtower/tv/seanime_sidebar.dart';
import 'package:watchtower/tv/tv_search_entry.dart';

/// The hub on a television: Seanime's icon rail on the left, the chosen page on
/// the right. The pages are given explicitly so the test stays on screens that
/// do not need the Isar database.
void main() {
  const fallback = SettingsHubItem(
    title: 'Page inconnue',
    subtitle: 'Aucune page associée',
    icon: Broken.folder_open,
    keywords: ['dossier', 'stockage'],
    route: '/unknownSettingsPage',
    group: SettingsHubGroup.device,
  );
  const controllers = SettingsHubItem(
    title: 'Contrôleurs',
    subtitle: 'Télécommande, manettes et clavier',
    icon: Broken.game,
    keywords: ['manette', 'remote'],
    route: '/remoteControls',
    group: SettingsHubGroup.device,
  );
  const about = SettingsHubItem(
    title: 'À propos',
    subtitle: 'Version et licences',
    icon: Broken.info_circle,
    keywords: ['version'],
    route: '/about',
    group: SettingsHubGroup.system,
  );
  const items = [fallback, controllers, about];

  Future<void> pumpDock(WidgetTester tester, {Size size = const Size(1280, 800)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final router = GoRouter(
      initialLocation: '/settings',
      routes: [
        GoRoute(
          path: '/settings',
          builder: (_, _) => const SettingsDockScreen(items: items),
        ),
        GoRoute(
          path: '/:any',
          builder: (_, _) => const Scaffold(body: SizedBox.shrink()),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp.router(
          routerConfig: router,
          locale: const Locale('fr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder rail() => find.byType(SeanimeSidebar);
  Finder entry(IconData icon) =>
      find.descendant(of: rail(), matching: find.byIcon(icon));

  testWidgets('the rail is Seanime\'s icon column, labels live in tooltips', (
    tester,
  ) async {
    await pumpDock(tester);

    expect(tester.takeException(), isNull);
    // One square per category, centred in an 80 px rail.
    expect(tester.getSize(rail()).width, kSeanimeRailWidth);
    expect(entry(Broken.folder_open), findsOneWidget);
    expect(entry(Broken.game), findsOneWidget);
    expect(entry(Broken.info_circle), findsOneWidget);
    // No label is painted: the name only appears in the hover card.
    expect(find.text('Contrôleurs'), findsNothing);
    final tooltips = tester
        .widgetList<Tooltip>(
          find.descendant(of: rail(), matching: find.byType(Tooltip)),
        )
        .map((t) => t.message)
        .toList();
    expect(tooltips, containsAll(['Page inconnue', 'Contrôleurs', 'À propos']));
  });

  testWidgets('picking a category swaps the right pane in place', (tester) async {
    await pumpDock(tester);

    // An unmapped route never asks the user to open another page: the pane
    // says so in place.
    expect(find.text('Cette page ne peut pas être affichée ici.'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);

    await tester.tap(entry(Broken.game));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    // The remote mockup is the proof the real page is mounted inline rather
    // than pushed over the hub.
    expect(find.byType(RemoteMockup), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('an embedded page keeps no chrome of its own', (tester) async {
    await pumpDock(tester);
    await tester.tap(entry(Broken.game));
    await tester.pumpAndSettle();

    // One title (the pane's), no back affordance: the page must not draw a
    // second header over the rail.
    expect(find.text('Contrôleurs'), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);
  });

  testWidgets('the search field narrows the rail without widening it', (
    tester,
  ) async {
    await pumpDock(tester);

    await tester.enterText(find.byType(TextField), 'manette');
    await tester.pumpAndSettle();

    expect(entry(Broken.game), findsOneWidget);
    expect(entry(Broken.folder_open), findsNothing);
    expect(tester.getSize(rail()).width, kSeanimeRailWidth);
  });

  testWidgets('the search waits for OK on a television panel', (tester) async {
    await pumpDock(tester, size: const Size(1920, 1080));

    // A d-pad must not pop the keyboard just by walking past the field.
    expect(find.byType(TvSearchEntry), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(tester.getSize(find.byType(SeanimeSidebar)).width, kSeanimeRailWidth);
  });

  test('every hub route resolves to an inline page', () {
    expect(settingsPageFor('/localSources'), isA<LocalBrowserPage>());
    expect(settingsPageFor('/MusicHubSettings'), isA<MusicDiscoveryScreen>());
    expect(settingsPageFor('/remoteMode'), isA<RemoteModeScreen>());
    expect(settingsPageFor('/about'), isA<AboutScreen>());
    expect(settingsPageFor('/unknownSettingsPage'), isNull);
  });

  testWidgets('the hub offers the controllers only on television and desktop', (
    tester,
  ) async {
    late List<SettingsHubItem> built;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('fr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) {
            built = buildSettingsHubItems(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    final routes = built.map((item) => item.route).toList();
    // The test host is Linux, i.e. a desktop build.
    expect(routes, contains('/remoteControls'));
    expect(routes, contains('/general'));
  });
}
