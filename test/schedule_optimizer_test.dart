import 'package:flutter_test/flutter_test.dart';

import 'package:vortex_ai/features/scheduler/optimization/schedule_optimizer.dart';
import 'package:vortex_ai/models/task.dart';
import 'package:vortex_ai/features/scheduler/time_blocking/time_block.dart';
import 'package:vortex_ai/features/scheduler/optimization/schedule_quality_analyzer.dart';

void main() {
  group('ScheduleOptimizer', () {
    test('returns an optimized schedule', () {
      final optimizer = ScheduleOptimizer();

      final tasks = [
        Task(
          id: 'physics',
          title: 'Physics',
          priority: TaskPriority.high,
          estimatedMinutes: 120,
          createdAt: DateTime.now(),
        ),
        Task(
          id: 'ict',
          title: 'ICT',
          priority: TaskPriority.medium,
          estimatedMinutes: 60,
          createdAt: DateTime.now(),
        ),
        Task(
          id: 'maths',
          title: 'Mathematics',
          priority: TaskPriority.urgent,
          estimatedMinutes: 90,
          createdAt: DateTime.now(),
        ),
      ];

      final start = DateTime(2026, 10, 10, 7, 0);

      final end = DateTime(2026, 10, 10, 23, 59);

      final result = optimizer.optimize(
        tasks: tasks,
        availableStart: start,
        availableEnd: end,
      );

      expect(result.blocks, isNotEmpty);
      expect(result.quality.overallScore, inInclusiveRange(0, 100));
    });

    test('does not create overlapping blocks', () {
      final optimizer = ScheduleOptimizer();

      final tasks = [
        Task(
          id: 'task_1',
          title: 'Task 1',
          estimatedMinutes: 120,
          createdAt: DateTime.now(),
        ),
        Task(
          id: 'task_2',
          title: 'Task 2',
          estimatedMinutes: 120,
          createdAt: DateTime.now(),
        ),
        Task(
          id: 'task_3',
          title: 'Task 3',
          estimatedMinutes: 120,
          createdAt: DateTime.now(),
        ),
      ];

      final start = DateTime(2026, 10, 11, 7, 0);

      final end = DateTime(2026, 10, 11, 13, 0);

      final result = optimizer.optimize(
        tasks: tasks,
        availableStart: start,
        availableEnd: end,
      );

      for (var i = 0; i < result.blocks.length; i++) {
        for (var j = i + 1; j < result.blocks.length; j++) {
          expect(result.blocks[i].overlaps(result.blocks[j]), isFalse);
        }
      }
    });

    test('respects task deadlines', () {
      final optimizer = ScheduleOptimizer();

      final deadline = DateTime(2026, 10, 12, 8, 0);

      final task = Task(
        id: 'deadline_task',
        title: 'Deadline Task',
        priority: TaskPriority.high,
        estimatedMinutes: 120,
        deadline: deadline,
        createdAt: DateTime.now(),
      );

      final result = optimizer.optimize(
        tasks: [task],
        availableStart: DateTime(2026, 10, 12, 7, 0),
        availableEnd: DateTime(2026, 10, 12, 23, 59),
      );

      expect(result.blocks, isEmpty);
    });

    test('includes protected blocks in schedule quality scoring', () {
      final optimizer = ScheduleOptimizer();

      final start = DateTime(2026, 10, 20, 9, 0);
      final end = DateTime(2026, 10, 20, 11, 0);

      final task = Task(
        id: 'physics',
        title: 'Physics',
        estimatedMinutes: 60,
        createdAt: DateTime(2026, 10, 20),
      );

      final protectedBlock = TimeBlock(
        id: 'protected_block',
        taskId: 'existing_event',
        startTime: start,
        endTime: start.add(const Duration(minutes: 30)),
      );

      final result = optimizer.optimize(
        tasks: [task],
        availableStart: start,
        availableEnd: end,
        existingBlocks: [protectedBlock],
      );

      expect(result.protectedBlocks, contains(protectedBlock));
      expect(result.allBlocks, contains(protectedBlock));
      expect(result.quality.timeUtilization, 75);

      // The generated task must not overlap the protected event.
      for (final block in result.blocks) {
        expect(
          block.startTime.isBefore(protectedBlock.endTime) &&
              block.endTime.isAfter(protectedBlock.startTime),
          isFalse,
          reason: 'Generated blocks must not overlap protected blocks.',
        );
      }

      // The 60-minute Physics task should fit after the protected event.
      final physicsBlocks = result.blocks
          .where((block) => block.taskId == task.id)
          .toList();

      expect(physicsBlocks, isNotEmpty);

      for (final block in physicsBlocks) {
        expect(block.startTime.isBefore(protectedBlock.endTime), isFalse);
      }
    });

    test('preserves all existing protected blocks unchanged', () {
      final optimizer = ScheduleOptimizer();

      final start = DateTime(2026, 12, 13, 9, 0);

      final firstAppointment = TimeBlock(
        id: 'appointment_1',
        taskId: 'meeting_1',
        startTime: start.add(const Duration(minutes: 30)),
        endTime: start.add(const Duration(minutes: 60)),
      );

      final secondAppointment = TimeBlock(
        id: 'appointment_2',
        taskId: 'meeting_2',
        startTime: start.add(const Duration(hours: 3)),
        endTime: start.add(const Duration(hours: 3, minutes: 30)),
      );

      final existingBlocks = [firstAppointment, secondAppointment];

      final result = optimizer.optimize(
        tasks: [
          Task(
            id: 'physics',
            title: 'Physics',
            estimatedMinutes: 60,
            createdAt: start,
          ),
          Task(
            id: 'maths',
            title: 'Maths',
            estimatedMinutes: 60,
            createdAt: start,
          ),
        ],
        availableStart: start,
        availableEnd: start.add(const Duration(hours: 5)),
        existingBlocks: existingBlocks,
      );

      expect(result.protectedBlocks.map((block) => block.id).toList(), [
        'appointment_1',
        'appointment_2',
      ]);

      expect(result.allBlocks.map((block) => block.id).toList(), [
        ...existingBlocks.map((block) => block.id),
        ...result.blocks.map((block) => block.id),
      ]);

      for (final original in existingBlocks) {
        final preserved = result.protectedBlocks.firstWhere(
          (block) => block.id == original.id,
        );

        expect(preserved.taskId, original.taskId);
        expect(preserved.startTime, original.startTime);
        expect(preserved.endTime, original.endTime);
        expect(preserved.isBreak, original.isBreak);
      }

      for (final generated in result.blocks) {
        for (final protectedBlock in existingBlocks) {
          expect(
            generated.overlaps(protectedBlock),
            isFalse,
            reason: 'Generated blocks must not overlap protected blocks.',
          );
        }
      }
    });
    test(
      'produces the same schedule regardless of protected block input order',
      () {
        final optimizer = ScheduleOptimizer();

        final start = DateTime(2026, 12, 13, 9, 0);
        final end = DateTime(2026, 12, 13, 16, 0);

        final tasks = [
          Task(
            id: 'physics',
            title: 'Physics',
            priority: TaskPriority.high,
            estimatedMinutes: 60,
            createdAt: start,
          ),
          Task(
            id: 'maths',
            title: 'Maths',
            priority: TaskPriority.medium,
            estimatedMinutes: 90,
            createdAt: start,
          ),
          Task(
            id: 'ict',
            title: 'ICT',
            priority: TaskPriority.low,
            estimatedMinutes: 45,
            createdAt: start,
          ),
        ];

        final appointment1 = TimeBlock(
          id: 'appointment_1',
          taskId: 'meeting_1',
          startTime: start.add(const Duration(minutes: 45)),
          endTime: start.add(const Duration(minutes: 75)),
        );

        final appointment2 = TimeBlock(
          id: 'appointment_2',
          taskId: 'meeting_2',
          startTime: start.add(const Duration(hours: 3)),
          endTime: start.add(const Duration(hours: 3, minutes: 30)),
        );

        List<String> generateSchedule(List<TimeBlock> protectedBlocks) {
          final result = optimizer.optimize(
            tasks: tasks,
            availableStart: start,
            availableEnd: end,
            existingBlocks: protectedBlocks,
          );

          final scheduledBlocks =
              result.blocks.where((block) => !block.isBreak).toList()
                ..sort((a, b) => a.startTime.compareTo(b.startTime));

          return scheduledBlocks
              .map(
                (block) =>
                    '${block.taskId}|${block.startTime}|${block.endTime}',
              )
              .toList();
        }

        final firstSchedule = generateSchedule([appointment1, appointment2]);

        final secondSchedule = generateSchedule([appointment2, appointment1]);

        expect(firstSchedule, isNotEmpty);
        expect(secondSchedule, firstSchedule);
      },
    );

    test('schedules feasible tasks when another task misses its deadline', () {
      final optimizer = ScheduleOptimizer();

      final start = DateTime(2026, 10, 12, 7, 0);
      final end = DateTime(2026, 10, 12, 10, 0);

      final tasks = [
        Task(
          id: 'impossible',
          title: 'Impossible Task',
          priority: TaskPriority.urgent,
          estimatedMinutes: 120,
          deadline: DateTime(2026, 10, 12, 8, 0),
          createdAt: DateTime(2026, 10, 12),
        ),
        Task(
          id: 'feasible',
          title: 'Feasible Task',
          priority: TaskPriority.medium,
          estimatedMinutes: 60,
          deadline: DateTime(2026, 10, 12, 10, 0),
          createdAt: DateTime(2026, 10, 12),
        ),
      ];

      final result = optimizer.optimize(
        tasks: tasks,
        availableStart: start,
        availableEnd: end,
      );

      expect(result.blocks.any((block) => block.taskId == 'feasible'), isTrue);

      expect(
        result.blocks.any((block) => block.taskId == 'impossible'),
        isFalse,
      );
    });
    test('selects the candidate with the highest quality score', () {
      final qualityAnalyzer = _TestQualityAnalyzer();
      final optimizer = ScheduleOptimizer(qualityAnalyzer: qualityAnalyzer);

      final mathsTask = Task(
        id: 'maths',
        title: 'Maths',
        estimatedMinutes: 30,
        createdAt: DateTime(2026, 10, 20),
      );

      final physicsTask = Task(
        id: 'physics',
        title: 'Physics',
        estimatedMinutes: 60,
        createdAt: DateTime(2026, 10, 20),
      );

      final result = optimizer.optimize(
        tasks: [mathsTask, physicsTask],
        availableStart: DateTime(2026, 10, 20, 9, 0),
        availableEnd: DateTime(2026, 10, 20, 12, 0),
      );

      expect(result.blocks, isNotEmpty);
      expect(qualityAnalyzer.evaluatedScores, hasLength(5));
      expect(qualityAnalyzer.evaluatedSchedules, hasLength(5));

      final highestScore = qualityAnalyzer.evaluatedScores.reduce(
        (a, b) => a > b ? a : b,
      );

      expect(result.quality.overallScore, highestScore);
      expect(qualityAnalyzer.evaluatedSchedules.toSet().length, greaterThan(1));
    });
    test('schedules urgent tasks before low-priority tasks', () {
      final optimizer = ScheduleOptimizer();

      final tasks = [
        Task(
          id: 'low',
          title: 'Organize desk',
          priority: TaskPriority.low,
          estimatedMinutes: 60,
          createdAt: DateTime(2026, 10, 10),
        ),
        Task(
          id: 'urgent',
          title: 'Finish Physics assignment',
          priority: TaskPriority.urgent,
          estimatedMinutes: 60,
          createdAt: DateTime(2026, 10, 10),
        ),
      ];

      final result = optimizer.optimize(
        tasks: tasks,
        availableStart: DateTime(2026, 10, 10, 9, 0),
        availableEnd: DateTime(2026, 10, 10, 12, 0),
      );

      final scheduledTaskBlocks =
          result.blocks.where((block) => !block.isBreak).toList()
            ..sort((a, b) => a.startTime.compareTo(b.startTime));

      expect(scheduledTaskBlocks, isNotEmpty);
      expect(scheduledTaskBlocks.first.taskId, 'urgent');
    });

    test('considers deadlines when scheduling tasks', () {
      final optimizer = ScheduleOptimizer();

      final tasks = [
        Task(
          id: 'urgent',
          title: 'Urgent task',
          priority: TaskPriority.urgent,
          estimatedMinutes: 60,
          deadline: DateTime(2026, 10, 10, 12, 0),
          createdAt: DateTime(2026, 10, 10),
        ),
        Task(
          id: 'low',
          title: 'Early deadline task',
          priority: TaskPriority.low,
          estimatedMinutes: 60,
          deadline: DateTime(2026, 10, 10, 10, 0),
          createdAt: DateTime(2026, 10, 10),
        ),
      ];

      final result = optimizer.optimize(
        tasks: tasks,
        availableStart: DateTime(2026, 10, 10, 9, 0),
        availableEnd: DateTime(2026, 10, 10, 13, 0),
      );

      final scheduledTaskBlocks =
          result.blocks.where((block) => !block.isBreak).toList()
            ..sort((a, b) => a.startTime.compareTo(b.startTime));

      expect(scheduledTaskBlocks, isNotEmpty);
      expect(scheduledTaskBlocks.first.taskId, 'low');
    });
    test('considers effective priority when deadlines are not urgent', () {
      final optimizer = ScheduleOptimizer();

      final start = DateTime(2026, 10, 10, 9, 0);
      final end = DateTime(2026, 10, 10, 13, 0);

      final tasks = [
        Task(
          id: 'ict',
          title: 'ICT assignment',
          priority: TaskPriority.low,
          estimatedMinutes: 60,
          deadline: DateTime(2026, 10, 15, 9, 0),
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

      final result = optimizer.optimize(
        tasks: tasks,
        availableStart: start,
        availableEnd: end,
      );

      final scheduledBlocks =
          result.blocks.where((block) => !block.isBreak).toList()
            ..sort((a, b) => a.startTime.compareTo(b.startTime));

      expect(scheduledBlocks, isNotEmpty);
      expect(scheduledBlocks.first.taskId, 'physics');
    });
    test(
      'ignores completed and missed tasks when evaluating schedule quality',
      () {
        final optimizer = ScheduleOptimizer();

        final start = DateTime(2026, 11, 17, 9, 0);
        final end = DateTime(2026, 11, 17, 13, 0);

        final completedTask = Task(
          id: 'completed',
          title: 'Completed task',
          estimatedMinutes: 60,
          status: TaskStatus.completed,
          createdAt: start,
        );

        final missedTask = Task(
          id: 'missed',
          title: 'Missed task',
          estimatedMinutes: 60,
          status: TaskStatus.missed,
          createdAt: start,
        );

        final pendingTask = Task(
          id: 'pending',
          title: 'Pending task',
          estimatedMinutes: 60,
          status: TaskStatus.pending,
          createdAt: start,
        );

        final resultWithInactiveTasks = optimizer.optimize(
          tasks: [completedTask, missedTask, pendingTask],
          availableStart: start,
          availableEnd: end,
        );

        final resultWithPendingOnly = optimizer.optimize(
          tasks: [pendingTask],
          availableStart: start,
          availableEnd: end,
        );

        expect(
          resultWithInactiveTasks.quality.overallScore,
          resultWithPendingOnly.quality.overallScore,
        );
      },
    );
    test('keeps the first candidate when quality scores are equal', () {
      final qualityAnalyzer = _EqualQualityAnalyzer();
      final optimizer = ScheduleOptimizer(qualityAnalyzer: qualityAnalyzer);

      final start = DateTime(2026, 11, 18, 9, 0);
      final end = DateTime(2026, 11, 18, 13, 0);

      final tasks = [
        Task(
          id: 'short',
          title: 'Short task',
          estimatedMinutes: 30,
          createdAt: start,
        ),
        Task(
          id: 'long',
          title: 'Long task',
          estimatedMinutes: 90,
          createdAt: start,
        ),
      ];

      final result = optimizer.optimize(
        tasks: tasks,
        availableStart: start,
        availableEnd: end,
      );

      expect(qualityAnalyzer.evaluatedSchedules, hasLength(5));

      final firstCandidate = qualityAnalyzer.evaluatedSchedules.first;

      final selectedSchedule = result.blocks
          .where((block) => !block.isBreak)
          .map((block) => block.taskId)
          .toList();

      expect(selectedSchedule, firstCandidate);
    });

    test('prefers the candidate with fewer internal gaps when quality scores are equal', () {
      final qualityAnalyzer = _EqualQualityAnalyzer();
      final optimizer = ScheduleOptimizer(qualityAnalyzer: qualityAnalyzer);

      final start = DateTime(2026, 12, 12, 9, 0);
      final end = DateTime(2026, 12, 12, 13, 0);

      final tasks = [
        Task(
          id: 'a_short',
          title: 'Short task',
          estimatedMinutes: 30,
          createdAt: start,
        ),
        Task(
          id: 'z_long',
          title: 'Long task',
          estimatedMinutes: 40,
          createdAt: start,
        ),
      ];

      final protectedBlock = TimeBlock(
        id: 'existing_event',
        taskId: 'appointment',
        startTime: DateTime(2026, 12, 12, 10, 0),
        endTime: DateTime(2026, 12, 12, 11, 0),
      );

      final result = optimizer.optimize(
        tasks: tasks,
        availableStart: start,
        availableEnd: end,
        existingBlocks: [protectedBlock],
      );

      expect(qualityAnalyzer.evaluatedSchedules, hasLength(5));

      final scheduledTasks =
          result.blocks.where((block) => !block.isBreak).toList()
            ..sort((a, b) => a.startTime.compareTo(b.startTime));

      expect(scheduledTasks, isNotEmpty);

      expect(
        scheduledTasks.first.taskId,
        'z_long',
        reason:
            'When quality scores are equal, the optimizer should prefer '
            'the schedule with fewer internal gaps.',
      );

      expect(result.protectedBlocks, contains(protectedBlock));
    });

    test('schedules in-progress tasks and excludes inactive tasks', () {
      final optimizer = ScheduleOptimizer();

      final start = DateTime(2026, 11, 20, 9, 0);
      final end = DateTime(2026, 11, 20, 13, 0);

      final tasks = [
        Task(
          id: 'in_progress',
          title: 'In Progress Task',
          estimatedMinutes: 60,
          status: TaskStatus.inProgress,
          createdAt: start,
        ),
        Task(
          id: 'completed',
          title: 'Completed Task',
          estimatedMinutes: 60,
          status: TaskStatus.completed,
          createdAt: start,
        ),
        Task(
          id: 'missed',
          title: 'Missed Task',
          estimatedMinutes: 60,
          status: TaskStatus.missed,
          createdAt: start,
        ),
      ];

      final result = optimizer.optimize(
        tasks: tasks,
        availableStart: start,
        availableEnd: end,
      );

      expect(
        result.blocks.any((block) => block.taskId == 'in_progress'),
        isTrue,
      );
      expect(
        result.blocks.any((block) => block.taskId == 'completed'),
        isFalse,
      );
      expect(result.blocks.any((block) => block.taskId == 'missed'), isFalse);
    });

    test('does not modify the original task list during optimization', () {
      final optimizer = ScheduleOptimizer();

      final start = DateTime(2026, 11, 20, 9, 0);

      final tasks = [
        Task(
          id: 'long',
          title: 'Long Task',
          estimatedMinutes: 120,
          priority: TaskPriority.low,
          createdAt: start,
        ),
        Task(
          id: 'short',
          title: 'Short Task',
          estimatedMinutes: 30,
          priority: TaskPriority.high,
          createdAt: start,
        ),
        Task(
          id: 'medium',
          title: 'Medium Task',
          estimatedMinutes: 60,
          priority: TaskPriority.medium,
          createdAt: start,
        ),
      ];

      final originalOrder = tasks.map((task) => task.id).toList();

      optimizer.optimize(
        tasks: tasks,
        availableStart: start,
        availableEnd: start.add(const Duration(hours: 6)),
      );

      expect(tasks.map((task) => task.id).toList(), originalOrder);
    });

    test('returns no generated blocks when tasks are empty and preserves existing blocks', () {
      final optimizer = ScheduleOptimizer();

      final start = DateTime(2026, 11, 20, 9, 0);

      final protectedBlock = TimeBlock(
        id: 'existing_event',
        taskId: 'appointment',
        startTime: start,
        endTime: start.add(const Duration(minutes: 30)),
      );

      final result = optimizer.optimize(
        tasks: [],
        availableStart: start,
        availableEnd: start.add(const Duration(hours: 3)),
        existingBlocks: [protectedBlock],
      );

      expect(result.blocks, isEmpty);
      expect(result.protectedBlocks, [protectedBlock]);
      expect(result.allBlocks, [protectedBlock]);
    });

    test('considers deadline slack and task duration together', () {
      final qualityAnalyzer = _EqualQualityAnalyzer();
      final optimizer = ScheduleOptimizer(qualityAnalyzer: qualityAnalyzer);

      final start = DateTime(2026, 12, 11, 9);

      final tasks = [
        Task(
          id: 'earlier_deadline',
          title: 'Earlier deadline, shorter task',
          priority: TaskPriority.medium,
          estimatedMinutes: 30,
          deadline: DateTime(2026, 12, 11, 11),
          createdAt: start,
        ),
        Task(
          id: 'less_slack',
          title: 'Later deadline, longer task',
          priority: TaskPriority.medium,
          estimatedMinutes: 150,
          deadline: DateTime(2026, 12, 11, 12),
          createdAt: start,
        ),
      ];

      optimizer.optimize(
        tasks: tasks,
        availableStart: start,
        availableEnd: DateTime(2026, 12, 11, 16),
      );

      expect(qualityAnalyzer.evaluatedSchedules, hasLength(5));

      final leastSlackCandidate = qualityAnalyzer.evaluatedSchedules.last;

      expect(
        leastSlackCandidate.first,
        'less_slack',
        reason: 'The longer task has less remaining deadline slack.',
      );
    });
    test('produces deterministic task ordering regardless of input order', () {
      final optimizer = ScheduleOptimizer();

      final start = DateTime(2026, 12, 12, 9, 0);
      final end = DateTime(2026, 12, 12, 15, 0);

      final taskA = Task(
        id: 'task_a',
        title: 'Task A',
        priority: TaskPriority.medium,
        estimatedMinutes: 30,
        createdAt: start,
      );

      final taskB = Task(
        id: 'task_b',
        title: 'Task B',
        priority: TaskPriority.medium,
        estimatedMinutes: 30,
        createdAt: start,
      );

      final taskC = Task(
        id: 'task_c',
        title: 'Task C',
        priority: TaskPriority.medium,
        estimatedMinutes: 30,
        createdAt: start,
      );

      List<String> getScheduledOrder(List<Task> tasks) {
        final result = optimizer.optimize(
          tasks: tasks,
          availableStart: start,
          availableEnd: end,
        );

        final scheduledBlocks =
            result.blocks.where((block) => !block.isBreak).toList()
              ..sort((a, b) => a.startTime.compareTo(b.startTime));

        return scheduledBlocks.map((block) => block.taskId).toList();
      }

      final firstOrder = getScheduledOrder([taskA, taskB, taskC]);
      final secondOrder = getScheduledOrder([taskC, taskA, taskB]);
      final thirdOrder = getScheduledOrder([taskB, taskC, taskA]);

      expect(firstOrder, ['task_a', 'task_b', 'task_c']);
      expect(secondOrder, firstOrder);
      expect(thirdOrder, firstOrder);
    });
  });
}

class _TestQualityAnalyzer extends ScheduleQualityAnalyzer {
  final List<int> evaluatedScores = [];
  final List<List<String>> evaluatedSchedules = [];

  @override
  ScheduleQualityResult analyze({
    required List<Task> tasks,
    required List<TimeBlock> scheduledBlocks,
    required DateTime availableStart,
    required DateTime availableEnd,
  }) {
    final taskIds = scheduledBlocks
        .where((block) => !block.isBreak)
        .map((block) => block.taskId)
        .toList();

    evaluatedSchedules.add(taskIds);

    // Score candidates according to their scheduled task order.
    final score = taskIds.length < 2
        ? 10
        : taskIds.first == 'physics'
        ? 90
        : taskIds.first == 'maths'
        ? 70
        : 40;

    evaluatedScores.add(score);

    return ScheduleQualityResult(
      taskCoverage: 100,
      deadlineSafety: 100,
      priorityFulfilment: 100,
      conflictScore: 100,
      workloadBalance: 100,
      timeUtilization: 100,
      overallScore: score,
    );
  }
}

class _EqualQualityAnalyzer extends ScheduleQualityAnalyzer {
  final List<List<String>> evaluatedSchedules = [];

  @override
  ScheduleQualityResult analyze({
    required List<Task> tasks,
    required List<TimeBlock> scheduledBlocks,
    required DateTime availableStart,
    required DateTime availableEnd,
  }) {
    evaluatedSchedules.add(
      scheduledBlocks
          .where((block) => !block.isBreak)
          .map((block) => block.taskId)
          .toList(),
    );

    return const ScheduleQualityResult(
      taskCoverage: 100,
      deadlineSafety: 100,
      priorityFulfilment: 100,
      conflictScore: 100,
      workloadBalance: 100,
      timeUtilization: 100,
      overallScore: 80,
    );
  }
}
