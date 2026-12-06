import 'dart:async';
import 'dart:io'
    if (dart.library.js_interop) 'package:watchtower/utils/io_stub.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:go_router/go_router.dart';
import 'package:watchtower/l10n/generated/app_localizations.dart';
import 'package:watchtower/router/router.dart' show navigatorKey;
import 'package:watchtower/services/notification_response_router.dart';
import 'package:watchtower/utils/log/logger.dart';

/// System-notification mirror of a backup restore.
///
/// A Mihon/Tachiyomi backup can hold tens of thousands of chapters, and the
/// restore used to run inside the settings page: the UI froze, and a user who
/// left the app lost the progress entirely. The run now posts one ongoing
/// notification with a real progress bar, a "Voir" action that reopens the
/// in-app progress box, and ends with a "Redémarrer / Plus tard" pair because
/// several restored settings only apply on the next launch.
///
/// Android also promotes the process to a `dataSync` foreground service while
/// the restore runs, so leaving the app does not suspend the write loop.
class RestoreNotificationService {
  RestoreNotificationService._();
  static final RestoreNotificationService instance =
      RestoreNotificationService._();

  static const _kChannelId = 'watchtower_restore';
  static const _kNotifId = 9905;

  static const actionView = 'restore_view';
  static const actionRestart = 'restore_restart';
  static const actionLater = 'restore_later';

  static const _payload = '{"type":"restore"}';

  /// Native side channel that owns the Android foreground service and the
  /// process restart.
  static const _ch = MethodChannel('watchtower/restore_service');

  /// Route of the in-app progress box.
  static const progressRoute = '/restoreProgress';

  static const _kMinInterval = Duration(milliseconds: 400);

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  DateTime? _lastPost;
  Locale _locale = const Locale('en');

  AppLocalizations get _l10n => lookupAppLocalizations(_locale);

  bool get supported =>
      !kIsWeb && _initialized && (Platform.isAndroid || Platform.isIOS);

