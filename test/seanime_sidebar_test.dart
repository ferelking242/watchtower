import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/tv/seanime_sidebar.dart';

/// Seanime's rail has to survive a 1080p television, which reports 960×540 dp:
/// thirteen titles plus the logo, the footer and the hairline still fit.
void main() {
  const palette = [
    Broken.home_1,
    Broken.video_square,
    Broken.book_1,
    Broken.music_playlist,
    Broken.gameboy,
  ];

  Widget rail({int count = 13, bool footer = true}) {
    return MaterialApp(
      theme: ThemeData(brightness: Brightness.dark),
      home: Scaffold(
        body: Row(
          children: [
            SeanimeSidebar(
              logo: const SizedBox(width: 40, height: 40),
              items: [
                for (var i = 0; i < count; i++)
                  SeanimeSidebarItem(
                    icon: palette[i % palette.length],
                    label: 'Entrée $i',
                    active: i == 0,
                    onTap: () {},
                  ),
              ],
              footerItems: footer
                  ? [
                      SeanimeSidebarItem(
                        icon: Broken.setting_2,
                        label: 'Réglages',
                        onTap: () {},
                      ),
                    ]
                  : const [],
            ),
            const Expanded(child: SizedBox.shrink()),
          ],
        ),
      ),
    );
  }

  testWidgets('thirteen entries fit a 960×540 panel without a scroll', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(rail());
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final railRect = tester.getRect(find.byType(SeanimeSidebar));
    expect(railRect.width, kSeanimeRailWidth);
    // The last entry, footer included, is fully inside the panel.
    final lastIcon = find.byIcon(Broken.setting_2);
    expect(tester.getRect(lastIcon).bottom, lessThanOrEqualTo(railRect.bottom));
    // Icons keep Seanime's 20 px whatever the row height becomes.
    expect(tester.getSize(find.byIcon(palette[0]).first).height, 20);
  });

  testWidgets('a tall window keeps the 40 px entry of the web build', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(rail(count: 6));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    // 40 px row + the 4 px gap of the web build (`h-10` + `gap-1`).
    expect(tester.getSize(find.byType(SeanimeSidebarEntry).first).height, 44);
  });
  testWidgets('the rail is a bare box, with no surface of its own', (
    tester,
  ) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: rail(count: 4))));
    await tester.pumpAndSettle();

    // Seanime ships `bg-transparent` + `border-transparent`; a painted
    // container is what turned the rail into a black band next to the page.
    final root = tester.widget<SeanimeSidebar>(find.byType(SeanimeSidebar));
    expect(root.width, kSeanimeRailWidth);
    final box = tester.renderObject<RenderBox>(
      find.descendant(
        of: find.byType(SeanimeSidebar),
        matching: find.byType(SizedBox),
      ).first,
    );
    expect(box.size.width, kSeanimeRailWidth);
    expect(
      find.descendant(
        of: find.byType(SeanimeSidebar),
        matching: find.byType(Divider),
      ),
      findsNothing,
    );
  });
}
