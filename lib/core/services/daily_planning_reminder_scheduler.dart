import 'package:flutter/foundation.dart';

import 'notification_service.dart';
import 'notification_settings_repository.dart';

typedef DailyNotificationCallback = Future<void> Function({
  required int id,
  required String title,
  required String body,
  required int hour,
  required int minute,
  String? payload,
});

typedef DailyCancelCallback = Future<void> Function(int id);

class DailyPlanningReminderScheduler {
  DailyPlanningReminderScheduler({
    required this._settingsStore,
    required this._scheduleDailyNotification,
    required this._cancelNotification,
    bool? isWeb,
  }) : _isWeb = isWeb ?? kIsWeb;

  static const int notificationId = 0x7ffffffe;
  static const String payload = 'vortex_daily_planning';

  static final DailyPlanningReminderScheduler instance =
      DailyPlanningReminderScheduler(
        settingsStore: NotificationSettingsRepository.instance,
        scheduleDailyNotification:
            NotificationService.instance.scheduleDailyNotification,
        cancelNotification: NotificationService.instance.cancelNotification,
      );

  final NotificationSettingsStore _settingsStore;
  final DailyNotificationCallback _scheduleDailyNotification;
  final DailyCancelCallback _cancelNotification;
  final bool _isWeb;

  Future<void> sync() async {
    if (_isWeb) return;

    final settings = _settingsStore.settings;

    try {
      if (settings.dailyPlanningReminderEnabled) {
        await _scheduleDailyNotification(
          id: notificationId,
          title: 'Plan your day',
          body: 'Take a moment to plan your day in Vortex AI.',
          hour: settings.dailyReminderHour,
          minute: settings.dailyReminderMinute,
          payload: payload,
        );
      } else {
        await _cancelNotification(notificationId);
      }
    } catch (error, stackTrace) {
      debugPrint('Failed to synchronize daily planning reminder: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }
}
