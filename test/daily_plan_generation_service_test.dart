import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:vortex_ai/core/services/schedule_repository.dart';
import 'package:vortex_ai/features/scheduler/ai_scheduler/daily_plan_generation_service.dart';
import 'package:vortex_ai/models/task.dart';
import 'package:vortex_ai/models/scheduled_task.dart';

void main() {
  setUpAll(() async {
    final directory = await Directory.systemTemp.createTemp('vortex_ai_test');

    Hive.init(directory.path);

    await ScheduleRepository.instance.init();
  });

  setUp(() async {
    await ScheduleRepository.instance.clearAll();
  });

  test('generates and saves a daily plan', () async {
    final start = DateTime(2026, 9, 22, 8, 0);
    final end = DateTime(2026, 9, 22, 12, 0);

    final tasks = [
      Task(
        id: '1',
        title: 'Physics',
        priority: TaskPriority.high,
        estimatedMinutes: 60,
        createdAt: start,
      ),
      Task(
        id: '2',
        title: 'ICT',
        priority: TaskPriority.medium,
        estimatedMinutes: 60,
        createdAt: start,
      ),
    ];

    final service = DailyPlanGenerationService();

    final plan = await service.generateAndSaveDailyPlan(
      tasks: tasks,
      availableStart: start,
      availableEnd: end,
    );

    expect(plan.length, 2);

    final savedTasks = ScheduleRepository.instance.getScheduledTasksForDate(
      start,
    );

    expect(savedTasks.length, 2);
  });

  test('does not duplicate existing scheduled blocks', () async {
    final start = DateTime(2026, 9, 22, 8, 0);
    final end = DateTime(2026, 9, 22, 12, 0);

    final task = Task(
      id: '1',
      title: 'Physics',
      estimatedMinutes: 60,
      createdAt: start,
    );

    final service = DailyPlanGenerationService();

    await service.generateAndSaveDailyPlan(
      tasks: [task],
      availableStart: start,
      availableEnd: end,
    );

    final firstCount = ScheduleRepository.instance
        .getScheduledTasksForDate(start)
        .length;

    await service.generateAndSaveDailyPlan(
      tasks: [task],
      availableStart: start,
      availableEnd: end,
    );

    final secondCount = ScheduleRepository.instance
        .getScheduledTasksForDate(start)
        .length;

    expect(firstCount, 1);
    expect(secondCount, 1);
  });

  test('respects existing scheduled tasks', () async {
    final start = DateTime(2026, 9, 22, 8, 0);
    final end = DateTime(2026, 9, 22, 12, 0);

    final existingTask = Task(
      id: 'existing',
      title: 'Existing Task',
      estimatedMinutes: 60,
      createdAt: start,
    );

    final newTask = Task(
      id: 'new',
      title: 'New Task',
      estimatedMinutes: 60,
      createdAt: start,
    );

    final service = DailyPlanGenerationService();

    await service.generateAndSaveDailyPlan(
      tasks: [existingTask],
      availableStart: start,
      availableEnd: end,
    );

    final plan = await service.generateAndSaveDailyPlan(
      tasks: [newTask],
      availableStart: start,
      availableEnd: end,
    );

    expect(plan.length, 1);
    expect(plan.first.taskId, 'new');
    expect(plan.first.startTime, DateTime(2026, 9, 22, 9, 0));

    final savedTasks = ScheduleRepository.instance.getScheduledTasksForDate(
      start,
    );

    expect(savedTasks.length, 2);
  });

  test(
    'schedules only the remaining duration of a partially scheduled task',
    () async {
      final start = DateTime(2026, 9, 22, 8, 0);
      final end = DateTime(2026, 9, 22, 12, 0);

      final task = Task(
        id: 'partial_task',
        title: 'Physics Revision',
        estimatedMinutes: 60,
        createdAt: start,
      );

      await ScheduleRepository.instance.addScheduledTask(
        ScheduledTask(
          id: 'partial_task_existing',
          taskId: task.id,
          startTime: start,
          endTime: start.add(const Duration(minutes: 30)),
        ),
      );

      final service = DailyPlanGenerationService();

      final plan = await service.generateAndSaveDailyPlan(
        tasks: [task],
        availableStart: start,
        availableEnd: end,
      );

      expect(plan, hasLength(1));
      expect(plan.first.taskId, task.id);
      expect(plan.first.duration, const Duration(minutes: 30));
      expect(plan.first.startTime, DateTime(2026, 9, 22, 8, 30));

      final savedBlocks = ScheduleRepository.instance.getScheduledTasksForDate(
        start,
      );

      final taskBlocks = savedBlocks
          .where((block) => block.taskId == task.id)
          .toList();

      expect(taskBlocks, hasLength(2));

      final totalScheduledMinutes = taskBlocks.fold<int>(
        0,
        (total, block) => total + block.duration.inMinutes,
      );

      expect(totalScheduledMinutes, 60);
    },
  );
  test(
    'preserves existing breaks without reducing remaining task duration',
    () async {
      final start = DateTime(2026, 9, 22, 8, 0);
      final end = DateTime(2026, 9, 22, 12, 0);

      final task = Task(
        id: 'break_test',
        title: 'Physics',
        estimatedMinutes: 60,
        createdAt: start,
      );

      await ScheduleRepository.instance.addScheduledTask(
        ScheduledTask(
          id: 'existing_break',
          taskId: 'break',
          startTime: start,
          endTime: start.add(const Duration(minutes: 10)),
          blockType: ScheduledBlockType.shortBreak,
        ),
      );

      final service = DailyPlanGenerationService();

      final plan = await service.generateAndSaveDailyPlan(
        tasks: [task],
        availableStart: start,
        availableEnd: end,
      );

      expect(plan, hasLength(1));
      expect(plan.first.taskId, task.id);
      expect(plan.first.duration, const Duration(minutes: 60));
      expect(plan.first.startTime, start.add(const Duration(minutes: 10)));
    },
  );
  test('does not schedule a task that is already fully scheduled', () async {
    final start = DateTime(2026, 9, 22, 8, 0);
    final end = DateTime(2026, 9, 22, 12, 0);

    final task = Task(
      id: 'complete_task',
      title: 'ICT Assignment',
      estimatedMinutes: 60,
      createdAt: start,
    );

    await ScheduleRepository.instance.addScheduledTask(
      ScheduledTask(
        id: 'complete_existing',
        taskId: task.id,
        startTime: start,
        endTime: start.add(const Duration(minutes: 60)),
      ),
    );

    final service = DailyPlanGenerationService();

    final plan = await service.generateAndSaveDailyPlan(
      tasks: [task],
      availableStart: start,
      availableEnd: end,
    );

    expect(plan, isEmpty);

    final savedTasks = ScheduleRepository.instance.getScheduledTasksForDate(
      start,
    );

    expect(savedTasks, hasLength(1));
  });

  test('counts overlapping existing task blocks only once when calculating remaining duration', () async {
    final start = DateTime(2026, 9, 22, 8, 0);
    final end = DateTime(2026, 9, 22, 12, 0);

    final task = Task(
      id: 'overlapping_task',
      title: 'Physics Revision',
      estimatedMinutes: 60,
      createdAt: start,
    );

    await ScheduleRepository.instance.addScheduledTask(
      ScheduledTask(
        id: 'overlap_block_1',
        taskId: task.id,
        startTime: start,
        endTime: start.add(const Duration(minutes: 40)),
      ),
    );

    await ScheduleRepository.instance.addScheduledTask(
      ScheduledTask(
        id: 'overlap_block_2',
        taskId: task.id,
        startTime: start.add(const Duration(minutes: 20)),
        endTime: start.add(const Duration(minutes: 50)),
      ),
    );

    final service = DailyPlanGenerationService();

    final plan = await service.generateAndSaveDailyPlan(
      tasks: [task],
      availableStart: start,
      availableEnd: end,
    );

    expect(plan, hasLength(1));
    expect(plan.first.taskId, task.id);
    expect(plan.first.duration, const Duration(minutes: 10));
    expect(plan.first.startTime, start.add(const Duration(minutes: 50)));
  });

  test(
    'does not count existing task blocks outside the available window',
    () async {
      final start = DateTime(2026, 9, 22, 8, 0);
      final end = DateTime(2026, 9, 22, 12, 0);

      final task = Task(
        id: 'outside_window_task',
        title: 'Physics Revision',
        estimatedMinutes: 60,
        createdAt: start,
      );

      await ScheduleRepository.instance.addScheduledTask(
        ScheduledTask(
          id: 'outside_window_block',
          taskId: task.id,
          startTime: DateTime(2026, 9, 22, 6, 0),
          endTime: DateTime(2026, 9, 22, 7, 0),
        ),
      );

      final service = DailyPlanGenerationService();

      final plan = await service.generateAndSaveDailyPlan(
        tasks: [task],
        availableStart: start,
        availableEnd: end,
      );

      expect(plan, hasLength(1));
      expect(plan.first.taskId, task.id);
      expect(plan.first.duration, const Duration(minutes: 60));
      expect(plan.first.startTime, start);
    },
  );

  test('does not generate duplicate plans for duplicate task IDs', () async {
    final start = DateTime(2026, 9, 22, 8, 0);
    final end = DateTime(2026, 9, 22, 12, 0);

    final task = Task(
      id: 'duplicate_task',
      title: 'Physics Revision',
      estimatedMinutes: 60,
      createdAt: start,
    );

    final service = DailyPlanGenerationService();

    final plan = await service.generateAndSaveDailyPlan(
      tasks: [task, task],
      availableStart: start,
      availableEnd: end,
    );

    expect(plan, hasLength(1));
    expect(plan.first.taskId, task.id);

    final savedBlocks = ScheduleRepository.instance.getScheduledTasksForDate(
      start,
    );

    expect(savedBlocks.where((block) => block.taskId == task.id), hasLength(1));
  });

  test(
    'does not generate or save blocks for an invalid planning window',
    () async {
      final start = DateTime(2026, 9, 22, 12, 0);
      final end = DateTime(2026, 9, 22, 8, 0);

      final task = Task(
        id: 'invalid_window_task',
        title: 'Physics Revision',
        estimatedMinutes: 60,
        createdAt: start,
      );

      final service = DailyPlanGenerationService();

      final plan = await service.generateAndSaveDailyPlan(
        tasks: [task],
        availableStart: start,
        availableEnd: end,
      );

      expect(plan, isEmpty);

      final savedBlocks = ScheduleRepository.instance.getScheduledTasksForDate(
        start,
      );

      expect(savedBlocks, isEmpty);
    },
  );

  test('does not generate or save blocks when the planning window has zero duration', () async {
    final start = DateTime(2026, 9, 22, 8, 0);

    final task = Task(
      id: 'zero_window_task',
      title: 'Physics Revision',
      estimatedMinutes: 60,
      createdAt: start,
    );

    final service = DailyPlanGenerationService();

    final plan = await service.generateAndSaveDailyPlan(
      tasks: [task],
      availableStart: start,
      availableEnd: start,
    );

    expect(plan, isEmpty);

    final savedBlocks = ScheduleRepository.instance.getScheduledTasksForDate(
      start,
    );

    expect(savedBlocks, isEmpty);
  });

  test(
    'does not generate blocks for tasks with non-positive duration',
    () async {
      final start = DateTime(2026, 9, 22, 8, 0);
      final end = DateTime(2026, 9, 22, 12, 0);

      final tasks = [
        Task(
          id: 'zero_duration',
          title: 'Zero Duration',
          estimatedMinutes: 0,
          createdAt: start,
        ),
        Task(
          id: 'negative_duration',
          title: 'Negative Duration',
          estimatedMinutes: -30,
          createdAt: start,
        ),
      ];

      final service = DailyPlanGenerationService();

      final plan = await service.generateAndSaveDailyPlan(
        tasks: tasks,
        availableStart: start,
        availableEnd: end,
      );

      expect(plan, isEmpty);

      final savedBlocks = ScheduleRepository.instance.getScheduledTasksForDate(
        start,
      );

      expect(savedBlocks, isEmpty);
    },
  );

  test(
    'counts only the portion of an existing block inside the planning window',
    () async {
      final start = DateTime(2026, 9, 22, 8, 0);
      final end = DateTime(2026, 9, 22, 12, 0);

      final task = Task(
        id: 'partial_window_task',
        title: 'Physics Revision',
        estimatedMinutes: 60,
        createdAt: start,
      );

      await ScheduleRepository.instance.addScheduledTask(
        ScheduledTask(
          id: 'partial_window_block',
          taskId: task.id,
          startTime: start.subtract(const Duration(minutes: 30)),
          endTime: start.add(const Duration(minutes: 30)),
        ),
      );

      final service = DailyPlanGenerationService();

      final plan = await service.generateAndSaveDailyPlan(
        tasks: [task],
        availableStart: start,
        availableEnd: end,
      );

      expect(plan, hasLength(1));
      expect(plan.first.taskId, task.id);
      expect(plan.first.duration, const Duration(minutes: 30));
      expect(plan.first.startTime, start.add(const Duration(minutes: 30)));
    },
  );

  test('does not count previous-day scheduled blocks toward today', () async {
    final previousDay = DateTime(2026, 9, 21, 8, 0);
    final start = DateTime(2026, 9, 22, 8, 0);
    final end = DateTime(2026, 9, 22, 12, 0);

    final task = Task(
      id: 'previous_day_task',
      title: 'Physics Revision',
      estimatedMinutes: 60,
      createdAt: previousDay,
    );

    await ScheduleRepository.instance.addScheduledTask(
      ScheduledTask(
        id: 'previous_day_block',
        taskId: task.id,
        startTime: previousDay,
        endTime: previousDay.add(const Duration(minutes: 60)),
      ),
    );

    final service = DailyPlanGenerationService();

    final plan = await service.generateAndSaveDailyPlan(
      tasks: [task],
      availableStart: start,
      availableEnd: end,
    );

    expect(plan, hasLength(1));
    expect(plan.first.taskId, task.id);
    expect(plan.first.duration, const Duration(minutes: 60));
    expect(plan.first.startTime, start);
  });

  test(
    'preserves the first task when duplicate IDs have different details',
    () async {
      final start = DateTime(2026, 9, 22, 8, 0);
      final end = DateTime(2026, 9, 22, 12, 0);

      final firstTask = Task(
        id: 'shared_task_id',
        title: 'Physics Revision',
        estimatedMinutes: 60,
        priority: TaskPriority.high,
        createdAt: start,
      );

      final duplicateTask = Task(
        id: 'shared_task_id',
        title: 'ICT Assignment',
        estimatedMinutes: 120,
        priority: TaskPriority.low,
        createdAt: start,
      );

      final service = DailyPlanGenerationService();

      final plan = await service.generateAndSaveDailyPlan(
        tasks: [firstTask, duplicateTask],
        availableStart: start,
        availableEnd: end,
      );

      expect(plan, hasLength(1));
      expect(plan.first.taskId, firstTask.id);
      expect(plan.first.duration, const Duration(minutes: 60));

      final savedBlocks = ScheduleRepository.instance.getScheduledTasksForDate(
        start,
      );

      expect(savedBlocks, hasLength(1));
    },
  );

  test('respects existing scheduled blocks on following days', () async {
    final start = DateTime(2026, 9, 22, 8, 0);
    final nextDay = DateTime(2026, 9, 23, 8, 0);
    final end = DateTime(2026, 9, 23, 12, 0);

    await ScheduleRepository.instance.addScheduledTask(
      ScheduledTask(
        id: 'next_day_existing',
        taskId: 'appointment',
        startTime: nextDay,
        endTime: nextDay.add(const Duration(hours: 1)),
      ),
    );

    final task = Task(
      id: 'multi_day_task',
      title: 'Physics Revision',
      estimatedMinutes: 600,
      createdAt: start,
    );

    final service = DailyPlanGenerationService();

    final plan = await service.generateAndSaveDailyPlan(
      tasks: [task],
      availableStart: start,
      availableEnd: end,
    );

    final existingStart = nextDay;
    final existingEnd = nextDay.add(const Duration(hours: 1));

    for (final block in plan) {
      expect(
        block.startTime.isBefore(existingEnd) &&
            block.endTime.isAfter(existingStart),
        isFalse,
        reason: 'Generated blocks must not overlap following-day appointments.',
      );
    }
  });

  test('counts existing same-task work on following days', () async {
    final start = DateTime(2026, 9, 22, 8, 0);
    final nextDay = DateTime(2026, 9, 23, 8, 0);
    final end = DateTime(2026, 9, 23, 12, 0);

    final task = Task(
      id: 'multi_day_partial_task',
      title: 'Physics Revision',
      estimatedMinutes: 60,
      createdAt: start,
    );

    await ScheduleRepository.instance.addScheduledTask(
      ScheduledTask(
        id: 'next_day_partial_work',
        taskId: task.id,
        startTime: nextDay,
        endTime: nextDay.add(const Duration(minutes: 30)),
      ),
    );

    final service = DailyPlanGenerationService();

    final plan = await service.generateAndSaveDailyPlan(
      tasks: [task],
      availableStart: start,
      availableEnd: end,
    );

    final generatedWorkMinutes = plan.fold<int>(
      0,
      (total, block) => total + block.duration.inMinutes,
    );

    expect(generatedWorkMinutes, 30);
  });

}
