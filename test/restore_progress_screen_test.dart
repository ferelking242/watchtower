import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/l10n/generated/app_localizations.dart';
import 'package:watchtower/modules/more/data_and_storage/providers/restore_progress.dart';
import 'package:watchtower/modules/more/data_and_storage/providers/restore_report.dart';
import 'package:watchtower/modules/more/data_and_storage/restore_progress_screen.dart';

/// Keeps the page on a fixed state: the screen only reads it.
class _FixedProgress extends RestoreProgressNotifier {
  _FixedProgress(this._initial);

  final RestoreProgressState _initial;

  @override
  RestoreProgressState build() => _initial;
}

Widget _app(RestoreProgressState state) {
  return ProviderScope(
    overrides: [
      restoreProgressProvider.overrideWith(() => _FixedProgress(state)),
    ],
    child: MaterialApp(
      locale: const Locale('fr'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const RestoreProgressScreen(),
    ),
  );
}

/// The page is one scroll; a tall window keeps every section mounted so the
/// finders see what the user would after scrolling.
Future<void> _pump(WidgetTester tester, RestoreProgressState state) async {
  tester.view.physicalSize = const Size(1000, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(_app(state));
  await tester.pump();
}

RestoreProgressState _running() => const RestoreProgressState(
  phase: RestorePhase.extensions,
  done: 2,
  total: 5,
  detail: 'Harimanga',
  sources: [
    RestoreSourceProgress(
      name: 'Harimanga',
      lang: 'fr',
      mangaCount: 20,
      chapterCount: 340,
      historyCount: 18,
      readCount: 120,
      state: RestoreSourceState.installing,
    ),
    RestoreSourceProgress(
      name: 'MangaDex',
      mangaCount: 12,
      chapterCount: 210,
      historyCount: 9,
      readCount: 80,
      state: RestoreSourceState.failed,
      error: 'HTTP 404',
    ),
    RestoreSourceProgress(
      name: 'Comick',
      mangaCount: 4,
      state: RestoreSourceState.pending,
    ),
  ],
  missing: [
    RestoreMissingExtension(
      name: 'MangaDex',
      lang: 'en',
      catalogueId: 2000000002,
      siteUrl: 'https://mangadex.org',
    ),
    RestoreMissingExtension(
      name: 'Comick',
      lang: 'en',
      siteUrl: 'https://comick.com',
    ),
  ],
  log: [],
);

void main() {
  testWidgets('renders the live progress of a running restore', (
    tester,
  ) async {
    await _pump(tester, _running());

    expect(find.byType(RestoreProgressScreen), findsOneWidget);
    // The whole job, not the extension counter: 2 of 5 extensions sit in the
    // installing slice of the ring, which ends where the repair pass starts.
    expect(find.text('78%'), findsOneWidget);
    expect(find.text('Harimanga'), findsWidgets);
  });

  testWidgets('the header keeps the title on the page and no search field', (
    tester,
  ) async {
    await _pump(tester, _running());

    expect(find.text('Restauration'), findsWidgets);
    expect(find.byType(TextField), findsNothing);
    expect(find.byIcon(Icons.search), findsNothing);
  });

  testWidgets('every extension of the backup sits on the page, no tabs', (
    tester,
  ) async {
    await _pump(tester, _running());

    expect(find.text('Harimanga (fr)'), findsOneWidget);
    expect(find.text('MangaDex'), findsOneWidget);
    expect(find.text('HTTP 404'), findsOneWidget);
    expect(find.text('Échec'), findsOneWidget);
    expect(find.text('En attente'), findsOneWidget);
    // The dock is gone: the tabs were removed with it.
    expect(find.text('Progression'), findsNothing);
    expect(find.text('Compte rendu'), findsNothing);
  });

  testWidgets('a missing extension offers its site and an install', (
    tester,
  ) async {
    await _pump(tester, _running());

    expect(find.text('mangadex.org'), findsOneWidget);
    expect(find.text('Installer'), findsOneWidget);
    // Comick has no catalogue entry: it can only be requested.
    expect(find.text('comick.com'), findsOneWidget);
    expect(find.text('Soumettre'), findsOneWidget);
  });

  testWidgets('the journal is one row of the page, not a tab', (
    tester,
  ) async {
    await _pump(tester, _running());

    // The report metric and the journal row share the label; the point is that
    // the log is reachable without a tab.
    expect(find.text('Historique'), findsWidgets);
    expect(find.text('Progression'), findsNothing);
  });

  testWidgets('the finished restore shows the report and a restart button', (
    tester,
  ) async {
    await _pump(
      tester,
      const RestoreProgressState(
        phase: RestorePhase.finished,
        done: 5,
        total: 5,
        report: RestoreReport(
          mangaCount: 20,
          chapterCount: 340,
          historyCount: 18,
          readCount: 120,
          bookmarkedCount: 2,
          withCoverCount: 20,
          sources: [
            RestoreSourceReport(
              name: 'Harimanga',
              lang: 'fr',
              mangaCount: 20,
              chapterCount: 340,
              historyCount: 18,
              readCount: 120,
              withCoverCount: 20,
              installed: true,
            ),
          ],
        ),
      ),
    );

    // At 100% the progress view is gone: the page is the report.
    expect(find.text('78%'), findsNothing);
    expect(find.text('Restauration terminée'), findsWidgets);
    expect(find.text('Harimanga (fr)'), findsOneWidget);
    expect(find.text('Redémarrer'), findsOneWidget);
  });
}
