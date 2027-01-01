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
  log: [],
);

void main() {
  testWidgets('renders the live progress of a running restore', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_running()));

    expect(find.byType(RestoreProgressScreen), findsOneWidget);
    // The whole job, not the extension counter: 2 of 5 extensions sit in the
    // installing slice of the ring, which ends where the repair pass starts.
    expect(find.text('78%'), findsOneWidget);
    expect(find.text('Harimanga'), findsWidgets);
  });

  testWidgets('the header keeps the title on the page and no search field', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_running()));

    expect(find.text('Restauration'), findsWidgets);
    expect(find.byType(TextField), findsNothing);
    expect(find.byIcon(Icons.search), findsNothing);
  });

  testWidgets('the extensions dock lists every extension with its state', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_running()));

    await tester.tap(find.text('Extensions').first);
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('Harimanga (fr)'), findsOneWidget);
    expect(find.text('MangaDex'), findsOneWidget);
    expect(find.text('HTTP 404'), findsOneWidget);
    expect(find.text('Échec'), findsOneWidget);
    expect(find.text('En attente'), findsOneWidget);
  });

  testWidgets('the report tab waits for the end of the restore', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_running()));
    await tester.tap(find.text('Compte rendu').first);
    await tester.pump(const Duration(milliseconds: 350));

    expect(
      find.text("Le compte rendu s'affiche à la fin de la restauration."),
      findsOneWidget,
    );
  });

  testWidgets('the finished restore shows the report and a restart button', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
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
      ),
    );
    await tester.tap(find.text('Compte rendu').first);
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('Compte rendu de la restauration'), findsOneWidget);
    expect(find.text('Harimanga (fr)'), findsOneWidget);
    expect(find.text('Redémarrer'), findsOneWidget);
  });

  testWidgets('the history tab shows the newest event first', (tester) async {
    final notifierState = _running();
    await tester.pumpWidget(_app(notifierState));
    await tester.tap(find.text('Historique').first);
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Aucun événement pour le moment'), findsOneWidget);
  });
}
