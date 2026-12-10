import 'package:flutter_test/flutter_test.dart';

import 'package:vortex_ai/features/scheduler/time_blocking/time_block.dart';
import 'package:vortex_ai/features/scheduler/time_blocking/time_blocking_engine.dart';
import 'package:vortex_ai/models/task.dart';

void main() {
  group('TimeBlockingEngine', () {
    test('finds the earliest available slot', () {
      final engine = TimeBlockingEngine();

      final task = Task(
        id: 'task_1',
        title: 'Physics Revision',
        estimatedMinutes: 60,
        createdAt: DateTime.now(),
      );

      final start = DateTime(2026, 9, 22, 9, 0);
      final end = DateTime(2026, 9, 22, 12, 0);

      final result = engine.findAvailableSlot(
        task: task,
        availableStart: start,
        availableEnd: end,
        existingBlocks: [],
      );

      expect(result, isNotNull);
      expect(result!.startTime, start);
      expect(result.endTime, DateTime(2026, 9, 22, 10, 0));
    });

    test('avoids an existing time block', () {
      final engine = TimeBlockingEngine();

      final task = Task(
        id: 'task_2',
        title: 'ICT Assignment',
        estimatedMinutes: 60,
        createdAt: DateTime.now(),
      );

      final start = DateTime(2026, 9, 22, 9, 0);
      final end = DateTime(2026, 9, 22, 12, 0);

      final existingBlock = TimeBlock(
        id: 'existing',
        taskId: 'existing_task',
        startTime: DateTime(2026, 9, 22, 9, 0),
        endTime: DateTime(2026, 9, 22, 10, 0),
      );

      final result = engine.findAvailableSlot(
        task: task,
        availableStart: start,
        availableEnd: end,
        existingBlocks: [existingBlock],
      );

      expect(result, isNotNull);
      expect(result!.startTime, DateTime(2026, 9, 22, 10, 0));
      expect(result.endTime, DateTime(2026, 9, 22, 11, 0));
    });

    test('returns null when there is not enough time', () {
      final engine = TimeBlockingEngine();

      final task = Task(
        id: 'task_3',
        title: 'Mathematics Practice',
        estimatedMinutes: 120,
        createdAt: DateTime.now(),
      );

      final start = DateTime(2026, 9, 22, 9, 0);
      final end = DateTime(2026, 9, 22, 10, 0);

      final result = engine.findAvailableSlot(
        task: task,
        availableStart: start,
        availableEnd: end,
        existingBlocks: [],
      );

      expect(result, isNull);
    });
    test('finds a slot immediately after an oddly timed appointment', () {
      final engine = TimeBlockingEngine();

      final start = DateTime(2026, 9, 22, 9, 0);
      final end = DateTime(2026, 9, 22, 12, 0);

      final task = Task(
        id: 'task_4',
        title: 'Study session',
        estimatedMinutes: 60,
        createdAt: start,
      );

      final existingBlock = TimeBlock(
        id: 'existing_odd_time',
        taskId: 'existing_task',
        startTime: DateTime(2026, 9, 22, 9, 0),
        endTime: DateTime(2026, 9, 22, 10, 10),
      );

      final result = engine.findAvailableSlot(
        task: task,
        availableStart: start,
        availableEnd: end,
        existingBlocks: [existingBlock],
      );

      expect(result, isNotNull);
      expect(result!.startTime, DateTime(2026, 9, 22, 10, 10));
      expect(result.endTime, DateTime(2026, 9, 22, 11, 10));
    });
    test('returns null when task duration is zero', () {
      final engine = TimeBlockingEngine();

      final task = Task(
        id: 'task_zero',
        title: 'Invalid zero-duration task',
        estimatedMinutes: 0,
        createdAt: DateTime(2026, 9, 22, 9, 0),
      );

      final result = engine.findAvailableSlot(
        task: task,
        availableStart: DateTime(2026, 9, 22, 9, 0),
        availableEnd: DateTime(2026, 9, 22, 12, 0),
        existingBlocks: [],
      );

      expect(result, isNull);
    });

    test('returns null when task duration is negative', () {
      final engine = TimeBlockingEngine();

      final task = Task(
        id: 'task_negative',
        title: 'Invalid negative-duration task',
        estimatedMinutes: -15,
        createdAt: DateTime(2026, 9, 22, 9, 0),
      );

      final result = engine.findAvailableSlot(
        task: task,
        availableStart: DateTime(2026, 9, 22, 9, 0),
        availableEnd: DateTime(2026, 9, 22, 12, 0),
        existingBlocks: [],
      );

      expect(result, isNull);
    });

    test('finds a conflict-free slot with overlapping unsorted blocks', () {
      final engine = TimeBlockingEngine();
      final start = DateTime(2026, 9, 22, 9, 0);
      final end = DateTime(2026, 9, 22, 13, 0);

      final task = Task(
        id: 'overlap-test-task',
        title: 'Study session',
        estimatedMinutes: 60,
        createdAt: start,
      );

      final laterBlock = TimeBlock(
        id: 'later-block',
        taskId: 'appointment-2',
        startTime: DateTime(2026, 9, 22, 10, 0),
        endTime: DateTime(2026, 9, 22, 11, 0),
      );

      final earlierBlock = TimeBlock(
        id: 'earlier-block',
        taskId: 'appointment-1',
        startTime: DateTime(2026, 9, 22, 9, 30),
        endTime: DateTime(2026, 9, 22, 10, 30),
      );

      final result = engine.findAvailableSlot(
        task: task,
        availableStart: start,
        availableEnd: end,
        existingBlocks: [laterBlock, earlierBlock],
      );

      expect(result, isNotNull);
      expect(result!.startTime, DateTime(2026, 9, 22, 11, 0));
      expect(result.endTime, DateTime(2026, 9, 22, 12, 0));
      expect(result.overlaps(laterBlock), isFalse);
      expect(result.overlaps(earlierBlock), isFalse);
    });

    test('starts a task exactly when an appointment ends', () {
      final engine = TimeBlockingEngine();
      final start = DateTime(2026, 9, 22, 9, 0);
      final end = DateTime(2026, 9, 22, 12, 0);

      final task = Task(
        id: 'adjacent-task',
        title: 'Study session',
        estimatedMinutes: 60,
        createdAt: start,
      );

      final appointment = TimeBlock(
        id: 'morning-appointment',
        taskId: 'appointment-task',
        startTime: DateTime(2026, 9, 22, 9, 0),
        endTime: DateTime(2026, 9, 22, 10, 0),
      );

      final result = engine.findAvailableSlot(
        task: task,
        availableStart: start,
        availableEnd: end,
        existingBlocks: [appointment],
      );

      expect(result, isNotNull);
      expect(result!.startTime, appointment.endTime);
      expect(result.endTime, DateTime(2026, 9, 22, 11, 0));
      expect(result.overlaps(appointment), isFalse);
    });

    test('skips a chain of overlapping blocks to find the next free slot', () {
      final engine = TimeBlockingEngine();
      final start = DateTime(2026, 9, 22, 9, 0);
      final end = DateTime(2026, 9, 22, 13, 0);

      final task = Task(
        id: 'chain-task',
        title: 'Study session',
        estimatedMinutes: 60,
        createdAt: start,
      );

      final blocks = [
        TimeBlock(
          id: 'block-3',
          taskId: 'appointment-3',
          startTime: DateTime(2026, 9, 22, 10, 30),
          endTime: DateTime(2026, 9, 22, 11, 30),
        ),
        TimeBlock(
          id: 'block-1',
          taskId: 'appointment-1',
          startTime: DateTime(2026, 9, 22, 9, 30),
          endTime: DateTime(2026, 9, 22, 10, 15),
        ),
        TimeBlock(
          id: 'block-2',
          taskId: 'appointment-2',
          startTime: DateTime(2026, 9, 22, 10, 0),
          endTime: DateTime(2026, 9, 22, 10, 45),
        ),
      ];

      final result = engine.findAvailableSlot(
        task: task,
        availableStart: start,
        availableEnd: end,
        existingBlocks: blocks,
      );

      expect(result, isNotNull);
      expect(result!.startTime, DateTime(2026, 9, 22, 11, 30));
      expect(result.endTime, DateTime(2026, 9, 22, 12, 30));

      for (final block in blocks) {
        expect(result.overlaps(block), isFalse);
      }
    });

    test('schedules a task that exactly fills the available window', () {
      final engine = TimeBlockingEngine();

      final start = DateTime(2026, 9, 22, 9, 0);
      final end = DateTime(2026, 9, 22, 10, 0);

      final task = Task(
        id: 'exact_window_task',
        title: 'Exact Window Task',
        estimatedMinutes: 60,
        createdAt: start,
      );

      final result = engine.findAvailableSlot(
        task: task,
        availableStart: start,
        availableEnd: end,
        existingBlocks: [],
      );

      expect(result, isNotNull);
      expect(result!.startTime, start);
      expect(result.endTime, end);
    });

    test('returns null when the available window is invalid', () {
      final engine = TimeBlockingEngine();

      final start = DateTime(2026, 9, 22, 12, 0);
      final end = DateTime(2026, 9, 22, 9, 0);

      final task = Task(
        id: 'invalid_window_task',
        title: 'Invalid Window Task',
        estimatedMinutes: 30,
        createdAt: start,
      );

      final result = engine.findAvailableSlot(
        task: task,
        availableStart: start,
        availableEnd: end,
        existingBlocks: [],
      );

      expect(result, isNull);
    });

    test('returns null when a conflict leaves insufficient time', () {
      final engine = TimeBlockingEngine();

      final start = DateTime(2026, 9, 22, 9, 0);
      final end = DateTime(2026, 9, 22, 10, 30);

      final task = Task(
        id: 'insufficient_after_conflict',
        title: 'Insufficient Time Task',
        estimatedMinutes: 60,
        createdAt: start,
      );

      final appointment = TimeBlock(
        id: 'long_appointment',
        taskId: 'appointment_task',
        startTime: start,
        endTime: DateTime(2026, 9, 22, 9, 45),
      );

      final result = engine.findAvailableSlot(
        task: task,
        availableStart: start,
        availableEnd: end,
        existingBlocks: [appointment],
      );

      expect(result, isNull);
    });
  });
}
