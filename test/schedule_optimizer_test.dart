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
      expect(qualityAnalyzer.evaluatedScores, hasLength(4));
      expect(qualityAnalyzer.evaluatedSchedules, hasLength(4));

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
