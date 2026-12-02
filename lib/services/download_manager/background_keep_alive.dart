import 'dart:io' if (dart.library.js_interop) 'package:watchtower/utils/io_stub.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Cross-platform background keep-alive for the active download queue.
///
/// ┌─────────┬──────────────────────────────────────────────────────────────┐
/// │ Android │ Starts/stops a real Foreground Service so Android does NOT  │
/// │         │ kill the process during RAM pressure, Doze or app-standby.  │
/// │         │ The service shows a persistent "X téléchargements en cours" │
/// │         │ notification that the user can tap to return to the app.    │
/// ├─────────┼──────────────────────────────────────────────────────────────┤
/// │ iOS     │ Info.plist already declares background-fetch + processing   │
/// │         │ modes.  We additionally hold a WakeLock while the app is    │
/// │         │ in foreground so the CPU never sleeps mid-segment.          │
/// ├─────────┼──────────────────────────────────────────────────────────────┤
/// │ macOS   │ WakeLock prevents display sleep (important for long batches).│
/// │ Linux   │ WakeLock; OS does not kill processes.                        │
/// │ Windows │ WakeLock; OS does not kill processes.                        │
/// ├─────────┼──────────────────────────────────────────────────────────────┤
/// │ Web     │ No-op — downloads run in the browser tab.                   │
/// └─────────┴──────────────────────────────────────────────────────────────┘
class BackgroundKeepAlive {
  BackgroundKeepAlive._();

  static const _ch = MethodChannel('watchtower/download_service');

  /// Called when Android revokes the foreground service: the `dataSync`
  /// budget (six hours per day on Android 15) is exhausted, or the system
  /// refused the promotion. The queue keeps running, but only while the app
  /// is in the foreground, so the caller is expected to say so.
  static void Function()? onForegroundTimeout;

  static bool _timeoutHandlerInstalled = false;

  /// Listens for the native `timeout` call. Safe to call repeatedly.
  static void _installTimeoutHandler() {
    if (_timeoutHandlerInstalled || kIsWeb || !Platform.isAndroid) return;
    _timeoutHandlerInstalled = true;
    _ch.setMethodCallHandler(handleNativeCall);
  }

  /// Dispatches a call coming from the Android service. Extracted so the
  /// timeout path is reachable from a test: the channel handler is only
  /// installed on Android.
  @visibleForTesting
  static Future<void> handleNativeCall(MethodCall call) async {
    if (call.method != 'timeout') return;
    try {
      onForegroundTimeout?.call();
    } catch (_) {}
  }

  static bool _wakelockHeld = false;

  /// Whether the Android foreground service is currently running, so the
  /// queue can start it on the first active download and stop it on the last.
  static bool _serviceRunning = false;

  @visibleForTesting
  static bool get isServiceRunning => _serviceRunning;
  static DateTime? _lastNotificationUpdate;
  static int _lastNotificationProgress = -2;
  static String _lastNotificationTitle = '';
  static String _lastNotificationSubtitle = '';
  static int _lastNotificationCount = -1;
  static int _lastNotificationDownloadedBytes = -1;
  static int? _lastNotificationTotalBytes;
  static double _lastNotificationSpeedMbs = -1;
  static int? _lastNotificationEtaSeconds;
  static String _lastNotificationQuality = '';
  static String _lastNotificationCoverPath = '';

  // ── Public API ─────────────────────────────────────────────────────────────

  /// Call when the first download starts (queue becomes active).
  static Future<void> start({
    int count = 0,
    String title = 'Téléchargement en cours…',
  }) async {
    _serviceRunning = true;
    await _acquireWakelock();
    if (!kIsWeb && Platform.isAndroid) {
      _installTimeoutHandler();
      try {
        await _ch.invokeMethod<void>('start', {'count': count, 'title': title});
      } catch (_) {}
    }
  }

  /// Keeps the foreground service in sync with the queue: it runs while at
  /// least one download is active and is torn down as soon as the last one
  /// finishes.
  ///
  /// Starting it unconditionally at launch (the previous behaviour) left a
  /// permanent "Téléchargement en cours…" card in the notification shade with
  /// nothing downloading behind it.
  static Future<void> syncWithActiveDownloads(int activeCount) async {
    if (activeCount > 0) {
      if (_serviceRunning) return;
      await start(count: activeCount);
      return;
    }
    if (!_serviceRunning) return;
    await stop();
  }

