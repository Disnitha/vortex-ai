import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'core/services/interval_settings_repository.dart';
import 'core/services/notification_service.dart';
import 'core/services/notification_settings_repository.dart';
import 'core/services/schedule_repository.dart';
import 'core/services/task_repository.dart';
import 'core/theme/app_theme.dart';
import 'features/navigation/main_navigation.dart';
import 'core/services/deadline_reminder_scheduler.dart';

import 'dart:async';

import 'core/services/daily_planning_reminder_scheduler.dart';
import 'core/services/schedule_start_reminder_scheduler.dart';
import 'core/services/google_calendar_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Hive.initFlutter();
  await GoogleCalendarService.instance.initialize();

  await TaskRepository.instance.init();
  await ScheduleRepository.instance.init();
  await TaskRepository.instance.recoverPendingScheduleCleanups();
  await ScheduleRepository.instance.reconcileTaskSchedules({
    for (final task in TaskRepository.instance.tasks) task.id: task.status,
  });
  ScheduleRepository.instance.configureTaskEligibilityValidator((taskId) async {
    final taskBox = Hive.box('tasks');
    final taskData = taskBox.get(taskId);

    if (taskData is! Map) {
      throw StateError(
        'Cannot schedule task "$taskId": the task no longer exists.',
      );
    }

    if (taskData['status'] == 'completed') {
      throw StateError(
        'Cannot schedule task "$taskId": the task is already completed.',
      );
    }
  });
  await IntervalSettingsRepository.instance.init();
  await NotificationSettingsRepository.instance.init();

  // The local notification plugin is not initialized on web.
  if (!kIsWeb) {
    await NotificationService.instance.initialize();

    final deadlineScheduler = DeadlineReminderScheduler.instance;
    final scheduleStartScheduler = ScheduleStartReminderScheduler.instance;
    final dailyPlanningScheduler = DailyPlanningReminderScheduler.instance;

    // Configure automatic deadline reminder synchronization.
    TaskRepository.instance.configureDeadlineReminderScheduler(
      deadlineScheduler,
    );

    // Synchronize schedule-start reminders whenever scheduled blocks change.
    ScheduleRepository.instance.addListener(() {
      unawaited(
        scheduleStartScheduler.syncSchedules(
          ScheduleRepository.instance.scheduledTasks,
        ),
      );
    });

    // Also refresh reminders when task details or status change.
    TaskRepository.instance.addListener(() {
      unawaited(
        scheduleStartScheduler.syncSchedules(
          ScheduleRepository.instance.scheduledTasks,
        ),
      );
    });

    // Synchronize all reminder types whenever notification settings change.
    NotificationSettingsRepository.instance.setOnSettingsChanged(() async {
      await deadlineScheduler.syncTasks(TaskRepository.instance.tasks);

      await scheduleStartScheduler.syncSchedules(
        ScheduleRepository.instance.scheduledTasks,
      );

      await dailyPlanningScheduler.sync();
    });

    // Synchronize existing data when the application starts.
    await deadlineScheduler.syncTasks(TaskRepository.instance.tasks);

    await scheduleStartScheduler.syncSchedules(
      ScheduleRepository.instance.scheduledTasks,
    );

    await dailyPlanningScheduler.sync();
  }

  runApp(const VortexAI());
}

class VortexAI extends StatelessWidget {
  const VortexAI({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Vortex AI',
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.dark,
      home: const MainNavigation(),
    );
  }
}
