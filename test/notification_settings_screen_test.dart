import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:vortex_ai/core/services/notification_settings_repository.dart';
import 'package:vortex_ai/features/notifications/notification_settings_screen.dart';
import 'package:vortex_ai/models/notification_reminder_settings.dart';

class FakeNotificationSettingsStore implements NotificationSettingsStore {
  NotificationReminderSettings _settings = const NotificationReminderSettings();

  @override
  NotificationReminderSettings get settings => _settings;

  @override
  Future<void> saveSettings(NotificationReminderSettings settings) async {
    _settings = settings;
  }

  void reset() {
    _settings = const NotificationReminderSettings();
  }
}

void main() {
  final store = FakeNotificationSettingsStore();

  setUp(() {
    store.reset();
  });

  Future<void> pumpSettingsScreen(
    WidgetTester tester, {
    Future<bool> Function()? requestPermission,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: NotificationSettingsScreen(
          requestPermission: requestPermission,
          settingsStore: store,
        ),
      ),
    );

    await tester.pump();
  }

  Future<void> scrollTo(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      250,
      scrollable: find.byType(Scrollable).first,
    );

    await tester.pump();
  }

  Future<void> waitUntilSwitchEnabled(
    WidgetTester tester,
    Finder finder,
  ) async {
    for (var attempt = 0; attempt < 50; attempt++) {
      await tester.pump();

      final tile = tester.widget<SwitchListTile>(finder);

      if (tile.onChanged != null) {
        return;
      }
    }

    throw TestFailure('Reminder switch did not become enabled after saving.');
  }

  Future<void> waitForTaskReminderSave(
    WidgetTester tester,
    Finder switchFinder,
  ) async {
    for (var attempt = 0; attempt < 50; attempt++) {
      await tester.pump();

      final reminderSwitch = tester.widget<SwitchListTile>(switchFinder);

      if (store.settings.taskRemindersEnabled &&
          reminderSwitch.onChanged != null) {
        return;
      }
    }

    throw TestFailure('Task reminder save did not finish.');
  }

  Future<void> waitUntilDropdownEnabled(
    WidgetTester tester,
    Finder finder,
  ) async {
    for (var attempt = 0; attempt < 50; attempt++) {
      await tester.pump();

      final dropdown = tester.widget<DropdownButton<int>>(finder);

      if (dropdown.onChanged != null) {
        return;
      }
    }

    throw TestFailure(
      'Deadline reminder dropdown did not become enabled after saving.',
    );
  }

  Future<void> tapReminderSwitch(WidgetTester tester, Key key) async {
    final finder = find.byKey(key);

    await scrollTo(tester, finder);
    await tester.tap(finder);
    await tester.pump();

    await waitUntilSwitchEnabled(tester, finder);
  }

  testWidgets('displays all reminder settings', (tester) async {
    await pumpSettingsScreen(tester, requestPermission: () async => true);

    expect(find.text('Notification Settings'), findsOneWidget);
    expect(find.text('Task reminders'), findsOneWidget);
    expect(find.text('Deadline reminders'), findsOneWidget);

    await scrollTo(tester, find.text('Schedule-start reminders'));

    expect(find.text('Schedule-start reminders'), findsOneWidget);

    await scrollTo(tester, find.text('Daily planning reminder'));

    expect(find.text('Daily planning reminder'), findsOneWidget);
    expect(find.text('Remind me before'), findsOneWidget);
    expect(find.text('Reminder time'), findsOneWidget);
  });

  testWidgets('all reminders are disabled by default', (tester) async {
    await pumpSettingsScreen(tester, requestPermission: () async => true);

    final switchKeys = [
      const Key('task-reminders-switch'),
      const Key('deadline-reminders-switch'),
      const Key('schedule-start-reminders-switch'),
      const Key('daily-planning-reminders-switch'),
    ];

    for (final key in switchKeys) {
      final finder = find.byKey(key);

      await scrollTo(tester, finder);

      expect(tester.widget<SwitchListTile>(finder).value, isFalse);
    }
  });

  testWidgets('enables task reminders after permission is granted', (
    tester,
  ) async {
    var permissionRequested = false;

    await pumpSettingsScreen(
      tester,
      requestPermission: () async {
        permissionRequested = true;
        return true;
      },
    );

    final switchFinder = find.byKey(const Key('task-reminders-switch'));

    await tester.tap(switchFinder);
    await tester.pump();

    await waitForTaskReminderSave(tester, switchFinder);

    expect(permissionRequested, isTrue);
    expect(store.settings.taskRemindersEnabled, isTrue);
    expect(tester.widget<SwitchListTile>(switchFinder).value, isTrue);
  });

  testWidgets('does not enable reminders when permission is denied', (
    tester,
  ) async {
    var permissionRequested = false;

    await pumpSettingsScreen(
      tester,
      requestPermission: () async {
        permissionRequested = true;
        return false;
      },
    );

    final switchFinder = find.byKey(const Key('task-reminders-switch'));

    await tester.ensureVisible(switchFinder);
    await tester.tap(switchFinder);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(permissionRequested, isTrue);
    expect(store.settings.taskRemindersEnabled, isFalse);
    expect(tester.widget<SwitchListTile>(switchFinder).value, isFalse);

    expect(
      find.text('Notification permission is required to enable reminders.'),
      findsOneWidget,
    );
  });

  testWidgets('disabling a reminder does not request permission', (
    tester,
  ) async {
    store.reset();

    await store.saveSettings(
      store.settings.copyWith(taskRemindersEnabled: true),
    );

    var permissionRequested = false;

    await pumpSettingsScreen(
      tester,
      requestPermission: () async {
        permissionRequested = true;
        return true;
      },
    );

    await tapReminderSwitch(tester, const Key('task-reminders-switch'));

    expect(permissionRequested, isFalse);
    expect(store.settings.taskRemindersEnabled, isFalse);
  });

  testWidgets('updates deadline reminder timing', (tester) async {
    await pumpSettingsScreen(tester, requestPermission: () async => true);

    final dropdown = find.byKey(const Key('deadline-reminder-time'));

    await scrollTo(tester, dropdown);
    await tester.tap(dropdown);
    await tester.pumpAndSettle();

    await tester.tap(find.text('30 min').last);
    await tester.pump();

    await waitUntilDropdownEnabled(tester, dropdown);

    expect(store.settings.deadlineReminderMinutesBefore, 30);
  });

  testWidgets('displays the saved daily reminder time', (tester) async {
    await store.saveSettings(
      store.settings.copyWith(dailyReminderHour: 9, dailyReminderMinute: 30),
    );

    await pumpSettingsScreen(tester, requestPermission: () async => true);

    final timeFinder = find.byKey(const Key('daily-reminder-time'));

    await scrollTo(tester, timeFinder);

    expect(find.text('9:30 AM'), findsOneWidget);
  });
}
