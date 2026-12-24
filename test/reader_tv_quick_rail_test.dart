import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:watchtower/modules/manga/reader/tv/tv_reader_prefs.dart';
import 'package:watchtower/modules/manga/reader/widgets/reader_tv_quick_rail.dart';

void main() {
  testWidgets('right rail exposes single, dual and horizontal layouts', (
    tester,
  ) async {
    final picked = <TvReaderMode>[];
    var settings = 0;
    var hidden = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReaderTvQuickRail(
            visible: true,
            scale: 1,
            mode: TvReaderMode.spread,
            textScale: 1.3,
            onMode: picked.add,
            onTextScaleDown: () {},
            onTextScaleUp: () {},
            onSettings: () => settings++,
            onHide: () => hidden++,
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Page seule (horizontal)'));
    await tester.tap(find.byTooltip('Double page (horizontal)'));
    await tester.tap(find.byTooltip('Horizontal continu'));
    await tester.tap(find.byTooltip('Réglages du lecteur'));
    await tester.tap(find.byTooltip('Masquer les commandes'));
    await tester.pump();

    expect(picked, [
      TvReaderMode.single,
      TvReaderMode.spread,
      TvReaderMode.horizontal,
    ]);
    expect(settings, 1);
    expect(hidden, 1);
  });

  testWidgets('text buttons stop at the configured bounds', (tester) async {
    var up = 0;
    var down = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReaderTvQuickRail(
            visible: true,
            scale: 1,
            mode: TvReaderMode.single,
            textScale: 1.75,
            onMode: (_) {},
            onTextScaleDown: () => down++,
            onTextScaleUp: () => up++,
            onSettings: () {},
            onHide: () {},
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Agrandir le texte (175 %)'));
    await tester.tap(find.byTooltip('Réduire le texte (175 %)'));
    await tester.pump();

    expect(up, 0);
    expect(down, 1);
  });
}
