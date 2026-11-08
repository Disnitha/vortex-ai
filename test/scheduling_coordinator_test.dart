import 'package:flutter_test/flutter_test.dart';

import 'package:vortex_ai/features/scheduler/ai_scheduler/scheduling_coordinator.dart';
import 'package:vortex_ai/features/scheduler/time_blocking/time_block.dart';
import 'package:vortex_ai/models/task.dart';
import 'package:vortex_ai/models/scheduled_task.dart';

void main() {
  final coordinator = SchedulingCoordinator();

  group('SchedulingCoordinator', () {
    test('schedules a task when it fits exactly', () {
      final start = DateTime(2026, 9, 23, 8, 0);
      final end = DateTime(2026, 9, 23, 9, 0);

      final task = Task(
        id: '1',
        title: 'One hour task',
        estimatedMinutes: 60,
        createdAt: start,
      );

      final result = coordinator.generateSchedule(
        tasks: [task],
        availableStart: start,
        availableEnd: end,
      );

      expect(result.length, 1);
      expect(result.first.startTime, start);
      expect(result.first.endTime, end);
    });

    test('does not schedule a task that is too long', () {
      final start = DateTime(2026, 9, 23, 8, 0);
      final end = DateTime(2026, 9, 23, 9, 0);

      final task = Task(
        id: '1',
        title: 'Two hour task',
        estimatedMinutes: 120,
        createdAt: start,
      );

      final result = coordinator.generateSchedule(
        tasks: [task],
        availableStart: start,
        availableEnd: end,
      );

      expect(result, isEmpty);
    });

    test('does not create overlapping blocks', () {
      final start = DateTime(2026, 9, 23, 8, 0);
      final end = DateTime(2026, 9, 23, 12, 0);

      final firstTask = Task(
        id: '1',
        title: 'First task',
        estimatedMinutes: 120,
        createdAt: start,
      );

      final secondTask = Task(
        id: '2',
        title: 'Second task',
        estimatedMinutes: 120,
        createdAt: start,
      );

      final result = coordinator.generateSchedule(
        tasks: [firstTask, secondTask],
        availableStart: start,
        availableEnd: end,
      );

      expect(result.length, 2);
      expect(result[0].overlaps(result[1]), isFalse);
    });

    test('respects existing scheduled blocks', () {
      final start = DateTime(2026, 9, 23, 8, 0);
      final end = DateTime(2026, 9, 23, 12, 0);

      final existingBlock = TimeBlock(
        id: 'existing',
        taskId: 'existing-task',
        startTime: DateTime(2026, 9, 23, 8, 0),
        endTime: DateTime(2026, 9, 23, 10, 0),
      );

      final task = Task(
        id: '1',
        title: 'New task',
        estimatedMinutes: 60,
        createdAt: start,
      );

      final result = coordinator.generateSchedule(
        tasks: [task],
        availableStart: start,
        availableEnd: end,
        existingBlocks: [existingBlock],
      );

      expect(result.length, 2);

      final newBlock = result.firstWhere((block) => block.taskId == '1');

      expect(newBlock.startTime, DateTime(2026, 9, 23, 10, 0));

      expect(newBlock.endTime, DateTime(2026, 9, 23, 11, 0));
    });

    test('schedules smaller tasks when a larger task cannot fit', () {
      final start = DateTime(2026, 9, 23, 8, 0);
      final end = DateTime(2026, 9, 23, 10, 0);

      final largeTask = Task(
        id: '1',
        title: 'Large task',
        estimatedMinutes: 180,
        priority: TaskPriority.high,
        createdAt: start,
      );

      final smallTask = Task(
        id: '2',
        title: 'Small task',
        estimatedMinutes: 60,
        priority: TaskPriority.medium,
        createdAt: start,
      );

      final result = coordinator.generateSchedule(
        tasks: [largeTask, smallTask],
        availableStart: start,
        availableEnd: end,
      );

      expect(result.length, 1);
      expect(result.first.taskId, '2');
    });
    test('keeps task priority higher than workload balancing', () {
      final start = DateTime(2026, 9, 23, 8, 0);
      final end = DateTime(2026, 9, 23, 13, 0);

      final urgentLongTask = Task(
        id: '1',
        title: 'Urgent long task',
        priority: TaskPriority.urgent,
        estimatedMinutes: 120,
        createdAt: start,
      );

      final lowShortTask = Task(
        id: '2',
        title: 'Short task',
        priority: TaskPriority.low,
        estimatedMinutes: 60,
        createdAt: start,
      );

      final result = coordinator.generateSchedule(
        tasks: [urgentLongTask, lowShortTask],
        availableStart: start,
        availableEnd: end,
      );

      expect(result.length, 2);
      expect(result.first.taskId, '1');
      expect(result.first.startTime, start);
    });

    test('schedules multiple tasks without overlap', () {
      final start = DateTime(2026, 9, 23, 8, 0);
      final end = DateTime(2026, 9, 23, 14, 0);

      final tasks = [
        Task(
          id: '1',
          title: 'Long task',
          priority: TaskPriority.high,
          estimatedMinutes: 120,
          createdAt: start,
        ),
        Task(
          id: '2',
          title: 'Short task',
          priority: TaskPriority.medium,
          estimatedMinutes: 60,
          createdAt: start,
        ),
        Task(
          id: '3',
          title: 'Another task',
          priority: TaskPriority.medium,
          estimatedMinutes: 120,
          createdAt: start,
        ),
      ];

      final result = coordinator.generateSchedule(
        tasks: tasks,
        availableStart: start,
        availableEnd: end,
      );

      for (var i = 0; i < result.length; i++) {
        for (var j = i + 1; j < result.length; j++) {
          expect(result[i].overlaps(result[j]), isFalse);
        }
      }
    });

    test('prioritizes urgent tasks over tasks with distant deadlines', () {
      final start = DateTime(2026, 9, 23, 8, 0);
      final end = DateTime(2026, 9, 23, 12, 0);

      final tasks = [
        Task(
          id: 'ict',
          title: 'ICT assignment',
          priority: TaskPriority.low,
          estimatedMinutes: 60,
          deadline: DateTime(2026, 9, 28, 8, 0),
          createdAt: start,
        ),
        Task(
          id: 'physics',
          title: 'Physics revision',
          priority: TaskPriority.urgent,
          estimatedMinutes: 60,
          createdAt: start,
        ),
      ];

      final result = coordinator.generateSchedule(
        tasks: tasks,
        availableStart: start,
        availableEnd: end,
      );

      final workBlocks = result.where((block) => !block.isBreak).toList()
        ..sort((a, b) => a.startTime.compareTo(b.startTime));

      expect(workBlocks, hasLength(2));
      expect(workBlocks.first.taskId, 'physics');
    });

    test('respects urgent deadline over workload preference', () {
      final start = DateTime(2026, 9, 23, 8, 0);
      final end = DateTime(2026, 9, 23, 13, 0);

      final now = DateTime(2026, 9, 23, 8, 0);

      final urgentTask = Task(
        id: '1',
        title: 'Urgent task',
        priority: TaskPriority.medium,
        estimatedMinutes: 120,
        deadline: now.add(const Duration(hours: 4)),
        createdAt: start,
      );

      final shortTask = Task(
        id: '2',
        title: 'Short task',
        priority: TaskPriority.medium,
        estimatedMinutes: 30,
        deadline: now.add(const Duration(days: 2)),
        createdAt: start,
      );

      final result = coordinator.generateSchedule(
        tasks: [shortTask, urgentTask],
        availableStart: start,
        availableEnd: end,
      );

      expect(result.length, 2);
      expect(result.first.taskId, '1');
    });

    test('adds a short break when interval breaks are enabled', () {
      final start = DateTime(2026, 9, 23, 8, 0);
      final end = DateTime(2026, 9, 23, 12, 0);

      final tasks = [
        Task(
          id: '1',
          title: 'First task',
          estimatedMinutes: 60,
          createdAt: start,
        ),
        Task(
          id: '2',
          title: 'Second task',
          estimatedMinutes: 60,
          createdAt: start,
        ),
      ];

      final result = coordinator.generateSchedule(
        tasks: tasks,
        availableStart: start,
        availableEnd: end,
        enableBreaks: true,
      );

      final breaks = result.where((block) => block.isBreak).toList();

      expect(breaks, isNotEmpty);
      expect(breaks.first.blockType, ScheduledBlockType.shortBreak);

      for (var i = 0; i < result.length; i++) {
        expect(result[i].startTime.isBefore(start), isFalse);
        expect(result[i].endTime.isAfter(end), isFalse);

        for (var j = i + 1; j < result.length; j++) {
          expect(result[i].overlaps(result[j]), isFalse);
        }
      }
    });

    test('splits a long task into work sessions with breaks', () {
      final start = DateTime(2026, 9, 23, 8, 0);
      final end = DateTime(2026, 9, 23, 12, 0);

      final task = Task(
        id: 'long-task',
        title: 'Long task',
        estimatedMinutes: 120,
        createdAt: start,
      );

      final result = coordinator.generateSchedule(
        tasks: [task],
        availableStart: start,
        availableEnd: end,
        enableBreaks: true,
      );

      final workBlocks = result.where((block) => !block.isBreak).toList()
        ..sort((a, b) => a.startTime.compareTo(b.startTime));

      final breakBlocks = result.where((block) => block.isBreak).toList();

      expect(workBlocks.length, 3);
      expect(workBlocks.map((block) => block.duration.inMinutes).toList(), [
        50,
        50,
        20,
      ]);
      expect(breakBlocks.length, 2);
      expect(workBlocks.every((block) => block.taskId == 'long-task'), isTrue);
    });

    test('does not keep partial work when a task cannot be fully scheduled with breaks', () {
      final start = DateTime(2026, 9, 23, 8, 0);
      final end = DateTime(2026, 9, 23, 9, 30);

      final task = Task(
        id: 'partial-task',
        title: 'Task requiring two sessions',
        estimatedMinutes: 100,
        createdAt: start,
      );

      final result = coordinator.generateSchedule(
        tasks: [task],
        availableStart: start,
        availableEnd: end,
        enableBreaks: true,
      );

      expect(result.where((block) => !block.isBreak), isEmpty);
    });

    test('does not keep breaks when a task cannot be fully scheduled', () {
      final start = DateTime(2026, 9, 23, 8, 0);
      final end = DateTime(2026, 9, 23, 9, 30);

      final task = Task(
        id: 'partial-task',
        title: 'Task requiring two sessions',
        estimatedMinutes: 100,
        createdAt: start,
      );

      final result = coordinator.generateSchedule(
        tasks: [task],
        availableStart: start,
        availableEnd: end,
        enableBreaks: true,
      );

      expect(result, isEmpty);
    });
    test('does not overlap existing events when scheduling with breaks', () {
      final start = DateTime(2026, 9, 23, 8, 0);
      final end = DateTime(2026, 9, 23, 12, 0);

      final appointment = TimeBlock(
        id: 'appointment',
        taskId: 'appointment-task',
        startTime: DateTime(2026, 9, 23, 9, 0),
        endTime: DateTime(2026, 9, 23, 10, 0),
      );

      final task = Task(
        id: 'break-test-task',
        title: 'Task with breaks',
        estimatedMinutes: 100,
        createdAt: start,
      );

      final result = coordinator.generateSchedule(
        tasks: [task],
        availableStart: start,
        availableEnd: end,
        existingBlocks: [appointment],
        enableBreaks: true,
      );

      for (final block in result) {
        if (block.id == appointment.id) continue;
        expect(block.overlaps(appointment), isFalse);
      }
    });

    test('does not add a break after the final work session', () {
      final start = DateTime(2026, 9, 23, 8, 0);
      final end = DateTime(2026, 9, 23, 10, 0);

      final task = Task(
        id: 'final-session-task',
        title: 'Single session task',
        estimatedMinutes: 30,
        createdAt: start,
        deadline: DateTime(2026, 9, 23, 9, 0),
      );

      final result = coordinator.generateSchedule(
        tasks: [task],
        availableStart: start,
        availableEnd: end,
        enableBreaks: true,
      );

      final workBlocks = result.where((block) => !block.isBreak).toList();
      final breakBlocks = result.where((block) => block.isBreak).toList();

      expect(workBlocks.length, 1);
      expect(workBlocks.single.duration.inMinutes, 30);
      expect(breakBlocks, isEmpty);
    });

    test('finishes work before the task deadline when breaks are enabled', () {
      final start = DateTime(2026, 9, 23, 8, 0);
      final end = DateTime(2026, 9, 23, 12, 0);
      final deadline = DateTime(2026, 9, 23, 9, 0);

      final task = Task(
        id: 'deadline-task',
        title: 'Urgent deadline task',
        estimatedMinutes: 30,
        createdAt: start,
        deadline: deadline,
      );

      final result = coordinator.generateSchedule(
        tasks: [task],
        availableStart: start,
        availableEnd: end,
        enableBreaks: true,
      );

      final workBlocks = result
          .where((block) => block.taskId == task.id && !block.isBreak)
          .toList();

      expect(workBlocks, isNotEmpty);

      for (final block in workBlocks) {
        expect(
          block.endTime.isAfter(deadline),
          isFalse,
          reason: 'Work must not finish after its task deadline.',
        );
      }

      expect(
        workBlocks.last.endTime.isAtSameMomentAs(deadline) ||
            workBlocks.last.endTime.isBefore(deadline),
        isTrue,
      );
    });
    test(
      'does not schedule a task when its deadline is before available start',
      () {
        final start = DateTime(2026, 9, 23, 8, 0);
        final end = DateTime(2026, 9, 23, 12, 0);

        final task = Task(
          id: 'overdue-at-start-task',
          title: 'Already overdue task',
          estimatedMinutes: 30,
          createdAt: start,
          deadline: DateTime(2026, 9, 23, 7, 30),
        );

        final result = coordinator.generateSchedule(
          tasks: [task],
          availableStart: start,
          availableEnd: end,
          enableBreaks: true,
        );

        final taskBlocks = result
            .where((block) => block.taskId == task.id && !block.isBreak)
            .toList();

        expect(
          taskBlocks,
          isEmpty,
          reason: 'A task must not be scheduled after its deadline.',
        );
      },
    );
    test('does not schedule a zero-duration task when breaks are enabled', () {
      final start = DateTime(2026, 9, 23, 8, 0);
      final end = DateTime(2026, 9, 23, 12, 0);

      final task = Task(
        id: 'zero-duration-task',
        title: 'Zero-duration task',
        estimatedMinutes: 0,
        createdAt: start,
      );

      final result = coordinator.generateSchedule(
        tasks: [task],
        availableStart: start,
        availableEnd: end,
        enableBreaks: true,
      );

      final taskBlocks = result
          .where((block) => block.taskId == task.id)
          .toList();

      expect(
        taskBlocks,
        isEmpty,
        reason: 'A zero-duration task must not create work or break blocks.',
      );
    });
    test(
      'does not schedule a negative-duration task when breaks are enabled',
      () {
        final start = DateTime(2026, 9, 23, 8, 0);
        final end = DateTime(2026, 9, 23, 12, 0);

        final task = Task(
          id: 'negative-duration-task',
          title: 'Negative-duration task',
          estimatedMinutes: -30,
          createdAt: start,
        );

        final result = coordinator.generateSchedule(
          tasks: [task],
          availableStart: start,
          availableEnd: end,
          enableBreaks: true,
        );

        final taskBlocks = result
            .where((block) => block.taskId == task.id)
            .toList();

        expect(
          taskBlocks,
          isEmpty,
          reason:
              'A negative-duration task must not create work or break blocks.',
        );
      },
    );

    test(
      'moves a conflicting break after an appointment and completes the task',
      () {
        final start = DateTime(2026, 9, 23, 8, 0);
        final end = DateTime(2026, 9, 23, 12, 0);
        final deadline = DateTime(2026, 9, 23, 11, 0);

        final appointment = TimeBlock(
          id: 'appointment',
          taskId: 'appointment-task',
          startTime: DateTime(2026, 9, 23, 8, 50),
          endTime: DateTime(2026, 9, 23, 9, 10),
        );

        final task = Task(
          id: 'break-reschedule-task',
          title: 'Task with rescheduled break',
          estimatedMinutes: 100,
          createdAt: start,
          deadline: deadline,
        );

        final result = coordinator.generateSchedule(
          tasks: [task],
          availableStart: start,
          availableEnd: end,
          existingBlocks: [appointment],
          enableBreaks: true,
        );

        final workBlocks =
            result
                .where((block) => block.taskId == task.id && !block.isBreak)
                .toList()
              ..sort((a, b) => a.startTime.compareTo(b.startTime));

        final breakBlocks = result.where((block) => block.isBreak).toList();

        expect(workBlocks, isNotEmpty);
        expect(
          workBlocks.fold<int>(
            0,
            (total, block) => total + block.duration.inMinutes,
          ),
          100,
        );

        expect(breakBlocks, isNotEmpty);

        for (final block in workBlocks) {
          expect(block.endTime.isAfter(deadline), isFalse);
        }

        for (final block in [...workBlocks, ...breakBlocks]) {
          expect(block.overlaps(appointment), isFalse);
        }

        expect(result, contains(appointment));
      },
    );
    test('reschedules breaks around multiple existing appointments', () {
      final start = DateTime(2026, 9, 23, 8, 0);
      final end = DateTime(2026, 9, 23, 12, 0);
      final deadline = DateTime(2026, 9, 23, 11, 0);

      final firstAppointment = TimeBlock(
        id: 'appointment-1',
        taskId: 'appointment-task-1',
        startTime: DateTime(2026, 9, 23, 8, 50),
        endTime: DateTime(2026, 9, 23, 9, 10),
      );

      final secondAppointment = TimeBlock(
        id: 'appointment-2',
        taskId: 'appointment-task-2',
        startTime: DateTime(2026, 9, 23, 9, 20),
        endTime: DateTime(2026, 9, 23, 9, 40),
      );

      final task = Task(
        id: 'multiple-appointments-task',
        title: 'Task with multiple appointments',
        estimatedMinutes: 100,
        createdAt: start,
        deadline: deadline,
      );

      final result = coordinator.generateSchedule(
        tasks: [task],
        availableStart: start,
        availableEnd: end,
        existingBlocks: [firstAppointment, secondAppointment],
        enableBreaks: true,
      );

      final workBlocks = result
          .where((block) => block.taskId == task.id && !block.isBreak)
          .toList();

      final breakBlocks = result.where((block) => block.isBreak).toList();

      expect(
        workBlocks.fold<int>(
          0,
          (total, block) => total + block.duration.inMinutes,
        ),
        100,
      );

      expect(breakBlocks, isNotEmpty);

      for (final block in [...workBlocks, ...breakBlocks]) {
        expect(block.overlaps(firstAppointment), isFalse);
        expect(block.overlaps(secondAppointment), isFalse);
      }

      for (final workBlock in workBlocks) {
        expect(workBlock.endTime.isAfter(deadline), isFalse);
      }

      expect(result, contains(firstAppointment));
      expect(result, contains(secondAppointment));
    });
    test('does not schedule partial work when a break conflicts with an existing event', () {
      final start = DateTime(2026, 9, 23, 8, 0);
      final end = DateTime(2026, 9, 23, 12, 0);

      final appointment = TimeBlock(
        id: 'appointment',
        taskId: 'appointment-task',
        startTime: DateTime(2026, 9, 23, 8, 50),
        endTime: DateTime(2026, 9, 23, 9, 10),
      );

      final task = Task(
        id: 'break-conflict-task',
        title: 'Task with break conflict',
        estimatedMinutes: 100,
        createdAt: start,
        deadline: DateTime(2026, 9, 23, 9, 30),
      );

      final result = coordinator.generateSchedule(
        tasks: [task],
        availableStart: start,
        availableEnd: end,
        existingBlocks: [appointment],
        enableBreaks: true,
      );

      expect(result.where((block) => !block.isBreak), hasLength(1));

      expect(result.where((block) => !block.isBreak).single.id, appointment.id);

      expect(result.where((block) => block.isBreak), isEmpty);

      expect(result, contains(appointment));
    });
    test('does not overlap work sessions for different tasks when breaks are enabled', () {
      final start = DateTime(2026, 9, 23, 8, 0);
      final end = DateTime(2026, 9, 23, 12, 0);

      final firstTask = Task(
        id: 'first-task',
        title: 'First task',
        estimatedMinutes: 60,
        createdAt: start,
      );

      final secondTask = Task(
        id: 'second-task',
        title: 'Second task',
        estimatedMinutes: 60,
        createdAt: start,
      );

      final result = coordinator.generateSchedule(
        tasks: [firstTask, secondTask],
        availableStart: start,
        availableEnd: end,
        enableBreaks: true,
      );

      final workBlocks = result.where((block) => !block.isBreak).toList()
        ..sort((a, b) => a.startTime.compareTo(b.startTime));

      expect(workBlocks, isNotEmpty);
      expect(
        workBlocks.map((block) => block.taskId).toSet(),
        containsAll([firstTask.id, secondTask.id]),
      );

      for (var i = 1; i < workBlocks.length; i++) {
        expect(
          workBlocks[i].startTime.isBefore(workBlocks[i - 1].endTime),
          isFalse,
          reason: 'Different tasks must not have overlapping work sessions.',
        );
      }
    });

    test('does not schedule work that cannot finish before its deadline', () {
      final start = DateTime(2026, 9, 23, 8, 0);
      final end = DateTime(2026, 9, 23, 12, 0);
      final deadline = DateTime(2026, 9, 23, 8, 30);

      final task = Task(
        id: 'tight-deadline-task',
        title: 'Task that cannot meet its deadline',
        estimatedMinutes: 60,
        createdAt: start,
        deadline: deadline,
      );

      final result = coordinator.generateSchedule(
        tasks: [task],
        availableStart: start,
        availableEnd: end,
      );

      expect(
        result.where((block) => block.taskId == task.id),
        isEmpty,
        reason: 'Work must not be scheduled beyond its deadline.',
      );
    });

    test('does not schedule a task past its deadline when an appointment blocks the available time', () {
      final start = DateTime(2026, 9, 23, 8, 0);
      final end = DateTime(2026, 9, 23, 12, 0);
      final deadline = DateTime(2026, 9, 23, 9, 0);

      final appointment = TimeBlock(
        id: 'busy-appointment',
        taskId: 'appointment-task',
        startTime: DateTime(2026, 9, 23, 8, 0),
        endTime: DateTime(2026, 9, 23, 8, 45),
      );

      final task = Task(
        id: 'deadline-conflict-task',
        title: 'Task that cannot fit before deadline',
        estimatedMinutes: 60,
        createdAt: start,
        deadline: deadline,
      );

      final result = coordinator.generateSchedule(
        tasks: [task],
        availableStart: start,
        availableEnd: end,
        existingBlocks: [appointment],
      );

      expect(result, contains(appointment));
      expect(
        result.where((block) => block.taskId == task.id),
        isEmpty,
        reason: 'The task cannot fit in the 15 minutes before its deadline.',
      );
    });

    test('schedules a feasible task when another task cannot fit before its deadline', () {
      final start = DateTime(2026, 9, 23, 8, 0);
      final end = DateTime(2026, 9, 23, 10, 0);

      final impossibleTask = Task(
        id: 'impossible-task',
        title: 'Task with an impossible deadline',
        estimatedMinutes: 60,
        createdAt: start,
        deadline: DateTime(2026, 9, 23, 8, 30),
        priority: TaskPriority.urgent,
      );

      final feasibleTask = Task(
        id: 'feasible-task',
        title: 'Task that can be completed',
        estimatedMinutes: 60,
        createdAt: start,
        deadline: DateTime(2026, 9, 23, 10, 0),
        priority: TaskPriority.medium,
      );

      final result = coordinator.generateSchedule(
        tasks: [impossibleTask, feasibleTask],
        availableStart: start,
        availableEnd: end,
      );

      expect(
        result.where((block) => block.taskId == impossibleTask.id),
        isEmpty,
      );
      expect(
        result.where((block) => block.taskId == feasibleTask.id),
        hasLength(1),
      );
    });
    test('preserves input task order when preserveTaskOrder is enabled', () {
      final start = DateTime(2026, 9, 23, 8, 0);
      final end = DateTime(2026, 9, 23, 12, 0);

      final laterDeadlineTask = Task(
        id: 'later',
        title: 'Later deadline',
        estimatedMinutes: 30,
        deadline: DateTime(2026, 9, 25),
        createdAt: start,
      );

      final earlierDeadlineTask = Task(
        id: 'earlier',
        title: 'Earlier deadline',
        estimatedMinutes: 30,
        deadline: DateTime(2026, 9, 24),
        createdAt: start,
      );

      final result = coordinator.generateSchedule(
        tasks: [laterDeadlineTask, earlierDeadlineTask],
        availableStart: start,
        availableEnd: end,
        preserveTaskOrder: true,
      );

      final workBlocks = result.where((block) => !block.isBreak).toList();

      expect(workBlocks, hasLength(2));
      expect(workBlocks[0].taskId, 'later');
      expect(workBlocks[1].taskId, 'earlier');
    });
  });
}
