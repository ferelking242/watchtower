import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive/hive.dart';

import 'package:watchtower/tv/remote_action.dart';

/// Controller layouts that ship with the app.
///
/// Every profile is a complete map on its own: switching profile never leaves
/// an action unreachable. User edits are stored as per-profile overrides on top
/// of the defaults, so a later release can still improve the defaults without
/// throwing away what the user changed.
enum RemoteProfile { tvRemote, ps3, ps4, ps5, keyboard }

extension RemoteProfileInfo on RemoteProfile {
  String get storageKey => switch (this) {
    RemoteProfile.tvRemote => 'tv_remote',
    RemoteProfile.ps3 => 'ps3',
    RemoteProfile.ps4 => 'ps4',
    RemoteProfile.ps5 => 'ps5',
    RemoteProfile.keyboard => 'keyboard',
  };

  String labelFor(String languageCode) {
    final fr = languageCode == 'fr';
    return switch (this) {
      RemoteProfile.tvRemote => fr ? 'Télécommande TV' : 'TV remote',
      RemoteProfile.ps3 => 'PlayStation 3',
      RemoteProfile.ps4 => 'PlayStation 4',
      RemoteProfile.ps5 => 'PlayStation 5',
      RemoteProfile.keyboard => fr ? 'Clavier' : 'Keyboard',
    };
  }

  String hintFor(String languageCode) {
    final fr = languageCode == 'fr';
    return switch (this) {
      RemoteProfile.tvRemote =>
        fr ? 'D-pad, OK, retour et touches média' : 'D-pad, OK, back and media keys',
      RemoteProfile.ps3 =>
        fr ? 'Croix, rond, carré, triangle, L1/R1' : 'Cross, circle, square, triangle, L1/R1',
      RemoteProfile.ps4 =>
        fr ? 'Croix, rond, carré, triangle, L1/R1, L2/R2' : 'Cross, circle, square, triangle, L1/R1, L2/R2',
      RemoteProfile.ps5 =>
        fr ? 'Croix, rond, carré, triangle, gâchettes' : 'Cross, circle, square, triangle, triggers',
      RemoteProfile.keyboard =>
        fr ? 'Flèches, Entrée, Échap, Espace' : 'Arrows, Enter, Escape, Space',
    };
  }
}

