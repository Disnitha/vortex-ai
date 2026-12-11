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
    test('prioritizes a task with a deadline over one without a deadline when effective priorities are equal', () {
      final analyzer = ScheduleQualityAnalyzer();

      final start = DateTime(2026, 10, 10, 9, 0);
      final end = DateTime(2026, 10, 10, 13, 0);

      final taskWithoutDeadline = Task(
        id: 'no_deadline',
        title: 'Task without deadline',
        priority: TaskPriority.medium,
        estimatedMinutes: 60,
        createdAt: start,
      );

      final taskWithDeadline = Task(
        id: 'has_deadline',
        title: 'Task with deadline',
        priority: TaskPriority.medium,
        estimatedMinutes: 60,
        deadline: DateTime(2026, 10, 20, 9, 0),
        createdAt: start,
      );

      final result = analyzer.analyze(
        tasks: [taskWithoutDeadline, taskWithDeadline],
        scheduledBlocks: [
          TimeBlock(
            id: 'block_1',
            taskId: 'no_deadline',
            startTime: start,
            endTime: start.add(const Duration(minutes: 60)),
          ),
          TimeBlock(
            id: 'block_2',
            taskId: 'has_deadline',
            startTime: start.add(const Duration(hours: 1)),
            endTime: start.add(const Duration(hours: 2)),
          ),
        ],
        availableStart: start,
        availableEnd: end,
      );

      expect(result.priorityFulfilment, 0);
    });

    test('does not count task blocks outside the available window', () {
      final task = Task(
        id: 'physics',
        title: 'Physics',
        estimatedMinutes: 60,
        createdAt: DateTime(2026, 10, 5),
      );

      final blocks = [
        TimeBlock(
          id: 'block_1',
          taskId: 'physics',
          startTime: DateTime(2026, 10, 5, 8, 0),
          endTime: DateTime(2026, 10, 5, 9, 0),
        ),
      ];

      final result = ScheduleQualityAnalyzer().analyze(
        tasks: [task],
        scheduledBlocks: blocks,
        availableStart: DateTime(2026, 10, 5, 10, 0),
        availableEnd: DateTime(2026, 10, 5, 12, 0),
      );

      expect(result.taskCoverage, 0);
    });

    test('ignores conflicts outside the available planning window', () {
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
          startTime: DateTime(2026, 10, 5, 8, 0),
          endTime: DateTime(2026, 10, 5, 9, 0),
        ),
        TimeBlock(
          id: 'block_2',
          taskId: 'ict',
          startTime: DateTime(2026, 10, 5, 8, 30),
          endTime: DateTime(2026, 10, 5, 9, 30),
        ),
      ];

      final result = ScheduleQualityAnalyzer().analyze(
        tasks: tasks,
        scheduledBlocks: blocks,
        availableStart: DateTime(2026, 10, 5, 10, 0),
        availableEnd: DateTime(2026, 10, 5, 12, 0),
      );

      expect(result.conflictScore, 100);
    });
    test(
      'detects conflicts when blocks partially overlap the available window',
      () {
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
            startTime: DateTime(2026, 10, 5, 9, 30),
            endTime: DateTime(2026, 10, 5, 10, 30),
          ),
          TimeBlock(
            id: 'block_2',
            taskId: 'ict',
            startTime: DateTime(2026, 10, 5, 10, 15),
            endTime: DateTime(2026, 10, 5, 11, 0),
          ),
        ];

        final result = ScheduleQualityAnalyzer().analyze(
          tasks: tasks,
          scheduledBlocks: blocks,
          availableStart: DateTime(2026, 10, 5, 10, 0),
          availableEnd: DateTime(2026, 10, 5, 12, 0),
        );

        expect(result.conflictScore, 75);
      },
    );

    test(
      'counts conflicts involving break blocks inside the available window',
      () {
        final tasks = [
          Task(
            id: 'physics',
            title: 'Physics',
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
            id: 'break_1',
            taskId: 'physics',
            startTime: DateTime(2026, 10, 5, 10, 30),
            endTime: DateTime(2026, 10, 5, 10, 40),
            blockType: ScheduledBlockType.shortBreak,
          ),
        ];

        final result = ScheduleQualityAnalyzer().analyze(
          tasks: tasks,
          scheduledBlocks: blocks,
          availableStart: DateTime(2026, 10, 5, 10, 0),
          availableEnd: DateTime(2026, 10, 5, 12, 0),
        );

        expect(result.conflictScore, 75);
      },
    );
    test(
      'ignores long task sequences outside the available planning window',
      () {
        final tasks = [
          Task(
            id: 'physics',
            title: 'Physics',
            estimatedMinutes: 120,
            createdAt: DateTime(2026, 10, 5),
          ),
          Task(
            id: 'mathematics',
            title: 'Mathematics',
            estimatedMinutes: 120,
            createdAt: DateTime(2026, 10, 5),
          ),
        ];

        final blocks = [
          TimeBlock(
            id: 'block_1',
            taskId: 'physics',
            startTime: DateTime(2026, 10, 5, 7, 0),
            endTime: DateTime(2026, 10, 5, 9, 0),
          ),
          TimeBlock(
            id: 'block_2',
            taskId: 'mathematics',
            startTime: DateTime(2026, 10, 5, 9, 0),
            endTime: DateTime(2026, 10, 5, 11, 0),
          ),
        ];

        final result = ScheduleQualityAnalyzer().analyze(
          tasks: tasks,
          scheduledBlocks: blocks,
          availableStart: DateTime(2026, 10, 5, 12, 0),
          availableEnd: DateTime(2026, 10, 5, 18, 0),
        );

        expect(result.workloadBalance, 100);
      },
    );
    test('returns zero time utilization when all task blocks are outside the available window', () {
      final task = Task(
        id: 'physics',
        title: 'Physics',
        estimatedMinutes: 60,
        createdAt: DateTime(2026, 10, 5),
      );

      final blocks = [
        TimeBlock(
          id: 'block_1',
          taskId: 'physics',
          startTime: DateTime(2026, 10, 5, 7, 0),
          endTime: DateTime(2026, 10, 5, 8, 0),
        ),
      ];

      final result = ScheduleQualityAnalyzer().analyze(
        tasks: [task],
        scheduledBlocks: blocks,
        availableStart: DateTime(2026, 10, 5, 10, 0),
        availableEnd: DateTime(2026, 10, 5, 18, 0),
      );

      expect(result.timeUtilization, 0);
    });

    test('does not penalize a single long task split into multiple blocks', () {
      final task = Task(
        id: 'physics',
        title: 'Physics',
        estimatedMinutes: 120,
        createdAt: DateTime(2026, 10, 5),
      );

      final blocks = [
        TimeBlock(
          id: 'physics_part_1',
          taskId: 'physics',
          startTime: DateTime(2026, 10, 5, 10, 0),
          endTime: DateTime(2026, 10, 5, 10, 50),
        ),
        TimeBlock(
          id: 'physics_part_2',
          taskId: 'physics',
          startTime: DateTime(2026, 10, 5, 11, 0),
          endTime: DateTime(2026, 10, 5, 11, 50),
        ),
      ];

      final result = ScheduleQualityAnalyzer().analyze(
        tasks: [task],
        scheduledBlocks: blocks,
        availableStart: DateTime(2026, 10, 5, 9, 0),
        availableEnd: DateTime(2026, 10, 5, 13, 0),
      );

      expect(result.workloadBalance, 100);
    });
    test('ignores task blocks outside the available window for priority fulfilment', () {
      final start = DateTime(2026, 10, 5, 10, 0);

      final urgentTask = Task(
        id: 'urgent',
        title: 'Urgent task',
        priority: TaskPriority.urgent,
        estimatedMinutes: 60,
        createdAt: start,
      );

      final lowTask = Task(
        id: 'low',
        title: 'Low priority task',
        priority: TaskPriority.low,
        estimatedMinutes: 60,
        createdAt: start,
      );

      final result = ScheduleQualityAnalyzer().analyze(
        tasks: [urgentTask, lowTask],
        scheduledBlocks: [
          TimeBlock(
            id: 'urgent_old',
            taskId: 'urgent',
            startTime: DateTime(2026, 10, 5, 8, 0),
            endTime: DateTime(2026, 10, 5, 9, 0),
          ),
          TimeBlock(
            id: 'low_today',
            taskId: 'low',
            startTime: start,
            endTime: start.add(const Duration(hours: 1)),
          ),
          TimeBlock(
            id: 'urgent_today',
            taskId: 'urgent',
            startTime: start.add(const Duration(hours: 1)),
            endTime: start.add(const Duration(hours: 2)),
          ),
        ],
        availableStart: start,
        availableEnd: DateTime(2026, 10, 5, 13, 0),
      );

      expect(result.priorityFulfilment, 0);
    });
    test('excludes completed and missed tasks from task coverage', () {
      final start = DateTime(2026, 10, 5, 10, 0);

      final tasks = [
        Task(
          id: 'completed',
          title: 'Completed task',
          estimatedMinutes: 60,
          status: TaskStatus.completed,
          createdAt: start,
        ),
        Task(
          id: 'missed',
          title: 'Missed task',
          estimatedMinutes: 60,
          status: TaskStatus.missed,
          createdAt: start,
        ),
        Task(
          id: 'pending',
          title: 'Pending task',
          estimatedMinutes: 60,
          status: TaskStatus.pending,
          createdAt: start,
        ),
      ];

      final result = ScheduleQualityAnalyzer().analyze(
        tasks: tasks,
        scheduledBlocks: [
          TimeBlock(
            id: 'pending_block',
            taskId: 'pending',
            startTime: start,
            endTime: start.add(const Duration(minutes: 60)),
          ),
        ],
        availableStart: start,
        availableEnd: start.add(const Duration(hours: 3)),
      );

      expect(result.taskCoverage, 100);
    });
    test('does not consider a partially scheduled task deadline-safe', () {
      final start = DateTime(2026, 10, 5, 10, 0);

      final task = Task(
        id: 'physics',
        title: 'Physics',
        estimatedMinutes: 120,
        deadline: DateTime(2026, 10, 5, 12, 0),
        createdAt: start,
      );

      final result = ScheduleQualityAnalyzer().analyze(
        tasks: [task],
        scheduledBlocks: [
          TimeBlock(
            id: 'physics_part',
            taskId: 'physics',
            startTime: start,
            endTime: start.add(const Duration(minutes: 60)),
          ),
        ],
        availableStart: start,
        availableEnd: DateTime(2026, 10, 5, 13, 0),
      );

      expect(result.deadlineSafety, 0);
    });

    test('ignores task blocks scheduled after the planning window for priority fulfilment', () {
      final start = DateTime(2026, 10, 5, 10, 0);
      final end = DateTime(2026, 10, 5, 13, 0);

      final tasks = [
        Task(
          id: 'urgent',
          title: 'Urgent task',
          estimatedMinutes: 60,
          priority: TaskPriority.urgent,
          createdAt: start,
        ),
        Task(
          id: 'low',
          title: 'Low priority task',
          estimatedMinutes: 60,
          priority: TaskPriority.low,
          createdAt: start,
        ),
      ];

      final result = ScheduleQualityAnalyzer().analyze(
        tasks: tasks,
        scheduledBlocks: [
          TimeBlock(
            id: 'urgent_future',
            taskId: 'urgent',
            startTime: end.add(const Duration(hours: 2)),
            endTime: end.add(const Duration(hours: 3)),
          ),
          TimeBlock(
            id: 'low_future',
            taskId: 'low',
            startTime: end.add(const Duration(hours: 3)),
            endTime: end.add(const Duration(hours: 4)),
          ),
        ],
        availableStart: start,
        availableEnd: end,
      );

      expect(result.priorityFulfilment, 0);
    });

    test('excludes completed and missed tasks from priority fulfilment', () {
      final start = DateTime(2026, 10, 5, 10, 0);

      final tasks = [
        Task(
          id: 'completed_urgent',
          title: 'Completed urgent task',
          estimatedMinutes: 60,
          priority: TaskPriority.urgent,
          status: TaskStatus.completed,
          createdAt: start,
        ),
        Task(
          id: 'missed_urgent',
          title: 'Missed urgent task',
          estimatedMinutes: 60,
          priority: TaskPriority.urgent,
          status: TaskStatus.missed,
          createdAt: start,
        ),
        Task(
          id: 'pending_low',
          title: 'Pending low priority task',
          estimatedMinutes: 60,
          priority: TaskPriority.low,
          status: TaskStatus.pending,
          createdAt: start,
        ),
      ];

      final result = ScheduleQualityAnalyzer().analyze(
        tasks: tasks,
        scheduledBlocks: [
          TimeBlock(
            id: 'pending_block',
            taskId: 'pending_low',
            startTime: start,
            endTime: start.add(const Duration(minutes: 60)),
          ),
        ],
        availableStart: start,
        availableEnd: start.add(const Duration(hours: 3)),
      );

      expect(result.priorityFulfilment, 100);
    });

    test(
      'ignores task blocks outside the planning window for deadline safety',
      () {
        final start = DateTime(2026, 10, 5, 10, 0);
        final end = DateTime(2026, 10, 5, 13, 0);

        final task = Task(
          id: 'physics',
          title: 'Physics',
          estimatedMinutes: 60,
          deadline: DateTime(2026, 10, 5, 12, 0),
          createdAt: start,
        );

        final result = ScheduleQualityAnalyzer().analyze(
          tasks: [task],
          scheduledBlocks: [
            TimeBlock(
              id: 'physics_outside',
              taskId: 'physics',
              startTime: end.add(const Duration(hours: 1)),
              endTime: end.add(const Duration(hours: 2)),
            ),
          ],
          availableStart: start,
          availableEnd: end,
        );

        expect(result.deadlineSafety, 0);
      },
    );

    test(
      'ignores blocks after planning window when calculating deadline safety',
      () {
        final start = DateTime(2026, 10, 5, 10, 0);
        final end = DateTime(2026, 10, 5, 13, 0);

        final task = Task(
          id: 'physics',
          title: 'Physics',
          estimatedMinutes: 60,
          deadline: DateTime(2026, 10, 5, 17, 0),
          createdAt: start,
        );

        final result = ScheduleQualityAnalyzer().analyze(
          tasks: [task],
          scheduledBlocks: [
            TimeBlock(
              id: 'future_block',
              taskId: 'physics',
              startTime: end.add(const Duration(hours: 1)),
              endTime: end.add(const Duration(hours: 2)),
            ),
          ],
          availableStart: start,
          availableEnd: end,
        );

        expect(result.deadlineSafety, 0);
      },
    );

    test(
      'ignores blocks before planning window when calculating deadline safety',
      () {
        final start = DateTime(2026, 10, 5, 10, 0);
        final end = DateTime(2026, 10, 5, 13, 0);

        final task = Task(
          id: 'physics',
          title: 'Physics',
          estimatedMinutes: 60,
          deadline: DateTime(2026, 10, 5, 17, 0),
          createdAt: start,
        );

        final result = ScheduleQualityAnalyzer().analyze(
          tasks: [task],
          scheduledBlocks: [
            TimeBlock(
              id: 'past_block',
              taskId: 'physics',
              startTime: start.subtract(const Duration(hours: 2)),
              endTime: start.subtract(const Duration(hours: 1)),
            ),
          ],
          availableStart: start,
          availableEnd: end,
        );

        expect(result.deadlineSafety, 0);
      },
    );

    test('does not combine inside and outside window blocks to satisfy task duration', () {
      final start = DateTime(2026, 10, 5, 10, 0);
      final end = DateTime(2026, 10, 5, 13, 0);

      final task = Task(
        id: 'physics',
        title: 'Physics',
        estimatedMinutes: 120,
        deadline: DateTime(2026, 10, 5, 17, 0),
        createdAt: start,
      );

      final result = ScheduleQualityAnalyzer().analyze(
        tasks: [task],
        scheduledBlocks: [
          TimeBlock(
            id: 'inside_block',
            taskId: 'physics',
            startTime: start,
            endTime: start.add(const Duration(minutes: 60)),
          ),
          TimeBlock(
            id: 'outside_block',
            taskId: 'physics',
            startTime: end.add(const Duration(hours: 1)),
            endTime: end.add(const Duration(hours: 2)),
          ),
        ],
        availableStart: start,
        availableEnd: end,
      );

      expect(result.deadlineSafety, 0);
    });

    test('does not count overlapping blocks twice for deadline safety', () {
      final start = DateTime(2026, 10, 5, 10, 0);

      final task = Task(
        id: 'physics',
        title: 'Physics',
        estimatedMinutes: 120,
        deadline: DateTime(2026, 10, 5, 13, 0),
        createdAt: start,
      );

      final result = ScheduleQualityAnalyzer().analyze(
        tasks: [task],
        scheduledBlocks: [
          TimeBlock(
            id: 'block_one',
            taskId: 'physics',
            startTime: start,
            endTime: start.add(const Duration(minutes: 60)),
          ),
          TimeBlock(
            id: 'block_two',
            taskId: 'physics',
            startTime: start.add(const Duration(minutes: 30)),
            endTime: start.add(const Duration(minutes: 90)),
          ),
        ],
        availableStart: start,
        availableEnd: start.add(const Duration(hours: 3)),
      );

      expect(result.deadlineSafety, 0);
    });

    test('excludes completed and missed tasks from deadline safety', () {
      final start = DateTime(2026, 10, 5, 10, 0);

      final tasks = [
        Task(
          id: 'completed',
          title: 'Completed task',
          estimatedMinutes: 60,
          status: TaskStatus.completed,
          deadline: DateTime(2026, 10, 5, 12, 0),
          createdAt: start,
        ),
        Task(
          id: 'missed',
          title: 'Missed task',
          estimatedMinutes: 60,
          status: TaskStatus.missed,
          deadline: DateTime(2026, 10, 5, 12, 0),
          createdAt: start,
        ),
      ];

      final result = ScheduleQualityAnalyzer().analyze(
        tasks: tasks,
        scheduledBlocks: [],
        availableStart: start,
        availableEnd: start.add(const Duration(hours: 3)),
      );

      expect(result.deadlineSafety, 100);
    });

    test('a break separates consecutive long task sessions', () {
      final start = DateTime(2026, 10, 5, 9, 0);

      final tasks = [
        Task(
          id: 'physics',
          title: 'Physics',
          estimatedMinutes: 120,
          createdAt: start,
        ),
        Task(
          id: 'maths',
          title: 'Mathematics',
          estimatedMinutes: 120,
          createdAt: start,
        ),
      ];

      final result = ScheduleQualityAnalyzer().analyze(
        tasks: tasks,
        scheduledBlocks: [
          TimeBlock(
            id: 'physics_block',
            taskId: 'physics',
            startTime: start,
            endTime: start.add(const Duration(hours: 2)),
          ),
          TimeBlock(
            id: 'break',
            taskId: 'break',
            startTime: start.add(const Duration(hours: 2)),
            endTime: start.add(const Duration(hours: 2, minutes: 15)),
            blockType: ScheduledBlockType.shortBreak,
          ),
          TimeBlock(
            id: 'maths_block',
            taskId: 'maths',
            startTime: start.add(const Duration(hours: 2, minutes: 15)),
            endTime: start.add(const Duration(hours: 4, minutes: 15)),
          ),
        ],
        availableStart: start,
        availableEnd: start.add(const Duration(hours: 5)),
      );

      expect(result.workloadBalance, 100);
    });

    test(
      'does not count blocks that only touch at their boundaries as conflicts',
      () {
        final start = DateTime(2026, 10, 5, 10, 0);

        final result = ScheduleQualityAnalyzer().analyze(
          tasks: [],
          scheduledBlocks: [
            TimeBlock(
              id: 'first',
              taskId: 'first',
              startTime: start,
              endTime: start.add(const Duration(hours: 1)),
            ),
            TimeBlock(
              id: 'second',
              taskId: 'second',
              startTime: start.add(const Duration(hours: 1)),
              endTime: start.add(const Duration(hours: 2)),
            ),
          ],
          availableStart: start,
          availableEnd: start.add(const Duration(hours: 3)),
        );

        expect(result.conflictScore, 100);
      },
    );

    test('counts each overlapping pair when three blocks overlap', () {
      final start = DateTime(2026, 10, 5, 10, 0);

      final result = ScheduleQualityAnalyzer().analyze(
        tasks: [],
        scheduledBlocks: [
          TimeBlock(
            id: 'first',
            taskId: 'first',
            startTime: start,
            endTime: start.add(const Duration(hours: 2)),
          ),
          TimeBlock(
            id: 'second',
            taskId: 'second',
            startTime: start.add(const Duration(minutes: 30)),
            endTime: start.add(const Duration(hours: 2, minutes: 30)),
          ),
          TimeBlock(
            id: 'third',
            taskId: 'third',
            startTime: start.add(const Duration(minutes: 45)),
            endTime: start.add(const Duration(hours: 1, minutes: 45)),
          ),
        ],
        availableStart: start,
        availableEnd: start.add(const Duration(hours: 3)),
      );

      expect(result.conflictScore, 25);
    });

    test('calculates the exact overall score for an empty schedule', () {
      final start = DateTime(2026, 10, 5, 10, 0);

      final result = ScheduleQualityAnalyzer().analyze(
        tasks: [],
        scheduledBlocks: [],
        availableStart: start,
        availableEnd: start.add(const Duration(hours: 2)),
      );

      expect(result.taskCoverage, 100);
      expect(result.deadlineSafety, 100);
      expect(result.priorityFulfilment, 100);
      expect(result.conflictScore, 100);
      expect(result.workloadBalance, 100);
      expect(result.timeUtilization, 0);
      expect(result.overallScore, 91);
    });

    test('rewards evenly distributed workload across the day', () {
      final start = DateTime(2026, 12, 11, 8);

      final blocks = List.generate(
        4,
        (index) => TimeBlock(
          id: 'task_$index',
          taskId: 'task_$index',
          startTime: start.add(Duration(hours: index)),
          endTime: start.add(Duration(hours: index, minutes: 30)),
        ),
      );

      final result = ScheduleQualityAnalyzer().analyze(
        tasks: const [],
        scheduledBlocks: blocks,
        availableStart: start,
        availableEnd: start.add(const Duration(hours: 4)),
      );

      expect(result.workloadBalance, 100);
    });

    test('penalizes workload concentrated in one part of the day', () {
      final start = DateTime(2026, 12, 11, 8);

      final blocks = [
        TimeBlock(
          id: 'task_1',
          taskId: 'task_1',
          startTime: start,
          endTime: start.add(const Duration(minutes: 60)),
        ),
        TimeBlock(
          id: 'task_2',
          taskId: 'task_2',
          startTime: start.add(const Duration(minutes: 60)),
          endTime: start.add(const Duration(minutes: 120)),
        ),
      ];

      final result = ScheduleQualityAnalyzer().analyze(
        tasks: const [],
        scheduledBlocks: blocks,
        availableStart: start,
        availableEnd: start.add(const Duration(hours: 4)),
      );

      expect(result.workloadBalance, lessThan(100));
    });

    test('does not count breaks as workload', () {
      final start = DateTime(2026, 12, 11, 8);

      final blocks = [
        TimeBlock(
          id: 'work_1',
          taskId: 'task_1',
          startTime: start,
          endTime: start.add(const Duration(minutes: 30)),
        ),
        TimeBlock(
          id: 'break_1',
          taskId: 'break',
          startTime: start.add(const Duration(minutes: 30)),
          endTime: start.add(const Duration(minutes: 60)),
          blockType: ScheduledBlockType.shortBreak,
        ),
        TimeBlock(
          id: 'work_2',
          taskId: 'task_2',
          startTime: start.add(const Duration(hours: 1)),
          endTime: start.add(const Duration(hours: 1, minutes: 30)),
        ),
      ];

      final result = ScheduleQualityAnalyzer().analyze(
        tasks: const [],
        scheduledBlocks: blocks,
        availableStart: start,
        availableEnd: start.add(const Duration(hours: 2)),
      );

      expect(result.workloadBalance, 100);
    });
  });
}
