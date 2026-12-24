import 'dart:async';
import 'dart:convert';
import 'dart:io'
    if (dart.library.js_interop) 'package:watchtower/utils/io_stub.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:watchtower/main.dart';
import 'package:watchtower/models/chapter.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/models/source.dart';
import 'package:watchtower/utils/log/logger.dart';

/// The screen the user was on, kept across a process kill.
///
/// Android (and several OEM launchers) drop a backgrounded app without
/// warning. On the way back the whole Dart VM starts again, the router falls
/// back to its first tab and the user has to walk back to where they were.
/// Screens that carry arguments the URL cannot express (`extra`) register
/// themselves here, and [SessionRestore.restore] reopens the top one once the
/// app is running again.
@immutable
class SessionSnapshot {
  const SessionSnapshot({
    required this.kind,
    this.args = const <String, Object?>{},
    this.tab = '/Library',
    this.savedAtMs = 0,
  });

  /// `tab`, `extensionHome`, `localLibrary`, `mangaDetail`, `mangaReader`,
  /// `animePlayer`.
  final String kind;
  final Map<String, Object?> args;

  /// The dock destination under the screen, restored first so Back still lands
  /// on the tab the user came from.
  final String tab;
  final int savedAtMs;

  bool get restorable => kind != 'tab';

  Map<String, Object?> toJson() => {
    'kind': kind,
    'args': args,
    'tab': tab,
    'at': savedAtMs,
  };

  static SessionSnapshot? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final kind = raw['kind'];
    if (kind is! String || kind.isEmpty) return null;
    final args = raw['args'];
    return SessionSnapshot(
      kind: kind,
      args: args is Map
          ? args.map((key, value) => MapEntry(key.toString(), value))
          : const {},
      tab: raw['tab'] is String && (raw['tab'] as String).isNotEmpty
          ? raw['tab'] as String
          : '/Library',
      savedAtMs: raw['at'] is num ? (raw['at'] as num).toInt() : 0,
    );
  }
}

/// Persists a small snapshot of the current screen (never widget state) so a
/// relaunch can reopen it. All writes are best-effort.
class SessionRestore {
  SessionRestore._();

  static final SessionRestore instance = SessionRestore._();

  static const _prefsKey = 'session.restore.v1';
  static const _enabledKey = 'session.restore.enabled';
  static const _maxAge = Duration(days: 7);
  static const _flushDelay = Duration(milliseconds: 400);
  static const _cleanRestartMarker = 'clean_restart.flag';

  SessionSnapshot? _snapshot;
  String _tab = '/Library';
  bool _enabled = true;
  Timer? _flushTimer;
  Timer? _restoreWindow;
  bool _restoring = false;

  /// Whether the next launch may reopen the screen the user left.
  bool get enabled => _enabled;

