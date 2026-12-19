import 'package:flutter_test/flutter_test.dart';

import 'package:vortex_ai/core/services/daily_planning_reminder_scheduler.dart';
import 'package:vortex_ai/core/services/notification_settings_repository.dart';
import 'package:vortex_ai/models/notification_reminder_settings.dart';

class FakeDailySettingsStore implements NotificationSettingsStore {
  FakeDailySettingsStore(this.settings);

  @override
  NotificationReminderSettings settings;

  @override
  Future<void> saveSettings(NotificationReminderSettings value) async {
    settings = value;
  }
}

class FakeDailyReminderClient {
  int scheduleCount = 0;
  int cancelCount = 0;

  int? scheduledId;
  String? scheduledTitle;
  String? scheduledBody;
  int? scheduledHour;
  int? scheduledMinute;
  String? scheduledPayload;
  int? cancelledId;

  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required int hour,
    required int minute,
    String? payload,
  }) async {
    scheduleCount++;
    scheduledId = id;
    scheduledTitle = title;
    scheduledBody = body;
    scheduledHour = hour;
    scheduledMinute = minute;
    scheduledPayload = payload;
  }

  Future<void> cancel(int id) async {
    cancelCount++;
    cancelledId = id;
  }
}

void main() {
  group('DailyPlanningReminderScheduler', () {
    late FakeDailySettingsStore settingsStore;
    late FakeDailyReminderClient client;
    late DailyPlanningReminderScheduler scheduler;

    setUp(() {
      settingsStore = FakeDailySettingsStore(
        const NotificationReminderSettings(
          dailyPlanningReminderEnabled: true,
          dailyReminderHour: 8,
          dailyReminderMinute: 0,
        ),
      );

      client = FakeDailyReminderClient();

      scheduler = DailyPlanningReminderScheduler(
        settingsStore: settingsStore,
        scheduleDailyNotification: client.schedule,
        cancelNotification: client.cancel,
        isWeb: false,
      );
    });

    test('schedules the daily planning reminder when enabled', () async {
      await scheduler.sync();

      expect(client.scheduleCount, 1);
      expect(client.cancelCount, 0);
      expect(client.scheduledId, DailyPlanningReminderScheduler.notificationId);
      expect(client.scheduledTitle, 'Plan your day');
      expect(
        client.scheduledBody,
        'Take a moment to plan your day in Vortex AI.',
      );
      expect(client.scheduledHour, 8);
      expect(client.scheduledMinute, 0);
      expect(client.scheduledPayload, DailyPlanningReminderScheduler.payload);
    });

    test('uses the configured daily reminder time', () async {
      settingsStore.settings = const NotificationReminderSettings(
        dailyPlanningReminderEnabled: true,
        dailyReminderHour: 19,
        dailyReminderMinute: 45,
      );

      await scheduler.sync();

      expect(client.scheduledHour, 19);
      expect(client.scheduledMinute, 45);
    });

    test('cancels the daily reminder when disabled', () async {
      settingsStore.settings = const NotificationReminderSettings(
        dailyPlanningReminderEnabled: false,
      );

      await scheduler.sync();

      expect(client.scheduleCount, 0);
      expect(client.cancelCount, 1);
      expect(client.cancelledId, DailyPlanningReminderScheduler.notificationId);
    });

    test('does not call notification callbacks on web', () async {
      var scheduleCalls = 0;
      var cancelCalls = 0;

      final webScheduler = DailyPlanningReminderScheduler(
        settingsStore: settingsStore,
        scheduleDailyNotification:
            ({
              required int id,
              required String title,
              required String body,
              required int hour,
              required int minute,
              String? payload,
            }) async {
              scheduleCalls++;
            },
        cancelNotification: (id) async {
          cancelCalls++;
        },
        isWeb: true,
      );

      await webScheduler.sync();

      expect(scheduleCalls, 0);
      expect(cancelCalls, 0);
    });
  });
}