  /// Prepares the plugin. Safe to call repeatedly; the work happens once.
  ///
  /// [requestPermission] is false at startup: asking for notification access
  /// before the user ever starts a restore is noise. The restore path passes
  /// true, and the system only shows the dialog when it has not been answered.
  Future<void> init({Locale? locale, bool requestPermission = false}) async {
    if (locale != null) {
      _locale = locale;
    } else if (_locale.languageCode == 'en' && !kIsWeb) {
      // Startup init has no BuildContext: fall back to the system language so
      // the channel and the actions are not English on a French device.
      _locale = Locale.fromSubtags(
        languageCode: Platform.localeName.split('_').first,
      );
    }

    if (!_initialized) {
      if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) {
        _initialized = true;
        return;
      }
      try {
        const androidInit = AndroidInitializationSettings(
          '@mipmap/launcher_icon',
        );
        final iosInit = DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
          notificationCategories: <DarwinNotificationCategory>[
            DarwinNotificationCategory(
              'restore_actions',
              actions: <DarwinNotificationAction>[
                DarwinNotificationAction.plain(
                  actionRestart,
                  _l10n.restore_action_restart,
                  options: <DarwinNotificationActionOption>{
                    DarwinNotificationActionOption.foreground,
                  },
                ),
                DarwinNotificationAction.plain(
                  actionLater,
                  _l10n.restore_action_later,
                  options: <DarwinNotificationActionOption>{
                    DarwinNotificationActionOption.foreground,
                  },
                ),
              ],
            ),
          ],
        );
        await _plugin.initialize(
          InitializationSettings(android: androidInit, iOS: iosInit),
          onDidReceiveNotificationResponse: NotificationResponseRouter.handle,
        );
        NotificationResponseRouter.register(_handleResponse);
        if (Platform.isAndroid) {
          final android = _plugin
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >();
          await android?.createNotificationChannel(
            AndroidNotificationChannel(
              _kChannelId,
              _l10n.restore_notif_channel,
              description: _l10n.restore_notif_channel_desc,
              importance: Importance.low,
              playSound: false,
              enableVibration: false,
              showBadge: false,
            ),
          );
        }
        _initialized = true;

        // A tap on "Voir" or "Redémarrer" can be what launched the process.
        final launch = await _plugin.getNotificationAppLaunchDetails();
        final response = launch?.notificationResponse;
        if (launch?.didNotificationLaunchApp == true && response != null) {
          _handleResponse(response);
        }
      } catch (e) {
        AppLogger.log(
          'RestoreNotificationService init failed: $e',
          logLevel: LogLevel.warning,
        );
        return;
      }
    }

    if (requestPermission) await _requestPermission();
  }

  Future<void> _requestPermission() async {
    if (kIsWeb || !_initialized) return;
    try {
      if (Platform.isAndroid) {
        await _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.requestNotificationsPermission();
      } else if (Platform.isIOS) {
        await _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
            ?.requestPermissions(alert: true, badge: false, sound: false);
      }
    } catch (e) {
      AppLogger.log(
        'RestoreNotificationService permission request failed: $e',
        logLevel: LogLevel.debug,
      );
    }
  }

  void _handleResponse(NotificationResponse response) {
    if (response.payload != _payload) return;
    switch (response.actionId) {
      case actionRestart:
        unawaited(restartApp());
        return;
      case actionLater:
        return;
      case actionView:
      case null:
        unawaited(_openProgress());
        return;
    }
  }

  /// Reopens the in-app progress box, waiting for the router if the app was
  /// launched straight from the notification.
  Future<void> _openProgress() async {
    // 40 attempts: a cold start from the notification builds the router only
    // after the database is open, which can take a few seconds on a big
    // library. Giving up early left the tap doing nothing at all.
    for (var attempt = 0; attempt < 40; attempt++) {
      final context = navigatorKey.currentContext;
      if (context != null && context.mounted) {
        try {
          final router = GoRouter.of(context);
          // The page is already on screen when the restore was started from
          // the app; pushing it again would stack two copies of the same
          // state.
          if (router.routerDelegate.currentConfiguration.uri.toString() ==
              progressRoute) {
            return;
          }
          router.push(progressRoute);
          return;
        } catch (e) {
          // The router exists but is not ready yet: keep waiting.
          AppLogger.log(
            'RestoreNotificationService progress page not ready: $e',
            logLevel: LogLevel.debug,
          );
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
  }

  /// Relaunches the app so the restored settings are read again.
  ///
  /// `clearSession` drops the saved screen: otherwise the relaunch would
  /// reopen this very restore box on top of the freshly restored library.
  Future<void> restartApp({bool clearSession = true}) async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _ch.invokeMethod<void>('restart', {
        'clearSession': clearSession,
      });
    } catch (e) {
      AppLogger.log(
        'RestoreNotificationService restart failed: $e',
        logLevel: LogLevel.warning,
      );
    }
  }

  Future<void> startForeground(String title) async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _ch.invokeMethod<void>('start', {'title': title});
    } catch (e) {
      AppLogger.log(
        'RestoreNotificationService foreground start failed: $e',
        logLevel: LogLevel.debug,
      );
    }
  }

  Future<void> stopForeground() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await _ch.invokeMethod<void>('stop');
    } catch (_) {}
  }

  /// Starts the run: ongoing notification with a "Voir" action.
  Future<void> start({Locale? locale}) async {
    await init(locale: locale, requestPermission: true);
    if (!supported) return;
    _lastPost = null;
    final l10n = _l10n;
    await startForeground(l10n.restore_notif_title);
    await _post(
      title: l10n.restore_notif_title,
      body: l10n.restore_phase_reading,
      progress: null,
      force: true,
      actions: <AndroidNotificationAction>[
        AndroidNotificationAction(
          actionView,
          l10n.restore_action_view,
          showsUserInterface: true,
          cancelNotification: false,
        ),
      ],
      ongoing: true,
    );
  }

  /// Throttled determinate update.
  Future<void> progress({
    required String title,
    required String body,
    int? percent,
  }) async {
    await init();
    if (!supported) return;
    final now = DateTime.now();
    if (_lastPost != null && now.difference(_lastPost!) < _kMinInterval) {
      return;
    }
    _lastPost = now;
    await _post(
      title: title,
      body: body,
      progress: percent,
      actions: <AndroidNotificationAction>[
        AndroidNotificationAction(
          actionView,
          _l10n.restore_action_view,
          showsUserInterface: true,
          cancelNotification: false,
        ),
      ],
      ongoing: true,
    );
  }

  /// Terminal state: a dismissible notification with "Redémarrer" and
  /// "Plus tard".
  Future<void> finish({required String title, required String body}) async {
    await init(requestPermission: true);
    if (!supported) return;
    await stopForeground();
    final l10n = _l10n;
    await _post(
      title: title,
      body: body,
      progress: null,
      force: true,
      ongoing: false,
      showProgress: false,
      actions: <AndroidNotificationAction>[
        AndroidNotificationAction(
          actionRestart,
          l10n.restore_action_restart,
          showsUserInterface: true,
          cancelNotification: true,
        ),
        AndroidNotificationAction(
          actionLater,
          l10n.restore_action_later,
          showsUserInterface: true,
          cancelNotification: true,
        ),
      ],
    );
  }

  Future<void> fail({required String title, required String body}) async {
    await init();
    if (!supported) return;
    await stopForeground();
    await _post(
      title: title,
      body: body,
      progress: null,
      force: true,
      ongoing: false,
      showProgress: false,
      actions: <AndroidNotificationAction>[
        AndroidNotificationAction(
          actionView,
          _l10n.restore_action_view,
          showsUserInterface: true,
          cancelNotification: true,
        ),
      ],
    );
  }

  Future<void> cancel() async {
    await init();
    if (!supported) return;
    try {
      await _plugin.cancel(_kNotifId);
    } catch (_) {}
  }

  Future<void> _post({
    required String title,
    required String body,
    required int? progress,
    bool force = false,
    bool ongoing = true,
    bool showProgress = true,
    List<AndroidNotificationAction> actions = const [],
  }) async {
    try {
      final android = AndroidNotificationDetails(
        _kChannelId,
        _l10n.restore_notif_channel,
        channelDescription: _l10n.restore_notif_channel_desc,
        importance: Importance.low,
        priority: Priority.low,
        onlyAlertOnce: true,
        showProgress: showProgress,
        indeterminate: showProgress && progress == null,
        maxProgress: 100,
        progress: progress?.clamp(0, 100) ?? 0,
        ongoing: ongoing,
        autoCancel: !ongoing,
        playSound: false,
        enableVibration: false,
        actions: actions,
        icon: '@mipmap/launcher_icon',
      );
      final ios = DarwinNotificationDetails(
        presentAlert: !ongoing,
        presentBadge: false,
        presentSound: false,
        categoryIdentifier: ongoing ? null : 'restore_actions',
      );
      await _plugin.show(
        _kNotifId,
        title,
        body,
        NotificationDetails(android: android, iOS: ios),
        payload: _payload,
      );
    } catch (e) {
      AppLogger.log(
        'RestoreNotificationService post failed: $e',
        logLevel: LogLevel.debug,
      );
    }
  }
}