  /// Reads the stored preference. Called from `load()` before the router is
  /// built, so `pendingTab` can stay null when the feature is off.
  Future<bool> readEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _enabled = prefs.getBool(_enabledKey) ?? true;
    } catch (_) {
      _enabled = true;
    }
    return _enabled;
  }

  Future<void> setEnabled(bool value) async {
    _enabled = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_enabledKey, value);
      if (value) {
        _snapshot = SessionSnapshot(
          kind: 'tab',
          tab: _tab,
          savedAtMs: DateTime.now().millisecondsSinceEpoch,
        );
        _scheduleFlush();
      } else {
        _snapshot = null;
        await prefs.remove(_prefsKey);
      }
    } catch (error) {
      AppLogger.log(
        'Session restore: could not save the enabled preference',
        logLevel: LogLevel.debug,
        error: error,
      );
    }
  }

  /// True while a restored screen is being built. A widget error in that
  /// window means the screen itself is broken, so the next launch must not
  /// reopen it.
  bool get isRestoring => _restoring;

  /// Read once from disk in `main()` before `runApp`, so the router can start
  /// on the tab the user left instead of the first dock item.
  String? get pendingTab => _enabled ? _snapshot?.tab : null;

  SessionSnapshot? get snapshot => _snapshot;

  /// Loads the snapshot written by the previous run. A snapshot older than a
  /// week is ignored: reopening a screen from a stale session is surprising.
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _enabled = prefs.getBool(_enabledKey) ?? true;
      if (!_enabled) {
        await prefs.remove(_prefsKey);
        return;
      }
      if (!kIsWeb) {
        try {
          final support = await getApplicationSupportDirectory();
          final marker = File(p.join(support.path, _cleanRestartMarker));
          if (await marker.exists()) {
            await marker.delete();
            await prefs.remove(_prefsKey);
            return;
          }
        } catch (_) {}
      }
      final raw = prefs.getString(_prefsKey);
      if (raw == null || raw.isEmpty) return;
      final snapshot = SessionSnapshot.fromJson(jsonDecode(raw));
      if (snapshot == null) return;
      if (snapshot.savedAtMs > 0) {
        final age = DateTime.now().millisecondsSinceEpoch - snapshot.savedAtMs;
        if (age > _maxAge.inMilliseconds) return;
      }
      _snapshot = snapshot;
      _tab = snapshot.tab;
    } catch (error) {
      AppLogger.log(
        'Session restore: could not read the snapshot',
        logLevel: LogLevel.debug,
        error: error,
      );
    }
  }

  /// Called for every router event. A location that resolves without a pushed
  /// page on top becomes the tab that a restored screen is pushed over, and
  /// drops any pending screen: the user is back on a base page.
  void observeBaseLocation(String location, {required bool isBaseLayer}) {
    if (!isBaseLayer || location.isEmpty) return;
    final changed = location != _tab || _snapshot?.restorable == true;
    _tab = location;
    if (!_enabled || !changed) return;
    _snapshot = SessionSnapshot(
      kind: 'tab',
      tab: location,
      savedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    _scheduleFlush();
  }

  /// Records the screen that is now on top. [args] must stay JSON-encodable.
  void noteScreen(String kind, [Map<String, Object?> args = const {}]) {
    if (!_enabled) return;
    final snapshot = SessionSnapshot(
      kind: kind,
      args: args,
      tab: _tab,
      savedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    if (snapshot.toJson().toString() == _snapshot?.toJson().toString()) return;
    _snapshot = snapshot;
    _scheduleFlush();
  }

  /// Drops the in-memory state. Tests only: a real launch builds a fresh
  /// singleton, these tests share one.
  @visibleForTesting
  void resetForTest() {
    _flushTimer?.cancel();
    _flushTimer = null;
    _restoreWindow?.cancel();
    _restoreWindow = null;
    _restoring = false;
    _snapshot = null;
    _tab = '/Library';
    _enabled = true;
  }

  /// Forget everything: used when the screen could not be reopened anyway.
  void clear() {
    _restoreWindow?.cancel();
    _restoreWindow = null;
    _restoring = false;
    if (!_enabled) {
      _snapshot = null;
      return;
    }
    _snapshot = SessionSnapshot(
      kind: 'tab',
      tab: _tab,
      savedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    _scheduleFlush();
  }

  /// Called by the global error handlers when a restored screen throws while
  /// it is being built. Keeps the crash from being replayed on every launch.
  void noteBrokenRestoredScreen() {
    if (!_restoring) return;
    clear();
  }

  void _scheduleFlush() {
    _flushTimer?.cancel();
    _flushTimer = Timer(_flushDelay, () => unawaited(flush()));
  }

  /// Writes the pending snapshot immediately (app going to the background).
  Future<void> flush() async {
    _flushTimer?.cancel();
    _flushTimer = null;
    if (!_enabled) return;
    final snapshot = _snapshot;
    if (snapshot == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, jsonEncode(snapshot.toJson()));
    } catch (error) {
      AppLogger.log(
        'Session restore: could not write the snapshot',
        logLevel: LogLevel.debug,
        error: error,
      );
    }
  }

  /// Reopens the screen recorded by the previous run, if it can still be
  /// rebuilt. Returns the route that was pushed, or null when nothing was.
  Future<String?> restore(GoRouter router) async {
    if (!_enabled) return null;
    final snapshot = _snapshot;
    if (snapshot == null || !snapshot.restorable) return null;
    try {
      final route = await _routeFor(snapshot);
      if (route == null) return null;
      _restoring = true;
      _restoreWindow?.cancel();
      _restoreWindow = Timer(const Duration(seconds: 3), () {
        _restoring = false;
      });
      router.pushNamed(route.name, extra: route.extra);
      await WidgetsBinding.instance.endOfFrame;
      return route.name;
    } catch (error) {
      AppLogger.log(
        'Session restore: could not reopen "${snapshot.kind}"',
        logLevel: LogLevel.debug,
        error: error,
      );
      clear();
      return null;
    }
  }

  Future<_RestoredRoute?> _routeFor(SessionSnapshot snapshot) async {
    switch (snapshot.kind) {
      case 'extensionHome':
        final source = await _sourceFrom(snapshot.args);
        if (source == null) return null;
        if (source.itemType == ItemType.novel) {
          return _RestoredRoute('novelHome', (source, false));
        }
        if (source.itemType == ItemType.anime) {
          return _RestoredRoute('watchExtensionHome', source);
        }
        if (source.itemType == ItemType.short) {
          return _RestoredRoute('shortHome', source);
        }
        return _RestoredRoute('mangaHome', (source, false));
      case 'localLibrary':
        final name = snapshot.args['itemType'];
        final itemType = ItemType.values.firstWhere(
          (value) => value.name == name,
          orElse: () => ItemType.manga,
        );
        return _RestoredRoute('localWatchHome', itemType);
      case 'mangaDetail':
        final mangaId = _asId(snapshot.args['mangaId']);
        if (mangaId == null) return null;
        if (await isar.mangas.get(mangaId) == null) return null;
        return _RestoredRoute('mangaReaderDetail', mangaId);
      case 'mangaReader':
        final chapterId = _asId(snapshot.args['chapterId']);
        if (chapterId == null) return null;
        if (await isar.chapters.get(chapterId) == null) return null;
        return _RestoredRoute('mangaReaderView', chapterId);
      case 'animePlayer':
        final episodeId = _asId(snapshot.args['episodeId']);
        if (episodeId == null) return null;
        if (await isar.chapters.get(episodeId) == null) return null;
        return _RestoredRoute('animePlayerView', episodeId);
      default:
        return null;
    }
  }

  Future<Source?> _sourceFrom(Map<String, Object?> args) async {
    final id = _asId(args['sourceId']);
    if (id == null) return null;
    return isar.sources.get(id);
  }

  static int? _asId(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }
}

@immutable
class _RestoredRoute {
  const _RestoredRoute(this.name, this.extra);
  final String name;
  final Object extra;
}
