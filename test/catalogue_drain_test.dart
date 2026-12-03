import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/eval/model/m_manga.dart';
import 'package:watchtower/l10n/generated/app_localizations.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/models/source.dart';
import 'package:watchtower/modules/media/widgets/catalog_bulk_download_sheet.dart';

MManga _video(String link) => MManga(name: link, link: link);

/// Loader that replays canned pages and records how many were requested.
CataloguePageLoader _loader(
  List<({List<MManga> items, bool hasMore})> pages, {
  void Function(int calls)? onCall,
}) {
  var calls = 0;
  return () async {
    final index = calls < pages.length ? calls : pages.length - 1;
    calls++;
    onCall?.call(calls);
    return pages[index];
  };
}

void main() {
  group('isBulkDownloadTarget', () {
    test('keeps entries that carry a video link', () {
      expect(isBulkDownloadTarget(_video('https://x.test/video/1')), isTrue);
    });

    test('drops entries without a link', () {
      expect(isBulkDownloadTarget(MManga(name: 'No link')), isFalse);
      expect(isBulkDownloadTarget(_video('   ')), isFalse);
    });

    test('drops collection rows, which open a sub-list instead', () {
      expect(
        isBulkDownloadTarget(
          MManga(name: 'Studio', link: 'https://x.test/video?o=playlist-1'),
        ),
        isFalse,
      );
      expect(
        isBulkDownloadTarget(
          MManga(
            name: 'Studio',
            link: 'https://x.test/studio',
            collectionId: 'studio_1',
          ),
        ),
        isFalse,
      );
    });
  });

  group('CatalogueDrain', () {
    test('collects every page until the catalogue reports its end', () async {
      final drain = CatalogueDrain(
        loadMore: _loader([
          (items: [_video('https://x.test/1')], hasMore: true),
          (items: [_video('https://x.test/2')], hasMore: true),
          (items: [_video('https://x.test/3')], hasMore: false),
        ]),
      );

      await drain.run();

      expect(drain.items.map((item) => item.link), [
        'https://x.test/1',
        'https://x.test/2',
        'https://x.test/3',
      ]);
      expect(drain.pages, 3);
    });

    test('hands each new batch to onPage with the page number', () async {
      final batches = <int>[];
      final drain = CatalogueDrain(
        loadMore: _loader([
          (items: [_video('https://x.test/1')], hasMore: true),
          (items: [_video('https://x.test/2')], hasMore: false),
        ]),
        onPage: (fresh, pages) => batches.add(pages),
      );

      await drain.run();

      expect(batches, [1, 2]);
    });

    test('marks itself finished once the catalogue ends', () async {
      final drain = CatalogueDrain(
        loadMore: _loader([
          (items: [_video('https://x.test/1')], hasMore: false),
        ]),
      );

      expect(drain.finished, isFalse);
      await drain.run();
      expect(drain.finished, isTrue);
    });

    test('routes later pages to a swapped onPage callback', () async {
      // What the sheet does when the user confirms: the drain outlives the
      // widget and its pages go to the background runner instead.
      final handed = <String?>[];
      final drain = CatalogueDrain(
        loadMore: _loader([
          (items: [_video('https://x.test/1')], hasMore: true),
          (items: [_video('https://x.test/2')], hasMore: false),
        ]),
        onPage: (fresh, pages) => handed.add('sheet'),
      );

      drain.onPage = (fresh, pages) {
        handed.addAll(fresh.map((item) => item.link));
      };
      await drain.run();

      expect(handed, ['https://x.test/1', 'https://x.test/2']);
    });

    test('ignores a card repeated across a page boundary', () async {
      final drain = CatalogueDrain(
        loadMore: _loader([
          (items: [_video('https://x.test/1')], hasMore: true),
          (
            items: [_video('https://x.test/1'), _video('https://x.test/2')],
            hasMore: false,
          ),
        ]),
      );

      await drain.run();

      expect(drain.items.map((item) => item.link), [
        'https://x.test/1',
        'https://x.test/2',
      ]);
    });

    test('stops after three consecutive empty pages', () async {
      var calls = 0;
      final drain = CatalogueDrain(
        loadMore: _loader(
          [
            (items: [_video('https://x.test/1')], hasMore: true),
            (items: const <MManga>[], hasMore: true),
          ],
          onCall: (count) => calls = count,
        ),
      );

      await drain.run();

      // One useful page, then three stalled ones.
      expect(calls, 4);
      expect(drain.items, hasLength(1));
    });

    test('stops at the requested count without fetching more pages', () async {
      var calls = 0;
      final drain = CatalogueDrain(
        limit: 2,
        loadMore: _loader(
          [
            (
              items: [_video('https://x.test/1'), _video('https://x.test/2')],
              hasMore: true,
            ),
            (items: [_video('https://x.test/3')], hasMore: true),
          ],
          onCall: (count) => calls = count,
        ),
      );

      await drain.run();

      expect(calls, 1);
      expect(drain.items.map((item) => item.link), [
        'https://x.test/1',
        'https://x.test/2',
      ]);
    });

    test('truncates the page that overshoots the requested count', () async {
      final drain = CatalogueDrain(
        limit: 2,
        loadMore: _loader([
          (
            items: [
              _video('https://x.test/1'),
              _video('https://x.test/2'),
              _video('https://x.test/3'),
            ],
            hasMore: true,
          ),
        ]),
      );

      await drain.run();

      expect(drain.items, hasLength(2));
    });

    test('leaves the rows alone when the sheet is closed', () async {
      late CatalogueDrain drain;
      drain = CatalogueDrain(
        loadMore: () async {
          drain.stop();
          return (items: [_video('https://x.test/1')], hasMore: true);
        },
      );

      await drain.run();

      expect(drain.stopped, isTrue);
      expect(drain.items, isEmpty);
    });

    test('skips rows that cannot be queued', () async {
      final drain = CatalogueDrain(
        loadMore: _loader([
          (
            items: [
              _video('https://x.test/1'),
              MManga(name: 'No link'),
              MManga(
                name: 'Studio',
                link: 'https://x.test/studio',
                collectionId: 'studio_1',
              ),
            ],
            hasMore: false,
          ),
        ]),
      );

      await drain.run();

      expect(drain.items.map((item) => item.link), ['https://x.test/1']);
    });
  });

  group('showCatalogBulkDownloadSheet', () {
    testWidgets('opens on the tap, without waiting for the drain', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final loaded = [_video('https://x.test/1')];
      final gate = Completer<({List<MManga> items, bool hasMore})>();
      var drainCalls = 0;

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) => TextButton(
                  onPressed: () => showCatalogBulkDownloadSheet(
                    context: context,
                    ref: ref,
                    source: Source(name: 'Test', itemType: ItemType.manga),
                    items: loaded,
                    loadMore: () {
                      drainCalls++;
                      return gate.future;
                    },
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // The box is on screen while the very first catalogue page is still
      // pending: waiting for the drain before showing it was the bug.
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(
        find.text('Loading the catalogue · 1 items'),
        findsOneWidget,
      );
      expect(drainCalls, 1);

      // The drain then feeds the open sheet.
      gate.complete((
        items: [...loaded, _video('https://x.test/2')],
        hasMore: false,
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // The drain is over, so the banner is gone and the sheet still stands.
      expect(find.textContaining('Loading the catalogue'), findsNothing);
      expect(find.byType(BottomSheet), findsOneWidget);
    });

    testWidgets('shows every name and cover before asking for any format', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      // A video source: each entry is its own episode, so a row needs no
      // `getDetail` — its name, cover and duration come from the page the
      // catalogue already fetched.
      final items = [
        MManga(
          name: 'Alpha',
          link: 'https://x.test/1',
          imageUrl: 'https://img.test/1.jpg',
          description: 'Duration: 9:50',
        ),
        MManga(
          name: 'Bravo',
          link: 'https://x.test/2',
          imageUrl: 'https://img.test/2.jpg',
          description: 'Duration: 1:02:33',
        ),
        MManga(name: 'Charlie', link: 'https://x.test/3'),
      ];

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) => TextButton(
                  onPressed: () => showCatalogBulkDownloadSheet(
                    context: context,
                    ref: ref,
                    source: Source(name: 'Test', itemType: ItemType.anime),
                    items: items,
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // The three catalogue rows are on screen at once — no skeleton, no
      // per-entry request — and the durations read straight from the page.
      expect(find.text('Alpha'), findsOneWidget);
      expect(find.text('Bravo'), findsOneWidget);
      expect(find.text('Charlie'), findsOneWidget);
      expect(find.textContaining('9 min 50'), findsOneWidget);
      expect(find.textContaining('62 min 33'), findsOneWidget);

      // Header: the Watch Tower wordmark, searchable, filterable — and no
      // close cross.
      expect(find.text('WATCH'), findsOneWidget);
      expect(find.text('TOWER'), findsOneWidget);
      expect(find.byIcon(Icons.close_rounded), findsNothing);
      expect(find.byIcon(Broken.search_normal_1), findsOneWidget);
      expect(find.byIcon(Broken.filter), findsOneWidget);
      expect(find.byIcon(Broken.more_2), findsOneWidget);
    });

    testWidgets('header shows the logo and each box its own icon', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final items = [MManga(name: 'Alpha', link: 'https://x.test/1')];

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) => TextButton(
                  onPressed: () => showCatalogBulkDownloadSheet(
                    context: context,
                    ref: ref,
                    source: Source(name: 'Test', itemType: ItemType.anime),
                    items: items,
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // The Watchtower mark sits at the left of the title.
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Image &&
              widget.image is AssetImage &&
              (widget.image as AssetImage).assetName ==
                  'assets/app_icons/icon.png',
        ),
        findsOneWidget,
      );

      // Quality, fallback, language and season each carry an icon.
      expect(find.byIcon(Broken.medal), findsOneWidget);
      expect(find.byIcon(Broken.arrow_swap_horizontal), findsOneWidget);
      expect(find.byIcon(Broken.global), findsOneWidget);
      expect(find.byIcon(Broken.calendar), findsOneWidget);
    });

    testWidgets('three-dots menu offers refresh and full screen', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final items = [MManga(name: 'Alpha', link: 'https://x.test/1')];

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) => TextButton(
                  onPressed: () => showCatalogBulkDownloadSheet(
                    context: context,
                    ref: ref,
                    source: Source(name: 'Test', itemType: ItemType.anime),
                    items: items,
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final sheetHeight = tester.getSize(find.byType(BottomSheet)).height;
      await tester.tap(find.byIcon(Broken.more_2));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Plein écran'), findsOneWidget);
      expect(find.textContaining('Rafraîchir'), findsOneWidget);

      await tester.tap(find.text('Plein écran'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // Full screen grows the box instead of leaving it at its usual height.
      expect(
        tester.getSize(find.byType(BottomSheet)).height,
        greaterThan(sheetHeight),
      );
    });

    testWidgets('search narrows the rows as the user types', (tester) async {
      tester.view.physicalSize = const Size(400, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final items = [
        MManga(name: 'Café crème', link: 'https://x.test/1'),
        MManga(name: 'Thé vert', link: 'https://x.test/2'),
      ];

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            locale: const Locale('fr'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) => TextButton(
                  onPressed: () => showCatalogBulkDownloadSheet(
                    context: context,
                    ref: ref,
                    source: Source(name: 'Test', itemType: ItemType.anime),
                    items: items,
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.byIcon(Broken.search_normal_1));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.enterText(find.byType(TextField).first, 'cafe');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Café crème'), findsOneWidget);
      expect(find.text('Thé vert'), findsNothing);
      expect(find.textContaining('1 sur 2'), findsOneWidget);
    });
  });
}
