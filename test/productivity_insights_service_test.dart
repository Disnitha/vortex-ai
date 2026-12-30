import 'package:flutter_test/flutter_test.dart';
import 'package:vortex_ai/features/insights/services/productivity_insights_service.dart';
import 'package:vortex_ai/models/scheduled_task.dart';
import 'package:vortex_ai/models/task.dart';

void main() {
  const service = ProductivityInsightsService();

  final now = DateTime(2026, 12, 29, 12);

  Task createTask({
    required String id,
    TaskStatus status = TaskStatus.pending,
    DateTime? completedAt,
    String category = 'General',
  }) {
    return Task(
      id: id,
      title: 'Task $id',
      status: status,
      completedAt: completedAt,
      category: category,
      createdAt: DateTime(2026, 12, 20),
    );
  }

  group('ProductivityInsightsService', () {
    test('returns zero statistics for empty data', () {
      final result = service.calculate(
        tasks: [],
        scheduledTasks: [],
        now: now,
      );

      expect(result.totalTasks, 0);
      expect(result.completedTasks, 0);
      expect(result.completionRate, 0);
      expect(result.completedInPeriod, 0);
      expect(result.scheduledMinutesInPeriod, 0);
      expect(result.dailyCompletions, hasLength(7));
      expect(result.categoryCompletions, isEmpty);
    });

    test('calculates task status counts and completion rate', () {
      final tasks = [
        createTask(id: '1', status: TaskStatus.completed),
        createTask(id: '2', status: TaskStatus.completed),
        createTask(id: '3', status: TaskStatus.pending),
        createTask(id: '4', status: TaskStatus.inProgress),
        createTask(id: '5', status: TaskStatus.missed),
      ];

      final result = service.calculate(
        tasks: tasks,
        scheduledTasks: [],
        now: now,
      );

      expect(result.totalTasks, 5);
      expect(result.completedTasks, 2);
      expect(result.pendingTasks, 1);
      expect(result.inProgressTasks, 1);
      expect(result.missedTasks, 1);
      expect(result.completionRate, 0.4);
    });

    test('counts completions on the correct days', () {
      final tasks = [
        createTask(
          id: '1',
          status: TaskStatus.completed,
          completedAt: DateTime(2026, 12, 29, 9),
        ),
        createTask(
          id: '2',
          status: TaskStatus.completed,
          completedAt: DateTime(2026, 12, 29, 15),
        ),
        createTask(
          id: '3',
          status: TaskStatus.completed,
          completedAt: DateTime(2026, 12, 27, 10),
        ),
      ];

      final result = service.calculate(
        tasks: tasks,
        scheduledTasks: [],
        now: now,
      );

      expect(result.completedInPeriod, 3);
      expect(result.dailyCompletions.last.completedTasks, 2);
      expect(result.dailyCompletions[4].completedTasks, 1);
    });

    test('excludes completions outside the selected period', () {
      final tasks = [
        createTask(
          id: '1',
          status: TaskStatus.completed,
          completedAt: DateTime(2026, 12, 22, 23, 59),
        ),
        createTask(
          id: '2',
          status: TaskStatus.completed,
          completedAt: DateTime(2026, 12, 23),
        ),
        createTask(
          id: '3',
          status: TaskStatus.completed,
          completedAt: DateTime(2026, 12, 30),
        ),
      ];

      final result = service.calculate(
        tasks: tasks,
        scheduledTasks: [],
        now: now,
      );

      expect(result.completedInPeriod, 1);
    });

    test('ignores completion timestamps for tasks not currently completed', () {
      final tasks = [
        createTask(
          id: '1',
          status: TaskStatus.pending,
          completedAt: DateTime(2026, 12, 29),
        ),
      ];

      final result = service.calculate(
        tasks: tasks,
        scheduledTasks: [],
        now: now,
      );

      expect(result.completedInPeriod, 0);
    });

    test('groups completed tasks by category', () {
      final tasks = [
        createTask(
          id: '1',
          status: TaskStatus.completed,
          completedAt: DateTime(2026, 12, 29),
          category: 'Study',
        ),
        createTask(
          id: '2',
          status: TaskStatus.completed,
          completedAt: DateTime(2026, 12, 28),
          category: 'Study',
        ),
        createTask(
          id: '3',
          status: TaskStatus.completed,
          completedAt: DateTime(2026, 12, 29),
          category: 'Work',
        ),
      ];

      final result = service.calculate(
        tasks: tasks,
        scheduledTasks: [],
        now: now,
      );

      expect(result.categoryCompletions['Study'], 2);
      expect(result.categoryCompletions['Work'], 1);
    });

    test('counts scheduled task time but excludes breaks', () {
      final schedules = [
        ScheduledTask(
          id: '1',
          taskId: 'task-1',
          startTime: DateTime(2026, 12, 29, 9),
          endTime: DateTime(2026, 12, 29, 10),
        ),
        ScheduledTask(
          id: '2',
          taskId: 'task-1',
          startTime: DateTime(2026, 12, 29, 10),
          endTime: DateTime(2026, 12, 29, 10, 15),
          blockType: ScheduledBlockType.shortBreak,
        ),
        ScheduledTask(
          id: '3',
          taskId: 'task-2',
          startTime: DateTime(2026, 12, 29, 11),
          endTime: DateTime(2026, 12, 29, 12),
        ),
      ];

      final result = service.calculate(
        tasks: [],
        scheduledTasks: schedules,
        now: now,
      );

      expect(result.scheduledMinutesInPeriod, 120);
    });

    test('clips scheduled time to the selected period', () {
      final schedules = [
        ScheduledTask(
          id: '1',
          taskId: 'task-1',
          startTime: DateTime(2026, 12, 22, 23),
          endTime: DateTime(2026, 12, 23, 1),
        ),
      ];

      final result = service.calculate(
        tasks: [],
        scheduledTasks: schedules,
        now: now,
      );

      expect(result.scheduledMinutesInPeriod, 60);
    });

    test('rejects an invalid period length', () {
      expect(
        () => service.calculate(
          tasks: [],
          scheduledTasks: [],
          now: now,
          periodDays: 0,
        ),
        throwsArgumentError,
      );
    });
  });
}