import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/modules/more/data_and_storage/providers/restore_progress.dart';

void main() {
  group('RestoreProgressState', () {
    test('fraction stays indeterminate until a total is known', () {
      const state = RestoreProgressState(phase: RestorePhase.parsing);
      expect(state.fraction, isNull);
      expect(state.isRunning, isTrue);
    });

    test('fraction reports the real write progress', () {
      const state = RestoreProgressState(
        phase: RestorePhase.applying,
        done: 250,
        total: 1000,
      );
      expect(state.fraction, 0.25);
    });

    test('fraction is clamped when a batch overshoots the total', () {
      const state = RestoreProgressState(
        phase: RestorePhase.applying,
        done: 1010,
        total: 1000,
      );
      expect(state.fraction, 1.0);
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
}