final Map<RemoteProfile, Map<LogicalKeyboardKey, RemoteAction>>
kDefaultRemoteBindings = {
  RemoteProfile.tvRemote: {
    LogicalKeyboardKey.arrowUp: RemoteAction.focusUp,
    LogicalKeyboardKey.arrowDown: RemoteAction.focusDown,
    LogicalKeyboardKey.arrowLeft: RemoteAction.focusLeft,
    LogicalKeyboardKey.arrowRight: RemoteAction.focusRight,
    LogicalKeyboardKey.select: RemoteAction.activate,
    LogicalKeyboardKey.enter: RemoteAction.activate,
    LogicalKeyboardKey.goBack: RemoteAction.back,
    LogicalKeyboardKey.browserBack: RemoteAction.back,
    LogicalKeyboardKey.escape: RemoteAction.back,
    LogicalKeyboardKey.contextMenu: RemoteAction.menu,
    LogicalKeyboardKey.tvContentsMenu: RemoteAction.menu,
    LogicalKeyboardKey.browserSearch: RemoteAction.search,
    LogicalKeyboardKey.tv: RemoteAction.home,
    LogicalKeyboardKey.mediaPlayPause: RemoteAction.playPause,
    LogicalKeyboardKey.mediaPlay: RemoteAction.play,
    LogicalKeyboardKey.mediaPause: RemoteAction.pause,
    LogicalKeyboardKey.mediaStop: RemoteAction.stop,
    LogicalKeyboardKey.mediaFastForward: RemoteAction.seekForward,
    LogicalKeyboardKey.mediaRewind: RemoteAction.seekBackward,
    LogicalKeyboardKey.mediaTrackNext: RemoteAction.nextItem,
    LogicalKeyboardKey.mediaTrackPrevious: RemoteAction.previousItem,
    LogicalKeyboardKey.audioVolumeUp: RemoteAction.volumeUp,
    LogicalKeyboardKey.audioVolumeDown: RemoteAction.volumeDown,
    LogicalKeyboardKey.audioVolumeMute: RemoteAction.mute,
    LogicalKeyboardKey.channelUp: RemoteAction.pageUp,
    LogicalKeyboardKey.channelDown: RemoteAction.pageDown,
    LogicalKeyboardKey.info: RemoteAction.stats,
    LogicalKeyboardKey.guide: RemoteAction.stats,
    LogicalKeyboardKey.subtitle: RemoteAction.subtitles,
    LogicalKeyboardKey.lang1: RemoteAction.audioTrack,
    LogicalKeyboardKey.settings: RemoteAction.settings,
    LogicalKeyboardKey.f1: RemoteAction.sectionPrevious,
    LogicalKeyboardKey.f2: RemoteAction.sectionNext,
    LogicalKeyboardKey.zoomIn: RemoteAction.zoomIn,
    LogicalKeyboardKey.zoomOut: RemoteAction.zoomOut,
  },
  RemoteProfile.ps3: {
    LogicalKeyboardKey.arrowUp: RemoteAction.focusUp,
    LogicalKeyboardKey.arrowDown: RemoteAction.focusDown,
    LogicalKeyboardKey.arrowLeft: RemoteAction.focusLeft,
    LogicalKeyboardKey.arrowRight: RemoteAction.focusRight,
    LogicalKeyboardKey.gameButtonA: RemoteAction.activate,
    LogicalKeyboardKey.gameButtonB: RemoteAction.back,
    LogicalKeyboardKey.gameButtonX: RemoteAction.toggleLayout,
    LogicalKeyboardKey.gameButtonY: RemoteAction.menu,
    LogicalKeyboardKey.gameButtonLeft1: RemoteAction.sectionPrevious,
    LogicalKeyboardKey.gameButtonRight1: RemoteAction.sectionNext,
    LogicalKeyboardKey.gameButtonLeft2: RemoteAction.seekBackwardLong,
    LogicalKeyboardKey.gameButtonRight2: RemoteAction.seekForwardLong,
    LogicalKeyboardKey.gameButtonStart: RemoteAction.playPause,
    LogicalKeyboardKey.gameButtonSelect: RemoteAction.search,
    LogicalKeyboardKey.gameButtonThumbLeft: RemoteAction.favourite,
    LogicalKeyboardKey.gameButtonThumbRight: RemoteAction.stats,
  },
  RemoteProfile.ps4: {
    LogicalKeyboardKey.arrowUp: RemoteAction.focusUp,
    LogicalKeyboardKey.arrowDown: RemoteAction.focusDown,
    LogicalKeyboardKey.arrowLeft: RemoteAction.focusLeft,
    LogicalKeyboardKey.arrowRight: RemoteAction.focusRight,
    LogicalKeyboardKey.gameButtonA: RemoteAction.activate,
    LogicalKeyboardKey.gameButtonB: RemoteAction.back,
    LogicalKeyboardKey.gameButtonX: RemoteAction.toggleLayout,
    LogicalKeyboardKey.gameButtonY: RemoteAction.menu,
    LogicalKeyboardKey.gameButtonLeft1: RemoteAction.sectionPrevious,
    LogicalKeyboardKey.gameButtonRight1: RemoteAction.sectionNext,
    LogicalKeyboardKey.gameButtonLeft2: RemoteAction.seekBackward,
    LogicalKeyboardKey.gameButtonRight2: RemoteAction.seekForward,
    LogicalKeyboardKey.gameButtonStart: RemoteAction.playPause,
    LogicalKeyboardKey.gameButtonSelect: RemoteAction.search,
    LogicalKeyboardKey.gameButtonThumbLeft: RemoteAction.mute,
    LogicalKeyboardKey.gameButtonThumbRight: RemoteAction.subtitles,
    LogicalKeyboardKey.gameButtonMode: RemoteAction.home,
  },
  RemoteProfile.ps5: {
    LogicalKeyboardKey.arrowUp: RemoteAction.focusUp,
    LogicalKeyboardKey.arrowDown: RemoteAction.focusDown,
    LogicalKeyboardKey.arrowLeft: RemoteAction.focusLeft,
    LogicalKeyboardKey.arrowRight: RemoteAction.focusRight,
    LogicalKeyboardKey.gameButtonA: RemoteAction.activate,
    LogicalKeyboardKey.gameButtonB: RemoteAction.back,
    LogicalKeyboardKey.gameButtonX: RemoteAction.toggleLayout,
    LogicalKeyboardKey.gameButtonY: RemoteAction.menu,
    LogicalKeyboardKey.gameButtonLeft1: RemoteAction.sectionPrevious,
    LogicalKeyboardKey.gameButtonRight1: RemoteAction.sectionNext,
    LogicalKeyboardKey.gameButtonLeft2: RemoteAction.seekBackward,
    LogicalKeyboardKey.gameButtonRight2: RemoteAction.seekForward,
    LogicalKeyboardKey.gameButtonStart: RemoteAction.playPause,
    LogicalKeyboardKey.gameButtonSelect: RemoteAction.search,
    LogicalKeyboardKey.gameButtonThumbLeft: RemoteAction.mute,
    LogicalKeyboardKey.gameButtonThumbRight: RemoteAction.subtitles,
    LogicalKeyboardKey.gameButtonMode: RemoteAction.home,
    LogicalKeyboardKey.gameButtonC: RemoteAction.favourite,
    LogicalKeyboardKey.gameButtonZ: RemoteAction.stats,
  },
  RemoteProfile.keyboard: {
    LogicalKeyboardKey.arrowUp: RemoteAction.focusUp,
    LogicalKeyboardKey.arrowDown: RemoteAction.focusDown,
    LogicalKeyboardKey.arrowLeft: RemoteAction.focusLeft,
    LogicalKeyboardKey.arrowRight: RemoteAction.focusRight,
    LogicalKeyboardKey.enter: RemoteAction.activate,
    LogicalKeyboardKey.space: RemoteAction.playPause,
    LogicalKeyboardKey.escape: RemoteAction.back,
    LogicalKeyboardKey.keyF: RemoteAction.fullscreen,
    LogicalKeyboardKey.keyM: RemoteAction.mute,
    LogicalKeyboardKey.keyS: RemoteAction.subtitles,
    LogicalKeyboardKey.keyR: RemoteAction.refresh,
  },
};

