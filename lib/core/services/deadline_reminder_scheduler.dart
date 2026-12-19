import 'package:flutter/foundation.dart';

import '../../models/notification_reminder_settings.dart';
import '../../models/task.dart';
import 'notification_service.dart';
import 'notification_settings_repository.dart';

typedef DeadlineNotificationSchedule = Future<void> Function({
  required int id,
  required String title,
  required String body,
  required DateTime scheduledAt,
  String? payload,
});

typedef DeadlineNotificationCancel = Future<void> Function(int id);

typedef PendingDeadlineNotifications =
    Future<List<PendingNotificationInfo>> Function();

class DeadlineReminderScheduler {
  DeadlineReminderScheduler({
    required this.settingsStore,
    required this.scheduleNotification,
    required this.cancelNotification,
    required this.pendingNotifications,
    DateTime Function()? clock,
    bool? isWeb,
  }) : _clock = clock ?? DateTime.now,
       _isWeb = isWeb ?? kIsWeb;
  final bool _isWeb;
  static final DeadlineReminderScheduler instance = DeadlineReminderScheduler(
    settingsStore: NotificationSettingsRepository.instance,
    scheduleNotification:
        ({
          required int id,
          required String title,
          required String body,
          required DateTime scheduledAt,
          String? payload,
        }) {
          return NotificationService.instance.scheduleNotification(
            id: id,
            title: title,
            body: body,
            scheduledAt: scheduledAt,
            payload: payload,
          );
        },
    cancelNotification: (id) {
      return NotificationService.instance.cancelNotification(id);
    },
    pendingNotifications: () {
      return NotificationService.instance.getPendingNotifications();
    },
  );

  static const String payloadPrefix = 'vortex_deadline:';

  final NotificationSettingsStore settingsStore;
  final DeadlineNotificationSchedule scheduleNotification;
  final DeadlineNotificationCancel cancelNotification;
  final PendingDeadlineNotifications pendingNotifications;

  final DateTime Function() _clock;

  int notificationIdForTask(String taskId) {
    // Stable FNV-1a hash. Unlike String.hashCode, this remains
    // deterministic across application launches.
    var hash = 0x811c9dc5;

    for (final codeUnit in taskId.codeUnits) {
      hash ^= codeUnit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }

    return hash & 0x7fffffff;
  }

  Future<void> syncTask(Task task) async {
    if (_isWeb) return;
    final id = notificationIdForTask(task.id);
    final settings = settingsStore.settings;

    if (!_isEligible(task, settings)) {
      await cancelNotification(id);
      return;
    }

    final reminderTime = task.deadline!.subtract(
      Duration(minutes: settings.deadlineReminderMinutesBefore),
    );

    if (!reminderTime.isAfter(_clock())) {
      await cancelNotification(id);
      return;
    }

    final minutes = settings.deadlineReminderMinutesBefore;

    await scheduleNotification(
      id: id,
      title: 'Upcoming deadline',
      body: '"${task.title}" is due in $minutes minutes.',
      scheduledAt: reminderTime,
      payload: '$payloadPrefix${task.id}',
    );
  }

  Future<void> cancelTask(String taskId) async {
    if (_isWeb) return;
    await cancelNotification(notificationIdForTask(taskId));
  }

  Future<void> syncTasks(Iterable<Task> tasks) async {
    if (_isWeb) return;
    final taskList = tasks.toList(growable: false);
    final expectedNotificationIds = <int>{};

    for (final task in taskList) {
      final id = notificationIdForTask(task.id);

      if (_isEligible(task, settingsStore.settings)) {
        final reminderTime = task.deadline!.subtract(
          Duration(
            minutes: settingsStore.settings.deadlineReminderMinutesBefore,
          ),
        );

        if (reminderTime.isAfter(_clock())) {
          expectedNotificationIds.add(id);
        }
      }

      try {
        await syncTask(task);
      } catch (error, stackTrace) {
        debugPrint(
          'Deadline reminder synchronization failed for '
          '${task.id}: $error\n$stackTrace',
        );
      }
    }

    // Remove reminders belonging to tasks that no longer exist.
    // Only notifications owned by this scheduler are touched.
    try {
      final pending = await pendingNotifications();

      for (final notification in pending) {
        final payload = notification.payload;

        if (payload != null &&
            payload.startsWith(payloadPrefix) &&
            !expectedNotificationIds.contains(notification.id)) {
          await cancelNotification(notification.id);
        }
      }
    } catch (error, stackTrace) {
      debugPrint(
        'Could not clean up obsolete deadline reminders: '
        '$error\n$stackTrace',
      );
    }
  }

  bool _isEligible(Task task, NotificationReminderSettings settings) {
    return settings.deadlineRemindersEnabled &&
        task.deadline != null &&
        task.status != TaskStatus.completed &&
        task.status != TaskStatus.missed;
  }
}
