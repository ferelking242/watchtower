import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/services/notification_response_router.dart';

void main() {
  tearDown(() {
    NotificationResponseRouter.reset();
  });

  test('every registered service receives the response', () {
    final received = <String>[];
    NotificationResponseRouter.register(
      (response) => received.add('update:${response.actionId}'),
    );
    NotificationResponseRouter.register(
      (response) => received.add('maintenance:${response.actionId}'),
    );

    NotificationResponseRouter.handle(
      const NotificationResponse(
        notificationResponseType:
            NotificationResponseType.selectedNotificationAction,
        actionId: 'action_update_download',
        payload: '{"type":"app_update"}',
      ),
    );

    expect(received, [
      'update:action_update_download',
      'maintenance:action_update_download',
    ]);
  });

  test('registering the same handler twice dispatches once', () {
    var calls = 0;
    void handler(NotificationResponse _) => calls++;
    NotificationResponseRouter.register(handler);
    NotificationResponseRouter.register(handler);

    NotificationResponseRouter.handle(
      const NotificationResponse(
        notificationResponseType: NotificationResponseType.selectedNotification,
      ),
    );

    expect(calls, 1);
  });

  test('unregistered handlers no longer receive responses', () {
    var calls = 0;
    void handler(NotificationResponse _) => calls++;
    NotificationResponseRouter.register(handler);
    NotificationResponseRouter.unregister(handler);

    NotificationResponseRouter.handle(
      const NotificationResponse(
        notificationResponseType: NotificationResponseType.selectedNotification,
      ),
    );

    expect(calls, 0);
  });
}
