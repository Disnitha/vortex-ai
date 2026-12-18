import 'package:hive_flutter/hive_flutter.dart';

import '../../models/notification_reminder_settings.dart';

abstract class NotificationSettingsStore {
  NotificationReminderSettings get settings;

  Future<void> saveSettings(NotificationReminderSettings settings);
}

class NotificationSettingsRepository implements NotificationSettingsStore {
  NotificationSettingsRepository._();

  static final NotificationSettingsRepository instance =
      NotificationSettingsRepository._();

  static const String _boxName = 'notification_settings';
  static const String _settingsKey = 'reminder_preferences';

  Box? _box;

  bool get isInitialized => _box?.isOpen ?? false;

  @override
  NotificationReminderSettings get settings {
    if (!isInitialized) {
      return const NotificationReminderSettings();
    }

    final value = _box!.get(_settingsKey);

    if (value is Map) {
      return NotificationReminderSettings.fromMap(value);
    }

    return const NotificationReminderSettings();
  }

  Future<void> init() async {
    if (isInitialized) {
      return;
    }

    _box = await Hive.openBox(_boxName);
  }

  @override
  Future<void> saveSettings(NotificationReminderSettings settings) async {
    if (!isInitialized) {
      throw StateError(
        'NotificationSettingsRepository has not been initialized.',
      );
    }

    await _box!.put(_settingsKey, settings.toMap());

    await _onSettingsChanged?.call();
  }

  Future<void> resetSettings() async {
    await saveSettings(const NotificationReminderSettings());
  }

  Future<void> Function()? _onSettingsChanged;

  void setOnSettingsChanged(Future<void> Function()? callback) {
    _onSettingsChanged = callback;
  }
}
