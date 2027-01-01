import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/modules/more/data_and_storage/providers/restore_progress.dart';
import 'package:watchtower/modules/more/data_and_storage/providers/restore_report.dart';

void main() {
  group('RestoreProgressState', () {
    test('fraction never goes back when a phase hands over', () {
      // Reading and parsing carry no counter: the ring still names the slice
      // of the job they cover instead of an indeterminate dash.
      expect(
        const RestoreProgressState(phase: RestorePhase.reading).fraction,
        0.02,
      );
      expect(
        const RestoreProgressState(phase: RestorePhase.parsing).fraction,
        0.05,
      );
      const write = RestoreProgressState(
        phase: RestorePhase.applying,
        done: 1000,
        total: 1000,
      );
      // Installing extensions restarts its own counter at 1/N; the ring must
      // stay where the library write left it.
      const installStart = RestoreProgressState(
        phase: RestorePhase.extensions,
        done: 1,
        total: 40,
      );
      expect(installStart.fraction! >= write.fraction!, isTrue);
    });

    test('a failed job has no fraction to show', () {
      const state = RestoreProgressState(phase: RestorePhase.failed);
      expect(state.fraction, isNull);
      expect(state.isRunning, isFalse);
    });

    test('fraction reports the real write progress', () {
      const state = RestoreProgressState(
        phase: RestorePhase.applying,
        done: 250,
        total: 1000,
      );
      expect(state.fraction, closeTo(0.255, 1e-9));
    });

    test('fraction is clamped when a batch overshoots the total', () {
      const state = RestoreProgressState(
        phase: RestorePhase.applying,
        done: 1010,
        total: 1000,
      );
      expect(state.fraction, closeTo(0.72, 1e-9));
    });

    test('terminal phases stop counting as running', () {
      expect(
        const RestoreProgressState(phase: RestorePhase.finished).isRunning,
        isFalse,
      );
      expect(
        const RestoreProgressState(phase: RestorePhase.failed).isRunning,
        isFalse,
      );
      expect(
        const RestoreProgressState(phase: RestorePhase.idle).isRunning,
        isFalse,
      );
    });

    test('copyWith keeps the counters unless they are replaced', () {
      const state = RestoreProgressState(
        phase: RestorePhase.applying,
        done: 10,
        total: 40,
        detail: 'Bibliothèque',
      );
      final next = state.copyWith(phase: RestorePhase.extensions);
      expect(next.done, 10);
      expect(next.total, 40);
      expect(next.detail, 'Bibliothèque');
      expect(next.phase, RestorePhase.extensions);
    });

    test('copyWith can clear a stale detail or error', () {
      const state = RestoreProgressState(
        phase: RestorePhase.failed,
        detail: 'x',
        error: 'boom',
      );
      final next = state.copyWith(clearDetail: true, clearError: true);
      expect(next.detail, isNull);
      expect(next.error, isNull);
    });
  });

  group('RestoreProgressNotifier', () {
    test('sourceState moves one extension and leaves the others', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(restoreProgressProvider.notifier);
      notifier.setSources(const [
        RestoreSourceProgress(name: 'Harimanga', mangaCount: 20),
        RestoreSourceProgress(name: 'MangaDex', mangaCount: 12),
      ]);

      notifier.sourceState('harimanga', RestoreSourceState.installed);

      final state = container.read(restoreProgressProvider);
      expect(state.sources.first.state, RestoreSourceState.installed);
      expect(state.sources.last.state, RestoreSourceState.pending);
      expect(state.installedSourceCount, 1);
    });

    test('sourceState ignores an extension the backup never named', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(restoreProgressProvider.notifier);
      notifier.setSources(const [RestoreSourceProgress(name: 'MangaDex')]);

      notifier.sourceState('Comick', RestoreSourceState.installed);

      final state = container.read(restoreProgressProvider);
      expect(state.sources, hasLength(1));
      expect(state.sources.single.state, RestoreSourceState.pending);
    });

    test('sourceState records the install error and clears it later', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(restoreProgressProvider.notifier);
      notifier.setSources(const [RestoreSourceProgress(name: 'Harimanga')]);

      notifier.sourceState(
        'Harimanga',
        RestoreSourceState.failed,
        error: 'HTTP 404',
      );
      expect(
        container.read(restoreProgressProvider).sources.single.error,
        'HTTP 404',
      );

      notifier.sourceState('Harimanga', RestoreSourceState.installed);
      expect(
        container.read(restoreProgressProvider).sources.single.error,
        isNull,
      );
    });

    test('finish rebuilds the extension rows from the report', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(restoreProgressProvider.notifier);
      notifier.setSources(const [
        RestoreSourceProgress(name: 'Harimanga', mangaCount: 20),
      ]);

      notifier.finish(
        report: const RestoreReport(
          mangaCount: 32,
          chapterCount: 900,
          historyCount: 40,
          readCount: 500,
          bookmarkedCount: 3,
          withCoverCount: 30,
          sources: [
            RestoreSourceReport(
              name: 'Harimanga',
              lang: 'fr',
              mangaCount: 20,
              chapterCount: 700,
              historyCount: 25,
              readCount: 400,
              withCoverCount: 18,
              installed: true,
            ),
            RestoreSourceReport(
              name: 'MangaDex',
              lang: 'en',
              mangaCount: 12,
              chapterCount: 200,
              historyCount: 15,
              readCount: 100,
              withCoverCount: 12,
              unresolvedCount: 12,
            ),
          ],
        ),
      );

      final state = container.read(restoreProgressProvider);
      expect(state.isFinished, isTrue);
      expect(state.sources, hasLength(2));
      expect(state.sources.first.state, RestoreSourceState.installed);
      expect(state.sources.last.state, RestoreSourceState.unavailable);
      expect(state.sources.last.unresolvedCount, 12);
      expect(state.installedSourceCount, 1);
    });

    test('log keeps the newest entries when it overflows', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final notifier = container.read(restoreProgressProvider.notifier);

      for (var index = 0; index < 320; index++) {
        notifier.log('entry $index');
      }

      final log = container.read(restoreProgressProvider).log;
      expect(log, hasLength(300));
      expect(log.last.message, 'entry 319');
    });
  });

  group('base source name', () {
    test('strips the decorations Mihon extensions add', () {
      expect(baseSourceName('nHentai.com (unoriginal)'), 'nhentai');
      expect(baseSourceName('NHentai.xxx'), 'nhentai');
      expect(baseSourceName('NHentai.to'), 'nhentai');
      expect(baseSourceName('Mangas-Origines.fr'), 'mangasorigines');
      expect(baseSourceName('3Hentai (FR)'), '3hentai');
      expect(baseSourceName('Webtoons.com'), 'webtoons');
    });

    test('keeps distinct providers apart', () {
      expect(
        baseSourceName('MangaDex'),
        isNot(baseSourceName('Manga District')),
      );
      expect(baseSourceName('AllPornComic.io'), 'allporncomic');
      expect(baseSourceName('AllPornComics.co'), 'allporncomics');
    });
  });

  group('source name matching', () {
    test('ignores case, accents, spaces and punctuation', () {
      expect(mihonSourceNamesMatch('Harimanga', 'Hari Manga'), isTrue);
      expect(mihonSourceNamesMatch('MANGA Dex', 'manga-dex'), isTrue);
      expect(mihonSourceNamesMatch('Scan VF', 'scan_vf'), isTrue);
      expect(mihonSourceNamesMatch('Séries', 'series'), isTrue);
    });

    test('does not merge different extensions', () {
      expect(mihonSourceNamesMatch('MangaDex', 'MangaDex FR'), isFalse);
      expect(mihonSourceNamesMatch('Harimanga', 'Hari Manga Scan'), isFalse);
      expect(mihonSourceNamesMatch('', 'MangaDex'), isFalse);
    });
  });

  group('missing extension site', () {
    test('keeps the domain the Mihon source already carries', () {
      expect(
        guessExtensionSite('Mangas-Origines.fr'),
        'https://mangas-origines.fr',
      );
      expect(
        guessExtensionSite('NHentai.xxx (unoriginal)'),
        'https://nhentai.xxx',
      );
    });

    test('falls back to .com for a plain name', () {
      expect(guessExtensionSite('Harimanga'), 'https://harimanga.com');
    });

    test('returns nothing it cannot make a site out of', () {
      expect(guessExtensionSite(''), isNull);
      expect(guessExtensionSite('a'), isNull);
      expect(guessExtensionSite('(v2)'), isNull);
      expect(faviconForSite(null), isNull);
      expect(faviconForSite(''), isNull);
      expect(
        faviconForSite('https://harimanga.com'),
        'https://icons.duckduckgo.com/ip3/harimanga.com.ico',
      );
    });
  });
}
