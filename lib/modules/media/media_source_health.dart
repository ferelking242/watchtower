import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// What the player learned about each extension.
///
/// CloudStream demotes sources that errored, Kazumi keeps a validity set; here
/// the record survives restarts, so a catalogue that failed yesterday is
/// scanned last today and the one that just worked opens instantly.
class MediaSourceHealth {
  MediaSourceHealth._();

  static final MediaSourceHealth instance = MediaSourceHealth._();

  static const _prefsKey = 'media_stream_source_health';

  /// Enough history to tell a bad day from a broken extension; older outcomes
  /// are forgotten so a fixed catalogue gets a clean slate.
  static const _window = 8;

  final Map<String, List<bool>> _outcomes = {};
  Future<void>? _loading;

  Future<void> ensureLoaded() => _loading ??= _load();

  static String keyOf(int? sourceId, String? sourceName) =>
      '${sourceId ?? -1}:${(sourceName ?? '').trim().toLowerCase()}';

  /// Number of consecutive clean plays. Used to sort sources before a scan.
  int trust(String key) {
    final outcomes = _outcomes[key];
    if (outcomes == null || outcomes.isEmpty) return 0;
    var failures = 0;
    for (final ok in outcomes.reversed) {
      if (ok) break;
      failures++;
    }
    return -failures;
  }

  Future<void> recordSuccess(String key) => _record(key, true);

  Future<void> recordFailure(String key) => _record(key, false);

  Future<void> _record(String key, bool ok) async {
    final outcomes = _outcomes.putIfAbsent(key, () => <bool>[]);
    outcomes.add(ok);
    if (outcomes.length > _window) outcomes.removeAt(0);
    await _persist();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      decoded.forEach((key, value) {
        if (key is! String || value is! List) return;
        _outcomes[key] = value.whereType<bool>().toList();
      });
    } catch (_) {
      // A corrupt record is not worth a failed playback: start from scratch.
    }
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, jsonEncode(_outcomes));
    } catch (_) {
      // Same: losing the ranking only costs a little time next run.
    }
  }
}
