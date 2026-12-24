import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:watchtower/services/session_restore.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SessionRestore.instance.resetForTest();
  });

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

    test('a pushed location keeps the tab under the open screen', () {
      final restore = SessionRestore.instance;
      addTearDown(restore.flush);

      restore.observeBaseLocation('/MangaLibrary', isBaseLayer: true);
      restore.noteScreen('mangaDetail', {'mangaId': 3});
      // A push on top of the tab must not be mistaken for the new base layer.
      restore.observeBaseLocation('/manga-reader/detail', isBaseLayer: false);

      expect(restore.pendingTab, '/MangaLibrary');
      expect(restore.snapshot!.kind, 'mangaDetail');
      expect(restore.snapshot!.args, {'mangaId': 3});
    });

    test('coming back to a tab drops the screen that was open', () {
      final restore = SessionRestore.instance;
      addTearDown(restore.flush);

      restore.noteScreen('mangaReader', {'chapterId': 7});
      restore.observeBaseLocation('/Library', isBaseLayer: true);

      expect(restore.snapshot!.kind, 'tab');
      expect(restore.snapshot!.restorable, isFalse);
      expect(restore.pendingTab, '/Library');
    });

    test('coerces non-string argument keys coming from JSON', () {
      final restored = SessionSnapshot.fromJson({
        'kind': 'mangaReader',
        'args': {1: 'two'},
      });

      expect(restored!.args, {'1': 'two'});
    });
  });

  group('SessionRestore', () {
    test(
      'writes the open screen and loads it back on the next launch',
      () async {
        final restore = SessionRestore.instance;
        restore.observeBaseLocation('/MangaLibrary', isBaseLayer: true);
        restore.noteScreen('extensionHome', {'sourceId': 11});
        await restore.flush();

        final raw = (await SharedPreferences.getInstance()).getString(
          'session.restore.v1',
        );
        expect(raw, isNotNull);
        expect(raw, contains('extensionHome'));

        restore.resetForTest();
        await restore.load();

        expect(restore.pendingTab, '/MangaLibrary');
        expect(restore.snapshot!.kind, 'extensionHome');
        expect(restore.snapshot!.args['sourceId'], 11);
      },
    );

    test('ignores a snapshot older than a week', () async {
      SharedPreferences.setMockInitialValues({
        'session.restore.v1': jsonEncode({
          'kind': 'mangaReader',
          'args': {'chapterId': 5},
          'tab': '/MangaLibrary',
          'at': DateTime.now()
              .subtract(const Duration(days: 30))
              .millisecondsSinceEpoch,
        }),
      });

      await SessionRestore.instance.load();

      expect(SessionRestore.instance.snapshot, isNull);
      expect(SessionRestore.instance.pendingTab, isNull);
    });

    test('keeps a snapshot written in the last few days', () async {
      SharedPreferences.setMockInitialValues({
        'session.restore.v1': jsonEncode({
          'kind': 'animePlayer',
          'args': {'episodeId': 9},
          'tab': '/AnimeLibrary',
          'at': DateTime.now()
              .subtract(const Duration(days: 2))
              .millisecondsSinceEpoch,
        }),
      });

      await SessionRestore.instance.load();

      expect(SessionRestore.instance.pendingTab, '/AnimeLibrary');
      expect(SessionRestore.instance.snapshot!.kind, 'animePlayer');
    });

    test('a disabled preference drops the stored screen and stops recording',
        () async {
      SharedPreferences.setMockInitialValues({
        'session.restore.enabled': false,
        'session.restore.v1': jsonEncode({
          'kind': 'mangaReader',
          'args': {'chapterId': 5},
          'tab': '/MangaLibrary',
          'at': DateTime.now().millisecondsSinceEpoch,
        }),
      });
      final restore = SessionRestore.instance;

      await restore.load();

      expect(restore.enabled, isFalse);
      expect(restore.pendingTab, isNull);
      expect(restore.snapshot, isNull);
      expect(
        (await SharedPreferences.getInstance()).getString('session.restore.v1'),
        isNull,
      );

      restore.observeBaseLocation('/MangaLibrary', isBaseLayer: true);
      restore.noteScreen('mangaReader', {'chapterId': 7});

      expect(restore.snapshot, isNull);
      expect(restore.pendingTab, isNull);
    });

    test('turning the option off clears the saved snapshot', () async {
      final restore = SessionRestore.instance;
      restore.observeBaseLocation('/MangaLibrary', isBaseLayer: true);
      restore.noteScreen('mangaReader', {'chapterId': 7});
      await restore.flush();

      await restore.setEnabled(false);

      expect(restore.enabled, isFalse);
      expect(restore.snapshot, isNull);
      expect(restore.pendingTab, isNull);
      expect(
        (await SharedPreferences.getInstance()).getString('session.restore.v1'),
        isNull,
      );
    });

    test('turning the option back on saves the current tab', () async {
      final restore = SessionRestore.instance;
      restore.observeBaseLocation('/AnimeLibrary', isBaseLayer: true);
      await restore.setEnabled(false);
      await restore.setEnabled(true);
      await restore.flush();

      expect(restore.enabled, isTrue);
      expect(restore.pendingTab, '/AnimeLibrary');
      expect(
        (await SharedPreferences.getInstance()).getString('session.restore.v1'),
        isNotNull,
      );
    });
  });
}
