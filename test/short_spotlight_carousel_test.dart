import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/models/gallery_component_palette.dart';
import 'package:watchtower/modules/media/content_cards.dart';
import 'package:watchtower/modules/media/short_spotlight_cards.dart';

List<ContentItem> _items() => [
  for (var i = 0; i < 4; i++)
    ContentItem(key: 'short-$i', title: 'Short drama $i', badge: 'Court'),
];

Widget _app({required ValueChanged<int> onOpen, double width = 390}) {
  return MaterialApp(
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: width,
          child: SingleChildScrollView(
            child: ShortSpotlightCarousel(items: _items(), onOpen: onOpen),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('shows the active poster centred with its neighbours peeking', (
    tester,
  ) async {
    await tester.pumpWidget(_app(onOpen: (_) {}));
    await tester.pump();

    // The active poster plus the next one peeking from the right edge.
    expect(find.byIcon(Icons.play_arrow_rounded), findsNWidgets(2));
    expect(find.text('Short drama 0'), findsOneWidget);

    await tester.drag(find.byType(PageView), const Offset(-300, 0));
    await tester.pumpAndSettle();

    // Centred on the second short: both neighbours are now mounted.
    expect(find.byIcon(Icons.play_arrow_rounded), findsNWidgets(3));
  });

  testWidgets('swiping moves the caption to the next short', (tester) async {
    await tester.pumpWidget(_app(onOpen: (_) {}));
    await tester.pump();

    await tester.drag(find.byType(PageView), const Offset(-300, 0));
    await tester.pumpAndSettle();

    expect(find.text('Short drama 1'), findsOneWidget);
    expect(find.text('Short drama 0'), findsNothing);
  });

  testWidgets('tapping the centred poster opens it', (tester) async {
    final opened = <int>[];
    await tester.pumpWidget(_app(onOpen: opened.add));
    await tester.pump();

    await tester.tap(find.byIcon(Icons.play_arrow_rounded).first);
    await tester.pumpAndSettle();

    expect(opened, [0]);
  });

  testWidgets('tapping the peeking poster brings it to the centre', (
    tester,
  ) async {
    final opened = <int>[];
    await tester.pumpWidget(_app(onOpen: opened.add));
    await tester.pump();

    // Tap the visible sliver of the right-hand neighbour.
    final page = tester.getRect(find.byType(PageView));
    await tester.tapAt(Offset(page.right - 12, page.center.dy));
    await tester.pumpAndSettle();

    expect(opened, isEmpty);
    expect(find.text('Short drama 1'), findsOneWidget);
  });

  test('the short home stack uses the short spotlight, not the watch hero', () {
    final hero = GalleryComponentPalette.shortHomeStack.first;
    expect(hero.component, 'short-spotlight');
  });
}
