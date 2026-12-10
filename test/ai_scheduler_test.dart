import 'package:flutter_test/flutter_test.dart';

import 'package:vortex_ai/features/scheduler/ai_scheduler/ai_scheduler.dart';
import 'package:vortex_ai/models/task.dart';

void main() {
  const scheduler = AiScheduler();

  group('AiScheduler', () {
    test('prioritizes tasks with closer deadlines', () {
      final now = DateTime.now();

      final laterDeadlineTask = Task(
        id: '1',
        title: 'Later deadline',
        priority: TaskPriority.medium,
        estimatedMinutes: 60,
        deadline: now.add(const Duration(hours: 48)),
        createdAt: now,
      );

      final urgentDeadlineTask = Task(
        id: '2',
        title: 'Urgent deadline',
        priority: TaskPriority.medium,
        estimatedMinutes: 60,
        deadline: now.add(const Duration(hours: 4)),
        createdAt: now,
      );

      final result = scheduler.prioritizeTasks([
        laterDeadlineTask,
        urgentDeadlineTask,
      ]);

      expect(result.first.id, '2');
      expect(result[1].id, '1');
    });

    test('prioritizes urgent tasks over low-priority tasks with deadlines', () {
      final now = DateTime(2026, 10, 1, 8);
      final fixedScheduler = AiScheduler(clock: () => now);

      final noDeadlineTask = Task(
        id: '1',
        title: 'No deadline',
        priority: TaskPriority.urgent,
        estimatedMinutes: 60,
        createdAt: now,
      );

      final deadlineTask = Task(
        id: '2',
        title: 'Has deadline',
        priority: TaskPriority.low,
        estimatedMinutes: 60,
        deadline: now.add(const Duration(days: 2)),
        createdAt: now,
      );

      final result = fixedScheduler.prioritizeTasks([
        noDeadlineTask,
        deadlineTask,
      ]);

      expect(result.first.id, '1');
      expect(result[1].id, '2');
    });

    test('ignores completed and missed tasks', () {
      final now = DateTime.now();

      final pendingTask = Task(id: '1', title: 'Pending', createdAt: now);

      final completedTask = Task(
        id: '2',
        title: 'Completed',
        status: TaskStatus.completed,
        createdAt: now,
      );

      final missedTask = Task(
        id: '3',
        title: 'Missed',
        status: TaskStatus.missed,
        createdAt: now,
      );

      final result = scheduler.prioritizeTasks([
        pendingTask,
        completedTask,
        missedTask,
      ]);

      expect(result.length, 1);
      expect(result.first.id, '1');
    });

    test('uses the injected clock when prioritizing deadlines', () {
      final fixedNow = DateTime(2026, 10, 1, 8);

      final fixedScheduler = AiScheduler(clock: () => fixedNow);

      final laterDeadlineTask = Task(
        id: '1',
        title: 'Later deadline',
        priority: TaskPriority.medium,
        estimatedMinutes: 60,
        deadline: fixedNow.add(const Duration(hours: 48)),
        createdAt: fixedNow,
      );

      final urgentDeadlineTask = Task(
        id: '2',
        title: 'Urgent deadline',
        priority: TaskPriority.medium,
        estimatedMinutes: 60,
        deadline: fixedNow.add(const Duration(hours: 4)),
        createdAt: fixedNow,
      );

      final result = fixedScheduler.prioritizeTasks([
        laterDeadlineTask,
        urgentDeadlineTask,
      ]);

      expect(result.first.id, '2');
      expect(result[1].id, '1');
    });

    test('prioritizes in-progress tasks when scores are otherwise equal', () {
      final now = DateTime(2026, 10, 1, 8);
      final fixedScheduler = AiScheduler(clock: () => now);

      final pendingTask = Task(
        id: '1',
        title: 'Pending task',
        priority: TaskPriority.medium,
        estimatedMinutes: 60,
        createdAt: now,
      );

      final inProgressTask = Task(
        id: '2',
        title: 'In-progress task',
        priority: TaskPriority.medium,
        status: TaskStatus.inProgress,
        estimatedMinutes: 60,
        createdAt: now,
      );

      final result = fixedScheduler.prioritizeTasks([
        pendingTask,
        inProgressTask,
      ]);

      expect(result.first.id, '2');
      expect(result[1].id, '1');
    });

    test('prioritizes overdue tasks over tasks with later deadlines', () {
      final now = DateTime(2026, 10, 1, 8);
      final fixedScheduler = AiScheduler(clock: () => now);

      final laterTask = Task(
        id: '1',
        title: 'Later deadline',
        priority: TaskPriority.medium,
        estimatedMinutes: 60,
        deadline: now.add(const Duration(hours: 24)),
        createdAt: now,
      );

      final overdueTask = Task(
        id: '2',
        title: 'Overdue task',
        priority: TaskPriority.medium,
        estimatedMinutes: 60,
        deadline: now.subtract(const Duration(hours: 2)),
        createdAt: now,
      );

      final result = fixedScheduler.prioritizeTasks([laterTask, overdueTask]);

      expect(result.first.id, '2');
      expect(result[1].id, '1');
    });
    test(
      'prioritizes longer tasks when scores are equal and deadlines are absent',
      () {
        final now = DateTime(2026, 10, 1, 8);
        final fixedScheduler = AiScheduler(clock: () => now);

        final shortTask = Task(
          id: '1',
          title: 'Short task',
          priority: TaskPriority.medium,
          estimatedMinutes: 30,
          createdAt: now,
        );

        final longTask = Task(
          id: '2',
          title: 'Long task',
          priority: TaskPriority.medium,
          estimatedMinutes: 120,
          createdAt: now,
        );

        final result = fixedScheduler.prioritizeTasks([shortTask, longTask]);

        expect(result.first.id, '2');
        expect(result[1].id, '1');
      },
    );

    test('prioritizes a deadline within six hours over one beyond six hours when scores differ by urgency', () {
      final now = DateTime(2026, 10, 1, 8);
      final fixedScheduler = AiScheduler(clock: () => now);

      final beyondSixHours = Task(
        id: '1',
        title: 'Deadline in 6 hours 59 minutes',
        priority: TaskPriority.medium,
        estimatedMinutes: 60,
        deadline: now.add(const Duration(hours: 6, minutes: 59)),
        createdAt: now,
      );

      final withinSixHours = Task(
        id: '2',
        title: 'Deadline in 5 hours',
        priority: TaskPriority.medium,
        estimatedMinutes: 60,
        deadline: now.add(const Duration(hours: 5)),
        createdAt: now,
      );

      final result = fixedScheduler.prioritizeTasks([
        beyondSixHours,
        withinSixHours,
      ]);

      expect(result.first.id, '2');
      expect(result[1].id, '1');
    });

    test('prioritizes urgent tasks without deadlines over low-priority tasks with distant deadlines', () {
      final now = DateTime(2026, 10, 1, 8);
      final fixedScheduler = AiScheduler(clock: () => now);

      final urgentWithoutDeadline = Task(
        id: 'urgent',
        title: 'Urgent task without deadline',
        priority: TaskPriority.urgent,
        estimatedMinutes: 60,
        createdAt: now,
      );

      final lowPriorityWithDistantDeadline = Task(
        id: 'low',
        title: 'Low-priority task with distant deadline',
        priority: TaskPriority.low,
        estimatedMinutes: 60,
        deadline: now.add(const Duration(days: 7)),
        createdAt: now,
      );

      final result = fixedScheduler.prioritizeTasks([
        lowPriorityWithDistantDeadline,
        urgentWithoutDeadline,
      ]);

      expect(result.first.id, 'urgent');
      expect(result[1].id, 'low');
    });

    test('prioritizes overdue tasks over urgent tasks without deadlines', () {
      final now = DateTime(2026, 10, 1, 8);
      final fixedScheduler = AiScheduler(clock: () => now);

      final urgentTaskWithoutDeadline = Task(
        id: 'urgent',
        title: 'Urgent task without deadline',
        priority: TaskPriority.urgent,
        estimatedMinutes: 60,
        createdAt: now,
      );

      final overdueLowPriorityTask = Task(
        id: 'overdue',
        title: 'Overdue low-priority task',
        priority: TaskPriority.low,
        estimatedMinutes: 60,
        deadline: now.subtract(const Duration(hours: 2)),
        createdAt: now,
      );

      final result = fixedScheduler.prioritizeTasks([
        urgentTaskWithoutDeadline,
        overdueLowPriorityTask,
      ]);

      expect(result.first.id, 'overdue');
      expect(result[1].id, 'urgent');
    });
    test('prioritizes higher-priority tasks when both are overdue', () {
      final now = DateTime(2026, 10, 1, 8);
      final fixedScheduler = AiScheduler(clock: () => now);

      final lowPriorityOverdue = Task(
        id: 'low',
        title: 'Low-priority overdue task',
        priority: TaskPriority.low,
        estimatedMinutes: 60,
        deadline: now.subtract(const Duration(hours: 2)),
        createdAt: now,
      );

      final urgentOverdue = Task(
        id: 'urgent',
        title: 'Urgent overdue task',
        priority: TaskPriority.urgent,
        estimatedMinutes: 60,
        deadline: now.subtract(const Duration(hours: 2)),
        createdAt: now,
      );

      final result = fixedScheduler.prioritizeTasks([
        lowPriorityOverdue,
        urgentOverdue,
      ]);

      expect(result.first.id, 'urgent');
      expect(result[1].id, 'low');
    });
    test(
      'prioritizes tasks overdue for longer when priority and status match',
      () {
        final now = DateTime(2026, 10, 1, 8);
        final fixedScheduler = AiScheduler(clock: () => now);

        final slightlyOverdue = Task(
          id: 'slightly-overdue',
          title: 'Slightly overdue task',
          priority: TaskPriority.medium,
          estimatedMinutes: 60,
          deadline: now.subtract(const Duration(minutes: 30)),
          createdAt: now,
        );

        final severelyOverdue = Task(
          id: 'severely-overdue',
          title: 'Severely overdue task',
          priority: TaskPriority.medium,
          estimatedMinutes: 60,
          deadline: now.subtract(const Duration(days: 3)),
          createdAt: now,
        );

        final result = fixedScheduler.prioritizeTasks([
          slightlyOverdue,
          severelyOverdue,
        ]);

        expect(result.first.id, 'severely-overdue');
        expect(result[1].id, 'slightly-overdue');
      },
    );
    test('AiScheduler preserves priority over extreme overdue duration', () {
      final now = DateTime(2026, 10, 1, 8);

      final highPriorityTask = Task(
        id: 'high',
        title: 'High-priority task overdue by 30 minutes',
        priority: TaskPriority.high,
        estimatedMinutes: 60,
        deadline: now.subtract(const Duration(minutes: 30)),
        createdAt: now,
      );

      final lowPriorityTask = Task(
        id: 'low',
        title: 'Low-priority task overdue by 3 days',
        priority: TaskPriority.low,
        estimatedMinutes: 60,
        deadline: now.subtract(const Duration(days: 3)),
        createdAt: now,
      );

      final scheduler = AiScheduler(clock: () => now);

      final result = scheduler.prioritizeTasks([
        lowPriorityTask,
        highPriorityTask,
      ]);

      expect(result.map((task) => task.id).toList(), ['high', 'low']);
    });

    test('preserves input order when task scores and tie-breakers match', () {
      final now = DateTime(2026, 10, 1, 8);
      final fixedScheduler = AiScheduler(clock: () => now);

      final firstTask = Task(
        id: 'first',
        title: 'First task',
        priority: TaskPriority.medium,
        estimatedMinutes: 60,
        createdAt: now,
      );

      final secondTask = Task(
        id: 'second',
        title: 'Second task',
        priority: TaskPriority.medium,
        estimatedMinutes: 60,
        createdAt: now,
      );

      final result = fixedScheduler.prioritizeTasks([firstTask, secondTask]);

      expect(result.map((task) => task.id).toList(), ['first', 'second']);
    });

    test('returns the same order across repeated calls', () {
      final now = DateTime(2026, 10, 1, 8);
      final fixedScheduler = AiScheduler(clock: () => now);

      final tasks = [
        Task(
          id: 'first',
          title: 'First task',
          priority: TaskPriority.medium,
          estimatedMinutes: 60,
          createdAt: now,
        ),
        Task(
          id: 'urgent',
          title: 'Urgent task',
          priority: TaskPriority.urgent,
          estimatedMinutes: 30,
          createdAt: now,
        ),
        Task(
          id: 'last',
          title: 'Last task',
          priority: TaskPriority.medium,
          estimatedMinutes: 60,
          createdAt: now,
        ),
      ];

      final firstResult = fixedScheduler
          .prioritizeTasks(tasks)
          .map((task) => task.id)
          .toList();

      final secondResult = fixedScheduler
          .prioritizeTasks(tasks)
          .map((task) => task.id)
          .toList();

      expect(secondResult, firstResult);
      expect(firstResult, ['urgent', 'first', 'last']);
    });

    test('prioritizes a task due exactly six hours from now', () {
      final now = DateTime(2026, 10, 1, 8);
      final fixedScheduler = AiScheduler(clock: () => now);

      final beyondSixHours = Task(
        id: '1',
        title: 'Beyond six hours',
        priority: TaskPriority.medium,
        estimatedMinutes: 60,
        deadline: now.add(const Duration(hours: 6, minutes: 1)),
        createdAt: now,
      );

      final exactlySixHours = Task(
        id: '2',
        title: 'Exactly six hours',
        priority: TaskPriority.medium,
        estimatedMinutes: 60,
        deadline: now.add(const Duration(hours: 6)),
        createdAt: now,
      );

      final result = fixedScheduler.prioritizeTasks([
        beyondSixHours,
        exactlySixHours,
      ]);

      expect(result.first.id, '2');
    });

    test('applies the 24-hour deadline urgency boundary correctly', () {
      final now = DateTime(2026, 10, 1, 8);
      final fixedScheduler = AiScheduler(clock: () => now);

      final beyond24Hours = Task(
        id: '1',
        title: 'Beyond 24 hours',
        priority: TaskPriority.medium,
        estimatedMinutes: 60,
        deadline: now.add(const Duration(hours: 24, minutes: 1)),
        createdAt: now,
      );

      final exactly24Hours = Task(
        id: '2',
        title: 'Exactly 24 hours',
        priority: TaskPriority.medium,
        estimatedMinutes: 60,
        deadline: now.add(const Duration(hours: 24)),
        createdAt: now,
      );

      final result = fixedScheduler.prioritizeTasks([
        beyond24Hours,
        exactly24Hours,
      ]);

      expect(result.first.id, '2');
    });

    test('applies the 48-hour deadline urgency boundary correctly', () {
      final now = DateTime(2026, 10, 1, 8);
      final fixedScheduler = AiScheduler(clock: () => now);

      final beyond48Hours = Task(
        id: '1',
        title: 'Beyond 48 hours',
        priority: TaskPriority.medium,
        estimatedMinutes: 60,
        deadline: now.add(const Duration(hours: 48, minutes: 1)),
        createdAt: now,
      );

      final exactly48Hours = Task(
        id: '2',
        title: 'Exactly 48 hours',
        priority: TaskPriority.medium,
        estimatedMinutes: 60,
        deadline: now.add(const Duration(hours: 48)),
        createdAt: now,
      );

      final result = fixedScheduler.prioritizeTasks([
        beyond48Hours,
        exactly48Hours,
      ]);

      expect(result.first.id, '2');
    });

    test('treats a deadline exactly at the current time as overdue', () {
      final now = DateTime(2026, 10, 1, 8);
      final fixedScheduler = AiScheduler(clock: () => now);

      final noDeadlineTask = Task(
        id: '1',
        title: 'Urgent without deadline',
        priority: TaskPriority.urgent,
        estimatedMinutes: 60,
        createdAt: now,
      );

      final deadlineNowTask = Task(
        id: '2',
        title: 'Deadline now',
        priority: TaskPriority.low,
        estimatedMinutes: 60,
        deadline: now,
        createdAt: now,
      );

      final result = fixedScheduler.prioritizeTasks([
        noDeadlineTask,
        deadlineNowTask,
      ]);

      expect(result.first.id, '2');
    });

    test('returns an empty list when there are no tasks', () {
      final result = scheduler.prioritizeTasks([]);

      expect(result, isEmpty);
    });

    test('returns an empty list when all tasks are completed or missed', () {
      final now = DateTime(2026, 10, 1, 8);

      final tasks = [
        Task(
          id: '1',
          title: 'Completed',
          status: TaskStatus.completed,
          createdAt: now,
        ),
        Task(
          id: '2',
          title: 'Missed',
          status: TaskStatus.missed,
          createdAt: now,
        ),
      ];

      final result = scheduler.prioritizeTasks(tasks);

      expect(result, isEmpty);
    });

    test('does not modify the original task list', () {
      final now = DateTime(2026, 10, 1, 8);
      final fixedScheduler = AiScheduler(clock: () => now);

      final tasks = [
        Task(
          id: '1',
          title: 'Low priority',
          priority: TaskPriority.low,
          createdAt: now,
        ),
        Task(
          id: '2',
          title: 'Urgent priority',
          priority: TaskPriority.urgent,
          createdAt: now,
        ),
      ];

      final originalOrder = tasks.map((task) => task.id).toList();

      fixedScheduler.prioritizeTasks(tasks);

      expect(tasks.map((task) => task.id).toList(), originalOrder);
    });

    test('AiScheduler prevents overdue and in-progress bonuses from overpowering priority', () {
      final now = DateTime(2026, 10, 1, 8);

      final mediumPriorityTask = Task(
        id: 'medium',
        title: 'Medium-priority overdue task',
        priority: TaskPriority.medium,
        estimatedMinutes: 60,
        deadline: now.subtract(const Duration(days: 10)),
        createdAt: now,
        status: TaskStatus.pending,
      );

      final lowPriorityTask = Task(
        id: 'low',
        title: 'Low-priority overdue task in progress',
        priority: TaskPriority.low,
        estimatedMinutes: 60,
        deadline: now.subtract(const Duration(days: 10)),
        createdAt: now,
        status: TaskStatus.inProgress,
      );

      final scheduler = AiScheduler(clock: () => now);

      final result = scheduler.prioritizeTasks([
        lowPriorityTask,
        mediumPriorityTask,
      ]);

      expect(result.map((task) => task.id).toList(), ['medium', 'low']);
    });

    test('AiScheduler prioritizes earlier deadlines when scores are equal', () {
      final now = DateTime(2026, 10, 1, 8);

      final laterTask = Task(
        id: 'later',
        title: 'Later deadline',
        priority: TaskPriority.medium,
        estimatedMinutes: 60,
        deadline: now.add(const Duration(hours: 18)),
        createdAt: now,
      );

      final earlierTask = Task(
        id: 'earlier',
        title: 'Earlier deadline',
        priority: TaskPriority.medium,
        estimatedMinutes: 60,
        deadline: now.add(const Duration(hours: 12)),
        createdAt: now,
      );

      final scheduler = AiScheduler(clock: () => now);

      final result = scheduler.prioritizeTasks([laterTask, earlierTask]);

      expect(result.map((task) => task.id).toList(), ['earlier', 'later']);
    });

    test(
      'AiScheduler prioritizes tasks with deadlines when scores are equal',
      () {
        final now = DateTime(2026, 10, 1, 8);

        final noDeadlineTask = Task(
          id: 'no_deadline',
          title: 'Task without deadline',
          priority: TaskPriority.medium,
          estimatedMinutes: 60,
          createdAt: now,
        );

        final deadlineTask = Task(
          id: 'with_deadline',
          title: 'Task with distant deadline',
          priority: TaskPriority.medium,
          estimatedMinutes: 60,
          deadline: now.add(const Duration(days: 10)),
          createdAt: now,
        );

        final scheduler = AiScheduler(clock: () => now);

        final result = scheduler.prioritizeTasks([
          noDeadlineTask,
          deadlineTask,
        ]);

        expect(result.map((task) => task.id).toList(), [
          'with_deadline',
          'no_deadline',
        ]);
      },
    );
  });
}