  /// Update the notification text (Android) — call when active count changes.
  ///
  /// [title]    — short notification heading.
  /// [subtitle] — name of the current chapter/episode (shown below the bar).
  /// [progress] — download progress 0-100 (-1 = indeterminate).
  static Future<void> update({
    required int count,
    String title = 'Téléchargement en cours…',
    int progress = -1,
    String subtitle = '',
    int downloadedBytes = 0,
    int? totalBytes,
    double speedMbs = 0,
    int? etaSeconds,
    String quality = '',
    String? coverPath,
    bool force = false,
  }) async {
    if (!kIsWeb && Platform.isAndroid) {
      _installTimeoutHandler();
      // Normalise before comparing: a null cover must equal the empty string
      // the field starts with, or every tick would look like a change and
      // defeat the throttle below.
      final cover = coverPath ?? '';
      final now = DateTime.now();
      final progressChanged = progress != _lastNotificationProgress;
      final titleChanged = title != _lastNotificationTitle;
      final subtitleChanged = subtitle != _lastNotificationSubtitle;
      final countChanged = count != _lastNotificationCount;
      final visibleStateChanged =
          progressChanged || titleChanged || subtitleChanged || countChanged;
      final transferStatsChanged =
          downloadedBytes != _lastNotificationDownloadedBytes ||
          totalBytes != _lastNotificationTotalBytes ||
          speedMbs != _lastNotificationSpeedMbs ||
          etaSeconds != _lastNotificationEtaSeconds ||
          quality != _lastNotificationQuality ||
          cover != _lastNotificationCoverPath;
      final elapsed = _lastNotificationUpdate == null
          ? const Duration(seconds: 1)
          : now.difference(_lastNotificationUpdate!);
      // Progress callbacks can arrive for every network chunk. Throttle the
      // byte/speed-only updates to a steady cadence. A changed item or percent
      // is sent immediately; transfer statistics refresh at most every 250 ms.
      if (!force &&
          !visibleStateChanged &&
          (!transferStatsChanged ||
              elapsed < const Duration(milliseconds: 250))) {
        return;
      }
      _lastNotificationUpdate = now;
      _lastNotificationProgress = progress;
      _lastNotificationTitle = title;
      _lastNotificationSubtitle = subtitle;
      _lastNotificationCount = count;
      _lastNotificationDownloadedBytes = downloadedBytes;
      _lastNotificationTotalBytes = totalBytes;
      _lastNotificationSpeedMbs = speedMbs;
      _lastNotificationEtaSeconds = etaSeconds;
      _lastNotificationQuality = quality;
      _lastNotificationCoverPath = cover;
      try {
        await _ch.invokeMethod<void>('update', {
          'count': count,
          'title': title,
          'progress': progress,
          'subtitle': subtitle,
          'downloadedBytes': downloadedBytes,
          'totalBytes': totalBytes,
          'speedMbs': speedMbs,
          'etaSeconds': etaSeconds,
          'quality': quality,
          if (cover.isNotEmpty) 'coverPath': cover,
        });
      } catch (_) {}
    }
  }

  /// Call when the queue fully drains (no more active or pending downloads).
  static Future<void> stop() async {
    _serviceRunning = false;
    await _releaseWakelock();
    _lastNotificationUpdate = null;
    _lastNotificationProgress = -2;
    _lastNotificationTitle = '';
    _lastNotificationSubtitle = '';
    _lastNotificationCount = -1;
    _lastNotificationDownloadedBytes = -1;
    _lastNotificationTotalBytes = null;
    _lastNotificationSpeedMbs = -1;
    _lastNotificationEtaSeconds = null;
    _lastNotificationQuality = '';
    _lastNotificationCoverPath = '';
    if (!kIsWeb && Platform.isAndroid) {
      try {
        await _ch.invokeMethod<void>('stop');
      } catch (_) {}
    }
  }

  // ── WakeLock helpers ───────────────────────────────────────────────────────

  static Future<void> _acquireWakelock() async {
    if (_wakelockHeld) return;
    try {
      await WakelockPlus.enable();
      _wakelockHeld = true;
    } catch (_) {}
  }

  static Future<void> _releaseWakelock() async {
    if (!_wakelockHeld) return;
    try {
      await WakelockPlus.disable();
      _wakelockHeld = false;
    } catch (_) {}
  }
}
