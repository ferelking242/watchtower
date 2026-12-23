import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/l10n/generated/app_localizations.dart';
import 'package:watchtower/modules/browse/marketplace_screen.dart';
import 'package:watchtower/modules/library/widgets/search_text_form_field.dart';
import 'package:watchtower/modules/main_view/widgets/watchtower_brand_mark.dart';
import 'package:watchtower/modules/live_tv/models/live_provider.dart';
import 'package:watchtower/modules/live_tv/providers/live_providers.dart';
import 'package:watchtower/modules/more/settings/browse/providers/browse_state_provider.dart';

/// The Marketplace header.
///
/// It is the Library's header, unchanged — brand mark, bell, account — with the
/// search glyph in the slot the Library leaves empty, and the Library's
/// transition into the search field.
void main() {
  /// The screen keeps a repeating banner timer, so `pumpAndSettle` never
  /// settles. Bounded pumps reach the frames under test.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }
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

  testWidgets('the header draws the Library search glyph', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(wrap());
    await settle(tester);

    expect(find.byIcon(Broken.search_normal_1), findsOneWidget);
    expect(find.byType(SeachFormTextField), findsNothing);
  });

  testWidgets('opening search cross-fades the header into the Library field', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(wrap());
    await settle(tester);

    await tester.tap(find.byIcon(Broken.search_normal_1));
    await tester.pump();
    // Halfway through the 220 ms transition both children are on screen, which
    // is what makes it a cross-fade rather than a swap.
    await tester.pump(const Duration(milliseconds: 110));
    expect(find.byType(SeachFormTextField), findsOneWidget);
    expect(find.byType(AnimatedSwitcher), findsWidgets);

    await settle(tester);
    expect(find.byType(SeachFormTextField), findsOneWidget);
    expect(find.byType(WatchtowerBrandMark), findsNothing);
  });

  testWidgets('closing search brings the header row back', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(wrap());
    await settle(tester);

    await tester.tap(find.byIcon(Broken.search_normal_1));
    await settle(tester);

    await tester.tap(find.byIcon(Broken.arrow_left_2));
    await settle(tester);

    expect(find.byType(WatchtowerBrandMark), findsOneWidget);
    expect(find.byIcon(Broken.search_normal_1), findsOneWidget);
  });
}

class _EmptyProviders extends LiveProvidersNotifier {
  @override
  List<LiveProvider> build() => const [];
}
