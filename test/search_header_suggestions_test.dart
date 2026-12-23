import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:watchtower/modules/search/shared_search_chrome.dart';
import 'package:watchtower/modules/search/title_suggestion_list.dart';
import 'package:watchtower/modules/search/title_suggestions.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TitleSuggestions.debugLoad();
  });

  Future<void> pumpHeader(
    WidgetTester tester,
    TextEditingController controller, {
    required ValueChanged<String> onSubmit,
    bool readOnly = false,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              SharedSearchHeader(
                controller: controller,
                readOnly: readOnly,
                onBack: () {},
                onSubmit: onSubmit,
                onChanged: (_) {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('typing completes a work title under the field', (tester) async {
    final controller = TextEditingController();
    String? submitted;
    await pumpHeader(tester, controller, onSubmit: (v) => submitted = v);

    await tester.enterText(find.byType(TextField), 'Naruto S');
    await tester.pumpAndSettle();

    final row = find.descendant(
      of: find.byType(TitleSuggestionList),
      matching: find.textContaining('Naruto Shippuden', findRichText: true),
    );
    expect(row, findsOneWidget);

    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(controller.text, 'Naruto Shippuden');
    expect(submitted, 'Naruto Shippuden');
  });

  testWidgets('nothing is offered on an empty field', (tester) async {
    final controller = TextEditingController();
    await pumpHeader(tester, controller, onSubmit: (_) {});

    expect(find.textContaining('Naruto', findRichText: true), findsNothing);
    await tester.enterText(find.byType(TextField), 'zzzqqq');
    await tester.pumpAndSettle();
    expect(find.textContaining('Naruto', findRichText: true), findsNothing);
  });

  testWidgets('the read-only TV field never opens the dropdown', (
    tester,
  ) async {
    final controller = TextEditingController();
    await pumpHeader(
      tester,
      controller,
      onSubmit: (_) {},
      readOnly: true,
    );

    controller.text = 'Naruto S';
    await tester.pumpAndSettle();
    expect(find.textContaining('Naruto Shippuden', findRichText: true), findsNothing);
  });
}
