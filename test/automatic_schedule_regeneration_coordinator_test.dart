import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:vortex_ai/features/calendar/automatic_schedule_regeneration_coordinator.dart';

void main() {
  group('AutomaticScheduleRegenerationCoordinator', () {
    test('regenerates the selected day for queued task changes', () async {
      final calls = <({Set<String> taskIds, DateTime date})>[];

      final coordinator = AutomaticScheduleRegenerationCoordinator(
        regenerate: (taskIds, date) async {
          calls.add((taskIds: taskIds, date: date));
        },
      );

      final selectedDate = DateTime(2026, 12, 11, 15);

      coordinator.queueTaskChanges(
        taskIds: {'task-1'},
        selectedDate: selectedDate,
      );

      await coordinator.waitUntilIdle();

      expect(calls, hasLength(1));
      expect(calls.single.taskIds, {'task-1'});
      expect(calls.single.date, DateTime(2026, 12, 11));
      expect(coordinator.hasPendingChanges, isFalse);

      coordinator.dispose();
    });

    test('processes changes queued while regeneration is running', () async {
      final firstRegeneration = Completer<void>();
      final calls = <({Set<String> taskIds, DateTime date})>[];

      final coordinator = AutomaticScheduleRegenerationCoordinator(
        regenerate: (taskIds, date) async {
          calls.add((taskIds: taskIds, date: date));

          if (calls.length == 1) {
            await firstRegeneration.future;
          }
        },
      );

      coordinator.queueTaskChanges(
        taskIds: {'task-1'},
        selectedDate: DateTime(2026, 12, 11),
      );

      expect(coordinator.isRunning, isTrue);

      coordinator.queueTaskChanges(
        taskIds: {'task-2'},
        selectedDate: DateTime(2026, 12, 12),
      );

      firstRegeneration.complete();
      await coordinator.waitUntilIdle();

      expect(calls, hasLength(2));
      expect(calls[0].taskIds, {'task-1'});
      expect(calls[0].date, DateTime(2026, 12, 11));
      expect(calls[1].taskIds, {'task-2'});
      expect(calls[1].date, DateTime(2026, 12, 12));

      coordinator.dispose();
    });

    test(
      'combines multiple changes queued before regeneration starts',
      () async {
        final calls = <({Set<String> taskIds, DateTime date})>[];

        final coordinator = AutomaticScheduleRegenerationCoordinator(
          regenerate: (taskIds, date) async {
            calls.add((taskIds: taskIds, date: date));
          },
        );

        coordinator.queueTaskChanges(
          taskIds: {'task-1'},
          selectedDate: DateTime(2026, 12, 11),
        );

        // The first run may already have started. This test verifies that
        // additional changes are not lost while it is active.
        coordinator.queueTaskChanges(
          taskIds: {'task-2'},
          selectedDate: DateTime(2026, 12, 12),
        );

        await coordinator.waitUntilIdle();

        expect(calls, isNotEmpty);
        expect(
          calls.expand((call) => call.taskIds),
          containsAll({'task-1', 'task-2'}),
        );

        coordinator.dispose();
      },
    );

    test('retains failed changes without automatically retrying', () async {
      var attempts = 0;
      final errors = <Object>[];

      final coordinator = AutomaticScheduleRegenerationCoordinator(
        regenerate: (taskIds, date) async {
          attempts++;

          if (attempts == 1) {
            throw StateError('Regeneration failed');
          }
        },
        onError: (error, stackTrace) {
          errors.add(error);
        },
      );

      coordinator.queueTaskChanges(
        taskIds: {'task-1'},
        selectedDate: DateTime(2026, 12, 11),
      );

      await coordinator.waitUntilIdle();

      expect(attempts, 1);
      expect(errors, hasLength(1));
      expect(coordinator.hasPendingChanges, isTrue);
      expect(coordinator.isRunning, isFalse);

      // A failure must not cause an endless retry loop.
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(attempts, 1);

      coordinator.dispose();
    });

    test('retries pending changes when explicitly requested', () async {
      var attempts = 0;
      Set<String>? regeneratedTaskIds;

      final coordinator = AutomaticScheduleRegenerationCoordinator(
        regenerate: (taskIds, date) async {
          attempts++;

          if (attempts == 1) {
            throw StateError('Temporary failure');
          }

          regeneratedTaskIds = taskIds;
        },
      );

      coordinator.queueTaskChanges(
        taskIds: {'task-1'},
        selectedDate: DateTime(2026, 12, 11),
      );

      await coordinator.waitUntilIdle();

      expect(coordinator.hasPendingChanges, isTrue);

      coordinator.retry();
      await coordinator.waitUntilIdle();

      expect(attempts, 2);
      expect(regeneratedTaskIds, {'task-1'});
      expect(coordinator.hasPendingChanges, isFalse);

      coordinator.dispose();
    });

    test('does not queue changes when inactive', () async {
      var regenerationCount = 0;
      var active = false;

      final coordinator = AutomaticScheduleRegenerationCoordinator(
        regenerate: (taskIds, date) async {
          regenerationCount++;
        },
        isActive: () => active,
      );

      coordinator.queueTaskChanges(
        taskIds: {'task-1'},
        selectedDate: DateTime(2026, 12, 11),
      );

      await coordinator.waitUntilIdle();

      expect(regenerationCount, 0);
      expect(coordinator.hasPendingChanges, isFalse);

      active = true;

      coordinator.queueTaskChanges(
        taskIds: {'task-2'},
        selectedDate: DateTime(2026, 12, 11),
      );

      await coordinator.waitUntilIdle();

      expect(regenerationCount, 1);

      coordinator.dispose();
    });

    test('does not process queued changes after disposal', () async {
      var regenerationCount = 0;

      final coordinator = AutomaticScheduleRegenerationCoordinator(
        regenerate: (taskIds, date) async {
          regenerationCount++;
        },
      );

      coordinator.dispose();

      coordinator.queueTaskChanges(
        taskIds: {'task-1'},
        selectedDate: DateTime(2026, 12, 11),
      );

      coordinator.retry();
      await coordinator.waitUntilIdle();

      expect(regenerationCount, 0);
      expect(coordinator.hasPendingChanges, isFalse);
    });
  });
}
