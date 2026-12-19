import 'package:flutter_test/flutter_test.dart';

import 'package:vortex_ai/core/services/notification_service.dart';
import 'package:vortex_ai/core/services/notification_settings_repository.dart';
import 'package:vortex_ai/core/services/schedule_start_reminder_scheduler.dart';
import 'package:vortex_ai/models/notification_reminder_settings.dart';
import 'package:vortex_ai/models/scheduled_task.dart';
import 'package:vortex_ai/models/task.dart';

class FakeScheduleSettingsStore implements NotificationSettingsStore {
  FakeScheduleSettingsStore(this.settings);

  @override
  NotificationReminderSettings settings;

  @override
  Future<void> saveSettings(NotificationReminderSettings value) async {
    settings = value;
  }
}

class FakeScheduleReminderClient {
  final Map<int, PendingNotificationInfo> notifications = {};
  final Map<int, DateTime> scheduledTimes = {};

  int scheduleCount = 0;
  int cancelCount = 0;

  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledAt,
    String? payload,
  }) async {
    scheduleCount++;
    scheduledTimes[id] = scheduledAt;
    notifications[id] = PendingNotificationInfo(
      id: id,
      title: title,
      body: body,
      payload: payload,
    );
  }

  Future<void> cancel(int id) async {
    cancelCount++;
    notifications.remove(id);
    scheduledTimes.remove(id);
  }

  Future<List<PendingNotificationInfo>> pending() async {
    return notifications.values.toList(growable: false);
  }
}

