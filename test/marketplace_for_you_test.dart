import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/modules/browse/marketplace_for_you.dart';

Widget _host(Widget child) => MaterialApp(
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

MarketplaceBannerSlide _slide(String name) => MarketplaceBannerSlide(
  label: 'Featured',
  name: name,
  description: 'A source for $name',
  icon: const Icon(Icons.extension_rounded),
  actionLabel: 'Install',
);

void main() {
  group('MarketplaceSectionHeader', () {
    testWidgets('shows the title, the description and the count', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const MarketplaceSectionHeader(
            title: 'New extensions',
            description: 'The most recently published sources.',
            count: 12,
          ),
        ),
      );
      expect(find.text('New extensions'), findsOneWidget);
      expect(find.text('The most recently published sources.'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      // No action, no menu.
      expect(find.byIcon(Icons.more_vert_rounded), findsNothing);
    });

    testWidgets('the menu runs the bulk actions', (tester) async {
      var refreshed = 0;
      var installed = 0;
      var opened = 0;
      await tester.pumpWidget(
        _host(
          MarketplaceSectionHeader(
            title: 'Watch',
            count: 4,
            onRefresh: () => refreshed++,
            onInstallAll: () => installed++,
            onSeeAll: () => opened++,
            refreshLabel: 'Refresh catalogue',
            installAllLabel: 'Install all',
            seeAllLabel: 'See all',
          ),
        ),
      );

      Future<void> pick(String label) async {
        await tester.tap(find.byIcon(Icons.more_vert_rounded));
        await tester.pumpAndSettle();
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
      }

      await pick('Refresh catalogue');
      expect(refreshed, 1);
      await pick('Install all');
      expect(installed, 1);
      await pick('See all');
      expect(opened, 1);
    });

    testWidgets('tapping the title opens the full list', (tester) async {
      var opened = 0;
      await tester.pumpWidget(
        _host(
          MarketplaceSectionHeader(
            title: 'Watch',
            onSeeAll: () => opened++,
            onRefresh: () {},
          ),
        ),
      );
      await tester.tap(find.text('Watch'));
      await tester.pumpAndSettle();
      expect(opened, 1);
    });
  });

  group('MarketplaceBannerCarousel', () {
    testWidgets('pages through every slide and reports the tap', (tester) async {
      final tapped = <int>[];
      await tester.pumpWidget(
        _host(
          MarketplaceBannerCarousel(
            slides: [_slide('First'), _slide('Second'), _slide('Third')],
            onTap: tapped.add,
            interval: const Duration(seconds: 30),
          ),
        ),
      );

      expect(find.text('First'), findsOneWidget);
      await tester.tap(find.text('First'));
      expect(tapped, [0]);

      await tester.fling(
        find.byType(PageView),
        const Offset(-600, 0),
        1200,
      );
      await tester.pumpAndSettle();
      expect(find.text('Second'), findsOneWidget);
    });

    testWidgets('advances on its own', (tester) async {
      await tester.pumpWidget(
        _host(
          MarketplaceBannerCarousel(
            slides: [_slide('First'), _slide('Second')],
            onTap: (_) {},
            interval: const Duration(seconds: 2),
          ),
        ),
      );
      expect(find.text('First'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('Second'), findsOneWidget);
    });

    testWidgets('a single slide has no dots and no timer', (tester) async {
      await tester.pumpWidget(
        _host(
          MarketplaceBannerCarousel(
            slides: [_slide('Only')],
            onTap: (_) {},
            interval: const Duration(seconds: 2),
          ),
        ),
      );
      expect(find.text('Only'), findsOneWidget);
      // Nothing to advance to, so the widget settles immediately.
      await tester.pump(const Duration(seconds: 4));
      expect(find.text('Only'), findsOneWidget);
    });

    testWidgets('no slides paints nothing', (tester) async {
      await tester.pumpWidget(
        _host(MarketplaceBannerCarousel(slides: const [], onTap: (_) {})),
      );
      expect(find.byType(PageView), findsNothing);
    });
  });

  group('MarketplaceTasteCard', () {
    testWidgets('shows the reason and the install action', (tester) async {
      var installed = 0;
      await tester.pumpWidget(
        _host(
          MarketplaceTasteCard(
            name: 'VoirAnime',
            iconUrl: null,
            reason: 'Because you like action',
            installed: false,
            hasUpdate: false,
            busy: false,
            onTap: () {},
            onInstall: () => installed++,
          ),
        ),
      );
      expect(find.text('VoirAnime'), findsOneWidget);
      expect(find.text('Because you like action'), findsOneWidget);
      await tester.tap(find.text('Install'));
      expect(installed, 1);
    });

    testWidgets('an installed source opens instead of installing', (
      tester,
    ) async {
      var opened = 0;
      await tester.pumpWidget(
        _host(
          MarketplaceTasteCard(
            name: 'VoirAnime',
            iconUrl: null,
            reason: null,
            installed: true,
            hasUpdate: false,
            busy: false,
            onTap: () => opened++,
            onInstall: () {},
            installedLabel: 'Open',
          ),
        ),
      );
      expect(find.text('Install'), findsNothing);
      await tester.tap(find.text('Open'));
      expect(opened, 1);
    });

    testWidgets('an update keeps the install action with its own label', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          MarketplaceTasteCard(
            name: 'VoirAnime',
            iconUrl: null,
            reason: null,
            installed: true,
            hasUpdate: true,
            busy: false,
            onTap: () {},
            onInstall: () {},
            updateLabel: 'Update',
          ),
        ),
      );
      expect(find.text('Update'), findsOneWidget);
    });
  });
}
