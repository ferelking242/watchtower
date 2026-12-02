import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/modules/telegram/telegram_login_view.dart';
import 'package:watchtower/modules/telegram/telegram_setup_view.dart';
import 'package:watchtower/services/telegram/telegram_client.dart';

/// Both views only touch the bridge when the user submits something that needs
/// it; every step below is local, so the client never sends a request.
TelegramClient _offlineClient() =>
    TelegramClient(baseUrl: 'http://127.0.0.1:9');

Widget _host(Widget child) => MaterialApp(home: Scaffold(body: child));

/// The forms are long: a phone-sized viewport would leave the action button
/// below the fold, and a lazily built ListView would not create it at all.
void _useTallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('login starts on the mode choice, then the phone step', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        TelegramLoginView(client: _offlineClient(), onSignedIn: () async {}),
      ),
    );

    expect(find.text('Sign in to Telegram'), findsOneWidget);
    expect(find.text('My account'), findsOneWidget);
    expect(find.text('Bot token'), findsOneWidget);

    await tester.tap(find.text('My account'));
    await tester.pumpAndSettle();

    expect(find.text('Your phone number'), findsOneWidget);
    expect(find.text('Send the code'), findsOneWidget);
  });

  testWidgets('country picker replaces the dial code', (tester) async {
    _useTallScreen(tester);
    await tester.pumpWidget(
      _host(
        TelegramLoginView(client: _offlineClient(), onSignedIn: () async {}),
      ),
    );
    await tester.tap(find.text('My account'));
    await tester.pumpAndSettle();

    // Widget tests run with an en_US locale, so the picker starts on +1.
    expect(find.text('United States'), findsOneWidget);
    expect(find.text('+1'), findsOneWidget);

    await tester.tap(find.text('United States'));
    await tester.pumpAndSettle();
    expect(find.text('Country'), findsOneWidget);

    final sheetField = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(TextField),
    );
    await tester.enterText(sheetField, 'congo');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Congo (Brazzaville)'));
    await tester.pumpAndSettle();

    expect(find.text('Congo (Brazzaville)'), findsOneWidget);
    expect(find.text('+242'), findsOneWidget);
  });

  testWidgets('a number that is too short fails before reaching the bridge', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        TelegramLoginView(client: _offlineClient(), onSignedIn: () async {}),
      ),
    );
    await tester.tap(find.text('My account'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Phone number'),
      '12',
    );
    await tester.tap(find.text('Send the code'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Enter the number'), findsOneWidget);
  });

  testWidgets(
    'credentials step keeps Continue disabled until both fields fit',
    (tester) async {
      _useTallScreen(tester);
      await tester.pumpWidget(
        _host(
          TelegramSetupView(client: _offlineClient(), onSaved: () async {}),
        ),
      );

      expect(find.text('Connect Telegram'), findsOneWidget);
      expect(find.text('Open my.telegram.org'), findsOneWidget);

      FilledButton button() => tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Continue'),
      );
      expect(button().onPressed, isNull);

      await tester.enterText(
        find.widgetWithText(TextField, 'api_id'),
        '1234567',
      );
      await tester.pump();
      expect(button().onPressed, isNull, reason: 'api_hash is still empty');

      await tester.enterText(
        find.widgetWithText(TextField, 'api_hash'),
        '0123456789abcdef0123456789abcdef',
      );
      await tester.pump();
      expect(button().onPressed, isNotNull);
    },
  );
}
