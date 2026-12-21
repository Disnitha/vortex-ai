import 'package:flutter/foundation.dart';

import '../../models/scheduled_task.dart';
import '../../models/task.dart';
import 'notification_service.dart';
import 'notification_settings_repository.dart';
import 'task_repository.dart';

typedef ScheduleStartNotificationCallback = Future<void> Function({
  required int id,
  required String title,
  required String body,
  required DateTime scheduledAt,
  String? payload,
});

typedef ScheduleStartCancelCallback = Future<void> Function(int id);

typedef ScheduleStartPendingCallback =
    Future<List<PendingNotificationInfo>> Function();

typedef ScheduleStartTaskLookup = Task? Function(String taskId);

class ScheduleStartReminderScheduler {
  ScheduleStartReminderScheduler({
    required this._settingsStore,
    required this._scheduleNotification,
    required this._cancelNotification,
    required this._pendingNotifications,
    required this._taskLookup,
    DateTime Function()? clock,
    bool? isWeb,
  }) : _clock = clock ?? DateTime.now,
       _isWeb = isWeb ?? kIsWeb;

  static const int reminderMinutesBefore = 5;
  static const String payloadPrefix = 'vortex_schedule_start:';

  static final ScheduleStartReminderScheduler instance =
      ScheduleStartReminderScheduler(
        settingsStore: NotificationSettingsRepository.instance,
        scheduleNotification: NotificationService.instance.scheduleNotification,
        cancelNotification: NotificationService.instance.cancelNotification,
        pendingNotifications:
            NotificationService.instance.getPendingNotifications,
        taskLookup: (taskId) {
          for (final task in TaskRepository.instance.tasks) {
            if (task.id == taskId) return task;
          }
          return null;
        },
      );

  final NotificationSettingsStore _settingsStore;
  final ScheduleStartNotificationCallback _scheduleNotification;
  final ScheduleStartCancelCallback _cancelNotification;
  final ScheduleStartPendingCallback _pendingNotifications;
  final ScheduleStartTaskLookup _taskLookup;
  final DateTime Function() _clock;
  final bool _isWeb;

  Future<void> _operationQueue = Future<void>.value();

  bool _isEligibleTask(Task? task) {
    if (task == null) return false;

    return task.status != TaskStatus.completed &&
        task.status != TaskStatus.missed;
  }

  int notificationIdFor(String scheduleBlockId) {
    // FNV-1a 32-bit hash, using a namespace to distinguish schedule IDs.
    const int offsetBasis = 0x811c9dc5;
    const int prime = 0x01000193;
    const int mask = 0xffffffff;

    var hash = offsetBasis;

    for (final byte in 'schedule:$scheduleBlockId'.codeUnits) {
      hash ^= byte;
      hash = (hash * prime) & mask;
    }

    return hash & NotificationService.maximumNotificationId;
  }

  Future<void> _enqueue(Future<void> Function() operation) {
    final result = _operationQueue.then((_) => operation());

    // Keep the queue usable even if an unexpected operation error occurs.
    _operationQueue = result.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('Schedule-start reminder operation failed: $error');
        debugPrintStack(stackTrace: stackTrace);
      },
    );

    // Preserve the original operation's result for callers that await it.
    return result;
  }

  Future<void> syncSchedules(Iterable<ScheduledTask> blocks) {
    if (_isWeb) return Future<void>.value();

    // Capture the input immediately, before this operation waits in the queue.
    final snapshot = List<ScheduledTask>.unmodifiable(blocks);

    return _enqueue(() => _syncSchedules(snapshot));
  }

  Future<void> _syncSchedules(List<ScheduledTask> blocks) async {
    final settings = _settingsStore.settings;
    final now = _clock();
    final expectedIds = <int>{};

    if (settings.scheduleStartRemindersEnabled) {
      for (final block in blocks) {
        if (block.blockType != ScheduledBlockType.task) continue;

        final task = _taskLookup(block.taskId);
        if (!_isEligibleTask(task)) continue;

        final reminderTime = block.startTime.subtract(
          const Duration(minutes: reminderMinutesBefore),
        );

        if (!reminderTime.isAfter(now)) continue;

        final id = notificationIdFor(block.id);
        expectedIds.add(id);

        try {
          await _scheduleNotification(
            id: id,
            title: 'Upcoming task',
            body: '"${task!.title}" starts in $reminderMinutesBefore minutes.',
            scheduledAt: reminderTime,
            payload: '$payloadPrefix${block.id}',
          );
        } catch (error, stackTrace) {
          debugPrint('Failed to schedule start reminder: $error');
          debugPrintStack(stackTrace: stackTrace);
        }
      }
    }

    try {
      final pending = await _pendingNotifications();

      for (final notification in pending) {
        final payload = notification.payload;

        if (payload == null || !payload.startsWith(payloadPrefix)) {
          continue;
        }

        if (!expectedIds.contains(notification.id)) {
          try {
            await _cancelNotification(notification.id);
          } catch (error, stackTrace) {
            debugPrint('Failed to cancel stale start reminder: $error');
            debugPrintStack(stackTrace: stackTrace);
          }
        }
      }
    } catch (error, stackTrace) {
      debugPrint('Failed to reconcile start reminders: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<void> cancelSchedule(String scheduleBlockId) {
    if (_isWeb) return Future<void>.value();

    return _enqueue(() async {
      try {
        await _cancelNotification(notificationIdFor(scheduleBlockId));
      } catch (error, stackTrace) {
        debugPrint('Failed to cancel schedule-start reminder: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
    });
  }
}
