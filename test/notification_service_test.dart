import 'package:flutter_test/flutter_test.dart';
import 'package:vortex_ai/core/services/notification_service.dart';

class FakeNotificationClient
    implements NotificationClient, DailyNotificationClient {
  int dailyScheduleCount = 0;
  int? dailyHour;
  int? dailyMinute;
  int initializeCount = 0;
  int permissionRequestCount = 0;
  bool permissionGranted = true;

  final Map<int, PendingNotificationInfo> notifications = {};

  @override
  Future<void> scheduleDaily({
    required int id,
    required String title,
    required String body,
    required int hour,
    required int minute,
    String? payload,
  }) async {
    dailyScheduleCount++;
    dailyHour = hour;
    dailyMinute = minute;

    notifications[id] = PendingNotificationInfo(
      id: id,
      title: title,
      body: body,
      payload: payload,
    );
  }

  @override
  Future<void> initialize() async {
    initializeCount++;
  }

  @override
  Future<bool> requestPermission() async {
    permissionRequestCount++;
    return permissionGranted;
  }

  @override
  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledAt,
    String? payload,
  }) async {
    notifications[id] = PendingNotificationInfo(
      id: id,
      title: title,
      body: body,
      payload: payload,
    );
  }

  @override
  Future<void> cancel(int id) async {
    notifications.remove(id);
  }

  @override
  Future<void> cancelAll() async {
    notifications.clear();
  }

  @override
  Future<List<PendingNotificationInfo>> pendingNotifications() async {
    return notifications.values.toList(growable: false);
  }
}

void main() {
  group('NotificationService', () {
    late FakeNotificationClient client;
    late NotificationService service;
    late DateTime now;

    setUp(() {
      now = DateTime(2026, 12, 18, 10);

      client = FakeNotificationClient();

      service = NotificationService(client: client, clock: () => now);
    });

    test('initializes the client only once', () async {
      await service.initialize();
      await service.initialize();

      expect(service.isInitialized, isTrue);
      expect(client.initializeCount, 1);
    });

    test('initializes before requesting permission', () async {
      final result = await service.requestPermission();

      expect(result, isTrue);
      expect(client.initializeCount, 1);
      expect(client.permissionRequestCount, 1);
    });

    test('returns false when permission is denied', () async {
      client.permissionGranted = false;

      final result = await service.requestPermission();

      expect(result, isFalse);
    });

    test('schedules a future notification', () async {
      await service.scheduleNotification(
        id: 1,
        title: 'Task reminder',
        body: 'Time to work on your task.',
        scheduledAt: now.add(const Duration(minutes: 30)),
        payload: 'task-123',
      );

      expect(client.notifications.length, 1);
      expect(client.notifications[1]?.title, 'Task reminder');
      expect(client.notifications[1]?.body, 'Time to work on your task.');
      expect(client.notifications[1]?.payload, 'task-123');
    });

    test('trims notification title and body', () async {
      await service.scheduleNotification(
        id: 2,
        title: '  Task reminder  ',
        body: '  Complete your work.  ',
        scheduledAt: now.add(const Duration(minutes: 10)),
      );

      expect(client.notifications[2]?.title, 'Task reminder');
      expect(client.notifications[2]?.body, 'Complete your work.');
    });

    test('rejects a notification scheduled in the past', () async {
      expect(
        () => service.scheduleNotification(
          id: 3,
          title: 'Reminder',
          body: 'Past reminder',
          scheduledAt: now.subtract(const Duration(minutes: 1)),
        ),
        throwsArgumentError,
      );
    });

    test('rejects a notification scheduled for the current time', () async {
      expect(
        () => service.scheduleNotification(
          id: 4,
          title: 'Reminder',
          body: 'Current reminder',
          scheduledAt: now,
        ),
        throwsArgumentError,
      );
    });

    test('rejects a negative notification ID', () async {
      expect(
        () => service.scheduleNotification(
          id: -1,
          title: 'Reminder',
          body: 'Invalid ID',
          scheduledAt: now.add(const Duration(minutes: 10)),
        ),
        throwsRangeError,
      );
    });

    test('rejects an ID above the supported maximum', () async {
      expect(
        () => service.scheduleNotification(
          id: NotificationService.maximumNotificationId + 1,
          title: 'Reminder',
          body: 'Invalid ID',
          scheduledAt: now.add(const Duration(minutes: 10)),
        ),
        throwsRangeError,
      );
    });

    test('rejects an empty title', () async {
      expect(
        () => service.scheduleNotification(
          id: 5,
          title: '  ',
          body: 'Reminder body',
          scheduledAt: now.add(const Duration(minutes: 10)),
        ),
        throwsArgumentError,
      );
    });

    test('rejects an empty body', () async {
      expect(
        () => service.scheduleNotification(
          id: 6,
          title: 'Reminder title',
          body: '  ',
          scheduledAt: now.add(const Duration(minutes: 10)),
        ),
        throwsArgumentError,
      );
    });

    test('cancels one notification', () async {
      await service.scheduleNotification(
        id: 7,
        title: 'Reminder one',
        body: 'First reminder',
        scheduledAt: now.add(const Duration(minutes: 10)),
      );

      await service.scheduleNotification(
        id: 8,
        title: 'Reminder two',
        body: 'Second reminder',
        scheduledAt: now.add(const Duration(minutes: 20)),
      );

      await service.cancelNotification(7);

      expect(client.notifications.containsKey(7), isFalse);
      expect(client.notifications.containsKey(8), isTrue);
    });

    test('cancels all notifications', () async {
      await service.scheduleNotification(
        id: 9,
        title: 'Reminder one',
        body: 'First reminder',
        scheduledAt: now.add(const Duration(minutes: 10)),
      );

      await service.scheduleNotification(
        id: 10,
        title: 'Reminder two',
        body: 'Second reminder',
        scheduledAt: now.add(const Duration(minutes: 20)),
      );

      await service.cancelAllNotifications();

      expect(client.notifications, isEmpty);
    });

    test('returns pending notifications', () async {
      await service.scheduleNotification(
        id: 11,
        title: 'Study reminder',
        body: 'Start studying.',
        scheduledAt: now.add(const Duration(minutes: 15)),
      );

      final pending = await service.getPendingNotifications();

      expect(pending.length, 1);
      expect(pending.first.id, 11);
      expect(pending.first.title, 'Study reminder');
    });

    test('initializes before retrieving pending notifications', () async {
      await service.getPendingNotifications();

      expect(client.initializeCount, 1);
    });
  });
}