/// Per-profile overrides: action → key, plus explicit unbinds.
///
/// A profile is stored as `{actionName: keyId}`; a null key id means the user
/// deliberately cleared the binding (it must not fall back to the default).
@immutable
class RemoteBindings {
  const RemoteBindings({
    required this.profile,
    required this.overrides,
    required this.cleared,
  });

  const RemoteBindings.initial(this.profile)
    : overrides = const {},
      cleared = const {};

  final RemoteProfile profile;
  final Map<RemoteAction, LogicalKeyboardKey> overrides;
  final Set<RemoteAction> cleared;

  /// Defaults for the active profile, with the user's edits applied.
  Map<LogicalKeyboardKey, RemoteAction> get effective {
    final result = <LogicalKeyboardKey, RemoteAction>{
      ...kDefaultRemoteBindings[profile]!,
    };
    // User bindings win, including over another action's default key.
    for (final entry in overrides.entries) {
      result.removeWhere((_, action) => action == entry.key);
      result.remove(entry.value);
      result[entry.value] = entry.key;
    }
    for (final action in cleared) {
      result.removeWhere((_, bound) => bound == action);
    }
    return result;
  }

  RemoteAction? actionFor(LogicalKeyboardKey key) => effective[key];

  /// Every key currently producing [action], default included.
  List<LogicalKeyboardKey> keysFor(RemoteAction action) => [
    for (final entry in effective.entries)
      if (entry.value == action) entry.key,
  ];

  /// Binds [key] to [action], dropping the key from whatever action held it.
  RemoteBindings bind(RemoteAction action, LogicalKeyboardKey key) {
    final next = Map<RemoteAction, LogicalKeyboardKey>.from(overrides);
    next[action] = key;
    final nextCleared = Set<RemoteAction>.from(cleared)..remove(action);
    return RemoteBindings(
      profile: profile,
      overrides: next,
      cleared: nextCleared,
    );
  }

  /// Removes every key for [action] without re-adding the default.
  RemoteBindings unbind(RemoteAction action) => RemoteBindings(
    profile: profile,
    overrides: Map<RemoteAction, LogicalKeyboardKey>.from(overrides)
      ..remove(action),
    cleared: {...cleared, action},
  );

  /// Back to the shipped defaults for this profile.
  RemoteBindings resetProfile() =>
      RemoteBindings(profile: profile, overrides: const {}, cleared: const {});

