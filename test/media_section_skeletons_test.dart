import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/l10n/generated/app_localizations.dart';
import 'package:watchtower/modules/media/content_cards.dart';
import 'package:watchtower/modules/media/media_content_sections.dart';
import 'package:watchtower/modules/media/media_section_skeletons.dart';

Widget _host(Widget child) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

List<ContentItem> _items(int count) => [
  for (var i = 0; i < count; i++)
    ContentItem(
      key: 'item-$i',
      title: 'Item $i',
      posterUrl: 'https://example.test/$i.jpg',
    ),
];

/// A skeleton exists so the feed does not move when the real section arrives.
/// These tests pin that contract: the placeholder and the widget it stands for
/// must occupy the same box on a phone and on a tablet.
void main() {
  for (final size in const [Size(1080, 2400), Size(2400, 1600)]) {
    final label = size.width < size.height ? 'phone' : 'tablet';

    group('$label section skeletons', () {
      Future<double> heightOf(WidgetTester tester, Widget child) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(_host(child));
        await tester.pump(const Duration(milliseconds: 50));
        return tester.getSize(find.byType(Column).first).height;
      }

      testWidgets('poster rail matches its skeleton', (tester) async {
        final real = await heightOf(
          tester,
          MediaPosterRail(
            title: 'Popular',
            items: _items(6),
            onOpen: (_) {},
          ),
        );
        final skeleton = await heightOf(
          tester,
          const MediaPosterRailSkeleton(title: 'Popular'),
        );
        expect(skeleton, real);
      });

      testWidgets('ranked rail matches its skeleton', (tester) async {
        final real = await heightOf(
          tester,
          MediaRankedRail(
            title: 'Top 10',
            items: _items(6),
            onOpen: (_) {},
          ),
        );
        final skeleton = await heightOf(
          tester,
          const MediaRankedRailSkeleton(title: 'Top 10'),
        );
        expect(skeleton, real);
      });

      testWidgets('landscape rail is never shorter than its skeleton', (
        tester,
      ) async {
        final real = await heightOf(
          tester,
          MediaLandscapeRail(
            title: 'Continue',
            items: _items(5),
            onOpen: (_) {},
          ),
        );
        final skeleton = await heightOf(
          tester,
          const MediaLandscapeRailSkeleton(title: 'Continue'),
        );
        expect(skeleton, greaterThanOrEqualTo(real));
      });

      testWidgets('banner rail matches its skeleton', (tester) async {
        final real = await heightOf(
          tester,
          MediaBannerRail(
            title: 'Featured',
            items: _items(5),
            onOpen: (_) {},
          ),
        );
        final skeleton = await heightOf(
          tester,
          const MediaBannerRailSkeleton(title: 'Featured'),
        );
        expect(skeleton, real);
      });

      testWidgets('grid section matches its skeleton', (tester) async {
        final real = await heightOf(
          tester,
          MediaGridSection(
            title: 'Latest',
            items: _items(12),
            onOpen: (_) {},
            columns: 3,
            rows: 2,
          ),
        );
        final skeleton = await heightOf(
          tester,
          const MediaGridSectionSkeleton(
            title: 'Latest',
            columns: 3,
            rows: 2,
          ),
        );
        expect(skeleton, real);
      });

      testWidgets('tag grid section matches its skeleton', (tester) async {
        final real = await heightOf(
          tester,
          MediaGridSection(
            title: 'Genres',
            items: _items(12),
            onOpen: (_) {},
            columns: 3,
            rows: 2,
            cardStyle: 'tag',
          ),
        );
        final skeleton = await heightOf(
          tester,
          const MediaGridSectionSkeleton(
            title: 'Genres',
            columns: 3,
            rows: 2,
            cardStyle: 'tag',
          ),
        );
        expect(skeleton, real);
      });

      testWidgets('horizontal grid section matches its skeleton', (
        tester,
      ) async {
        final real = await heightOf(
          tester,
          MediaGridSection(
            title: 'Rows',
            items: _items(12),
            onOpen: (_) {},
            columns: 3,
            rows: 2,
            scrollDirection: 'horizontal',
          ),
        );
        final skeleton = await heightOf(
          tester,
          const MediaGridSectionSkeleton(
            title: 'Rows',
            columns: 3,
            rows: 2,
            scrollDirection: 'horizontal',
          ),
        );
        expect(skeleton, real);
      });
    });
  }
}
