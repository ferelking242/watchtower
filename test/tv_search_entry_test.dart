import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/tv/tv_search_entry.dart';

void main() {
  testWidgets('the field is a button, not a text input', (tester) async {
    final controller = TextEditingController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TvSearchEntry(controller: controller, hint: 'Rechercher'),
        ),
      ),
    );

    expect(find.byType(TextField), findsNothing);
    expect(find.text('Rechercher'), findsOneWidget);
  });

  testWidgets('OK opens the keyboard and typing updates the controller', (
    tester,
  ) async {
    final controller = TextEditingController();
    var changed = '';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TvSearchEntry(
            controller: controller,
            hint: 'Rechercher',
            onChanged: (value) => changed = value,
          ),
        ),
      ),
    );

    await tester.tap(find.text('Rechercher'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);

    await tester.tap(find.text('N'));
    await tester.tap(find.text('A'));
    await tester.pump();
    expect(controller.text, 'na');
    expect(changed, 'na');
  });

  testWidgets('Back closes the keyboard without leaving the screen', (
    tester,
  ) async {
    final controller = TextEditingController();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TvSearchEntry(controller: controller, hint: 'Rechercher'),
        ),
      ),
    );

    await tester.tap(find.text('Rechercher'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.search), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.search), findsNothing);
    expect(find.text('Rechercher'), findsOneWidget);
  });

  testWidgets('the keyboard Search action submits the typed text', (
    tester,
  ) async {
    final controller = TextEditingController();
    String? submitted;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TvSearchEntry(
            controller: controller,
            hint: 'Rechercher',
            onSubmit: (value) => submitted = value,
          ),
        ),
      ),
    );

    await tester.tap(find.text('Rechercher'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('A'));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.search));
    await tester.pumpAndSettle();

    expect(submitted, 'a');
    expect(find.byIcon(Icons.search), findsNothing);
  });

  testWidgets('OK opens the keyboard, a D-pad key never does', (tester) async {
    final controller = TextEditingController();
    final resultFocus = FocusNode(debugLabel: 'result');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              TvSearchEntry(
                controller: controller,
                hint: 'Rechercher',
                autofocus: true,
              ),
              ElevatedButton(
                focusNode: resultFocus,
                onPressed: () {},
                child: const Text('Résultat'),
              ),
            ],
          ),
        ),
      ),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.search), findsNothing);
    expect(resultFocus.hasFocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.search), findsOneWidget);
  });
}

