import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:watchtower/l10n/generated/app_localizations.dart';
import 'package:watchtower/modules/more/settings/tv/remote_controls_screen.dart';
import 'package:watchtower/modules/more/settings/tv/remote_mockup.dart';
import 'package:watchtower/tv/remote_action.dart';

void main() {
  testWidgets('the page the settings tile points at builds and draws', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final router = GoRouter(
      initialLocation: '/remoteControls',
      routes: [
        GoRoute(
          path: '/remoteControls',
          builder: (_, _) => const RemoteControlsScreen(),
        ),
        GoRoute(
          path: '/settings',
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

    expect(tester.takeException(), isNull);
    expect(find.text('Télécommande et manettes'), findsWidgets);
    expect(find.byType(RemoteMockup), findsOneWidget);
    // Every action needs a row to teach it a key.
    expect(
      find.text(remoteActionLabel(RemoteAction.focusUp, 'fr')),
      findsWidgets,
    );
  });
}
