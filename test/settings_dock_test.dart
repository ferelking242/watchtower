import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/l10n/generated/app_localizations.dart';
import 'package:watchtower/modules/more/settings/settings_dock_screen.dart';
import 'package:watchtower/modules/more/settings/settings_hub_items.dart';
import 'package:watchtower/modules/more/settings/tv/remote_mockup.dart';

/// The hub on a television: categories on a left dock, the chosen page on the
/// right. The pages are given explicitly so the test stays on screens that do
/// not need the Isar database.
void main() {
  const fallback = SettingsHubItem(
    title: 'Sources locales',
    subtitle: 'Dossiers de la machine',
    icon: Broken.folder_open,
    route: '/localSources',
    group: SettingsHubGroup.device,
  );
  const controllers = SettingsHubItem(
    title: 'Contrôleurs',
    subtitle: 'Télécommande, manettes et clavier',
    icon: Broken.game,
    route: '/remoteControls',
    group: SettingsHubGroup.device,
  );
  const about = SettingsHubItem(
    title: 'À propos',
    subtitle: 'Version et licences',
    icon: Broken.info_circle,
    route: '/localSources',
    group: SettingsHubGroup.system,
  );
  const items = [fallback, controllers, about];

  Future<void> pumpDock(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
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

  testWidgets('the dock groups the categories and opens one beside them', (
    tester,
  ) async {
    await pumpDock(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('Réglages'), findsOneWidget);
    expect(find.text('APPAREIL'), findsOneWidget);
    expect(find.text('SYSTÈME'), findsOneWidget);
    expect(find.text('Contrôleurs'), findsWidgets);
  });

  testWidgets('picking a category swaps the right pane in place', (tester) async {
    await pumpDock(tester);

    // A page that needs route arguments cannot be built from its name alone:
    // the pane offers a way in instead of breaking.
    expect(find.text('Sources locales'), findsWidgets);
    expect(find.byType(FilledButton), findsOneWidget);

    await tester.tap(find.text('Contrôleurs').last);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    // The remote mockup is the proof the real page is mounted inline rather
    // than pushed over the hub.
    expect(find.byType(RemoteMockup), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('an embedded page keeps no chrome of its own', (tester) async {
    await pumpDock(tester);
    await tester.tap(find.text('Contrôleurs').last);
    await tester.pumpAndSettle();

    // One title (the pane's), no back affordance: the page must not draw a
    // second header over the dock. The padding belongs to the pane, so the
    // embedded body starts flush with its card.
    expect(find.text('Contrôleurs'), findsNWidgets(2)); // dock tile + pane
    expect(find.byType(BackButton), findsNothing);
    expect(
      find.descendant(
        of: find.byType(RemoteMockup),
        matching: find.byType(BackButton),
      ),
      findsNothing,
    );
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
