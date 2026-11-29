import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shimmer/shimmer.dart';
import 'package:watchtower/l10n/generated/app_localizations.dart';
import 'package:watchtower/modules/anime/anime_discovery_feed.dart';
import 'package:watchtower/modules/media/app_ui_components.dart';

Widget _app(Widget home) => MaterialApp(
  locale: const Locale('fr'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: home,
);

void main() {
  group('hub skeleton animation', () {
    testWidgets('the anime hub loading screen animates one shimmer only', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _app(const Scaffold(body: AnimeDiscoveryLoadingScreen())),
      );
      await tester.pump(const Duration(milliseconds: 100));

      // Every placeholder used to build its own AnimationController and
      // ShaderMask: over a hundred per frame, which froze the hub while the
      // AniList request was pending.
      expect(find.byType(Shimmer), findsOneWidget);
      expect(find.byType(AppShimmerScope), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the hub skeleton spells out the section titles', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _app(const Scaffold(body: AnimeDiscoveryLoadingScreen())),
      );
      await tester.pump();

      // Titles never change, so hiding them behind a grey bar only made the
      // page look broken. They are real text from the first frame.
      final l10n = AppLocalizations.of(
        tester.element(find.byType(AnimeDiscoveryLoadingScreen)),
      )!;
      expect(find.text(l10n.anime_feed_featured), findsOneWidget);
      expect(find.text(l10n.anime_feed_top10), findsOneWidget);
      // Slivers below the fold are not built yet, so only the first screenful
      // can be asserted; the point is that these are real headings, not bars.
      expect(find.byType(AppSectionHeader), findsAtLeastNWidgets(2));
    });

    testWidgets('placeholders outside a scope keep their own shimmer', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          const Scaffold(body: SizedBox(height: 40, child: AppShimmerBlock())),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(Shimmer), findsOneWidget);
    });

    testWidgets('a scope collapses the nested placeholders to static blocks', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          const Scaffold(
            body: AppShimmerScope(
              child: Column(
                children: [
                  SizedBox(height: 20, child: AppShimmerBlock()),
                  SizedBox(height: 20, child: AppShimmerBlock(radius: 6)),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(Shimmer), findsOneWidget);
      expect(find.byType(AppShimmerBlock), findsNWidgets(2));
    });

    testWidgets('the hero carousel stops cycling in the background', (
      tester,
    ) async {
      final changes = <int>[];
      await tester.pumpWidget(
        _app(
          AppCrossfadeCarousel(
            itemCount: 3,
            interval: const Duration(milliseconds: 50),
            itemBuilder: (_, _) => const ColoredBox(color: Colors.red),
            onPageChanged: changes.add,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 120));
      expect(changes, isNotEmpty);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      final settled = changes.length;
      await tester.pump(const Duration(milliseconds: 400));
      expect(changes.length, settled);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(milliseconds: 120));
      expect(changes.length, greaterThan(settled));
    });

    testWidgets('a hidden carousel does not cycle at all', (tester) async {
      final changes = <int>[];
      await tester.pumpWidget(
        _app(
          TickerMode(
            enabled: false,
            child: AppCrossfadeCarousel(
              itemCount: 3,
              interval: const Duration(milliseconds: 50),
              itemBuilder: (_, _) => const ColoredBox(color: Colors.red),
              onPageChanged: changes.add,
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(changes, isEmpty);
    });

    testWidgets('a single scope survives a rebuild without extra shimmers', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(const Scaffold(body: AppShimmerScope(child: AppShimmerBlock()))),
      );
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byType(Shimmer), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
