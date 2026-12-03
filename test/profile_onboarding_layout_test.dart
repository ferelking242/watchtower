import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/l10n/generated/app_localizations.dart';
import 'package:watchtower/modules/profile/profile_onboarding_screen.dart';

const _sizes = <Size>[
  Size(360, 800),
  Size(1280, 720),
  Size(1920, 1080),
];

Future<void> _pumpAt(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('fr'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const ProfileOnboardingScreen(),
    ),
  );
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  for (final size in _sizes) {
    testWidgets('profile studio fits $size', (tester) async {
      await _pumpAt(tester, size);

      expect(find.text('Créez votre profil'), findsOneWidget);
      expect(find.text('Nom'), findsOneWidget);
      expect(find.text('Continuer'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('style and genre steps stay scrollable on a TV', (tester) async {
    await _pumpAt(tester, const Size(1920, 1080));

    await tester.enterText(find.byType(TextField).first, 'Test');
    await tester.pump();
    await tester.tap(find.text('Continuer'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Faites-le vôtre'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Continuer'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Qu’aimez-vous regarder ?'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
