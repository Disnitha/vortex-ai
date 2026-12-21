import 'package:flutter_test/flutter_test.dart';

import 'package:vortex_ai/core/services/deadline_reminder_scheduler.dart';
import 'package:vortex_ai/core/services/notification_service.dart';
import 'package:vortex_ai/core/services/notification_settings_repository.dart';
import 'package:vortex_ai/models/notification_reminder_settings.dart';
import 'package:vortex_ai/models/task.dart';

class FakeNotificationSettingsStore implements NotificationSettingsStore {
  NotificationReminderSettings _settings = const NotificationReminderSettings();

  @override
  NotificationReminderSettings get settings => _settings;

  @override
  Future<void> saveSettings(NotificationReminderSettings settings) async {
    _settings = settings;
  }
}

void main() {
  late FakeNotificationSettingsStore settingsStore;
  late DeadlineReminderScheduler scheduler;
  late DateTime now;

  late Map<int, PendingNotificationInfo> scheduled;
  late Map<int, DateTime> scheduledTimes;
  late Set<int> cancelled;

  setUp(() {
    now = DateTime(2026, 12, 18, 10);

    settingsStore = FakeNotificationSettingsStore();

    scheduled = {};
    scheduledTimes = {};
    cancelled = {};

    scheduler = DeadlineReminderScheduler(
      settingsStore: settingsStore,
      clock: () => now,
      scheduleNotification:
          ({
            required int id,
            required String title,
            required String body,
            required DateTime scheduledAt,
            String? payload,
          }) async {
            scheduled[id] = PendingNotificationInfo(
              id: id,
              title: title,
              body: body,
              payload: payload,
            );

            scheduledTimes[id] = scheduledAt;
            cancelled.remove(id);
          },
      cancelNotification: (id) async {
        scheduled.remove(id);
        scheduledTimes.remove(id);
        cancelled.add(id);
      },
      pendingNotifications: () async => scheduled.values.toList(),
    );
  });

  Task createTask({
    String id = 'task_1',
    String title = 'Complete project',
    TaskStatus status = TaskStatus.pending,
    DateTime? deadline,
  }) {
    return Task(
      id: id,
      title: title,
      status: status,
      deadline: deadline ?? now.add(const Duration(hours: 5)),
      createdAt: now,
    );
  }

  group('DeadlineReminderScheduler', () {
    test('schedules a reminder before the task deadline', () async {
      await settingsStore.saveSettings(
        settingsStore.settings.copyWith(
          deadlineRemindersEnabled: true,
          deadlineReminderMinutesBefore: 60,
        ),
      );

      final task = createTask();

      await scheduler.syncTask(task);

      final id = scheduler.notificationIdForTask(task.id);

      expect(scheduled.containsKey(id), isTrue);

      expect(scheduledTimes[id], now.add(const Duration(hours: 4)));

      expect(scheduled[id]!.title, 'Upcoming deadline');

      expect(scheduled[id]!.body, '"Complete project" is due in 60 minutes.');

      expect(
        scheduled[id]!.payload,
        '${DeadlineReminderScheduler.payloadPrefix}${task.id}',
      );
    });

    test('uses the configured reminder offset', () async {
      await settingsStore.saveSettings(
        settingsStore.settings.copyWith(
          deadlineRemindersEnabled: true,
          deadlineReminderMinutesBefore: 30,
        ),
      );

      final task = createTask();

      await scheduler.syncTask(task);

      final id = scheduler.notificationIdForTask(task.id);

      expect(
        scheduledTimes[id],
        now.add(const Duration(hours: 4, minutes: 30)),
      );
    });

    test('uses a stable notification ID for the same task ID', () {
      final first = scheduler.notificationIdForTask('stable_task');

      final second = scheduler.notificationIdForTask('stable_task');

      expect(first, second);
      expect(first, inInclusiveRange(0, 0x7fffffff));
    });

    test('does not schedule when deadline reminders are disabled', () async {
      final task = createTask();

      await scheduler.syncTask(task);

      expect(scheduled, isEmpty);
    });

    test('does not schedule a task without a deadline', () async {
      await settingsStore.saveSettings(
        settingsStore.settings.copyWith(deadlineRemindersEnabled: true),
      );

      final task = Task(
        id: 'no_deadline',
        title: 'Task without deadline',
        createdAt: now,
      );

      await scheduler.syncTask(task);

      expect(scheduled, isEmpty);
    });

    test('cancels a reminder when its scheduled time is in the past', () async {
      await settingsStore.saveSettings(
        settingsStore.settings.copyWith(
          deadlineRemindersEnabled: true,
          deadlineReminderMinutesBefore: 60,
        ),
      );

      final task = createTask(deadline: now.add(const Duration(minutes: 30)));

      await scheduler.syncTask(task);

      expect(scheduled, isEmpty);
      expect(cancelled, contains(scheduler.notificationIdForTask(task.id)));
    });

    test('cancels reminders for completed and missed tasks', () async {
      await settingsStore.saveSettings(
        settingsStore.settings.copyWith(deadlineRemindersEnabled: true),
      );

      final completedTask = createTask(
        id: 'completed_task',
        status: TaskStatus.completed,
      );

      final missedTask = createTask(
        id: 'missed_task',
        status: TaskStatus.missed,
      );

      await scheduler.syncTask(completedTask);
      await scheduler.syncTask(missedTask);

      expect(scheduled, isEmpty);
      expect(
        cancelled,
        contains(scheduler.notificationIdForTask(completedTask.id)),
      );
      expect(
        cancelled,
        contains(scheduler.notificationIdForTask(missedTask.id)),
      );
    });

    test(
      'updates an existing reminder instead of creating a duplicate',
      () async {
        await settingsStore.saveSettings(
          settingsStore.settings.copyWith(deadlineRemindersEnabled: true),
        );

        final task = createTask();

        await scheduler.syncTask(task);

        final updatedTask = task.copyWith(
          title: 'Updated project',
          deadline: now.add(const Duration(hours: 8)),
        );

        await scheduler.syncTask(updatedTask);

        final id = scheduler.notificationIdForTask(task.id);

        expect(scheduled.length, 1);
        expect(scheduled[id]!.body, contains('Updated project'));
        expect(scheduledTimes[id], now.add(const Duration(hours: 7)));
      },
    );

    test('cancels a task reminder explicitly', () async {
      await settingsStore.saveSettings(
        settingsStore.settings.copyWith(deadlineRemindersEnabled: true),
      );

      final task = createTask();

      await scheduler.syncTask(task);
      await scheduler.cancelTask(task.id);

      expect(scheduled, isEmpty);
      expect(cancelled, contains(scheduler.notificationIdForTask(task.id)));
    });

    test(
      'startup synchronization removes obsolete deadline reminders',
      () async {
        await settingsStore.saveSettings(
          settingsStore.settings.copyWith(deadlineRemindersEnabled: true),
        );

        final existingTask = createTask(id: 'existing_task');

        await scheduler.syncTask(existingTask);

        const obsoleteId = 123456789;

        scheduled[obsoleteId] = const PendingNotificationInfo(
          id: obsoleteId,
          title: 'Old deadline',
          body: 'Obsolete reminder',
          payload: '${DeadlineReminderScheduler.payloadPrefix}deleted_task',
        );

        await scheduler.syncTasks([existingTask]);

        expect(scheduled.containsKey(obsoleteId), isFalse);
        expect(cancelled, contains(obsoleteId));
        expect(
          scheduled.containsKey(
            scheduler.notificationIdForTask(existingTask.id),
          ),
          isTrue,
        );
      },
    );

    test('startup synchronization cancels reminders when disabled', () async {
      await settingsStore.saveSettings(
        settingsStore.settings.copyWith(deadlineRemindersEnabled: true),
      );

      final task = createTask();

      await scheduler.syncTask(task);

      await settingsStore.saveSettings(
        settingsStore.settings.copyWith(deadlineRemindersEnabled: false),
      );

      await scheduler.syncTasks([task]);

      expect(scheduled, isEmpty);
    });
    test('does not schedule or cancel notifications on web', () async {
      var scheduleCalls = 0;
      var cancelCalls = 0;
      var pendingCalls = 0;

      final scheduler = DeadlineReminderScheduler(
        settingsStore: settingsStore,
        scheduleNotification:
            ({
              required id,
              required title,
              required body,
              required scheduledAt,
              payload,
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
        isWeb: true,
      );

      final task = Task(
        id: 'web-test-task',
        title: 'Web test task',
        createdAt: DateTime.now(),
        deadline: DateTime.now().add(const Duration(hours: 3)),
      );

      await scheduler.syncTask(task);
      await scheduler.cancelTask(task.id);
      await scheduler.syncTasks([task]);

      expect(scheduleCalls, 0);
      expect(cancelCalls, 0);
      expect(pendingCalls, 0);
    });

    test('preserves an existing reminder when rescheduling fails', () async {
      await settingsStore.saveSettings(
        settingsStore.settings.copyWith(
          deadlineRemindersEnabled: true,
          deadlineReminderMinutesBefore: 60,
        ),
      );

      final task = createTask();
      final id = scheduler.notificationIdForTask(task.id);

      scheduled[id] = PendingNotificationInfo(
        id: id,
        title: 'Upcoming deadline',
        body: 'Previous reminder',
        payload: '${DeadlineReminderScheduler.payloadPrefix}${task.id}',
      );

      final failingScheduler = DeadlineReminderScheduler(
        settingsStore: settingsStore,
        clock: () => now,
        scheduleNotification:
            ({
              required id,
              required title,
              required body,
              required scheduledAt,
              payload,
            }) async {
              throw StateError('Simulated scheduling failure');
            },
        cancelNotification: (id) async {
          scheduled.remove(id);
          cancelled.add(id);
        },
        pendingNotifications: () async => scheduled.values.toList(),
      );

      await failingScheduler.syncTasks([task]);

      expect(scheduled.containsKey(id), isTrue);
      expect(cancelled, isNot(contains(id)));
    });

    test(
      'retries a failed cancellation during obsolete reminder cleanup',
      () async {
        await settingsStore.saveSettings(
          settingsStore.settings.copyWith(deadlineRemindersEnabled: true),
        );

        final task = createTask(
          id: 'completed_task',
          status: TaskStatus.completed,
        );

        final id = scheduler.notificationIdForTask(task.id);

        scheduled[id] = PendingNotificationInfo(
          id: id,
          title: 'Upcoming deadline',
          body: 'Old reminder',
          payload: '${DeadlineReminderScheduler.payloadPrefix}${task.id}',
        );

        var cancelAttempts = 0;

        final retryScheduler = DeadlineReminderScheduler(
          settingsStore: settingsStore,
          clock: () => now,
          scheduleNotification: ({
            required id,
            required title,
            required body,
            required scheduledAt,
            payload,
          }) async {},
          cancelNotification: (notificationId) async {
            cancelAttempts++;

            if (cancelAttempts == 1) {
              throw StateError('Simulated cancellation failure');
            }

            scheduled.remove(notificationId);
          },
          pendingNotifications: () async => scheduled.values.toList(),
        );

        await retryScheduler.syncTasks([task]);

        expect(cancelAttempts, 2);
        expect(scheduled.containsKey(id), isFalse);
      },
    );

    test('reschedules reminders after the configured offset changes', () async {
      await settingsStore.saveSettings(
        settingsStore.settings.copyWith(
          deadlineRemindersEnabled: true,
          deadlineReminderMinutesBefore: 60,
        ),
      );

      final task = createTask();

      await scheduler.syncTask(task);

      final id = scheduler.notificationIdForTask(task.id);

      expect(scheduledTimes[id], now.add(const Duration(hours: 4)));

      await settingsStore.saveSettings(
        settingsStore.settings.copyWith(deadlineReminderMinutesBefore: 30),
      );

      await scheduler.syncTasks([task]);

      expect(
        scheduledTimes[id],
        now.add(const Duration(hours: 4, minutes: 30)),
      );
      expect(scheduled.length, 1);
    });
  });
}
