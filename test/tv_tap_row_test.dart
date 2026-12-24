import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/tv/tv_ten_foot.dart';

void main() {
  testWidgets('the remote OK activates a TvTapRow', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: TvTapRow(
              autofocus: true,
              onTap: () => taps++,
              child: const SizedBox(width: 80, height: 48),
            ),
          ),
        ),
      ),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(taps, 1);
  });

  testWidgets('a D-pad key does not activate a TvTapRow', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: TvTapRow(
              autofocus: true,
              onTap: () => taps++,
              child: const SizedBox(width: 80, height: 48),
            ),
          ),
        ),
      ),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    expect(taps, 0);
  });
}
