import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/watch/detail/player_skip_hud.dart';

Widget _host(Widget child) => MaterialApp(
  home: Scaffold(backgroundColor: Colors.black, body: Center(child: child)),
);

List<IconData> _icons(WidgetTester tester) => tester
    .widgetList<Icon>(find.byType(Icon))
    .map((icon) => icon.icon!)
    .toList();

void main() {
  group('SkipBurst', () {
    test('seeks one step per tap while the label reports the running total', () {
      final burst = SkipBurst(stepSeconds: 15);
      expect(burst.add(isRight: true), 15);
      expect(burst.total, 15);
      expect(burst.add(isRight: true), 15);
      expect(burst.total, 30);
      expect(burst.add(isRight: true), 15);
      expect(burst.total, 45);
    });

    test('tapping the other side starts a fresh burst', () {
      final burst = SkipBurst(stepSeconds: 10);
      burst.add(isRight: true);
      expect(burst.total, 10);
      expect(burst.add(isRight: false), -10);
      expect(burst.total, -10);
    });
  });

  group('PlayerSkipHud', () {
    testWidgets('reveals > then >> and never grows past two chevrons', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(const PlayerSkipHud(isRight: true, seconds: 15)),
      );

      // Stage 1: the single chevron.
      expect(_icons(tester), [Broken.arrow_right]);

      await tester.pump(const Duration(milliseconds: 250));
      expect(_icons(tester), [Broken.forward]);

      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('+15'), findsOneWidget);
      // Two chevrons at most: one glyph, which is `forward` (a double chevron).
      expect(_icons(tester).length, 1);
      expect(_icons(tester).single, Broken.forward);
    });

    testWidgets('a repeated double-tap replays from the first chevron', (
      tester,
    ) async {
      var token = 0;
      await tester.pumpWidget(
        _host(PlayerSkipHud(key: ValueKey(token), isRight: true, seconds: 15)),
      );
      await tester.pump(const Duration(milliseconds: 520));
      expect(_icons(tester).single, Broken.forward);

      // Second double-tap of the same burst: fresh key, fresh animation.
      token++;
      await tester.pumpWidget(
        _host(
          PlayerSkipHud(key: ValueKey(token), isRight: true, seconds: 30),
        ),
      );
      expect(_icons(tester).single, Broken.arrow_right);
      await tester.pump(const Duration(milliseconds: 250));
      expect(_icons(tester).single, Broken.forward);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('+30'), findsOneWidget);
    });

    testWidgets('left zone mirrors the reveal with the left glyphs', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(const PlayerSkipHud(isRight: false, seconds: 15)),
      );
      expect(_icons(tester).single, Broken.arrow_left);
      await tester.pump(const Duration(milliseconds: 250));
      expect(_icons(tester).single, Broken.backward);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('-15'), findsOneWidget);
    });
  });
}
