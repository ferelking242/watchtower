import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/tv/tv_ambient_backdrop.dart';

/// The ambient layer has to stay free of filters and tickers: it sits behind a
/// scrolling catalogue on hardware that cannot afford either.
void main() {
  Widget wrap({String? artwork}) => MaterialApp(
    home: TvAmbientBackdrop(
      background: const Color(0xFF101014),
      accent: const Color(0xFFD8B25A),
      artworkUrl: artwork,
      child: const SizedBox.expand(child: Text('catalogue')),
    ),
  );

  void useTelevision(WidgetTester tester) {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  testWidgets('paints the page colour and both scrims without artwork', (
    tester,
  ) async {
    useTelevision(tester);
    await tester.pumpWidget(wrap());
    await tester.pump();

    expect(find.text('catalogue'), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.byType(AnimatedContainer), findsNothing);
    final gradients = tester
        .widgetList<DecoratedBox>(find.byType(DecoratedBox))
        .where(
          (box) =>
              box.decoration is BoxDecoration &&
              (box.decoration as BoxDecoration).gradient != null,
        );
    expect(gradients.length, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('never blocks the page on a television of any size', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(wrap());
    await tester.pump();

    expect(find.text('catalogue'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
