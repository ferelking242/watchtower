import 'dart:async';
import 'dart:io'
    if (dart.library.js_interop) 'package:watchtower/utils/io_stub.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:watchtower/l10n/generated/app_localizations.dart';
import 'package:watchtower/utils/log/logger.dart';
import 'package:watchtower/services/notification_response_router.dart';

/// System-notification progress for the Library maintenance actions
/// (reindex downloads, import the download folder, purge missing downloads).
///
/// These scans walk every download record and hit the filesystem; on a large
/// library they take long enough that the user backgrounds the app. Without a
/// notification the run looked frozen — the toast fired at the start and the
/// final one was easy to miss. One notification id mirrors the whole run, with
/// a real progress bar, and ends on a summary.
class MaintenanceNotificationService {
  MaintenanceNotificationService._();
  static final MaintenanceNotificationService instance =
      MaintenanceNotificationService._();

  static const _kChannelId = 'watchtower_maintenance';
  static const _kChannelName = 'Maintenance de la bibliothèque';
  static const _kChannelDesc =
      'Progression des opérations de maintenance de la bibliothèque';
  static const _kNotifId = 9904;

  static const _kMinInterval = Duration(milliseconds: 500);

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  DateTime? _lastPost;

  /// Re-posts the ongoing notification while a maintenance run is active.
  /// `ongoing: true` normally blocks the swipe, but some OEMs still let the
  /// user dismiss it; this makes it come back within two seconds.
  Timer? _heartbeat;
  bool _active = false;
  String? _activeTitle;
  String _activeBody = '';
  (int, int)? _activeProgress;

  Future<void> _init() async {
    if (_initialized) return;
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
      _initialized = true;
      return;
    }
    try {
      const initSettings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/launcher_icon'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      );
      await _plugin.initialize(
        initSettings,
        onDidReceiveNotificationResponse: NotificationResponseRouter.handle,
      );
      if (Platform.isAndroid) {
        final android = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        await android?.createNotificationChannel(
          const AndroidNotificationChannel(
            _kChannelId,
            _kChannelName,
            description: _kChannelDesc,
            importance: Importance.low,
            playSound: false,
            enableVibration: false,
            showBadge: false,
          ),
        );
        await android?.requestNotificationsPermission();
      } else if (Platform.isIOS) {
        await _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
            ?.requestPermissions(alert: true, badge: false, sound: false);
      }
      _initialized = true;
    } catch (e) {
      AppLogger.log(
        'MaintenanceNotificationService init failed: $e',
        logLevel: LogLevel.warning,
      );
    }
  }

  bool get _supported =>
      !kIsWeb && _initialized && (Platform.isAndroid || Platform.isIOS);

  /// Starts a run: an ongoing, indeterminate progress notification.
  Future<void> start(String title, Locale locale) async {
    await _init();
    if (!_supported) return;
    _lastPost = null;
    _active = true;
    _activeTitle = title;
    _activeBody = '';
    _activeProgress = null;
    // iOS has no equivalent of Android's ongoing flag, and re-posting the
    // same id every two seconds would just alert repeatedly there.
    if (Platform.isAndroid) _startHeartbeat();
    await _post(title: title, body: '', progress: null, force: true);
  }

  /// Throttled progress update.
  ///
  /// A non-positive [total] means the scan has not counted the entries yet.
  /// Keep the bar indeterminate and show the running scan count instead of
  /// freezing on a bogus `0 / 1` while the folder walk is still running.
  Future<void> update(String title, int done, int total) async {
    await _init();
    if (!_supported || !_active) return;
    final now = DateTime.now();
    if (_lastPost != null && now.difference(_lastPost!) < _kMinInterval) return;
    _lastPost = now;
    final body = total <= 0
        ? (done > 0 ? '$done / ?' : '')
        : '$done / $total';
    final progress = total <= 0 ? null : (done, total);
    _activeTitle = title;
    _activeBody = body;
    _activeProgress = progress;
    await _post(title: title, body: body, progress: progress);
  }

  /// Finishes the run with a summary body (kept in the shade, auto-cancels on
  /// tap).
  Future<void> finish(String title, String body) async {
    _stopHeartbeat();
    _active = false;
    await _init();
    if (!_supported) return;
    try {
      await _plugin.show(
        _kNotifId,
        title,
        body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            _kChannelId,
            _kChannelName,
            channelDescription: _kChannelDesc,
            importance: Importance.low,
            priority: Priority.low,
            onlyAlertOnce: true,
            ongoing: false,
            autoCancel: true,
            playSound: false,
            enableVibration: false,
            icon: '@mipmap/launcher_icon',
          ),
        ),
      );
    } catch (e) {
      AppLogger.log(
        'MaintenanceNotificationService finish failed: $e',
        logLevel: LogLevel.debug,
      );
    }
  }

  Future<void> cancel() async {
    _stopHeartbeat();
    _active = false;
    await _init();
    if (!_supported) return;
    try {
      await _plugin.cancel(_kNotifId);
    } catch (_) {}
  }

  void _startHeartbeat() {
    _heartbeat?.cancel();
    _heartbeat = Timer.periodic(const Duration(seconds: 2), (_) {
      final title = _activeTitle;
      if (!_active || title == null) return;
      unawaited(
        _post(
          title: title,
          body: _activeBody,
          progress: _activeProgress,
          force: true,
        ),
      );
    });
  }

  void _stopHeartbeat() {
    _heartbeat?.cancel();
    _heartbeat = null;
  }

  Future<void> _post({
    required String title,
    required String body,
    required (int, int)? progress,
    bool force = false,
  }) async {
    if (!_active) return;
    try {
      final (done, total) = progress ?? (0, 0);
      await _plugin.show(
        _kNotifId,
        title,
        body.isEmpty ? null : body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            _kChannelId,
            _kChannelName,
            channelDescription: _kChannelDesc,
            importance: Importance.low,
            priority: Priority.low,
            onlyAlertOnce: true,
            showProgress: progress != null,
            indeterminate: progress == null,
            maxProgress: total > 0 ? total : 100,
            progress: done.clamp(0, total > 0 ? total : 100),
            // Ongoing + autoCancel:false blocks the swipe on Android; the
            // heartbeat above restores it if an OEM still dismisses it.
            ongoing: true,
            autoCancel: false,
            playSound: false,
            enableVibration: false,
            icon: '@mipmap/launcher_icon',
          ),
        ),
      );
    } catch (e) {
      AppLogger.log(
        'MaintenanceNotificationService post failed: $e',
        logLevel: LogLevel.debug,
      );
    }
  }
}

/// Localised title for the reindex maintenance run.
String maintenanceReindexTitle(AppLocalizations l10n) =>
    l10n.settings_reindex_downloads;

/// Localised title for the download-folder import run.
String maintenanceImportTitle(AppLocalizations l10n) =>
    l10n.settings_downloads_not_in_library;

/// Localised title for the purge run.
String maintenancePurgeTitle(AppLocalizations l10n) =>
    l10n.settings_purge_missing_downloads;
