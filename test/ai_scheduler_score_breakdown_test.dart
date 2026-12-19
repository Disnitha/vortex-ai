import 'package:flutter_test/flutter_test.dart';

import 'package:vortex_ai/features/scheduler/ai_scheduler/ai_scheduler.dart';
import 'package:vortex_ai/models/task.dart';

void main() {
  group('AiScheduler score breakdown', () {
    final now = DateTime(2026, 10, 1, 8);

    Task createTask({
      String id = 'task',
      TaskPriority priority = TaskPriority.medium,
      TaskStatus status = TaskStatus.pending,
      DateTime? deadline,
    }) {
      return Task(
        id: id,
        title: 'Test task',
        priority: priority,
        status: status,
        deadline: deadline,
        createdAt: now,
      );
    }

    AiScheduler createScheduler() => AiScheduler(clock: () => now);

    test('includes the correct priority contribution', () {
      final scheduler = createScheduler();

      expect(
        scheduler
            .scoreBreakdownFor(createTask(priority: TaskPriority.low))
            .score,
        100,
      );

      expect(
        scheduler
            .scoreBreakdownFor(createTask(priority: TaskPriority.medium))
            .score,
        200,
      );

      expect(
        scheduler
            .scoreBreakdownFor(createTask(priority: TaskPriority.high))
            .score,
        300,
      );

      expect(
        scheduler
            .scoreBreakdownFor(createTask(priority: TaskPriority.urgent))
            .score,
        400,
      );
    });

    test('applies the exact deadline urgency thresholds', () {
      final scheduler = createScheduler();

      expect(
        scheduler
            .scoreBreakdownFor(
              createTask(deadline: now.add(const Duration(hours: 6))),
            )
            .score,
        280,
      );

      expect(
        scheduler
            .scoreBreakdownFor(
              createTask(deadline: now.add(const Duration(hours: 24))),
            )
            .score,
        250,
      );

      expect(
        scheduler
            .scoreBreakdownFor(
              createTask(deadline: now.add(const Duration(hours: 48))),
            )
            .score,
        225,
      );

      expect(
        scheduler
            .scoreBreakdownFor(
              createTask(deadline: now.add(const Duration(hours: 49))),
            )
            .score,
        200,
      );
    });

    test('applies the overdue bonus and caps its duration bonus at 80', () {
      final scheduler = createScheduler();

      final justOverdue = scheduler.scoreBreakdownFor(
        createTask(deadline: now),
      );

      final twoHoursOverdue = scheduler.scoreBreakdownFor(
        createTask(deadline: now.subtract(const Duration(hours: 2))),
      );

      final heavilyOverdue = scheduler.scoreBreakdownFor(
        createTask(deadline: now.subtract(const Duration(days: 10))),
      );

      expect(justOverdue.score, 550);
      expect(twoHoursOverdue.score, 570);
      expect(heavilyOverdue.score, 630);
    });

    test('adds the in-progress bonus', () {
      final scheduler = createScheduler();

      final result = scheduler.scoreBreakdownFor(
        createTask(status: TaskStatus.inProgress),
      );

      expect(result.score, 210);
      expect(result.reasons, contains('Already in progress (+10)'));
    });

    test('combines priority, deadline and in-progress contributions', () {
      final scheduler = createScheduler();

      final result = scheduler.scoreBreakdownFor(
        createTask(
          priority: TaskPriority.high,
          status: TaskStatus.inProgress,
          deadline: now.add(const Duration(hours: 4)),
        ),
      );

      expect(result.score, 390);
      expect(result.reasons, [
        'High priority (+300)',
        'Due within 6 hours (+80)',
        'Already in progress (+10)',
      ]);
    });

    test('uses the injected clock for score explanations', () {
      final fixedNow = DateTime(2026, 10, 1, 8);
      final scheduler = AiScheduler(clock: () => fixedNow);

      final result = scheduler.scoreBreakdownFor(
        createTask(deadline: fixedNow.add(const Duration(hours: 5))),
      );

      expect(result.score, 280);
      expect(result.reasons, contains('Due within 6 hours (+80)'));
    });

    test('returns an immutable list of scoring reasons', () {
      final scheduler = createScheduler();

      final result = scheduler.scoreBreakdownFor(createTask());

      expect(
        () => result.reasons.add('Incorrect bonus'),
        throwsUnsupportedError,
      );
    });

    test('does not change the existing task ranking', () {
      final scheduler = createScheduler();

      final tasks = [
        createTask(id: 'low', priority: TaskPriority.low),
        createTask(id: 'urgent', priority: TaskPriority.urgent),
        createTask(id: 'medium', priority: TaskPriority.medium),
      ];

      final result = scheduler.prioritizeTasks(tasks);

      expect(result.map((task) => task.id).toList(), [
        'urgent',
        'medium',
        'low',
      ]);
    });
  });
}
