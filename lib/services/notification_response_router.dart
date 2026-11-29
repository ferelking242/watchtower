import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Single delivery point for notification taps and action buttons.
///
/// Several services create their own [FlutterLocalNotificationsPlugin] and
/// each one calls `initialize()`. They all share one method channel, so the
/// last instance to initialize owns the response callback and every earlier
/// callback is silently replaced — that is why an "Install" button can stop
/// working as soon as the library maintenance or the local indexer shows up.
///
/// Every service therefore installs [handle] as its callback and registers the
/// handler it cares about here, so a response always reaches all of them.
class NotificationResponseRouter {
  NotificationResponseRouter._();

  static final List<void Function(NotificationResponse)> _handlers =
      <void Function(NotificationResponse)>[];

  /// Adds [handler]; calling it twice with the same closure is ignored.
  static void register(void Function(NotificationResponse) handler) {
    if (_handlers.contains(handler)) return;
    _handlers.add(handler);
  }

  static void unregister(void Function(NotificationResponse) handler) {
    _handlers.remove(handler);
  }

  @visibleForTesting
  static void reset() => _handlers.clear();

  /// Callback handed to `initialize()` by every notification service.
  static void handle(NotificationResponse response) {
    for (final handler in List<void Function(NotificationResponse)>.of(
      _handlers,
    )) {
      handler(response);
    }
  }
}
