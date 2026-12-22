import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/modules/search/tv_search_keyboard.dart';

void main() {
  test('maps digits like an old phone keypad', () {
    expect(tvT9LettersForDigit('2'), 'ABC');
    expect(tvT9LettersForDigit('6'), 'MNO');
    expect(tvT9LettersForDigit('7'), 'PQRS');
    expect(tvT9LettersForDigit('8'), 'TUV');
    expect(tvT9LettersForDigit('9'), 'WXYZ');
    expect(tvT9LettersForDigit('0'), '');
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

  testWidgets('T9 cycles three letters on 2 and four on 7', (tester) async {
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

    await tester.tap(find.text('123'));
    await tester.pump();

    await tester.tap(find.text('2'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(controller.text, 'a');
    await tester.tap(find.text('2'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(controller.text, 'b');
    await tester.tap(find.text('2'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(controller.text, 'c');

    await tester.tap(find.text('7'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('7'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('7'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('7'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(controller.text, 'cs');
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

    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.pump(const Duration(milliseconds: 50));
    expect(controller.text, 'ab');

    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await tester.pump();
    expect(controller.text, 'a');
  });
}
