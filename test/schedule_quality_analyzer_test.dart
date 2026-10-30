import 'package:flutter_test/flutter_test.dart';

import 'package:vortex_ai/features/scheduler/optimization/schedule_quality_analyzer.dart';
import 'package:vortex_ai/features/scheduler/time_blocking/time_block.dart';
import 'package:vortex_ai/models/task.dart';
import 'package:vortex_ai/models/scheduled_task.dart';

void main() {
  group('ScheduleQualityAnalyzer', () {
    test('returns perfect score for a fully scheduled clean plan', () {
      final tasks = [
        Task(
          id: 'physics',
          title: 'Physics',
          estimatedMinutes: 60,
          createdAt: DateTime(2026, 10, 5),
        ),
        Task(
          id: 'ict',
          title: 'ICT',
          estimatedMinutes: 60,
          createdAt: DateTime(2026, 10, 5),
        ),
      ];

      final blocks = [
        TimeBlock(
          id: 'block_1',
          taskId: 'physics',
          startTime: DateTime(2026, 10, 5, 10, 0),
          endTime: DateTime(2026, 10, 5, 11, 0),
        ),
        TimeBlock(
          id: 'block_2',
          taskId: 'ict',
          startTime: DateTime(2026, 10, 5, 12, 0),
          endTime: DateTime(2026, 10, 5, 13, 0),
        ),
      ];

      final analyzer = ScheduleQualityAnalyzer();

      final result = analyzer.analyze(
        tasks: tasks,
        scheduledBlocks: blocks,
        availableStart: DateTime(2026, 10, 5, 10, 0),
        availableEnd: DateTime(2026, 10, 5, 14, 0),
      );

      expect(result.taskCoverage, 100);
      expect(result.deadlineSafety, 100);
      expect(result.conflictScore, 100);
      expect(result.overallScore, greaterThan(80));
    });

    test('detects unscheduled tasks', () {
      final tasks = [
        Task(
          id: 'physics',
          title: 'Physics',
          estimatedMinutes: 60,
          createdAt: DateTime(2026, 10, 5),
        ),
        Task(
          id: 'ict',
          title: 'ICT',
          estimatedMinutes: 60,
          createdAt: DateTime(2026, 10, 5),
        ),
      ];

      final blocks = [
        TimeBlock(
          id: 'block_1',
          taskId: 'physics',
          startTime: DateTime(2026, 10, 5, 10, 0),
          endTime: DateTime(2026, 10, 5, 11, 0),
        ),
      ];

      final analyzer = ScheduleQualityAnalyzer();

      final result = analyzer.analyze(
        tasks: tasks,
        scheduledBlocks: blocks,
        availableStart: DateTime(2026, 10, 5, 10, 0),
        availableEnd: DateTime(2026, 10, 5, 14, 0),
      );

      expect(result.taskCoverage, 50);
      expect(result.overallScore, lessThan(100));
    });
    test('detects partially scheduled tasks', () {
      final task = Task(
        id: 'physics',
        title: 'Physics',
        estimatedMinutes: 120,
        createdAt: DateTime(2026, 10, 5),
      );

      final blocks = [
        TimeBlock(
          id: 'block_1',
          taskId: 'physics',
          startTime: DateTime(2026, 10, 5, 10, 0),
          endTime: DateTime(2026, 10, 5, 10, 15),
        ),
      ];

      final analyzer = ScheduleQualityAnalyzer();

      final result = analyzer.analyze(
        tasks: [task],
        scheduledBlocks: blocks,
        availableStart: DateTime(2026, 10, 5, 10, 0),
        availableEnd: DateTime(2026, 10, 5, 14, 0),
      );

      expect(result.taskCoverage, lessThan(100));
    });

    test('does not double-count overlapping blocks for task coverage', () {
      final task = Task(
        id: 'physics',
        title: 'Physics',
        estimatedMinutes: 120,
        createdAt: DateTime(2026, 10, 5),
      );

      final blocks = [
        TimeBlock(
          id: 'block_1',
          taskId: 'physics',
          startTime: DateTime(2026, 10, 5, 10, 0),
          endTime: DateTime(2026, 10, 5, 11, 0),
        ),
        TimeBlock(
          id: 'block_2',
          taskId: 'physics',
          startTime: DateTime(2026, 10, 5, 10, 30),
          endTime: DateTime(2026, 10, 5, 11, 30),
        ),
      ];

      final result = ScheduleQualityAnalyzer().analyze(
        tasks: [task],
        scheduledBlocks: blocks,
        availableStart: DateTime(2026, 10, 5, 10, 0),
        availableEnd: DateTime(2026, 10, 5, 14, 0),
      );

      expect(result.taskCoverage, 75);
    });

    test('detects a task scheduled beyond its deadline', () {
      final tasks = [
        Task(
          id: 'physics',
          title: 'Physics',
          estimatedMinutes: 120,
          deadline: DateTime(2026, 10, 5, 11, 0),
          createdAt: DateTime(2026, 10, 5),
        ),
      ];

      final blocks = [
        TimeBlock(
          id: 'block_1',
          taskId: 'physics',
          startTime: DateTime(2026, 10, 5, 10, 0),
          endTime: DateTime(2026, 10, 5, 12, 0),
        ),
      ];

      final analyzer = ScheduleQualityAnalyzer();

      final result = analyzer.analyze(
        tasks: tasks,
        scheduledBlocks: blocks,
        availableStart: DateTime(2026, 10, 5, 10, 0),
        availableEnd: DateTime(2026, 10, 5, 14, 0),
      );

      expect(result.deadlineSafety, 0);
      expect(result.overallScore, lessThan(100));
    });
    test('detects a split task whose final block ends after its deadline', () {
      final tasks = [
        Task(
          id: 'physics',
          title: 'Physics',
          estimatedMinutes: 120,
          deadline: DateTime(2026, 10, 5, 11, 0),
          createdAt: DateTime(2026, 10, 5),
        ),
      ];

      final blocks = [
        TimeBlock(
          id: 'physics_part_1',
          taskId: 'physics',
          startTime: DateTime(2026, 10, 5, 9, 0),
          endTime: DateTime(2026, 10, 5, 10, 0),
        ),
        TimeBlock(
          id: 'physics_part_2',
          taskId: 'physics',
          startTime: DateTime(2026, 10, 5, 10, 30),
          endTime: DateTime(2026, 10, 5, 11, 30),
        ),
      ];

      final result = ScheduleQualityAnalyzer().analyze(
        tasks: tasks,
        scheduledBlocks: blocks,
        availableStart: DateTime(2026, 10, 5, 9, 0),
        availableEnd: DateTime(2026, 10, 5, 13, 0),
      );

      expect(result.deadlineSafety, 0);
      expect(result.overallScore, lessThan(100));
    });

    test('detects overlapping scheduled blocks', () {
      final tasks = [
        Task(
          id: 'physics',
          title: 'Physics',
          estimatedMinutes: 60,
          createdAt: DateTime(2026, 10, 5),
        ),
        Task(
          id: 'maths',
          title: 'Mathematics',
          estimatedMinutes: 60,
          createdAt: DateTime(2026, 10, 5),
        ),
      ];

      final blocks = [
        TimeBlock(
          id: 'block_1',
          taskId: 'physics',
          startTime: DateTime(2026, 10, 5, 10, 0),
          endTime: DateTime(2026, 10, 5, 11, 0),
        ),
        TimeBlock(
          id: 'block_2',
          taskId: 'maths',
          startTime: DateTime(2026, 10, 5, 10, 30),
          endTime: DateTime(2026, 10, 5, 11, 30),
        ),
      ];

      final analyzer = ScheduleQualityAnalyzer();

      final result = analyzer.analyze(
        tasks: tasks,
        scheduledBlocks: blocks,
        availableStart: DateTime(2026, 10, 5, 10, 0),
        availableEnd: DateTime(2026, 10, 5, 14, 0),
      );

      expect(result.conflictScore, lessThan(100));
      expect(result.overallScore, lessThan(100));
    });

    test('returns zero coverage when there are no scheduled tasks', () {
      final tasks = [
        Task(
          id: 'physics',
          title: 'Physics',
          estimatedMinutes: 60,
          createdAt: DateTime(2026, 10, 5),
        ),
      ];

      final analyzer = ScheduleQualityAnalyzer();

      final result = analyzer.analyze(
        tasks: tasks,
        scheduledBlocks: const [],
        availableStart: DateTime(2026, 10, 5, 10, 0),
        availableEnd: DateTime(2026, 10, 5, 14, 0),
      );

      expect(result.taskCoverage, 0);
      expect(result.overallScore, lessThan(100));
    });

    test('checks the final work block when a task is split', () {
      final task = Task(
        id: 'physics',
        title: 'Physics',
        estimatedMinutes: 120,
        deadline: DateTime(2026, 10, 5, 12, 0),
        createdAt: DateTime(2026, 10, 5),
      );

      final blocks = [
        TimeBlock(
          id: 'physics_part_1',
          taskId: 'physics',
          startTime: DateTime(2026, 10, 5, 10, 0),
          endTime: DateTime(2026, 10, 5, 11, 0),
        ),
        TimeBlock(
          id: 'physics_part_2',
          taskId: 'physics',
          startTime: DateTime(2026, 10, 5, 11, 30),
          endTime: DateTime(2026, 10, 5, 12, 30),
        ),
      ];

      final result = ScheduleQualityAnalyzer().analyze(
        tasks: [task],
        scheduledBlocks: blocks,
        availableStart: DateTime(2026, 10, 5, 10, 0),
        availableEnd: DateTime(2026, 10, 5, 13, 0),
      );

      expect(result.deadlineSafety, 0);
    });
    test('excludes break blocks from time utilization', () {
      final task = Task(
        id: 'physics',
        title: 'Physics',
        estimatedMinutes: 60,
        createdAt: DateTime(2026, 10, 5),
      );

      final blocks = [
        TimeBlock(
          id: 'physics_work',
          taskId: 'physics',
          startTime: DateTime(2026, 10, 5, 10, 0),
          endTime: DateTime(2026, 10, 5, 11, 0),
        ),
        TimeBlock(
          id: 'short_break',
          taskId: 'break',
          startTime: DateTime(2026, 10, 5, 11, 0),
          endTime: DateTime(2026, 10, 5, 11, 15),
          blockType: ScheduledBlockType.shortBreak,
        ),
      ];

      final result = ScheduleQualityAnalyzer().analyze(
        tasks: [task],
        scheduledBlocks: blocks,
        availableStart: DateTime(2026, 10, 5, 10, 0),
        availableEnd: DateTime(2026, 10, 5, 12, 0),
      );

      expect(result.timeUtilization, 50);
    });
    test('does not double-count overlapping blocks in time utilization', () {
      final task = Task(
        id: 'physics',
        title: 'Physics',
        estimatedMinutes: 60,
        createdAt: DateTime(2026, 10, 5),
      );

      final blocks = [
        TimeBlock(
          id: 'block_one',
          taskId: 'physics',
          startTime: DateTime(2026, 10, 5, 10, 0),
          endTime: DateTime(2026, 10, 5, 11, 0),
        ),
        TimeBlock(
          id: 'block_two',
          taskId: 'maths',
          startTime: DateTime(2026, 10, 5, 10, 30),
          endTime: DateTime(2026, 10, 5, 11, 30),
        ),
      ];

      final result = ScheduleQualityAnalyzer().analyze(
        tasks: [task],
        scheduledBlocks: blocks,
        availableStart: DateTime(2026, 10, 5, 10, 0),
        availableEnd: DateTime(2026, 10, 5, 12, 0),
      );

      expect(result.timeUtilization, 75);
    });

    test('limits time utilization to the available window', () {
      final task = Task(
        id: 'physics',
        title: 'Physics',
        estimatedMinutes: 120,
        createdAt: DateTime(2026, 10, 5),
      );

      final blocks = [
        TimeBlock(
          id: 'physics_work',
          taskId: 'physics',
          startTime: DateTime(2026, 10, 5, 11, 0),
          endTime: DateTime(2026, 10, 5, 13, 0),
        ),
      ];

      final result = ScheduleQualityAnalyzer().analyze(
        tasks: [task],
        scheduledBlocks: blocks,
        availableStart: DateTime(2026, 10, 5, 10, 0),
        availableEnd: DateTime(2026, 10, 5, 12, 0),
      );

      expect(result.timeUtilization, 50);
    });
    test(
      'gives a higher quality score when urgent tasks are scheduled first',
      () {
        final urgentTask = Task(
          id: 'urgent',
          title: 'Physics assignment',
          priority: TaskPriority.urgent,
          estimatedMinutes: 60,
          createdAt: DateTime(2026, 10, 5),
        );

        final lowTask = Task(
          id: 'low',
          title: 'Organize desk',
          priority: TaskPriority.low,
          estimatedMinutes: 60,
          createdAt: DateTime(2026, 10, 5),
        );

        final urgentFirstBlocks = [
          TimeBlock(
            id: 'urgent_block',
            taskId: 'urgent',
            startTime: DateTime(2026, 10, 5, 9, 0),
            endTime: DateTime(2026, 10, 5, 10, 0),
          ),
          TimeBlock(
            id: 'low_block',
            taskId: 'low',
            startTime: DateTime(2026, 10, 5, 10, 0),
            endTime: DateTime(2026, 10, 5, 11, 0),
          ),
        ];

        final lowFirstBlocks = [
          TimeBlock(
            id: 'low_block',
            taskId: 'low',
            startTime: DateTime(2026, 10, 5, 9, 0),
            endTime: DateTime(2026, 10, 5, 10, 0),
          ),
          TimeBlock(
            id: 'urgent_block',
            taskId: 'urgent',
            startTime: DateTime(2026, 10, 5, 10, 0),
            endTime: DateTime(2026, 10, 5, 11, 0),
          ),
        ];

        final analyzer = ScheduleQualityAnalyzer();

        final urgentFirstResult = analyzer.analyze(
          tasks: [urgentTask, lowTask],
          scheduledBlocks: urgentFirstBlocks,
          availableStart: DateTime(2026, 10, 5, 9, 0),
          availableEnd: DateTime(2026, 10, 5, 11, 0),
        );

        final lowFirstResult = analyzer.analyze(
          tasks: [urgentTask, lowTask],
          scheduledBlocks: lowFirstBlocks,
          availableStart: DateTime(2026, 10, 5, 9, 0),
          availableEnd: DateTime(2026, 10, 5, 11, 0),
        );

        expect(
          urgentFirstResult.overallScore,
          greaterThan(lowFirstResult.overallScore),
        );
      },
    );
    test('penalizes schedules that leave urgent tasks unscheduled', () {
      final urgentTask = Task(
        id: 'urgent',
        title: 'Finish Physics assignment',
        priority: TaskPriority.urgent,
        estimatedMinutes: 60,
        createdAt: DateTime(2026, 10, 5),
      );

      final lowTask = Task(
        id: 'low',
        title: 'Organize desk',
        priority: TaskPriority.low,
        estimatedMinutes: 60,
        createdAt: DateTime(2026, 10, 5),
      );

      final result = ScheduleQualityAnalyzer().analyze(
        tasks: [urgentTask, lowTask],
        scheduledBlocks: [
          TimeBlock(
            id: 'low_block',
            taskId: 'low',
            startTime: DateTime(2026, 10, 5, 9, 0),
            endTime: DateTime(2026, 10, 5, 10, 0),
          ),
        ],
        availableStart: DateTime(2026, 10, 5, 9, 0),
        availableEnd: DateTime(2026, 10, 5, 11, 0),
      );

      expect(result.priorityFulfilment, lessThan(100));
    });
    test(
      'gives deadline urgency precedence over base priority when appropriate',
      () {
        final urgentTask = Task(
          id: 'urgent',
          title: 'Physics assignment',
          priority: TaskPriority.urgent,
          estimatedMinutes: 60,
          deadline: DateTime(2026, 10, 10, 17, 0),
          createdAt: DateTime(2026, 10, 5),
        );

        final mediumTask = Task(
          id: 'medium',
          title: 'ICT assignment',
          priority: TaskPriority.medium,
          estimatedMinutes: 60,
          deadline: DateTime(2026, 10, 5, 10, 30),
          createdAt: DateTime(2026, 10, 5),
        );

        final analyzer = ScheduleQualityAnalyzer();

        final mediumFirst = analyzer.analyze(
          tasks: [urgentTask, mediumTask],
          scheduledBlocks: [
            TimeBlock(
              id: 'medium_block',
              taskId: 'medium',
              startTime: DateTime(2026, 10, 5, 9, 0),
              endTime: DateTime(2026, 10, 5, 10, 0),
            ),
            TimeBlock(
              id: 'urgent_block',
              taskId: 'urgent',
              startTime: DateTime(2026, 10, 5, 10, 0),
              endTime: DateTime(2026, 10, 5, 11, 0),
            ),
          ],
          availableStart: DateTime(2026, 10, 5, 9, 0),
          availableEnd: DateTime(2026, 10, 5, 11, 0),
        );

        final urgentFirst = analyzer.analyze(
          tasks: [urgentTask, mediumTask],
          scheduledBlocks: [
            TimeBlock(
              id: 'urgent_block',
              taskId: 'urgent',
              startTime: DateTime(2026, 10, 5, 9, 0),
              endTime: DateTime(2026, 10, 5, 10, 0),
            ),
            TimeBlock(
              id: 'medium_block',
              taskId: 'medium',
              startTime: DateTime(2026, 10, 5, 10, 0),
              endTime: DateTime(2026, 10, 5, 11, 0),
            ),
          ],
          availableStart: DateTime(2026, 10, 5, 9, 0),
          availableEnd: DateTime(2026, 10, 5, 11, 0),
        );

        expect(
          mediumFirst.priorityFulfilment,
          greaterThan(urgentFirst.priorityFulfilment),
        );
      },
    );
  });
}