  /// Drops the user's edit for one action, so the shipped default applies
  /// again (which may leave it unbound if the default has no key).
  RemoteBindings resetAction(RemoteAction action) => RemoteBindings(
    profile: profile,
    overrides: Map<RemoteAction, LogicalKeyboardKey>.from(overrides)
      ..remove(action),
    cleared: Set<RemoteAction>.from(cleared)..remove(action),
  );

  bool get isDefault => overrides.isEmpty && cleared.isEmpty;

  Map<String, Object?> toJson() => {
    'profile': profile.storageKey,
    'overrides': {
      for (final entry in overrides.entries)
        entry.key.name: entry.value.keyId,
    },
    'cleared': [for (final action in cleared) action.name],
  };

  static RemoteBindings fromJson(Map<String, Object?> json) {
    final profile = RemoteProfile.values.firstWhere(
      (candidate) => candidate.storageKey == json['profile'],
      orElse: () => RemoteProfile.tvRemote,
    );
    final overrides = <RemoteAction, LogicalKeyboardKey>{};
    final rawOverrides = json['overrides'];
    if (rawOverrides is Map) {
      for (final entry in rawOverrides.entries) {
        final action = _actionNamed(entry.key);
        final keyId = entry.value;
        if (action == null || keyId is! int) continue;
        overrides[action] = LogicalKeyboardKey(keyId);
      }
    }
    final cleared = <RemoteAction>{};
    final rawCleared = json['cleared'];
    if (rawCleared is List) {
      for (final name in rawCleared) {
        final action = _actionNamed(name);
        if (action != null) cleared.add(action);
      }
    }
    return RemoteBindings(
      profile: profile,
      overrides: overrides,
      cleared: cleared,
    );
  }
}

RemoteAction? _actionNamed(Object? name) {
  if (name is! String) return null;
  for (final action in RemoteAction.values) {
    if (action.name == name) return action;
  }
  return null;
}

/// Durable key bindings: every profile is kept, plus which one is active.
class RemoteBindingsNotifier extends Notifier<RemoteBindings> {
  static const boxName = 'remote_controls';
  static const _key = 'state';

  Box? get _box => Hive.isBoxOpen(boxName) ? Hive.box(boxName) : null;

  Map<String, Object?> _stored() {
    final raw = _box?.get(_key);
    if (raw is! String) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return decoded.map((key, value) => MapEntry(key.toString(), value));
      }
    } catch (_) {
      // A corrupt box must never leave the remote dead: fall back to defaults.
    }
    return const {};
  }

  RemoteProfile _profileOf(Object? storageKey) => RemoteProfile.values
      .firstWhere(
        (candidate) => candidate.storageKey == storageKey,
        orElse: () => RemoteProfile.tvRemote,
      );

  RemoteBindings _bindingsOf(RemoteProfile profile, Object? raw) {
    if (raw is Map) {
      return RemoteBindings.fromJson({
        for (final entry in raw.entries)
          entry.key.toString(): entry.value,
        'profile': profile.storageKey,
      });
    }
    return RemoteBindings.initial(profile);
  }

  @override
  RemoteBindings build() {
    final stored = _stored();
    final profile = _profileOf(stored['active']);
    final profiles = stored['profiles'];
    final raw = profiles is Map ? profiles[profile.storageKey] : null;
    return _bindingsOf(profile, raw);
  }

  void _commit(RemoteBindings bindings) {
    state = bindings;
    final stored = _stored();
    final profiles = <String, Object?>{
      if (stored['profiles'] is Map)
        for (final entry in (stored['profiles'] as Map).entries)
          entry.key.toString(): entry.value,
      bindings.profile.storageKey: bindings.toJson(),
    };
    _box?.put(
      _key,
      jsonEncode({'active': bindings.profile.storageKey, 'profiles': profiles}),
    );
  }

  void selectProfile(RemoteProfile profile) {
    if (profile == state.profile) return;
    final stored = _stored();
    final profiles = stored['profiles'];
    final raw = profiles is Map ? profiles[profile.storageKey] : null;
    _commit(_bindingsOf(profile, raw));
  }

  void bind(RemoteAction action, LogicalKeyboardKey key) =>
      _commit(state.bind(action, key));

  void unbind(RemoteAction action) => _commit(state.unbind(action));

  void resetProfile() => _commit(state.resetProfile());

  void resetAction(RemoteAction action) =>
      _commit(state.resetAction(action));
}

final remoteBindingsProvider =
    NotifierProvider<RemoteBindingsNotifier, RemoteBindings>(
      RemoteBindingsNotifier.new,
    );
