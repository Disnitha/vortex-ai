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

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Hive.initFlutter();

  await TaskRepository.instance.init();
  await ScheduleRepository.instance.init();
  await IntervalSettingsRepository.instance.init();
  await NotificationSettingsRepository.instance.init();

  // The local notification plugin is not initialized on web.
  if (!kIsWeb) {
    await NotificationService.instance.initialize();

    final deadlineScheduler = DeadlineReminderScheduler.instance;

    TaskRepository.instance.configureDeadlineReminderScheduler(
      deadlineScheduler,
    );

    NotificationSettingsRepository.instance.setOnSettingsChanged(
      () => deadlineScheduler.syncTasks(TaskRepository.instance.tasks),
    );

    await deadlineScheduler.syncTasks(TaskRepository.instance.tasks);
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
