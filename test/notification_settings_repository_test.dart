import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:vortex_ai/core/services/notification_settings_repository.dart';
import 'package:vortex_ai/models/notification_reminder_settings.dart';

void main() {
  late Directory hiveDirectory;

  final repository = NotificationSettingsRepository.instance;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();

    hiveDirectory = await Directory.systemTemp.createTemp(
      'vortex_notification_settings_tests_',
    );

    Hive.init(hiveDirectory.path);
    await repository.init();
  });

  setUp(() async {
    await repository.resetSettings();
  });

  tearDownAll(() async {
    await Hive.close();

    if (await hiveDirectory.exists()) {
      await hiveDirectory.delete(recursive: true);
    }
  });

  group('NotificationReminderSettings', () {
    test('uses the expected default values', () {
      const settings = NotificationReminderSettings();

      expect(settings.taskRemindersEnabled, isFalse);
      expect(settings.deadlineRemindersEnabled, isFalse);
      expect(settings.scheduleStartRemindersEnabled, isFalse);
      expect(settings.dailyPlanningReminderEnabled, isFalse);
      expect(settings.deadlineReminderMinutesBefore, 60);
      expect(settings.dailyReminderHour, 8);
      expect(settings.dailyReminderMinute, 0);
    });

    test('copyWith updates only the selected values', () {
      const original = NotificationReminderSettings();

      final updated = original.copyWith(
        taskRemindersEnabled: true,
        dailyReminderHour: 9,
      );

      expect(updated.taskRemindersEnabled, isTrue);
      expect(updated.dailyReminderHour, 9);
      expect(updated.deadlineRemindersEnabled, isFalse);
      expect(updated.scheduleStartRemindersEnabled, isFalse);
      expect(updated.dailyPlanningReminderEnabled, isFalse);
      expect(updated.dailyReminderMinute, 0);
    });

    test('converts settings to and from a map', () {
      const original = NotificationReminderSettings(
        taskRemindersEnabled: true,
        deadlineRemindersEnabled: true,
        scheduleStartRemindersEnabled: true,
        dailyPlanningReminderEnabled: true,
        deadlineReminderMinutesBefore: 30,
        dailyReminderHour: 7,
        dailyReminderMinute: 45,
      );

      final restored = NotificationReminderSettings.fromMap(original.toMap());

      expect(restored.taskRemindersEnabled, isTrue);
      expect(restored.deadlineRemindersEnabled, isTrue);
      expect(restored.scheduleStartRemindersEnabled, isTrue);
      expect(restored.dailyPlanningReminderEnabled, isTrue);
      expect(restored.deadlineReminderMinutesBefore, 30);
      expect(restored.dailyReminderHour, 7);
      expect(restored.dailyReminderMinute, 45);
    });

    test('uses defaults when map values are missing', () {
      final settings = NotificationReminderSettings.fromMap({});

      expect(settings.taskRemindersEnabled, isFalse);
      expect(settings.deadlineRemindersEnabled, isFalse);
      expect(settings.scheduleStartRemindersEnabled, isFalse);
      expect(settings.dailyPlanningReminderEnabled, isFalse);
      expect(settings.deadlineReminderMinutesBefore, 60);
      expect(settings.dailyReminderHour, 8);
      expect(settings.dailyReminderMinute, 0);
    });

    test('uses safe defaults for invalid map values', () {
      final settings = NotificationReminderSettings.fromMap({
        'taskRemindersEnabled': 'yes',
        'deadlineRemindersEnabled': 1,
        'deadlineReminderMinutesBefore': -10,
        'dailyReminderHour': 25,
        'dailyReminderMinute': 90,
      });

      expect(settings.taskRemindersEnabled, isFalse);
      expect(settings.deadlineRemindersEnabled, isFalse);
      expect(settings.deadlineReminderMinutesBefore, 60);
      expect(settings.dailyReminderHour, 8);
      expect(settings.dailyReminderMinute, 0);
    });
  });

  group('NotificationSettingsRepository', () {
    test('returns default settings when no preferences are saved', () {
      expect(repository.settings.taskRemindersEnabled, isFalse);
      expect(repository.settings.dailyPlanningReminderEnabled, isFalse);
    });

    test('saves and retrieves reminder preferences', () async {
      const settings = NotificationReminderSettings(
        taskRemindersEnabled: true,
        deadlineRemindersEnabled: true,
        deadlineReminderMinutesBefore: 45,
      );

      await repository.saveSettings(settings);

      expect(repository.settings.taskRemindersEnabled, isTrue);
      expect(repository.settings.deadlineRemindersEnabled, isTrue);
      expect(repository.settings.deadlineReminderMinutesBefore, 45);
    });

    test('persists settings in Hive', () async {
      const settings = NotificationReminderSettings(
        scheduleStartRemindersEnabled: true,
        dailyPlanningReminderEnabled: true,
        dailyReminderHour: 9,
        dailyReminderMinute: 30,
      );

      await repository.saveSettings(settings);

      final stored = Hive.box('notification_settings')
          .get('reminder_preferences');

      expect(stored, isA<Map>());
      expect(stored['scheduleStartRemindersEnabled'], isTrue);
      expect(stored['dailyPlanningReminderEnabled'], isTrue);
      expect(stored['dailyReminderHour'], 9);
      expect(stored['dailyReminderMinute'], 30);
    });

    test('resetSettings restores all defaults', () async {
      await repository.saveSettings(
        const NotificationReminderSettings(
          taskRemindersEnabled: true,
          deadlineRemindersEnabled: true,
          scheduleStartRemindersEnabled: true,
          dailyPlanningReminderEnabled: true,
        ),
      );

      await repository.resetSettings();

      expect(repository.settings.taskRemindersEnabled, isFalse);
      expect(repository.settings.deadlineRemindersEnabled, isFalse);
      expect(repository.settings.scheduleStartRemindersEnabled, isFalse);
      expect(repository.settings.dailyPlanningReminderEnabled, isFalse);
      expect(repository.settings.deadlineReminderMinutesBefore, 60);
      expect(repository.settings.dailyReminderHour, 8);
      expect(repository.settings.dailyReminderMinute, 0);
    });
    test(
      'invokes settings changed callback after saving preferences',
      () async {
        var callbackInvoked = false;

        repository.setOnSettingsChanged(() async {
          callbackInvoked = true;
        });

        await repository.saveSettings(
          const NotificationReminderSettings(deadlineRemindersEnabled: true),
        );

        expect(callbackInvoked, isTrue);
        expect(repository.settings.deadlineRemindersEnabled, isTrue);
      },
    );
  });
}
