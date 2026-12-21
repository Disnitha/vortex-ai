import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:vortex_ai/core/services/notification_service.dart';
import 'package:vortex_ai/core/services/notification_settings_repository.dart';
import 'package:vortex_ai/core/services/schedule_start_reminder_scheduler.dart';
import 'package:vortex_ai/models/notification_reminder_settings.dart';
import 'package:vortex_ai/models/scheduled_task.dart';
import 'package:vortex_ai/models/task.dart';

class FakeScheduleSettingsStore implements NotificationSettingsStore {
  @override
  NotificationReminderSettings settings = const NotificationReminderSettings()
      .copyWith(scheduleStartRemindersEnabled: true);

  @override
  Future<void> saveSettings(NotificationReminderSettings settings) async {
    this.settings = settings;
  }
}

void main() {
  group('ScheduleStartReminderScheduler concurrency', () {
    late FakeScheduleSettingsStore settingsStore;
    late Map<int, PendingNotificationInfo> pending;
    late List<int> cancelled;
    late DateTime now;

    Task createTask() {
      return Task(
        id: 'task-1',
        title: 'Study mathematics',
        status: TaskStatus.pending,
        deadline: null,
        createdAt: now,
      );
    }

    ScheduledTask createBlock({String id = 'block-1', DateTime? startTime}) {
      final start = startTime ?? now.add(const Duration(minutes: 30));

      return ScheduledTask(
        id: id,
        taskId: 'task-1',
        startTime: start,
        endTime: start.add(const Duration(minutes: 30)),
        blockType: ScheduledBlockType.task,
      );
    }

    setUp(() {
      now = DateTime(2026, 12, 21, 10);
      settingsStore = FakeScheduleSettingsStore();
      pending = {};
      cancelled = [];
    });

    test(
      'serializes overlapping sync operations in invocation order',
      () async {
        final scheduleEntered = Completer<void>();
        final releaseSchedule = Completer<void>();

        var pendingReadCount = 0;

        final scheduler = ScheduleStartReminderScheduler(
          settingsStore: settingsStore,
          scheduleNotification:
              ({
                required int id,
                required String title,
                required String body,
                required DateTime scheduledAt,
                String? payload,
              }) async {
                if (!scheduleEntered.isCompleted) {
                  scheduleEntered.complete();
                }

                await releaseSchedule.future;

                pending[id] = PendingNotificationInfo(
                  id: id,
                  title: title,
                  body: body,
                  payload: payload,
                );
              },
          cancelNotification: (id) async {
            cancelled.add(id);
            pending.remove(id);
          },
          pendingNotifications: () async {
            pendingReadCount++;
            return pending.values.toList();
          },
          taskLookup: (taskId) {
            return taskId == 'task-1' ? createTask() : null;
          },
          clock: () => now,
          isWeb: false,
        );

        final firstSync = scheduler.syncSchedules([createBlock()]);

        await scheduleEntered.future;

        // This newer empty schedule must wait for the first sync to finish.
        final secondSync = scheduler.syncSchedules([]);

        expect(pendingReadCount, 0);

        releaseSchedule.complete();

        await firstSync;
        await secondSync;

        final reminderId = scheduler.notificationIdFor('block-1');

        expect(pendingReadCount, 2);
        expect(pending, isEmpty);
        expect(cancelled, contains(reminderId));
      },
    );

    test('serializes cancelSchedule after an in-progress sync', () async {
      final scheduleEntered = Completer<void>();
      final releaseSchedule = Completer<void>();

      final scheduler = ScheduleStartReminderScheduler(
        settingsStore: settingsStore,
        scheduleNotification:
            ({
              required int id,
              required String title,
              required String body,
              required DateTime scheduledAt,
              String? payload,
            }) async {
              scheduleEntered.complete();

              await releaseSchedule.future;

              pending[id] = PendingNotificationInfo(
                id: id,
                title: title,
                body: body,
                payload: payload,
              );
            },
        cancelNotification: (id) async {
          cancelled.add(id);
          pending.remove(id);
        },
        pendingNotifications: () async => pending.values.toList(),
        taskLookup: (taskId) {
          return taskId == 'task-1' ? createTask() : null;
        },
        clock: () => now,
        isWeb: false,
      );

      final sync = scheduler.syncSchedules([createBlock()]);

      await scheduleEntered.future;

      final cancel = scheduler.cancelSchedule('block-1');

      // The cancellation is queued behind the in-progress sync.
      expect(cancelled, isEmpty);

      releaseSchedule.complete();

      await sync;
      await cancel;

      final reminderId = scheduler.notificationIdFor('block-1');

      expect(cancelled, [reminderId]);
      expect(pending, isEmpty);
    });

    test(
      'continues processing queued operations after an unexpected error',
      () async {
        var lookupCount = 0;
        var pendingReadCount = 0;

        final scheduler = ScheduleStartReminderScheduler(
          settingsStore: settingsStore,
          scheduleNotification:
              ({
                required int id,
                required String title,
                required String body,
                required DateTime scheduledAt,
                String? payload,
              }) async {
                pending[id] = PendingNotificationInfo(
                  id: id,
                  title: title,
                  body: body,
                  payload: payload,
                );
              },
          cancelNotification: (id) async {
            cancelled.add(id);
            pending.remove(id);
          },
          pendingNotifications: () async {
            pendingReadCount++;
            return pending.values.toList();
          },
          taskLookup: (taskId) {
            lookupCount++;

            if (lookupCount == 1) {
              throw StateError('Unexpected task lookup failure');
            }

            return taskId == 'task-1' ? createTask() : null;
          },
          clock: () => now,
          isWeb: false,
        );

        await expectLater(
          scheduler.syncSchedules([createBlock()]),
          throwsStateError,
        );

        // A failed operation must not leave the queue unusable.
        await scheduler.syncSchedules([]);

        expect(pendingReadCount, 1);
      },
    );
  });
}
