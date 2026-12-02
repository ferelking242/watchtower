import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/watch/detail/player_skip_hud.dart';

void main() {
  group('SkipBurst', () {
    test('a burst accumulates while a single tap always returns one step', () {
      final burst = SkipBurst(stepSeconds: 15);
      expect(burst.add(isRight: true), 15);
      expect(burst.total, 15);
      expect(burst.add(isRight: true), 15);
      expect(burst.total, 30);
      expect(burst.add(isRight: true), 15);
      expect(burst.total, 45);
    });

    test('tapping the other side starts a fresh burst', () {
      final burst = SkipBurst(stepSeconds: 15);
      burst.add(isRight: true);
      burst.add(isRight: true);
      expect(burst.total, 30);
      expect(burst.add(isRight: false), -15);
      expect(burst.total, -15);
    });

    test('reset clears the running total', () {
      final burst = SkipBurst(stepSeconds: 10);
      burst.add(isRight: true);
      burst.reset();
      expect(burst.total, 0);
      expect(burst.add(isRight: true), 10);
    });
  });

  group('PlayerSkipHud', () {
    testWidgets('reveals > then >> then >>+N, never stacking arrows', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: PlayerSkipHud(isRight: true, seconds: 15),
          ),
        ),
      );

      // Beat 1 — a single chevron, no label yet.
      expect(find.byIcon(Broken.arrow_right), findsOneWidget);
      expect(find.byIcon(Broken.forward), findsNothing);
      expect(find.text('+15'), findsNothing);

      await tester.pump(const Duration(milliseconds: 140));
      // Beat 2 — the doubled chevron replaces it in the same slot.
      expect(find.byIcon(Broken.forward), findsOneWidget);
      expect(find.byIcon(Broken.arrow_right), findsNothing);
      expect(find.text('+15'), findsNothing);

      await tester.pump(const Duration(milliseconds: 140));
      // Beat 3 — total appended next to the doubled chevron.
      expect(find.byIcon(Broken.forward), findsOneWidget);
      expect(find.text('+15'), findsOneWidget);
      expect(find.byType(Icon), findsOneWidget);
    });

    testWidgets('a second double-tap replays from a single arrow', (
      tester,
    ) async {
      Widget build(int token, int seconds) => MaterialApp(
        home: Scaffold(
          body: PlayerSkipHud(
            key: ValueKey<int>(token),
            isRight: true,
            seconds: seconds,
            token: token,
          ),
        ),
      );

      await tester.pumpWidget(build(1, 15));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('+15'), findsOneWidget);

      // New burst: the HUD is re-keyed and must start over at one chevron,
      // showing the new total — never four chevrons.
      await tester.pumpWidget(build(2, 30));
      expect(find.byIcon(Broken.arrow_right), findsOneWidget);
      expect(find.byIcon(Broken.forward), findsNothing);
      expect(find.text('+15'), findsNothing);

      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byIcon(Broken.forward), findsOneWidget);
      expect(find.text('+30'), findsOneWidget);
      expect(find.byType(Icon), findsOneWidget);
    });
  });
}
