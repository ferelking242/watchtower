import 'package:flutter/gestures.dart';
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

  testWidgets('the entry paints Seanime\'s own tokens', (tester) async {
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(brightness: Brightness.dark),
        home: Scaffold(
          body: Row(
            children: [
              SeanimeSidebar(
                items: [
                  SeanimeSidebarItem(
                    icon: Broken.home_1,
                    label: 'Accueil',
                    active: true,
                    onTap: () {},
                  ),
                  SeanimeSidebarItem(
                    icon: Broken.book_1,
                    label: 'Manga',
                    onTap: () {},
                  ),
                ],
              ),
              const Expanded(child: SizedBox.shrink()),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final entries = find.byType(SeanimeSidebarEntry);
    expect(entries, findsNWidgets(2));

    Color iconColor(int index) => tester
        .widget<Icon>(
          find.descendant(of: entries.at(index), matching: find.byType(Icon)),
        )
        .color!;
    Color fill(int index) {
      final box = tester.widget<AnimatedContainer>(
        find
            .descendant(
              of: entries.at(index),
              matching: find.byType(AnimatedContainer),
            )
            .first,
      );
      return (box.decoration! as BoxDecoration).color!;
    }

    // `--foreground` (gray-200) on the current page, `--muted` everywhere
    // else, `--subtle` as the current fill.
    expect(iconColor(0).a, moreOrLessEquals(.88, epsilon: .01));
    expect(iconColor(1).a, moreOrLessEquals(.40, epsilon: .01));
    expect(fill(0).a, moreOrLessEquals(.06, epsilon: .01));
    expect(fill(1).a, 0);
  });

  testWidgets('hovering an icon reveals its name', (tester) async {
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(brightness: Brightness.dark),
        home: Scaffold(
          body: Row(
            children: [
              SeanimeSidebar(
                items: [
                  SeanimeSidebarItem(
                    icon: Broken.book_1,
                    label: 'Manga',
                    onTap: () {},
                  ),
                ],
              ),
              const Expanded(child: SizedBox.shrink()),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Manga'), findsNothing);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await tester.pump();
    await mouse.moveTo(tester.getCenter(find.byType(SeanimeSidebarEntry)));
    await tester.pumpAndSettle();

    // A rail of bare icons is unreadable on a television; the label has to
    // come back the moment the entry is pointed at.
    expect(find.text('Manga'), findsOneWidget);
  });
}
