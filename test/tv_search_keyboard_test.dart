import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/modules/search/tv_search_keyboard.dart';

void main() {
  test('maps the physical digits like an old phone keypad', () {
    expect(tvT9LettersForDigit('2'), 'ABC');
    expect(tvT9LettersForDigit('6'), 'MNO');
    expect(tvT9LettersForDigit('7'), 'PQRS');
    expect(tvT9LettersForDigit('8'), 'TUV');
    expect(tvT9LettersForDigit('9'), 'WXYZ');
    expect(tvT9LettersForDigit('0'), '');
  });

  test('offers the accents of the focused letter', () {
    expect(tvLetterVariants('E'), containsAll(['é', 'è', 'ê', 'ë']));
    expect(tvLetterVariants('C'), contains('ç'));
    expect(tvLetterVariants('B'), isEmpty);
  });

  testWidgets('letter grid types and the action keys edit the field', (
    tester,
  ) async {
    final controller = TextEditingController();
    var submitted = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TvSearchKeyboard(
            controller: controller,
            onSubmit: () => submitted = true,
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('N'));
    await tester.tap(find.text('A'));
    await tester.tap(find.text('R'));
    await tester.tap(find.text('U'));
    await tester.tap(find.text('T'));
    await tester.tap(find.text('O'));
    await tester.pump();
    expect(controller.text, 'naruto');

    await tester.tap(find.byIcon(Icons.backspace_outlined));
    await tester.pump();
    expect(controller.text, 'narut');

    await tester.tap(find.byIcon(Icons.search));
    await tester.pump();
    expect(submitted, isTrue);
  });

  testWidgets('physical 1-9 keys cycle T9 letters, not an on-screen pad', (
    tester,
  ) async {
    final controller = TextEditingController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TvSearchKeyboard(
            controller: controller,
            onSubmit: () {},
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('123'), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.pump(const Duration(milliseconds: 50));
    expect(controller.text, 'b');

    await tester.sendKeyEvent(LogicalKeyboardKey.digit7);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.sendKeyEvent(LogicalKeyboardKey.digit7);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.sendKeyEvent(LogicalKeyboardKey.digit7);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.sendKeyEvent(LogicalKeyboardKey.digit7);
    await tester.pump(const Duration(milliseconds: 50));
    expect(controller.text, 'bs');
  });

  testWidgets('focusing E shows its accents and an accent can be inserted', (
    tester,
  ) async {
    final controller = TextEditingController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TvSearchKeyboard(
            controller: controller,
            onSubmit: () {},
          ),
        ),
      ),
    );
    await tester.pump();

    for (var i = 0; i < 4; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
    }
    expect(find.text('é'), findsOneWidget);
    expect(find.text('è'), findsOneWidget);

    await tester.tap(find.text('é'));
    await tester.pump();
    expect(controller.text, 'é');
  });

  testWidgets('D-pad select activates the focused key', (tester) async {
    final controller = TextEditingController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TvSearchKeyboard(
            controller: controller,
            onSubmit: () {},
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(controller.text, 'a');
  });

  testWidgets('hardware backspace and letters work while a key is focused', (
    tester,
  ) async {
    final controller = TextEditingController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TvSearchKeyboard(
            controller: controller,
            onSubmit: () {},
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pump();
    expect(controller.text, 'a');

    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await tester.pump();
    expect(controller.text, isEmpty);
  });

  testWidgets('space applies the completion when auto-correction is on', (
    tester,
  ) async {
    final controller = TextEditingController(text: 'Naruto S');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 540,
            height: 420,
            child: TvSearchKeyboard(
              controller: controller,
              onSubmit: () {},
              autocorrect: true,
              completion: (_) => 'Naruto Shippuden',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await _tapSpace(tester);
    await tester.pumpAndSettle();
    expect(controller.text, 'Naruto Shippuden ');
  });

  testWidgets('space stays a space when auto-correction is off', (
    tester,
  ) async {
    final controller = TextEditingController(text: 'Naruto S');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 540,
            height: 420,
            child: TvSearchKeyboard(
              controller: controller,
              onSubmit: () {},
              autocorrect: false,
              completion: (_) => 'Naruto Shippuden',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _tapSpace(tester);
    await tester.pumpAndSettle();
    expect(controller.text, 'Naruto S ');
  });
}

/// The keyboard labels come from `MaterialLocalizations`, which is English in
/// tests: the space key reads "SPACE" here and "ESPACE" on a French device.
Future<void> _tapSpace(WidgetTester tester) async {
  final space = find.textContaining(
    RegExp(r'^(SPACE|ESPACE)$'),
    findRichText: true,
  );
  await tester.tap(space);
}
