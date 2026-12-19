import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'package:vortex_ai/core/services/schedule_repository.dart';
import 'package:vortex_ai/core/services/task_repository.dart';
import 'package:vortex_ai/features/calendar/calendar_screen.dart';
import 'package:vortex_ai/models/scheduled_task.dart';
import 'package:vortex_ai/models/task.dart';

void main() {
  late Directory hiveDirectory;

  final taskRepository = TaskRepository.instance;
  final scheduleRepository = ScheduleRepository.instance;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();

    hiveDirectory = await Directory.systemTemp.createTemp(
      'vortex_calendar_regeneration_tests_',
    );

    Hive.init(hiveDirectory.path);

    await taskRepository.init();
    await scheduleRepository.init();
  });

  Future<void> resetRepositories(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    await tester.runAsync(() async {
      for (final task in taskRepository.tasks.toList()) {
        await taskRepository.removeTask(task.id);
      }

      await scheduleRepository.clearAll();
    });
  }

  Task createTask({
    required String id,
    String title = 'Physics Revision',
    TaskPriority priority = TaskPriority.medium,
    TaskStatus status = TaskStatus.pending,
    int estimatedMinutes = 60,
    DateTime? deadline,
  }) {
    return Task(
      id: id,
      title: title,
      priority: priority,
      status: status,
      estimatedMinutes: estimatedMinutes,
      deadline: deadline,
      category: 'Study',
      createdAt: DateTime.now(),
    );
  }

  ScheduledTask createBlock({
    required String id,
    required String taskId,
    required DateTime start,
    required DateTime end,
    ScheduledBlockType blockType = ScheduledBlockType.task,
  }) {
    return ScheduledTask(
      id: id,
      taskId: taskId,
      startTime: start,
      endTime: end,
      blockType: blockType,
    );
  }

  Future<void> pumpCalendar(WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: CalendarScreen()));

    await tester.pumpAndSettle();
  }

  Future<void> waitForRegeneration(WidgetTester tester) async {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });

    await tester.pumpAndSettle();
  }

  Future<void> saveTask(WidgetTester tester, Task task) async {
    await tester.runAsync(() async {
      await taskRepository.addTask(task);
    });

    await tester.pump();
  }

  Future<void> saveBlock(WidgetTester tester, ScheduledTask block) async {
    await tester.runAsync(() async {
      await scheduleRepository.addScheduledTask(block);
    });

    await tester.pump();
  }

  group('CalendarScreen automatic regeneration', () {
    testWidgets('automatically generates a schedule when a task is created', (
      tester,
    ) async {
      await resetRepositories(tester);
      await pumpCalendar(tester);

      final now = DateTime.now();
      final scheduledDate = DateTime(now.year, now.month, now.day + 1);

      // Select tomorrow to guarantee a full planning window.
      // Move to next week when tomorrow falls outside the current week.
      if (DateTime.now().weekday == DateTime.sunday) {
        await tester.tap(find.byKey(const ValueKey('calendar-next-week')));
        await tester.pumpAndSettle();
      }

      await tester.tap(find.text('${scheduledDate.day}'));
      await tester.pumpAndSettle();

      final task = createTask(id: 'created_task');

      await saveTask(tester, task);
      await waitForRegeneration(tester);

      final scheduled = scheduleRepository.getScheduledTasksForDate(
        scheduledDate,
      );

      expect(
        scheduled.where((block) => block.taskId == task.id && !block.isBreak),
        isNotEmpty,
      );
    });

    testWidgets('regenerates the schedule when task details change', (
      tester,
    ) async {
      await resetRepositories(tester);

      final task = createTask(id: 'edited_task');
      await saveTask(tester, task);

      final now = DateTime.now();
      final scheduledDate = DateTime(now.year, now.month, now.day + 1);

      await saveBlock(
        tester,
        createBlock(
          id: 'old_edited_block',
          taskId: task.id,
          start: scheduledDate.add(const Duration(minutes: 30)),
          end: scheduledDate.add(const Duration(minutes: 90)),
        ),
      );

      await pumpCalendar(tester);

      // Select tomorrow so regeneration has a full planning window.
      // Move to next week when tomorrow falls outside the current week.
      if (DateTime.now().weekday == DateTime.sunday) {
        await tester.tap(find.byKey(const ValueKey('calendar-next-week')));
        await tester.pumpAndSettle();
      }

      await tester.tap(find.text('${scheduledDate.day}'));
      await tester.pumpAndSettle();

      final updatedTask = task.copyWith(
        priority: TaskPriority.urgent,
        estimatedMinutes: 90,
        deadline: DateTime(
          scheduledDate.year,
          scheduledDate.month,
          scheduledDate.day,
          22,
        ),
      );

      await tester.runAsync(() async {
        await taskRepository.updateTask(updatedTask);
      });

      await waitForRegeneration(tester);

      final scheduled = scheduleRepository.getScheduledTasksForDate(
        scheduledDate,
      );

      expect(scheduled.any((block) => block.id == 'old_edited_block'), isFalse);

      final regeneratedWork = scheduled.where(
        (block) => block.taskId == task.id && !block.isBreak,
      );

      expect(regeneratedWork, isNotEmpty);

      final totalMinutes = regeneratedWork.fold<int>(
        0,
        (total, block) => total + block.duration.inMinutes,
      );

      expect(totalMinutes, 90);
    });

    testWidgets(
      'removes future work and associated breaks when a task is completed',
      (tester) async {
        await resetRepositories(tester);

        final task = createTask(id: 'completed_task');

        await saveTask(tester, task);

        final now = DateTime.now();

        await saveBlock(
          tester,
          createBlock(
            id: 'future_work',
            taskId: task.id,
            start: now.add(const Duration(minutes: 30)),
            end: now.add(const Duration(minutes: 90)),
          ),
        );

        await saveBlock(
          tester,
          createBlock(
            id: 'future_break',
            taskId: task.id,
            start: now.add(const Duration(minutes: 90)),
            end: now.add(const Duration(minutes: 100)),
            blockType: ScheduledBlockType.shortBreak,
          ),
        );

        await pumpCalendar(tester);

        await tester.runAsync(() async {
          await taskRepository.completeTask(task.id);
        });

        await waitForRegeneration(tester);

        final scheduled = scheduleRepository.getScheduledTasksForDate(now);

        expect(scheduled.where((block) => block.taskId == task.id), isEmpty);
      },
    );

    testWidgets('removes future scheduled blocks when a task is deleted', (
      tester,
    ) async {
      await resetRepositories(tester);

      final task = createTask(id: 'deleted_task');

      await saveTask(tester, task);

      final now = DateTime.now();

      await saveBlock(
        tester,
        createBlock(
          id: 'deleted_future_block',
          taskId: task.id,
          start: now.add(const Duration(minutes: 30)),
          end: now.add(const Duration(minutes: 90)),
        ),
      );

      await pumpCalendar(tester);

      await tester.runAsync(() async {
        await taskRepository.removeTask(task.id);
      });

      await waitForRegeneration(tester);

      final scheduled = scheduleRepository.getScheduledTasksForDate(now);

      expect(scheduled.where((block) => block.taskId == task.id), isEmpty);
    });

    testWidgets('preserves other tasks and following-day schedules', (
      tester,
    ) async {
      await resetRepositories(tester);

      final taskA = createTask(id: 'changed_task');
      final taskB = createTask(id: 'unchanged_task');

      await saveTask(tester, taskA);
      await saveTask(tester, taskB);

      final now = DateTime.now();
      final scheduledDate = DateTime(now.year, now.month, now.day + 1);
      final followingDay = scheduledDate.add(const Duration(days: 1));

      await saveBlock(
        tester,
        createBlock(
          id: 'changed_today',
          taskId: taskA.id,
          start: scheduledDate.add(const Duration(hours: 7, minutes: 30)),
          end: scheduledDate.add(const Duration(hours: 8)),
        ),
      );

      await saveBlock(
        tester,
        createBlock(
          id: 'other_task_today',
          taskId: taskB.id,
          start: scheduledDate.add(const Duration(hours: 9)),
          end: scheduledDate.add(const Duration(hours: 9, minutes: 30)),
        ),
      );

      await saveBlock(
        tester,
        createBlock(
          id: 'changed_task_tomorrow',
          taskId: taskA.id,
          start: followingDay.add(const Duration(hours: 9)),
          end: followingDay.add(const Duration(hours: 10)),
        ),
      );

      await pumpCalendar(tester);

      // Regenerate tomorrow's schedule.
      // Move to next week when tomorrow falls outside the current week.
      if (DateTime.now().weekday == DateTime.sunday) {
        await tester.tap(find.byKey(const ValueKey('calendar-next-week')));
        await tester.pumpAndSettle();
      }

      await tester.tap(find.text('${scheduledDate.day}'));
      await tester.pumpAndSettle();

      await tester.runAsync(() async {
        await taskRepository.updateTask(taskA.copyWith(estimatedMinutes: 90));
      });

      await waitForRegeneration(tester);

      final todayBlocks = scheduleRepository.getScheduledTasksForDate(
        scheduledDate,
      );

      final followingDayBlocks = scheduleRepository.getScheduledTasksForDate(
        followingDay,
      );

      expect(
        todayBlocks.any((block) => block.id == 'other_task_today'),
        isTrue,
      );

      expect(
        followingDayBlocks.any((block) => block.id == 'changed_task_tomorrow'),
        isTrue,
      );
    });

    testWidgets(
      'preserves past and ongoing blocks while replacing future blocks',
      (tester) async {
        await resetRepositories(tester);

        final task = createTask(id: 'preserved_task');

        await saveTask(tester, task);

        final now = DateTime.now();

        await saveBlock(
          tester,
          createBlock(
            id: 'past_block',
            taskId: task.id,
            start: now.subtract(const Duration(minutes: 60)),
            end: now.subtract(const Duration(minutes: 30)),
          ),
        );

        await saveBlock(
          tester,
          createBlock(
            id: 'ongoing_block',
            taskId: task.id,
            start: now.subtract(const Duration(minutes: 10)),
            end: now.add(const Duration(minutes: 10)),
          ),
        );

        await saveBlock(
          tester,
          createBlock(
            id: 'obsolete_future_block',
            taskId: task.id,
            start: now.add(const Duration(minutes: 30)),
            end: now.add(const Duration(minutes: 60)),
          ),
        );

        await pumpCalendar(tester);

        await tester.runAsync(() async {
          await taskRepository.updateTask(
            task.copyWith(priority: TaskPriority.high),
          );
        });

        await waitForRegeneration(tester);

        final scheduled = scheduleRepository.getScheduledTasksForDate(now);

        final ids = scheduled.map((block) => block.id).toSet();

        expect(ids, contains('past_block'));
        expect(ids, contains('ongoing_block'));
        expect(ids, isNot(contains('obsolete_future_block')));
      },
    );
  });

  group('CalendarScreen date navigation', () {
    testWidgets('moves to the next week', (tester) async {
      await resetRepositories(tester);
      await pumpCalendar(tester);

      final today = DateUtils.dateOnly(DateTime.now());
      final nextWeek = today.add(const Duration(days: 7));

      await tester.tap(find.byKey(const ValueKey('calendar-next-week')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('calendar-selected-date')),
        findsOneWidget,
      );

      expect(
        find.byKey(
          ValueKey(
            'calendar-date-${nextWeek.year}-${nextWeek.month}-${nextWeek.day}',
          ),
        ),
        findsNothing,
      );
    });

    testWidgets('moves back to the previous week', (tester) async {
      await resetRepositories(tester);
      await pumpCalendar(tester);

      await tester.tap(find.byKey(const ValueKey('calendar-next-week')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('calendar-previous-week')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('calendar-selected-date')),
        findsOneWidget,
      );
    });

    testWidgets('opens the date picker', (tester) async {
      await resetRepositories(tester);
      await pumpCalendar(tester);

      await tester.tap(find.byKey(const ValueKey('calendar-date-picker')));
      await tester.pumpAndSettle();

      expect(find.byType(DatePickerDialog), findsOneWidget);
    });
  });
}
