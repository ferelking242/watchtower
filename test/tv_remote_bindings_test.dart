import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/tv/remote_action.dart';
import 'package:watchtower/tv/remote_bindings.dart';

void main() {
  group('default profiles', () {
    test('the TV remote always has a working D-pad and OK', () {
      final remote = kDefaultRemoteBindings[RemoteProfile.tvRemote]!;
      expect(remote[LogicalKeyboardKey.arrowUp], RemoteAction.focusUp);
      expect(remote[LogicalKeyboardKey.arrowDown], RemoteAction.focusDown);
      expect(remote[LogicalKeyboardKey.arrowLeft], RemoteAction.focusLeft);
      expect(remote[LogicalKeyboardKey.arrowRight], RemoteAction.focusRight);
      expect(remote[LogicalKeyboardKey.select], RemoteAction.activate);
    });

    test('every controller profile keeps the D-pad and OK reachable', () {
      for (final profile in RemoteProfile.values) {
        final map = kDefaultRemoteBindings[profile]!;
        expect(
          map.values.toSet(),
          containsAll(<RemoteAction>[
            RemoteAction.focusUp,
            RemoteAction.focusDown,
            RemoteAction.focusLeft,
            RemoteAction.focusRight,
            RemoteAction.activate,
          ]),
          reason: '${profile.name} would leave the user unable to navigate',
        );
      }
    });

    test('gamepad face buttons follow the console convention', () {
      for (final profile in [RemoteProfile.ps3, RemoteProfile.ps4]) {
        final map = kDefaultRemoteBindings[profile]!;
        expect(map[LogicalKeyboardKey.gameButtonA], RemoteAction.activate);
        expect(map[LogicalKeyboardKey.gameButtonB], RemoteAction.back);
        expect(
          map[LogicalKeyboardKey.gameButtonStart],
          RemoteAction.playPause,
        );
      }
    });

    test('no profile binds the same key twice', () {
      for (final profile in RemoteProfile.values) {
        final keys = kDefaultRemoteBindings[profile]!.keys.toList();
        expect(keys.length, keys.toSet().length, reason: profile.name);
      }
    });
  });

  group('user edits', () {
    const initial = RemoteBindings.initial(RemoteProfile.tvRemote);

    test('a rebound action follows its new key', () {
      final bindings = initial.bind(
        RemoteAction.playPause,
        LogicalKeyboardKey.keyP,
      );
      expect(bindings.actionFor(LogicalKeyboardKey.keyP), RemoteAction.playPause);
      expect(bindings.keysFor(RemoteAction.playPause), [
        LogicalKeyboardKey.keyP,
      ]);
    });

    test('binding a key that was used elsewhere steals it', () {
      final bindings = initial.bind(
        RemoteAction.search,
        LogicalKeyboardKey.arrowUp,
      );
      expect(bindings.actionFor(LogicalKeyboardKey.arrowUp), RemoteAction.search);
      // Up is gone, every other arrow still works.
      expect(bindings.actionFor(LogicalKeyboardKey.arrowDown), RemoteAction.focusDown);
    });

    test('unbind removes the default and survives a reload', () {
      final bindings = initial.unbind(RemoteAction.subtitles);
      expect(bindings.actionFor(LogicalKeyboardKey.subtitle), isNull);

      final reloaded = RemoteBindings.fromJson(bindings.toJson());
      expect(reloaded.actionFor(LogicalKeyboardKey.subtitle), isNull);
      expect(reloaded.cleared, contains(RemoteAction.subtitles));
    });

    test('resetAction brings the shipped default back', () {
      final custom = initial
          .bind(RemoteAction.playPause, LogicalKeyboardKey.keyP)
          .resetAction(RemoteAction.playPause);
      expect(custom.actionFor(LogicalKeyboardKey.mediaPlayPause),
          RemoteAction.playPause);
      expect(custom.actionFor(LogicalKeyboardKey.keyP), isNull);
      expect(custom.isDefault, isTrue);
    });

    test('json round-trip keeps the profile, edits and clears', () {
      final bindings = initial
          .bind(RemoteAction.mute, LogicalKeyboardKey.keyQ)
          .unbind(RemoteAction.download);
      final restored = RemoteBindings.fromJson(bindings.toJson());

      expect(restored.profile, RemoteProfile.tvRemote);
      expect(restored.actionFor(LogicalKeyboardKey.keyQ), RemoteAction.mute);
      expect(restored.cleared, contains(RemoteAction.download));
    });

    test('a corrupt payload falls back instead of throwing', () {
      final restored = RemoteBindings.fromJson({
        'profile': 'nope',
        'overrides': {'notAnAction': 12, 'playPause': 'notAKeyId'},
        'cleared': ['alsoNotAnAction'],
      });
      expect(restored.profile, RemoteProfile.tvRemote);
      expect(restored.overrides, isEmpty);
      expect(restored.cleared, isEmpty);
    });
  });

  group('action catalogue', () {
    test('every action has metadata in both languages', () {
      for (final action in RemoteAction.values) {
        final info = remoteActionInfo(action);
        expect(info.label, isNotEmpty);
        expect(info.labelEn, isNotEmpty);
        expect(info.description, isNotEmpty);
        expect(info.descriptionEn, isNotEmpty);
      }
    });

    test('the catalogue covers every enum value exactly once', () {
      expect(kRemoteActions.length, RemoteAction.values.length);
      expect(
        kRemoteActions.map((info) => info.action).toSet().length,
        RemoteAction.values.length,
      );
    });

    test('every default binding points at a real action', () {
      for (final profile in RemoteProfile.values) {
        for (final action in kDefaultRemoteBindings[profile]!.values) {
          expect(RemoteAction.values, contains(action));
        }
      }
    });
  });
}
