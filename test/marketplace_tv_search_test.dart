import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/l10n/generated/app_localizations.dart';
import 'package:watchtower/modules/browse/marketplace_screen.dart';
import 'package:watchtower/modules/home/widgets/home_header.dart';
import 'package:watchtower/modules/library/widgets/search_text_form_field.dart';
import 'package:watchtower/modules/live_tv/models/live_provider.dart';
import 'package:watchtower/modules/live_tv/providers/live_providers.dart';
import 'package:watchtower/modules/more/settings/browse/providers/browse_state_provider.dart';
import 'package:watchtower/modules/search/tv_search_keyboard.dart';
import 'package:watchtower/modules/search/title_suggestion_list.dart';

/// Television behaviour of the Marketplace.
///
/// Two things regressed on Android TV and are pinned here: the header is the
/// Library's (so the account button opens the shared account box) and the
/// search page is the Discovery-style page with the 10-foot keypad instead of a
/// phone field nobody can type into with a remote.
void main() {
  /// The catalogue keeps a repeating banner timer, so `pumpAndSettle` never
  /// settles. Bounded pumps reach the frames under test.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }
  }

  void useTelevision(WidgetTester tester) {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Widget wrap() => ProviderScope(
    overrides: [
      showNSFWStateProvider.overrideWithValue(false),
      liveProvidersProvider.overrideWith(_EmptyProviders.new),
      liveCatalogProvider.overrideWith(
        (ref) async => const <LiveProviderCatalogEntry>[],
      ),
    ],
    child: const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: MarketplaceScreen(),
    ),
  );

  testWidgets('search opens the television page with the 10-foot keypad', (
    tester,
  ) async {
    useTelevision(tester);
    await tester.pumpWidget(wrap());
    await settle(tester);

    await tester.tap(find.byIcon(Broken.search_normal_1));
    await settle(tester);

    expect(find.byType(TvSearchKeyboard), findsOneWidget);
    expect(find.byType(TitleSuggestionList), findsOneWidget);
    // The phone field would ask for a keyboard no remote can drive.
    expect(find.byType(SeachFormTextField), findsNothing);
  });

  testWidgets('the account button opens the shared account box', (
    tester,
  ) async {
    useTelevision(tester);
    await tester.pumpWidget(wrap());
    await settle(tester);

    await tester.tap(find.byType(Account3DButton));
    await settle(tester);

    expect(find.text('Votre compte'), findsOneWidget);
    // The Marketplace appends its own entries to that same box.
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.text('Marketplace'), findsOneWidget);
    expect(find.text(l10n.marketplace_manage_installed), findsOneWidget);
    expect(find.text(l10n.marketplace_preferences), findsOneWidget);
  });

  testWidgets('the bell opens the shared notification box', (tester) async {
    useTelevision(tester);
    await tester.pumpWidget(wrap());
    await settle(tester);

    await tester.tap(find.byIcon(Broken.notification_1));
    await settle(tester);

    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text('Tout marquer comme lu'), findsOneWidget);
  });
}

class _EmptyProviders extends LiveProvidersNotifier {
  @override
  List<LiveProvider> build() => const [];
}
