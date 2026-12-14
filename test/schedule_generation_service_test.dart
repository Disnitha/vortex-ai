import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:vortex_ai/core/services/schedule_repository.dart';
import 'package:vortex_ai/features/scheduler/ai_scheduler/schedule_generation_service.dart';
import 'package:vortex_ai/models/task.dart';
import 'package:vortex_ai/models/scheduled_task.dart';
import 'package:vortex_ai/features/scheduler/time_blocking/time_block.dart';

void main() {
  late Directory testDirectory;

  setUpAll(() async {
    testDirectory = await Directory.systemTemp.createTemp('vortex_ai_test_');

    Hive.init(testDirectory.path);
  });

  tearDownAll(() async {
    await Hive.close();

    if (await testDirectory.exists()) {
      await testDirectory.delete(recursive: true);
    }
  });

  group('ScheduleGenerationService', () {
    test('generates and saves scheduled tasks', () async {
      final repository = ScheduleRepository.instance;

      await repository.init();

      final service = ScheduleGenerationService(scheduleRepository: repository);

      final task = Task(
        id: 'schedule_test_task',
        title: 'Physics Revision',
        priority: TaskPriority.high,
        estimatedMinutes: 60,
        createdAt: DateTime.now(),
      );

      final start = DateTime(2026, 9, 22, 9, 0);
      final end = DateTime(2026, 9, 22, 12, 0);

      final result = await service.generateAndSaveSchedule(
        tasks: [task],
        availableStart: start,
        availableEnd: end,
      );

      expect(result.length, 1);
      expect(result.first.taskId, task.id);

      final savedTasks = repository.getScheduledTasksForDate(start);

      expect(
        savedTasks.any((scheduledTask) => scheduledTask.taskId == task.id),
        isTrue,
      );
    });

    test(
      'does not create duplicate blocks when generating repeatedly',
      () async {
        final repository = ScheduleRepository.instance;
        await repository.clearAll();

        final service = ScheduleGenerationService(
          scheduleRepository: repository,
        );

        final task = Task(
          id: 'second_test_task',
          title: 'ICT Assignment',
          priority: TaskPriority.medium,
          estimatedMinutes: 60,
          createdAt: DateTime.now(),
        );

        final start = DateTime(2026, 9, 23, 9, 0);
        final end = DateTime(2026, 9, 23, 12, 0);

        final firstResult = await service.generateAndSaveSchedule(
          tasks: [task],
          availableStart: start,
          availableEnd: end,
        );

        final secondResult = await service.generateAndSaveSchedule(
          tasks: [task],
          availableStart: start,
          availableEnd: end,
        );

        expect(firstResult, hasLength(1));
        expect(secondResult, isEmpty);

        final savedTasks = repository.getScheduledTasksForDate(start);

        final taskBlocks = savedTasks
            .where((block) => block.taskId == task.id)
            .toList();

        expect(taskBlocks, hasLength(1));
      },
    );

    test('automatically schedules a task into an available slot', () async {
      final service = ScheduleGenerationService();

      final task = Task(
        id: 'auto_task',
        title: 'Automatic Task',
        priority: TaskPriority.high,
        estimatedMinutes: 60,
        createdAt: DateTime.now(),
      );

      final start = DateTime(2026, 9, 24, 9, 0);
      final end = DateTime(2026, 9, 24, 12, 0);

      final result = await service.scheduleTaskAutomatically(
        task: task,
        availableStart: start,
        availableEnd: end,
      );

      expect(result, isNotNull);
      expect(result!.taskId, 'auto_task');
      expect(result.startTime, start);
      expect(result.endTime, DateTime(2026, 9, 24, 10, 0));
    });

    test('does not automatically schedule a task after its deadline', () async {
      final service = ScheduleGenerationService();

      final task = Task(
        id: 'deadline_task',
        title: 'Deadline Task',
        priority: TaskPriority.high,
        estimatedMinutes: 60,
        deadline: DateTime(2026, 9, 25, 9, 30),
        createdAt: DateTime.now(),
      );

      final start = DateTime(2026, 9, 25, 9, 0);
      final end = DateTime(2026, 9, 25, 12, 0);

      final result = await service.scheduleTaskAutomatically(
        task: task,
        availableStart: start,
        availableEnd: end,
      );

      expect(result, isNull);
    });
    test('reschedules an edited task with its updated duration', () async {
      final repository = ScheduleRepository.instance;

      final service = ScheduleGenerationService(scheduleRepository: repository);

      final originalTask = Task(
        id: 'edit_schedule_task',
        title: 'Physics Revision',
        priority: TaskPriority.high,
        estimatedMinutes: 60,
        createdAt: DateTime.now(),
      );

      final start = DateTime(2026, 9, 26, 9, 0);
      final end = DateTime(2026, 9, 26, 14, 0);

      final originalSchedule = await service.scheduleTaskAutomatically(
        task: originalTask,
        availableStart: start,
        availableEnd: end,
      );

      expect(originalSchedule, isNotNull);
      expect(originalSchedule!.endTime, DateTime(2026, 9, 26, 10, 0));

      await repository.removeScheduledTask(originalSchedule.id);

      final updatedTask = originalTask.copyWith(estimatedMinutes: 180);

      final updatedSchedule = await service.scheduleTaskAutomatically(
        task: updatedTask,
        availableStart: start,
        availableEnd: end,
      );

      expect(updatedSchedule, isNotNull);
      expect(updatedSchedule!.startTime, DateTime(2026, 9, 26, 9, 0));
      expect(updatedSchedule.endTime, DateTime(2026, 9, 26, 12, 0));
    });
    test('generates a schedule that can be evaluated for quality', () async {
      final repository = ScheduleRepository.instance;

      await repository.clearAll();

      final service = ScheduleGenerationService(scheduleRepository: repository);

      final tasks = [
        Task(
          id: 'quality_physics',
          title: 'Physics',
          priority: TaskPriority.high,
          estimatedMinutes: 120,
          createdAt: DateTime.now(),
        ),
        Task(
          id: 'quality_ict',
          title: 'ICT',
          priority: TaskPriority.medium,
          estimatedMinutes: 60,
          createdAt: DateTime.now(),
        ),
      ];

      final start = DateTime(2026, 10, 6, 9, 0);
      final end = DateTime(2026, 10, 6, 14, 0);

      final result = await service.generateAndSaveSchedule(
        tasks: tasks,
        availableStart: start,
        availableEnd: end,
      );

      expect(result, isNotEmpty);

      expect(result.any((block) => block.taskId == 'quality_physics'), isTrue);

      expect(result.any((block) => block.taskId == 'quality_ict'), isTrue);
    });

    test('generates and saves interval breaks', () async {
      final repository = ScheduleRepository.instance;
      await repository.init();
      await repository.clearAll();

      final service = ScheduleGenerationService(scheduleRepository: repository);

      final start = DateTime(2026, 10, 12, 8, 0);
      final end = DateTime(2026, 10, 12, 12, 0);

      final task = Task(
        id: 'interval_persistence_task',
        title: 'Long study session',
        estimatedMinutes: 120,
        createdAt: start,
      );

      final result = await service.generateScheduleWithQuality(
        tasks: [task],
        availableStart: start,
        availableEnd: end,
        enableBreaks: true,
      );

      expect(result.blocks.any((block) => block.isBreak), isTrue);

      final savedTasks = repository.getScheduledTasksForDate(start);

      expect(
        savedTasks.any(
          (scheduledTask) =>
              scheduledTask.blockType == ScheduledBlockType.shortBreak ||
              scheduledTask.blockType == ScheduledBlockType.longBreak,
        ),
        isTrue,
      );
    });
    test(
      'schedules the remaining duration of a partially scheduled task',
      () async {
        final repository = ScheduleRepository.instance;
        await repository.clearAll();

        final service = ScheduleGenerationService(
          scheduleRepository: repository,
        );

        final start = DateTime(2026, 11, 10, 9, 0);
        final end = DateTime(2026, 11, 10, 14, 0);

        final task = Task(
          id: 'partial_schedule_task',
          title: 'Physics Revision',
          estimatedMinutes: 120,
          createdAt: start,
        );

        await repository.addScheduledTask(
          ScheduledTask(
            id: 'partial_existing_block',
            taskId: task.id,
            startTime: start,
            endTime: start.add(const Duration(minutes: 60)),
          ),
        );

        final result = await service.generateScheduleWithQuality(
          tasks: [task],
          availableStart: start,
          availableEnd: end,
        );

        expect(
          result.blocks.any((block) => block.id == 'partial_existing_block'),
          isFalse,
        );

        final newTaskBlocks = result.blocks
            .where(
              (block) =>
                  block.taskId == task.id &&
                  block.id != 'partial_existing_block',
            )
            .toList();

        expect(newTaskBlocks, hasLength(1));
        expect(newTaskBlocks.first.duration, const Duration(minutes: 60));
        expect(newTaskBlocks.first.startTime, DateTime(2026, 11, 10, 10, 0));
        expect(newTaskBlocks.first.endTime, DateTime(2026, 11, 10, 11, 0));

        final savedBlocks = repository.getScheduledTasksForDate(start);

        final totalScheduledMinutes = savedBlocks
            .where((block) => block.taskId == task.id)
            .fold<int>(0, (total, block) => total + block.duration.inMinutes);

        expect(totalScheduledMinutes, 120);
      },
    );

    test('does not reschedule a fully scheduled task', () async {
      final repository = ScheduleRepository.instance;
      await repository.clearAll();

      final service = ScheduleGenerationService(scheduleRepository: repository);

      final start = DateTime(2026, 11, 12, 9, 0);
      final end = DateTime(2026, 11, 12, 14, 0);

      final task = Task(
        id: 'fully_scheduled_task',
        title: 'Complete Physics Revision',
        estimatedMinutes: 120,
        createdAt: start,
      );

      final existingBlock = ScheduledTask(
        id: 'fully_scheduled_existing_block',
        taskId: task.id,
        startTime: start,
        endTime: start.add(const Duration(minutes: 120)),
      );

      await repository.addScheduledTask(existingBlock);

      final result = await service.generateScheduleWithQuality(
        tasks: [task],
        availableStart: start,
        availableEnd: end,
      );

      expect(result.blocks, isEmpty);

      final savedBlocks = repository.getScheduledTasksForDate(start);

      expect(
        savedBlocks.where((block) => block.taskId == task.id),
        hasLength(1),
      );

      expect(savedBlocks.first.id, existingBlock.id);
    });
    test('does not schedule completed or missed tasks', () async {
      final repository = ScheduleRepository.instance;
      await repository.clearAll();

      final service = ScheduleGenerationService(scheduleRepository: repository);

      final start = DateTime(2026, 11, 13, 9, 0);
      final end = DateTime(2026, 11, 13, 14, 0);

      final completedTask = Task(
        id: 'completed_edge_task',
        title: 'Completed Mathematics',
        status: TaskStatus.completed,
        estimatedMinutes: 60,
        createdAt: start,
      );

      final missedTask = Task(
        id: 'missed_edge_task',
        title: 'Missed ICT Assignment',
        status: TaskStatus.missed,
        estimatedMinutes: 60,
        createdAt: start,
      );

      final result = await service.generateScheduleWithQuality(
        tasks: [completedTask, missedTask],
        availableStart: start,
        availableEnd: end,
      );

      expect(result.blocks, isEmpty);
      expect(repository.getScheduledTasksForDate(start), isEmpty);
    });
    test(
      'does not generate blocks when the available window is invalid',
      () async {
        final repository = ScheduleRepository.instance;
        await repository.clearAll();

        final service = ScheduleGenerationService(
          scheduleRepository: repository,
        );

        final start = DateTime(2026, 11, 14, 14, 0);
        final end = DateTime(2026, 11, 14, 9, 0);

        final task = Task(
          id: 'invalid_window_task',
          title: 'Invalid Window Test',
          estimatedMinutes: 60,
          createdAt: start,
        );

        final result = await service.generateScheduleWithQuality(
          tasks: [task],
          availableStart: start,
          availableEnd: end,
        );

        expect(result.blocks, isEmpty);
        expect(repository.getScheduledTasksForDate(start), isEmpty);
      },
    );
    test('includes in-progress tasks when generating a schedule', () async {
      final repository = ScheduleRepository.instance;
      await repository.clearAll();

      final service = ScheduleGenerationService(scheduleRepository: repository);

      final start = DateTime(2026, 11, 11, 9, 0);
      final end = DateTime(2026, 11, 11, 12, 0);

      final task = Task(
        id: 'in_progress_schedule_task',
        title: 'Continue Mathematics',
        priority: TaskPriority.high,
        status: TaskStatus.inProgress,
        estimatedMinutes: 60,
        createdAt: start,
      );

      final result = await service.generateScheduleWithQuality(
        tasks: [task],
        availableStart: start,
        availableEnd: end,
      );

      expect(result.blocks.any((block) => block.taskId == task.id), isTrue);

      final savedBlocks = repository.getScheduledTasksForDate(start);

      expect(savedBlocks.any((block) => block.taskId == task.id), isTrue);
    });
    test('does not exceed the available time when scheduling a task', () async {
      final repository = ScheduleRepository.instance;
      await repository.clearAll();

      final service = ScheduleGenerationService(scheduleRepository: repository);

      final start = DateTime(2026, 11, 15, 9, 0);
      final end = DateTime(2026, 11, 15, 10, 0);

      final task = Task(
        id: 'limited_time_task',
        title: 'Mathematics Practice',
        estimatedMinutes: 120,
        createdAt: start,
      );

      final result = await service.generateScheduleWithQuality(
        tasks: [task],
        availableStart: start,
        availableEnd: end,
      );

      expect(result.blocks, isEmpty);

      final savedBlocks = repository.getScheduledTasksForDate(start);

      expect(savedBlocks, isEmpty);
    });
    test(
      'does not schedule the same task twice when duplicate IDs are provided',
      () async {
        final repository = ScheduleRepository.instance;
        await repository.clearAll();

        final service = ScheduleGenerationService(
          scheduleRepository: repository,
        );

        final start = DateTime(2026, 11, 16, 9, 0);
        final end = DateTime(2026, 11, 16, 12, 0);

        final firstTask = Task(
          id: 'duplicate_task',
          title: 'Physics Revision',
          estimatedMinutes: 60,
          createdAt: start,
        );

        final duplicateTask = Task(
          id: 'duplicate_task',
          title: 'Physics Revision',
          estimatedMinutes: 60,
          createdAt: start,
        );

        final result = await service.generateScheduleWithQuality(
          tasks: [firstTask, duplicateTask],
          availableStart: start,
          availableEnd: end,
        );

        final taskBlocks = result.blocks
            .where((block) => block.taskId == firstTask.id && !block.isBreak)
            .toList();

        expect(taskBlocks, hasLength(1));

        final savedBlocks = repository.getScheduledTasksForDate(start);

        expect(
          savedBlocks.where(
            (block) => block.taskId == firstTask.id && !block.isBreak,
          ),
          hasLength(1),
        );
      },
    );

    test(
      'does not double-count overlapping scheduled work for the same task',
      () async {
        final repository = ScheduleRepository.instance;
        await repository.clearAll();

        final service = ScheduleGenerationService(
          scheduleRepository: repository,
        );

        final start = DateTime(2026, 11, 17, 9, 0);
        final end = DateTime(2026, 11, 17, 14, 0);

        final task = Task(
          id: 'overlapping_existing_task',
          title: 'Overlapping Schedule Test',
          estimatedMinutes: 120,
          createdAt: start,
        );

        await repository.addScheduledTask(
          ScheduledTask(
            id: 'overlap_block_one',
            taskId: task.id,
            startTime: start,
            endTime: start.add(const Duration(minutes: 60)),
          ),
        );

        await repository.addScheduledTask(
          ScheduledTask(
            id: 'overlap_block_two',
            taskId: task.id,
            startTime: start.add(const Duration(minutes: 30)),
            endTime: start.add(const Duration(minutes: 90)),
          ),
        );

        final result = await service.generateScheduleWithQuality(
          tasks: [task],
          availableStart: start,
          availableEnd: end,
        );

        final newWorkBlocks = result.blocks
            .where((block) => block.taskId == task.id && !block.isBreak)
            .toList();

        expect(newWorkBlocks, hasLength(1));
        expect(newWorkBlocks.first.duration, const Duration(minutes: 30));
        expect(newWorkBlocks.first.startTime, DateTime(2026, 11, 17, 10, 30));
      },
    );

    test('protects existing scheduled blocks on the following day', () async {
      final repository = ScheduleRepository.instance;
      await repository.clearAll();

      final service = ScheduleGenerationService(scheduleRepository: repository);

      final start = DateTime(2026, 11, 18, 23, 0);
      final end = DateTime(2026, 11, 19, 2, 0);

      final existingBlock = ScheduledTask(
        id: 'next_day_protected_block',
        taskId: 'another_task',
        startTime: DateTime(2026, 11, 19, 0, 0),
        endTime: DateTime(2026, 11, 19, 1, 0),
      );

      await repository.addScheduledTask(existingBlock);

      final task = Task(
        id: 'overnight_generation_task',
        title: 'Overnight Task',
        estimatedMinutes: 120,
        createdAt: start,
      );

      final result = await service.generateScheduleWithQuality(
        tasks: [task],
        availableStart: start,
        availableEnd: end,
      );

      final overlapsProtectedBlock = result.blocks.any(
        (block) =>
            block.startTime.isBefore(existingBlock.endTime) &&
            block.endTime.isAfter(existingBlock.startTime),
      );

      expect(overlapsProtectedBlock, isFalse);
    });

    test(
      'does not schedule over existing blocks belonging to other tasks',
      () async {
        final repository = ScheduleRepository.instance;
        await repository.clearAll();

        final service = ScheduleGenerationService(
          scheduleRepository: repository,
        );

        final start = DateTime(2026, 11, 20, 9, 0);
        final end = DateTime(2026, 11, 20, 12, 0);

        final existingBlock = ScheduledTask(
          id: 'another_task_protected_block',
          taskId: 'another_existing_task',
          startTime: start,
          endTime: start.add(const Duration(minutes: 60)),
        );

        await repository.addScheduledTask(existingBlock);

        final task = Task(
          id: 'protected_slot_test_task',
          title: 'Protected Slot Test',
          estimatedMinutes: 60,
          createdAt: start,
        );

        final result = await service.generateScheduleWithQuality(
          tasks: [task],
          availableStart: start,
          availableEnd: end,
        );

        final workBlocks = result.blocks
            .where((block) => block.taskId == task.id && !block.isBreak)
            .toList();

        expect(workBlocks, hasLength(1));
        expect(workBlocks.first.startTime, DateTime(2026, 11, 20, 10, 0));
        expect(workBlocks.first.endTime, DateTime(2026, 11, 20, 11, 0));
      },
    );
    test(
      'counts only the portion of an existing block inside the planning window',
      () async {
        final repository = ScheduleRepository.instance;
        await repository.clearAll();

        final service = ScheduleGenerationService(
          scheduleRepository: repository,
        );

        final start = DateTime(2026, 12, 1, 9, 0);
        final end = DateTime(2026, 12, 1, 12, 0);

        final task = Task(
          id: 'partial_window_schedule_task',
          title: 'Physics Revision',
          estimatedMinutes: 60,
          createdAt: start,
        );

        await repository.addScheduledTask(
          ScheduledTask(
            id: 'partial_window_existing_block',
            taskId: task.id,
            startTime: start.subtract(const Duration(minutes: 30)),
            endTime: start.add(const Duration(minutes: 30)),
          ),
        );

        final result = await service.generateScheduleWithQuality(
          tasks: [task],
          availableStart: start,
          availableEnd: end,
        );

        final newWork = result.blocks
            .where((block) => block.taskId == task.id && !block.isBreak)
            .toList();

        expect(newWork, hasLength(1));
        expect(newWork.single.duration, const Duration(minutes: 30));
        expect(newWork.single.startTime, DateTime(2026, 12, 1, 9, 30));
        expect(newWork.single.endTime, DateTime(2026, 12, 1, 10, 0));
      },
    );

    test(
      'does not count an existing block completely outside the planning window',
      () async {
        final repository = ScheduleRepository.instance;
        await repository.clearAll();

        final service = ScheduleGenerationService(
          scheduleRepository: repository,
        );

        final start = DateTime(2026, 12, 2, 9, 0);
        final end = DateTime(2026, 12, 2, 12, 0);

        final task = Task(
          id: 'outside_window_schedule_task',
          title: 'ICT Revision',
          estimatedMinutes: 60,
          createdAt: start,
        );

        await repository.addScheduledTask(
          ScheduledTask(
            id: 'outside_window_existing_block',
            taskId: task.id,
            startTime: start.subtract(const Duration(hours: 1)),
            endTime: start.subtract(const Duration(minutes: 30)),
          ),
        );

        final result = await service.generateScheduleWithQuality(
          tasks: [task],
          availableStart: start,
          availableEnd: end,
        );

        final newWork = result.blocks
            .where((block) => block.taskId == task.id && !block.isBreak)
            .toList();

        expect(newWork, hasLength(1));
        expect(newWork.single.duration, const Duration(minutes: 60));
        expect(newWork.single.startTime, start);
        expect(newWork.single.endTime, start.add(const Duration(minutes: 60)));
      },
    );

    test('counts only the portion of an existing block before the planning window ends', () async {
      final repository = ScheduleRepository.instance;
      await repository.clearAll();

      final service = ScheduleGenerationService(scheduleRepository: repository);

      final start = DateTime(2026, 12, 3, 9, 0);
      final end = DateTime(2026, 12, 3, 12, 0);

      final task = Task(
        id: 'end_boundary_schedule_task',
        title: 'Mathematics Revision',
        estimatedMinutes: 60,
        createdAt: start,
      );

      await repository.addScheduledTask(
        ScheduledTask(
          id: 'end_boundary_existing_block',
          taskId: task.id,
          startTime: end.subtract(const Duration(minutes: 30)),
          endTime: end.add(const Duration(minutes: 30)),
        ),
      );

      final result = await service.generateScheduleWithQuality(
        tasks: [task],
        availableStart: start,
        availableEnd: end,
      );

      final newWork = result.blocks
          .where((block) => block.taskId == task.id && !block.isBreak)
          .toList();

      expect(newWork, hasLength(1));
      expect(newWork.single.duration, const Duration(minutes: 30));
      expect(newWork.single.startTime, start);
      expect(newWork.single.endTime, start.add(const Duration(minutes: 30)));
    });

    test(
      'preserves existing scheduled block details during generation',
      () async {
        final repository = ScheduleRepository.instance;
        await repository.clearAll();

        final service = ScheduleGenerationService(
          scheduleRepository: repository,
        );

        final start = DateTime(2026, 12, 14, 9, 0);
        final end = DateTime(2026, 12, 14, 14, 0);

        final appointment = ScheduledTask(
          id: 'protected_appointment',
          taskId: 'external_meeting',
          startTime: start.add(const Duration(hours: 1)),
          endTime: start.add(const Duration(hours: 2)),
          blockType: ScheduledBlockType.task,
        );

        await repository.addScheduledTask(appointment);

        final task = Task(
          id: 'new_generation_task',
          title: 'Physics Revision',
          estimatedMinutes: 60,
          createdAt: start,
        );

        final result = await service.generateScheduleWithQuality(
          tasks: [task],
          availableStart: start,
          availableEnd: end,
        );

        final savedAppointment = repository.scheduledTasks.firstWhere(
          (block) => block.id == appointment.id,
        );

        expect(savedAppointment.id, appointment.id);
        expect(savedAppointment.taskId, appointment.taskId);
        expect(savedAppointment.startTime, appointment.startTime);
        expect(savedAppointment.endTime, appointment.endTime);
        expect(savedAppointment.blockType, appointment.blockType);

        expect(result.blocks, isNotEmpty);

        for (final generated in result.blocks) {
          expect(
            generated.overlaps(
              TimeBlock(
                id: appointment.id,
                taskId: appointment.taskId,
                startTime: appointment.startTime,
                endTime: appointment.endTime,
                blockType: appointment.blockType,
              ),
            ),
            isFalse,
          );
        }
      },
    );
  });
}
