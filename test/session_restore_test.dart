import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/services/session_restore.dart';

void main() {
  group('SessionSnapshot', () {
    test('round-trips the screen, its arguments and the tab under it', () {
      const snapshot = SessionSnapshot(
        kind: 'extensionHome',
        args: {'sourceId': 42},
        tab: '/MangaLibrary',
        savedAtMs: 1795464801000,
      );

      final restored = SessionSnapshot.fromJson(snapshot.toJson());

      expect(restored, isNotNull);
      expect(restored!.kind, 'extensionHome');
      expect(restored.args['sourceId'], 42);
      expect(restored.tab, '/MangaLibrary');
      expect(restored.savedAtMs, 1795464801000);
      expect(restored.restorable, isTrue);
    });

    test('a tab snapshot only restores the tab', () {
      const snapshot = SessionSnapshot(kind: 'tab', tab: '/Library');

      expect(snapshot.restorable, isFalse);
      expect(SessionSnapshot.fromJson(snapshot.toJson())!.tab, '/Library');
    });

    test('drops a snapshot without a usable kind', () {
      expect(SessionSnapshot.fromJson(null), isNull);
      expect(SessionSnapshot.fromJson('nonsense'), isNull);
      expect(SessionSnapshot.fromJson({'args': {}}), isNull);
      expect(SessionSnapshot.fromJson({'kind': ''}), isNull);
    });

    test('falls back to the first tab when the stored tab is unusable', () {
      final restored = SessionSnapshot.fromJson({'kind': 'mangaDetail'});

      expect(restored!.tab, '/Library');
      expect(restored.args, isEmpty);
      expect(restored.savedAtMs, 0);
    });

    test('coerces non-string argument keys coming from JSON', () {
      final restored = SessionSnapshot.fromJson({
        'kind': 'mangaReader',
        'args': {1: 'two'},
      });

      expect(restored!.args, {'1': 'two'});
    });
  });
}
