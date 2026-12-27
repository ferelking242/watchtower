import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:watchtower/tv/dock_surface.dart';

/// The dock is an overlay on top of the page, not a bar beside it: on a dark
/// theme it must be almost invisible, with no hairline and no raised slab.
void main() {
  BoxDecoration decorationFor(Brightness brightness, {bool glass = false}) {
    late BoxDecoration decoration;
    runApp(
      MaterialApp(
        theme: ThemeData(brightness: brightness, useMaterial3: true),
        home: Builder(
          builder: (context) {
            decoration = dockPillDecoration(context, isGlass: glass);
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    return decoration;
  }

  testWidgets('the dark dock is a near-invisible scrim', (tester) async {
    final decoration = decorationFor(Brightness.dark);
    await tester.pump();

    expect(decoration.color!.a, lessThanOrEqualTo(.12));
    // A border is the line that read as a separator above the carousel.
    expect(decoration.border, isNull);
    expect(decoration.boxShadow, anyOf(isNull, isEmpty));
  });

  testWidgets('the immersive dock is fainter still', (tester) async {
    final decoration = decorationFor(Brightness.dark, glass: true);
    await tester.pump();

    expect(decoration.color!.a, lessThanOrEqualTo(.06));
    expect(decoration.border, isNull);
  });

  testWidgets('the light dock stays readable', (tester) async {
    final decoration = decorationFor(Brightness.light);
    await tester.pump();

    expect(decoration.color!.a, greaterThanOrEqualTo(.9));
    expect(decoration.border, isNotNull);
  });
}
