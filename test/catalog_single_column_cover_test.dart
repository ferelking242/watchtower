import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/l10n/generated/app_localizations.dart';
import 'package:watchtower/modules/media/catalog_filter_sheet.dart';
import 'package:watchtower/modules/media/content_cards.dart';

/// A single-column catalogue cell is as wide as the screen. Rendering a 2:3
/// poster box there produced a cover taller than the viewport, cropped and
/// zoomed (the "Mode 1 colonne" bug). These tests pin the fixed geometry.
///
/// MissAV covers are landscape (330x248), so the box follows the source shape
/// and the image is drawn with `BoxFit.contain` — full frame, no zoom.

void main() {
  group('catalogSingleColumnAspectRatio', () {
    test('keeps a wide cell much shorter than the poster ratio', () {
      const cell = 360.0;
      final ratio = catalogSingleColumnAspectRatio(
        cellWidth: cell,
        titleBelow: false,
      );
      final height = cell / ratio;

      // A 2:3 box would be 540 px tall; the landscape box is ~240 px.
      expect(height, closeTo(cell / kLandscapeCoverAspectRatio, 0.01));
      expect(height, lessThan(cell / (2 / 3)));
      expect(ratio, greaterThan(1));
    });

    test('reserves one title line when the title sits below the cover', () {
      const cell = 360.0;
      final withTitle = catalogSingleColumnAspectRatio(
        cellWidth: cell,
        titleBelow: true,
      );
      final withoutTitle = catalogSingleColumnAspectRatio(
        cellWidth: cell,
        titleBelow: false,
      );

      final withTitleHeight = cell / withTitle;
      final withoutTitleHeight = cell / withoutTitle;
      expect(withTitleHeight - withoutTitleHeight, closeTo(36, 0.01));
    });

    test('never divides by zero on a degenerate cell width', () {
      final ratio = catalogSingleColumnAspectRatio(
        cellWidth: 0,
        titleBelow: false,
      );
      expect(ratio.isFinite, isTrue);
      expect(ratio, greaterThan(0));
    });
  });

  group('catalogDisplayColumns', () {
    test('an explicit single column wins over the device count', () {
      expect(
        catalogDisplayColumns(
          deviceColumns: 3,
          layout: CatalogLayout.grid,
          columns: 1,
        ),
        1,
      );
    });

    test('comfortable layout steps one column down', () {
      expect(
        catalogDisplayColumns(
          deviceColumns: 3,
          layout: CatalogLayout.comfortable,
          columns: 0,
        ),
        2,
      );
    });
  });

  group('catalogTitleBelow', () {
    test('grid draws the title on the cover, so no extra line is reserved', () {
      expect(catalogTitleBelow(CatalogLayout.grid), isFalse);
    });

    test('comfortable puts the title under the cover', () {
      expect(catalogTitleBelow(CatalogLayout.comfortable), isTrue);
    });

    test('cover-only shows no title at all', () {
      expect(catalogTitleBelow(CatalogLayout.coverOnly), isFalse);
    });
  });

  testWidgets('single-column PosterCard shows the whole cover, uncropped', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Material(
          child: Center(
            child: SizedBox(
              width: 360,
              child: PosterCard(
                item: ContentItem(
                  key: 'dldss-575',
                  title: 'DLDSS-575',
                  posterUrl: null,
                ),
                landscapeCover: true,
                onTap: _noop,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    // The cover box must be landscape, not the 2:3 poster box.
    final aspect = tester.widget<AspectRatio>(find.byType(AspectRatio).first);
    expect(aspect.aspectRatio, closeTo(kLandscapeCoverAspectRatio, 0.001));

    // The box is landscape, so the card stays shorter than the viewport.
    final size = tester.getSize(find.byType(AspectRatio).first);
    expect(size.height, lessThan(size.width));
    expect(
      size.height / size.width,
      closeTo(1 / kLandscapeCoverAspectRatio, 0.01),
    );

    // `contain` guarantees the full frame is visible (no crop / zoom).
    final image = tester.widget<ContentImage>(find.byType(ContentImage));
    expect(image.fit, BoxFit.contain);
  });

  testWidgets('multi-column PosterCard keeps the portrait cover and crop', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Material(
          child: Center(
            child: SizedBox(
              width: 120,
              child: PosterCard(
                item: ContentItem(key: 'x', title: 'X', posterUrl: null),
                onTap: _noop,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final aspect = tester.widget<AspectRatio>(find.byType(AspectRatio).first);
    expect(aspect.aspectRatio, closeTo(2 / 3, 0.001));

    final image = tester.widget<ContentImage>(find.byType(ContentImage));
    expect(image.fit, BoxFit.cover);
  });
}

void _noop() {}
