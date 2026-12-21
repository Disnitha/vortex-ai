import 'dart:async';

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
  late DateTime now;

  setUp(() {
    now = DateTime(2026, 12, 18, 10);
    settingsStore = FakeNotificationSettingsStore();
  });

  Task createTask({
    String id = 'task_1',
    String title = 'Complete project',
    DateTime? deadline,
  }) {
    return Task(
      id: id,
      title: title,
      createdAt: now,
      deadline: deadline ?? now.add(const Duration(hours: 5)),
    );
  }

  Future<void> enableReminders() {
    return settingsStore.saveSettings(
      settingsStore.settings.copyWith(
        deadlineRemindersEnabled: true,
        deadlineReminderMinutesBefore: 60,
      ),
    );
  }

  group('DeadlineReminderScheduler concurrency', () {
    test(
      'cancellation waits for an in-progress task synchronization',
      () async {
        await enableReminders();

        final scheduleStarted = Completer<void>();
        final releaseSchedule = Completer<void>();

        var cancelCalls = 0;

        final scheduler = DeadlineReminderScheduler(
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
                if (!scheduleStarted.isCompleted) {
                  scheduleStarted.complete();
                }

                await releaseSchedule.future;
              },
          cancelNotification: (id) async {
            cancelCalls++;
          },
          pendingNotifications: () async => [],
        );

        final task = createTask();

        final syncFuture = scheduler.syncTask(task);

        await scheduleStarted.future;

        final cancelFuture = scheduler.cancelTask(task.id);

        expect(cancelCalls, 0);

        releaseSchedule.complete();

        await syncFuture;
        await cancelFuture;

        expect(cancelCalls, 1);
      },
    );

    test('same-task updates execute in invocation order', () async {
      await enableReminders();

      final firstScheduleStarted = Completer<void>();
      final releaseFirstSchedule = Completer<void>();

      final scheduledBodies = <String>[];

      final scheduler = DeadlineReminderScheduler(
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
              scheduledBodies.add(body);

              if (scheduledBodies.length == 1) {
                firstScheduleStarted.complete();
                await releaseFirstSchedule.future;
              }
            },
        cancelNotification: (id) async {},
        pendingNotifications: () async => [],
      );

      final originalTask = createTask(title: 'Original project');
      final updatedTask = originalTask.copyWith(title: 'Updated project');

      final firstFuture = scheduler.syncTask(originalTask);

      await firstScheduleStarted.future;

      final secondFuture = scheduler.syncTask(updatedTask);

      expect(scheduledBodies, hasLength(1));
      expect(scheduledBodies.first, contains('Original project'));

      releaseFirstSchedule.complete();

      await firstFuture;
      await secondFuture;

      expect(scheduledBodies, hasLength(2));
      expect(scheduledBodies[0], contains('Original project'));
      expect(scheduledBodies[1], contains('Updated project'));
    });

    test('bulk cleanup completes before the next operation starts', () async {
      await enableReminders();

      final pendingQueryStarted = Completer<void>();
      final releasePendingQuery = Completer<List<PendingNotificationInfo>>();

      var scheduleCalls = 0;

      final scheduler = DeadlineReminderScheduler(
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
              scheduleCalls++;
            },
        cancelNotification: (id) async {},
        pendingNotifications: () {
          if (!pendingQueryStarted.isCompleted) {
            pendingQueryStarted.complete();
          }

          return releasePendingQuery.future;
        },
      );

      final bulkSyncFuture = scheduler.syncTasks([]);

      await pendingQueryStarted.future;

      final taskSyncFuture = scheduler.syncTask(createTask());

      // The task synchronization must wait for bulk cleanup.
      expect(scheduleCalls, 0);

      releasePendingQuery.complete([]);

      await bulkSyncFuture;
      await taskSyncFuture;

      expect(scheduleCalls, 1);
    });

    test('queue continues after a notification operation fails', () async {
      await enableReminders();

      var scheduleAttempts = 0;

      final scheduler = DeadlineReminderScheduler(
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
              scheduleAttempts++;

              if (scheduleAttempts == 1) {
                throw StateError('Simulated scheduling failure');
              }
            },
        cancelNotification: (id) async {},
        pendingNotifications: () async => [],
      );

      final firstFuture = scheduler.syncTask(createTask(id: 'first_task'));

      await expectLater(firstFuture, throwsA(isA<StateError>()));

      final secondFuture = scheduler.syncTask(createTask(id: 'second_task'));

      await secondFuture;

      expect(scheduleAttempts, 2);
    });
  });
}
