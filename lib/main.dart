import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'core/services/daily_planning_reminder_scheduler.dart';
import 'core/services/deadline_reminder_scheduler.dart';
import 'core/services/google_calendar_service.dart';
import 'core/services/interval_settings_repository.dart';
import 'core/services/notification_service.dart';
import 'core/services/notification_settings_repository.dart';
import 'core/services/onboarding_repository.dart';
import 'core/services/schedule_repository.dart';
import 'core/services/schedule_start_reminder_scheduler.dart';
import 'core/services/task_repository.dart';
import 'core/theme/app_theme.dart';
import 'features/navigation/main_navigation.dart';
import 'features/onboarding/onboarding_screen.dart';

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

  await OnboardingRepository.instance.init();

  // Existing installations with saved data should bypass onboarding.
  final hasExistingUserData = [
    Hive.box('tasks'),
    Hive.box('scheduled_tasks'),
    Hive.box('interval_settings'),
    Hive.box('notification_settings'),
    Hive.box('google_calendar_events'),
  ].any((box) => box.isNotEmpty);

  if (hasExistingUserData && !OnboardingRepository.instance.isCompleted) {
    await OnboardingRepository.instance.markCompleted();
  }

  if (!kIsWeb) {
    await NotificationService.instance.initialize();

    final deadlineScheduler = DeadlineReminderScheduler.instance;
    final scheduleStartScheduler = ScheduleStartReminderScheduler.instance;
    final dailyPlanningScheduler = DailyPlanningReminderScheduler.instance;

    TaskRepository.instance.configureDeadlineReminderScheduler(
      deadlineScheduler,
    );

    ScheduleRepository.instance.addListener(() {
      unawaited(
        scheduleStartScheduler.syncSchedules(
          ScheduleRepository.instance.scheduledTasks,
        ),
      );
    });

    TaskRepository.instance.addListener(() {
      unawaited(
        scheduleStartScheduler.syncSchedules(
          ScheduleRepository.instance.scheduledTasks,
        ),
      );
    });

    NotificationSettingsRepository.instance.setOnSettingsChanged(() async {
      await deadlineScheduler.syncTasks(TaskRepository.instance.tasks);

      await scheduleStartScheduler.syncSchedules(
        ScheduleRepository.instance.scheduledTasks,
      );

      await dailyPlanningScheduler.sync();
    });

    await deadlineScheduler.syncTasks(TaskRepository.instance.tasks);

    await scheduleStartScheduler.syncSchedules(
      ScheduleRepository.instance.scheduledTasks,
    );

    await dailyPlanningScheduler.sync();
  }

  runApp(VortexAI(showOnboarding: !OnboardingRepository.instance.isCompleted));
}

class VortexAI extends StatelessWidget {
  const VortexAI({super.key, required this.showOnboarding});

  final bool showOnboarding;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Vortex AI',
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.dark,
      home: _AppStartGate(showOnboarding: showOnboarding),
    );
  }
}

class _AppStartGate extends StatefulWidget {
  const _AppStartGate({required this.showOnboarding});

  final bool showOnboarding;

  @override
  State<_AppStartGate> createState() => _AppStartGateState();
}

class _AppStartGateState extends State<_AppStartGate> {
  late bool _showOnboarding = widget.showOnboarding;

  @override
  Widget build(BuildContext context) {
    if (_showOnboarding) {
      return OnboardingScreen(
        repository: OnboardingRepository.instance,
        onComplete: () {
          setState(() => _showOnboarding = false);
        },
      );
    }

    return const MainNavigation();
  }
}