void main() {
  group('ScheduleStartReminderScheduler', () {
    late FakeScheduleSettingsStore settingsStore;
    late FakeScheduleReminderClient client;
    late Map<String, Task> tasks;
    late ScheduleStartReminderScheduler scheduler;
    late DateTime now;

    Task createTask({
      required String id,
      TaskStatus status = TaskStatus.pending,
      String title = 'Study Physics',
    }) {
      return Task(
        id: id,
        title: title,
        status: status,
        estimatedMinutes: 30,
        createdAt: DateTime(2026, 12, 1),
      );
    }

    ScheduledTask createBlock({
      String id = 'block-1',
      String taskId = 'task-1',
      ScheduledBlockType type = ScheduledBlockType.task,
      DateTime? startTime,
    }) {
      final start = startTime ?? now.add(const Duration(minutes: 30));

      return ScheduledTask(
        id: id,
        taskId: taskId,
        startTime: start,
        endTime: start.add(const Duration(minutes: 30)),
        blockType: type,
      );
    }

    setUp(() {
      now = DateTime(2026, 12, 19, 8);
      settingsStore = FakeScheduleSettingsStore(
        const NotificationReminderSettings(scheduleStartRemindersEnabled: true),
      );
      client = FakeScheduleReminderClient();
      tasks = {'task-1': createTask(id: 'task-1')};

      scheduler = ScheduleStartReminderScheduler(
        settingsStore: settingsStore,
        scheduleNotification: client.schedule,
        cancelNotification: client.cancel,
        pendingNotifications: client.pending,
        taskLookup: (taskId) => tasks[taskId],
        clock: () => now,
        isWeb: false,
      );
    });

    test('schedules a task reminder five minutes before its start', () async {
      final block = createBlock();

      await scheduler.syncSchedules([block]);

      final id = scheduler.notificationIdFor(block.id);
      final notification = client.notifications[id];

      expect(client.scheduleCount, 1);
      expect(
        client.scheduledTimes[id],
        block.startTime.subtract(const Duration(minutes: 5)),
      );
      expect(notification, isNotNull);
      expect(notification!.title, 'Upcoming task');
      expect(notification.body, '"Study Physics" starts in 5 minutes.');
      expect(notification.payload, 'vortex_schedule_start:block-1');
    });

    test('does not schedule reminders for break blocks', () async {
      final block = createBlock(type: ScheduledBlockType.shortBreak);

      await scheduler.syncSchedules([block]);

      expect(client.scheduleCount, 0);
      expect(client.notifications, isEmpty);
    });

    test('does not schedule reminders when disabled', () async {
      settingsStore.settings = const NotificationReminderSettings(
        scheduleStartRemindersEnabled: false,
      );

      await scheduler.syncSchedules([createBlock()]);

      expect(client.scheduleCount, 0);
      expect(client.notifications, isEmpty);
    });

    test('does not schedule reminders for completed tasks', () async {
      tasks['task-1'] = createTask(id: 'task-1', status: TaskStatus.completed);

      await scheduler.syncSchedules([createBlock()]);

      expect(client.scheduleCount, 0);
    });

    test('does not schedule reminders for missed tasks', () async {
      tasks['task-1'] = createTask(id: 'task-1', status: TaskStatus.missed);

      await scheduler.syncSchedules([createBlock()]);

      expect(client.scheduleCount, 0);
    });

    test('does not schedule reminders for missing tasks', () async {
      await scheduler.syncSchedules([createBlock(taskId: 'missing-task')]);

      expect(client.scheduleCount, 0);
    });

    test('does not schedule when reminder time is in the past', () async {
      final block = createBlock(startTime: now.add(const Duration(minutes: 4)));

      await scheduler.syncSchedules([block]);

      expect(client.scheduleCount, 0);
    });

    test('does not schedule when reminder time is now', () async {
      final block = createBlock(startTime: now.add(const Duration(minutes: 5)));

      await scheduler.syncSchedules([block]);

      expect(client.scheduleCount, 0);
    });

    test('uses a stable notification ID for the same block', () {
      final first = scheduler.notificationIdFor('block-1');
      final second = scheduler.notificationIdFor('block-1');

      expect(first, second);
      expect(
        first,
        inInclusiveRange(0, NotificationService.maximumNotificationId),
      );
    });

    test('updates an existing reminder using the same ID', () async {
      final original = createBlock();

      await scheduler.syncSchedules([original]);

      final id = scheduler.notificationIdFor(original.id);
      final updated = ScheduledTask(
        id: original.id,
        taskId: original.taskId,
        startTime: original.startTime.add(const Duration(minutes: 20)),
        endTime: original.endTime.add(const Duration(minutes: 20)),
        blockType: original.blockType,
      );

      await scheduler.syncSchedules([updated]);

      expect(client.scheduleCount, 2);
      expect(client.notifications.length, 1);
      expect(
        client.scheduledTimes[id],
        updated.startTime.subtract(const Duration(minutes: 5)),
      );
    });

    test('cancels stale schedule-start notifications', () async {
      const staleId = 12345;

      await client.schedule(
        id: staleId,
        title: 'Old reminder',
        body: 'Old task',
        scheduledAt: now.add(const Duration(minutes: 10)),
        payload: 'vortex_schedule_start:deleted-block',
      );

      await scheduler.syncSchedules([]);

      expect(client.notifications.containsKey(staleId), isFalse);
      expect(client.cancelCount, 1);
    });

    test('preserves notifications owned by other features', () async {
      const otherId = 54321;

      await client.schedule(
        id: otherId,
        title: 'Deadline reminder',
        body: 'Deadline approaching',
        scheduledAt: now.add(const Duration(minutes: 10)),
        payload: 'vortex_deadline:task-1',
      );

      await scheduler.syncSchedules([]);

      expect(client.notifications.containsKey(otherId), isTrue);
      expect(client.cancelCount, 0);
    });

    test('cancels a reminder for a block that is no longer eligible', () async {
      final block = createBlock();

      await scheduler.syncSchedules([block]);

      final id = scheduler.notificationIdFor(block.id);
      expect(client.notifications.containsKey(id), isTrue);

      tasks['task-1'] = createTask(id: 'task-1', status: TaskStatus.completed);

      await scheduler.syncSchedules([block]);

      expect(client.notifications.containsKey(id), isFalse);
    });

    test('explicitly cancels a schedule reminder', () async {
      final block = createBlock();

      await scheduler.syncSchedules([block]);
      final id = scheduler.notificationIdFor(block.id);

      await scheduler.cancelSchedule(block.id);

      expect(client.notifications.containsKey(id), isFalse);
    });

    test('does not call notification callbacks on web', () async {
      var scheduleCalls = 0;
      var cancelCalls = 0;
      var pendingCalls = 0;

      final webScheduler = ScheduleStartReminderScheduler(
        settingsStore: settingsStore,
        scheduleNotification:
            ({
              required int id,
              required String title,
              required String body,
              required DateTime scheduledAt,
              String? payload,
            }) async {
              scheduleCalls++;
            },
        cancelNotification: (id) async {
          cancelCalls++;
        },
        pendingNotifications: () async {
          pendingCalls++;
          return [];
        },
        taskLookup: (taskId) => tasks[taskId],
        clock: () => now,
        isWeb: true,
      );

      await webScheduler.syncSchedules([createBlock()]);
      await webScheduler.cancelSchedule('block-1');

      expect(scheduleCalls, 0);
      expect(cancelCalls, 0);
      expect(pendingCalls, 0);
    });
  });
}
