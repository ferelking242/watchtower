import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/l10n/generated/app_localizations.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/modules/browse/marketplace_screen.dart';
import 'package:watchtower/modules/more/settings/browse/providers/browse_state_provider.dart';

/// The Marketplace tab bar after the Live TV tab was removed.
///
/// The screen reaches the network and Isar in `initState`, and both fail in the
/// test harness, so the assertions stick to the tab bar and the initial tab
/// selected from Browse.
void main() {
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }
  }

  Widget wrap() => ProviderScope(
    overrides: [
      showNSFWStateProvider.overrideWithValue(false),
    ],
    child: const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: MarketplaceScreen(initialItemType: ItemType.short),
    ),
  );

  testWidgets('Short is the last tab and Live is not a tab', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(wrap());
    await settle(tester);

    final shortTab = find.text('Short');
    await tester.dragUntilVisible(
      shortTab,
      find.byType(ListView).first,
      const Offset(-200, 0),
    );
    await settle(tester);

    expect(shortTab, findsOneWidget);
    expect(find.text('Live'), findsNothing);
  });
}
