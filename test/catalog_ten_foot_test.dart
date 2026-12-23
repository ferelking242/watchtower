import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/l10n/generated/app_localizations.dart';
import 'package:watchtower/models/catalog_entry.dart';
import 'package:watchtower/modules/browse/catalog_widgets.dart';

import 'catalog_taxonomy_test.dart' show FakeEntry;

Widget _host(Widget child) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

List<FakeEntry> _entries(int count) => [
  for (var i = 0; i < count; i++)
    FakeEntry(
      id: i,
      name: 'Extension number $i',
      itemType: 0,
      tags: const ['read', 'featured'],
      description: 'A source that serves its catalogue from a public API.',
    ),
];

Widget _card(BuildContext context, CatalogEntryView entry) => CatalogCard(
  entry: entry,
  tags: const ['read'],
  status: CatalogCardStatus.available,
  description: entry.description,
  onTap: () {},
  onInstall: () {},
);

/// A 1080p television that reports its box in dp at density 1.
void _useTelevision(WidgetTester tester) {
  tester.view.physicalSize = const Size(1920, 1080);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void _usePhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

void main() {
  group('ten-foot geometry', () {
    testWidgets('a 1080p set gets bigger cards than a phone', (tester) async {
      _useTelevision(tester);
      await tester.pumpWidget(
        _host(CatalogShelfGrid(entries: _entries(8), cardBuilder: _card)),
      );

      final grid = tester.widget<GridView>(find.byType(GridView));
      final delegate =
          grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
      // Two rows of tiles tall enough to read from a sofa.
      expect(delegate.crossAxisCount, 2);
      expect(
        delegate.mainAxisExtent,
        greaterThan(CatalogCardMetrics.maxCardWidth),
      );
      expect(
        tester.getSize(find.byType(CatalogShelfGrid)).height,
        CatalogCardMetrics.shelfHeightOf(tester.element(find.byType(GridView))),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('the type inside the tiles grows with the screen', (
      tester,
    ) async {
      _useTelevision(tester);
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 440,
            height: 304,
            child: Builder(builder: (context) => _card(context, _entries(1).first)),
          ),
        ),
      );

      final name = tester.widget<Text>(find.text('Extension number 0'));
      final context = tester.element(find.text('Extension number 0'));
      final scaled = MediaQuery.textScalerOf(
        context,
      ).scale(name.style!.fontSize!);
      expect(scaled, greaterThan(name.style!.fontSize!));
    });

    testWidgets('a phone keeps the phone card and type size', (tester) async {
      _usePhone(tester);
      await tester.pumpWidget(
        _host(CatalogShelfGrid(entries: _entries(8), cardBuilder: _card)),
      );

      final grid = tester.widget<GridView>(find.byType(GridView));
      final delegate =
          grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
      expect(
        delegate.mainAxisExtent,
        lessThanOrEqualTo(CatalogCardMetrics.maxCardWidth),
      );
      final context = tester.element(find.byType(GridView));
      expect(MediaQuery.textScalerOf(context).scale(10), 10);
    });

    testWidgets('the catalogue grid shows wide columns, not postage stamps', (
      tester,
    ) async {
      _useTelevision(tester);
      final context = tester.element(
        await tester.pumpWidget(_host(const SizedBox())).then(
          (_) => find.byType(MaterialApp),
        ),
      );
      expect(CatalogCardMetrics.columnsFor(context, 1920), lessThanOrEqualTo(4));
      expect(CatalogCardMetrics.columnsFor(context, 1920), greaterThanOrEqualTo(2));
      expect(CatalogCardMetrics.columnsFor(context, 390), 2);
    });
  });

  group('CatalogSpotlightBlock', () {
    testWidgets('breaks the rail on a wide screen', (tester) async {
      _useTelevision(tester);
      final entries = _entries(7);
      var tapped = false;
      await tester.pumpWidget(
        _host(
          CatalogSpotlightBlock(
            leader: entries.first,
            rest: entries.skip(1).toList(),
            cardBuilder: _card,
            description: entries.first.description,
            status: CatalogCardStatus.available,
            actionLabel: 'Install',
            onTap: () => tapped = true,
            onAction: () {},
          ),
        ),
      );

      expect(find.byType(CatalogSpotlightTile), findsOneWidget);
      expect(find.text('Extension number 0'), findsOneWidget);
      expect(find.text('Install'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Extension number 0'));
      expect(tapped, isTrue);
    });

    testWidgets('falls back to a plain rail on a phone', (tester) async {
      _usePhone(tester);
      final entries = _entries(7);
      await tester.pumpWidget(
        _host(
          CatalogSpotlightBlock(
            leader: entries.first,
            rest: entries.skip(1).toList(),
            cardBuilder: _card,
            status: CatalogCardStatus.available,
            actionLabel: 'Install',
            onTap: () {},
            onAction: () {},
          ),
        ),
      );

      expect(find.byType(CatalogSpotlightTile), findsNothing);
      expect(find.byType(CatalogShelfGrid), findsOneWidget);
    });

    testWidgets('a leader alone still renders a rail', (tester) async {
      _useTelevision(tester);
      await tester.pumpWidget(
        _host(
          CatalogSpotlightBlock(
            leader: _entries(1).first,
            rest: const [],
            cardBuilder: _card,
            status: CatalogCardStatus.available,
            actionLabel: 'Install',
            onTap: () {},
            onAction: () {},
          ),
        ),
      );

      expect(find.byType(CatalogSpotlightTile), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('idle animation', () {
    testWidgets('tags do not drift on a television', (tester) async {
      _useTelevision(tester);
      final entry = FakeEntry(
        id: 1,
        name: 'A source with a very long list of tags',
        tags: const ['read', 'manhwa', 'romance', 'action'],
      );
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 440,
            height: 304,
            child: CatalogCard(
              entry: entry,
              tags: entry.tags,
              status: CatalogCardStatus.available,
              onTap: () {},
              onInstall: () {},
            ),
          ),
        ),
      );

      final strip = tester.widget<SingleChildScrollView>(
        find.descendant(
          of: find.byType(CatalogCard),
          matching: find.byType(SingleChildScrollView),
        ),
      );
      final before = strip.controller!.offset;
      await tester.pump(const Duration(seconds: 3));
      // A looping ticker per card is what made the page drop frames: on a
      // television the strip stays where it is.
      expect(strip.controller!.offset, before);
    });
  });
}
