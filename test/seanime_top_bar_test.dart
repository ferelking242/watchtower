import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/tv/seanime_top_bar.dart';

void main() {
  Future<void> pumpBar(WidgetTester tester) async {
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SeanimeTopBar(
            leading: const Icon(Icons.menu),
            items: const [
              SeanimeTopBarItem(label: 'Home', onTap: _noop, active: true),
              SeanimeTopBarItem(label: 'Discover', onTap: _noop),
              SeanimeTopBarItem(label: 'Manga', onTap: _noop),
            ],
            actions: const [Icon(Icons.search)],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('everything sits on one row, like top-navbar.tsx', (
    tester,
  ) async {
    await pumpBar(tester);

    final row = tester.getCenter(find.byIcon(Icons.menu)).dy;
    for (final label in ['Home', 'Discover', 'Manga']) {
      expect(tester.getCenter(find.text(label)).dy, moreOrLessEquals(row));
    }
    expect(tester.getCenter(find.byIcon(Icons.search)).dy, moreOrLessEquals(row));
  });

  testWidgets('the bar is a plain row, not a raised app bar', (tester) async {
    await pumpBar(tester);

    expect(tester.getSize(find.byType(SeanimeTopBar)).height, kSeanimeTopBarHeight);
    expect(find.byType(AppBar), findsNothing);
    expect(
      find.descendant(
        of: find.byType(SeanimeTopBar),
        matching: find.byType(SeanimeHeaderFog),
      ),
      findsOneWidget,
    );
  });

  testWidgets('the fog fades into the page background', (tester) async {
    await pumpBar(tester);

    final boxes = tester.widgetList<DecoratedBox>(
      find.descendant(
        of: find.byType(SeanimeHeaderFog),
        matching: find.byType(DecoratedBox),
      ),
    );
    final gradient = boxes
        .map((b) => (b.decoration as BoxDecoration).gradient)
        .whereType<LinearGradient>()
        .single;
    // Transparent at the top edge, the page colour at the bottom, so the band
    // dissolves into the page instead of ending on a line.
    expect(gradient.colors.first.a, 0);
    expect(
      gradient.colors.last,
      Theme.of(tester.element(find.byType(SeanimeTopBar)))
          .scaffoldBackgroundColor,
    );
  });
}

void _noop() {}
