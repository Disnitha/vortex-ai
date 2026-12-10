import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:vortex_ai/core/services/schedule_repository.dart';
import 'package:vortex_ai/core/services/task_repository.dart';
import 'package:vortex_ai/features/scheduler/time_blocking/time_blocking_service.dart';
import 'package:vortex_ai/models/scheduled_task.dart';
import 'package:vortex_ai/models/task.dart';

void main() {
  late Directory testDirectory;

  setUpAll(() async {
    testDirectory = await Directory.systemTemp.createTemp(
      'vortex_ai_time_blocking_test_',
    );

    Hive.init(testDirectory.path);

    await TaskRepository.instance.init();
    await ScheduleRepository.instance.init();
  });

  tearDownAll(() async {
    await Hive.close();

    if (await testDirectory.exists()) {
      await testDirectory.delete(recursive: true);
    }
  });

  setUp(() async {
    await ScheduleRepository.instance.clearAll();
  });

  group('TimeBlockingService', () {
    test('schedules a task into an available slot', () async {
      final task = Task(
        id: 'time_block_task',
        title: 'Physics Revision',
        estimatedMinutes: 60,
        createdAt: DateTime.now(),
      );

      await TaskRepository.instance.addTask(task);

      final start = DateTime(2026, 11, 12, 9, 0);
      final end = DateTime(2026, 11, 12, 13, 0);

      final result = await TimeBlockingService.instance.scheduleTask(
        task: task,
        availableStart: start,
        availableEnd: end,
      );

      expect(result, isNotNull);
      expect(result!.taskId, task.id);
      expect(result.startTime, start);
      expect(result.endTime, DateTime(2026, 11, 12, 10, 0));

      final saved = ScheduleRepository.instance.getScheduledTaskForTask(
        task.id,
      );

      expect(saved, isNotNull);
    });

    test('avoids existing scheduled task blocks', () async {
      final existingTask = Task(
        id: 'time_block_existing_task',
        title: 'Existing Task',
        estimatedMinutes: 60,
        createdAt: DateTime.now(),
      );

      final task = Task(
        id: 'time_block_new_task',
        title: 'New Task',
        estimatedMinutes: 60,
        createdAt: DateTime.now(),
      );

      await TaskRepository.instance.addTask(existingTask);
      await TaskRepository.instance.addTask(task);

      final start = DateTime(2026, 11, 13, 9, 0);
      final end = DateTime(2026, 11, 13, 13, 0);

      await ScheduleRepository.instance.addScheduledTask(
        ScheduledTask(
          id: 'time_block_existing_schedule',
          taskId: existingTask.id,
          startTime: start,
          endTime: DateTime(2026, 11, 13, 10, 0),
        ),
      );

      final result = await TimeBlockingService.instance.scheduleTask(
        task: task,
        availableStart: start,
        availableEnd: end,
      );

      expect(result, isNotNull);
      expect(result!.startTime, DateTime(2026, 11, 13, 10, 0));
      expect(result.endTime, DateTime(2026, 11, 13, 11, 0));
    });

    test('avoids existing break blocks', () async {
      final task = Task(
        id: 'time_block_break_task',
        title: 'Mathematics Practice',
        estimatedMinutes: 60,
        createdAt: DateTime.now(),
      );

      await TaskRepository.instance.addTask(task);

      final start = DateTime(2026, 11, 14, 9, 0);

      await ScheduleRepository.instance.addScheduledTask(
        ScheduledTask(
          id: 'time_block_short_break',
          taskId: 'break',
          startTime: start,
          endTime: start.add(const Duration(minutes: 10)),
          blockType: ScheduledBlockType.shortBreak,
        ),
      );

      final result = await TimeBlockingService.instance.scheduleTask(
        task: task,
        availableStart: start,
        availableEnd: DateTime(2026, 11, 14, 13, 0),
      );

      expect(result, isNotNull);
      expect(result!.startTime, DateTime(2026, 11, 14, 9, 10));
      expect(result.endTime, DateTime(2026, 11, 14, 10, 10));
    });

    test('returns null when no slot is available', () async {
      final blockingTask = Task(
        id: 'time_block_full_task',
        title: 'Blocking Task',
        estimatedMinutes: 120,
        createdAt: DateTime.now(),
      );

      final task = Task(
        id: 'time_block_no_slot_task',
        title: 'No Slot Task',
        estimatedMinutes: 60,
        createdAt: DateTime.now(),
      );

      await TaskRepository.instance.addTask(blockingTask);
      await TaskRepository.instance.addTask(task);

      final start = DateTime(2026, 11, 15, 9, 0);
      final end = DateTime(2026, 11, 15, 11, 0);

      await ScheduleRepository.instance.addScheduledTask(
        ScheduledTask(
          id: 'time_block_full_schedule',
          taskId: blockingTask.id,
          startTime: start,
          endTime: end,
        ),
      );

      final result = await TimeBlockingService.instance.scheduleTask(
        task: task,
        availableStart: start,
        availableEnd: end,
      );

      expect(result, isNull);
    });

    test('does not schedule a completed task', () async {
      final task = Task(
        id: 'completed_time_block_task',
        title: 'Completed Task',
        status: TaskStatus.completed,
        estimatedMinutes: 60,
        createdAt: DateTime.now(),
      );

      final result = await TimeBlockingService.instance.scheduleTask(
        task: task,
        availableStart: DateTime(2026, 11, 16, 9, 0),
        availableEnd: DateTime(2026, 11, 16, 13, 0),
      );

      expect(result, isNull);
    });

    test('does not schedule a missed task through normal scheduling', () async {
      final task = Task(
        id: 'missed_time_block_task',
        title: 'Missed Task',
        status: TaskStatus.missed,
        estimatedMinutes: 60,
        createdAt: DateTime.now(),
      );

      final result = await TimeBlockingService.instance.scheduleTask(
        task: task,
        availableStart: DateTime(2026, 11, 17, 9, 0),
        availableEnd: DateTime(2026, 11, 17, 13, 0),
      );

      expect(result, isNull);
    });
    test('avoids existing scheduled blocks on following days', () async {
      final task = Task(
        id: 'time_block_following_day_task',
        title: 'Following Day Task',
        estimatedMinutes: 60,
        createdAt: DateTime.now(),
      );

      final existingTask = Task(
        id: 'time_block_following_day_existing',
        title: 'Following Day Existing Task',
        estimatedMinutes: 60,
        createdAt: DateTime.now(),
      );

      await TaskRepository.instance.addTask(task);
      await TaskRepository.instance.addTask(existingTask);

      final start = DateTime(2026, 11, 18, 9, 0);
      final end = DateTime(2026, 11, 19, 12, 0);

      await ScheduleRepository.instance.addScheduledTask(
        ScheduledTask(
          id: 'time_block_following_day_schedule',
          taskId: existingTask.id,
          startTime: DateTime(2026, 11, 19, 9, 0),
          endTime: DateTime(2026, 11, 19, 10, 0),
        ),
      );

      final result = await TimeBlockingService.instance.scheduleTask(
        task: task,
        availableStart: start,
        availableEnd: end,
      );

      expect(result, isNotNull);
      expect(result!.startTime, DateTime(2026, 11, 18, 9, 0));
    });
    test(
      'avoids conflicts on following days when first day is fully blocked',
      () async {
        final task = Task(
          id: 'time_block_multi_day_task',
          title: 'Multi-day Task',
          estimatedMinutes: 60,
          createdAt: DateTime.now(),
        );

        final existingTask = Task(
          id: 'time_block_multi_day_existing',
          title: 'Existing Task',
          estimatedMinutes: 60,
          createdAt: DateTime.now(),
        );

        await TaskRepository.instance.addTask(task);
        await TaskRepository.instance.addTask(existingTask);

        final start = DateTime(2026, 11, 20, 9, 0);
        final end = DateTime(2026, 11, 21, 11, 0);

        await ScheduleRepository.instance.addScheduledTask(
          ScheduledTask(
            id: 'time_block_first_day_block',
            taskId: existingTask.id,
            startTime: start,
            endTime: DateTime(2026, 11, 21, 9, 0),
          ),
        );

        await ScheduleRepository.instance.addScheduledTask(
          ScheduledTask(
            id: 'time_block_second_day_block',
            taskId: existingTask.id,
            startTime: DateTime(2026, 11, 21, 9, 0),
            endTime: DateTime(2026, 11, 21, 10, 0),
          ),
        );

        final result = await TimeBlockingService.instance.scheduleTask(
          task: task,
          availableStart: start,
          availableEnd: end,
        );

        expect(result, isNotNull);
        expect(result!.startTime, DateTime(2026, 11, 21, 10, 0));
        expect(result.endTime, DateTime(2026, 11, 21, 11, 0));
      },
    );
  });
}
