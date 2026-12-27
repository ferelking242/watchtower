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

  Widget wrap({Widget? home}) => ProviderScope(
    overrides: [
      showNSFWStateProvider.overrideWithValue(false),
      liveProvidersProvider.overrideWith(_EmptyProviders.new),
      liveCatalogProvider.overrideWith(
        (ref) async => const <LiveProviderCatalogEntry>[],
      ),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: home ?? const MarketplaceScreen(),
    ),
  );

  /// Types [text] with the 10-foot keypad the way the remote does: the keypad
  /// owns the controller, so writing to it is exactly what a key press does.
  Future<void> typeOnKeypad(WidgetTester tester, String text) async {
    final keyboard = tester.widget<TvSearchKeyboard>(
      find.byType(TvSearchKeyboard),
    );
    keyboard.controller.text = text;
    keyboard.controller.selection = TextSelection.collapsed(
      offset: text.length,
    );
    await settle(tester);
  }

  Future<void> openSearch(WidgetTester tester) async {
    await tester.tap(find.byIcon(Broken.search_normal_1));
    await settle(tester);
  }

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

  testWidgets('while composing: completions on the left, keypad on the right', (
    tester,
  ) async {
    useTelevision(tester);
    await tester.pumpWidget(wrap());
    await settle(tester);
    await openSearch(tester);
    await typeOnKeypad(tester, 'nar');

    // The results are not on screen yet: a half-typed query ranks worse than
    // the completions it is about to produce.
    expect(find.byKey(const ValueKey('tv-search-results')), findsNothing);
    final suggestions = tester.getRect(find.byType(TitleSuggestionList));
    final keypad = tester.getRect(find.byType(TvSearchKeyboard));
    expect(suggestions.right, lessThanOrEqualTo(keypad.left));
    expect(tester.takeException(), isNull);
  });

  testWidgets('submitting drops the keypad and the completions, full width', (
    tester,
  ) async {
    useTelevision(tester);
    await tester.pumpWidget(wrap());
    await settle(tester);
    await openSearch(tester);
    await typeOnKeypad(tester, 'nar');

    tester.widget<TvSearchKeyboard>(find.byType(TvSearchKeyboard)).onSubmit();
    await settle(tester);

    expect(find.byType(TvSearchKeyboard), findsNothing);
    expect(find.byType(TitleSuggestionList), findsNothing);
    final results = find.byKey(const ValueKey('tv-search-results'));
    expect(results, findsOneWidget);
    // Full width: no keypad column left over on the right.
    expect(tester.getSize(results).width, 1600);
    expect(tester.takeException(), isNull);
  });

  testWidgets('clearing the field brings the composer back', (tester) async {
    useTelevision(tester);
    await tester.pumpWidget(wrap());
    await settle(tester);
    await openSearch(tester);
    await typeOnKeypad(tester, 'nar');
    tester.widget<TvSearchKeyboard>(find.byType(TvSearchKeyboard)).onSubmit();
    await settle(tester);
    expect(find.byType(TvSearchKeyboard), findsNothing);

    await tester.tap(find.byIcon(Broken.edit_2));
    await settle(tester);

    expect(find.byType(TvSearchKeyboard), findsOneWidget);
    expect(find.byType(TitleSuggestionList), findsOneWidget);
    expect(find.byKey(const ValueKey('tv-search-results')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a page narrower than 900 dp keeps a way back to the keypad', (
    tester,
  ) async {
    useTelevision(tester);
    await tester.pumpWidget(
      wrap(
        home: const Center(
          child: SizedBox(width: 860, height: 900, child: MarketplaceScreen()),
        ),
      ),
    );
    await settle(tester);
    await openSearch(tester);

    // One pane at a time, and the header switch is on screen for both.
    expect(find.byType(TvSearchKeyboard), findsOneWidget);
    await tester.tap(find.byIcon(Broken.search_normal_1).last);
    await settle(tester);
    expect(find.byType(TitleSuggestionList), findsOneWidget);

    await tester.tap(find.byIcon(Broken.keyboard));
    await settle(tester);
    expect(find.byType(TvSearchKeyboard), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the TV filter is the floating overlay, not a phone sheet', (
    tester,
  ) async {
    useTelevision(tester);
    await tester.pumpWidget(wrap());
    await settle(tester);
    await openSearch(tester);
    await typeOnKeypad(tester, 'nar');

    await tester.tap(find.byIcon(Broken.filter));
    await settle(tester);

    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.text(l10n.marketplace_installed_only), findsOneWidget);

    // Picking a filter means "show me the narrowed list".
    await tester.tap(find.text(l10n.marketplace_installed_only));
    await settle(tester);

    expect(find.byKey(const ValueKey('tv-search-results')), findsOneWidget);
    expect(find.byType(TvSearchKeyboard), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no animation keeps running on the empty results', (
    tester,
  ) async {
    useTelevision(tester);
    await tester.pumpWidget(wrap());
    await settle(tester);
    await openSearch(tester);
    await typeOnKeypad(tester, 'zzzz');
    tester.widget<TvSearchKeyboard>(find.byType(TvSearchKeyboard)).onSubmit();
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    // A repeating Lottie on a ten-foot screen redraws forever on a cheap box.
    expect(find.byKey(const ValueKey('tv-search-results')), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}

class _EmptyProviders extends LiveProvidersNotifier {
  @override
  List<LiveProvider> build() => const [];
}
