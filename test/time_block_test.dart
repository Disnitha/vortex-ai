import 'package:flutter_test/flutter_test.dart';

import 'package:vortex_ai/features/scheduler/time_blocking/time_block.dart';
import 'package:vortex_ai/models/scheduled_task.dart';

void main() {
  group('TimeBlock', () {
    final start = DateTime(2026, 9, 22, 9, 0);
    final end = DateTime(2026, 9, 22, 10, 0);

    TimeBlock createBlock({
      String id = 'block_1',
      String taskId = 'task_1',
      DateTime? startTime,
      DateTime? endTime,
      ScheduledBlockType blockType = ScheduledBlockType.task,
    }) {
      return TimeBlock(
        id: id,
        taskId: taskId,
        startTime: startTime ?? start,
        endTime: endTime ?? end,
        blockType: blockType,
      );
    }

    test('calculates duration correctly', () {
      final block = createBlock();

      expect(block.duration, const Duration(hours: 1));
    });

    test('detects task blocks correctly', () {
      final block = createBlock();

      expect(block.isBreak, isFalse);
    });

    test('detects short breaks correctly', () {
      final block = createBlock(blockType: ScheduledBlockType.shortBreak);

      expect(block.isBreak, isTrue);
    });

    test('detects long breaks correctly', () {
      final block = createBlock(blockType: ScheduledBlockType.longBreak);

      expect(block.isBreak, isTrue);
    });

    test('copyWith updates selected fields', () {
      final original = createBlock();

      final updated = original.copyWith(
        id: 'updated_block',
        blockType: ScheduledBlockType.shortBreak,
      );

      expect(updated.id, 'updated_block');
      expect(updated.taskId, original.taskId);
      expect(updated.startTime, original.startTime);
      expect(updated.endTime, original.endTime);
      expect(updated.blockType, ScheduledBlockType.shortBreak);
    });

    test('copyWith preserves all fields when no values are supplied', () {
      final original = createBlock();

      final copied = original.copyWith();

      expect(copied.id, original.id);
      expect(copied.taskId, original.taskId);
      expect(copied.startTime, original.startTime);
      expect(copied.endTime, original.endTime);
      expect(copied.blockType, original.blockType);
    });

    test('detects overlapping blocks', () {
      final first = createBlock();

      final second = createBlock(
        id: 'block_2',
        startTime: DateTime(2026, 9, 22, 9, 30),
        endTime: DateTime(2026, 9, 22, 10, 30),
      );

      expect(first.overlaps(second), isTrue);
      expect(second.overlaps(first), isTrue);
    });

    test('does not detect adjacent blocks as overlapping', () {
      final first = createBlock();

      final second = createBlock(
        id: 'block_2',
        startTime: end,
        endTime: DateTime(2026, 9, 22, 11, 0),
      );

      expect(first.overlaps(second), isFalse);
      expect(second.overlaps(first), isFalse);
    });

    test('does not detect separated blocks as overlapping', () {
      final first = createBlock();

      final second = createBlock(
        id: 'block_2',
        startTime: DateTime(2026, 9, 22, 11, 0),
        endTime: DateTime(2026, 9, 22, 12, 0),
      );

      expect(first.overlaps(second), isFalse);
    });

    test('converts to ScheduledTask correctly', () {
      final block = createBlock(blockType: ScheduledBlockType.longBreak);

      final scheduledTask = block.toScheduledTask();

      expect(scheduledTask, isA<ScheduledTask>());
      expect(scheduledTask.id, block.id);
      expect(scheduledTask.taskId, block.taskId);
      expect(scheduledTask.startTime, block.startTime);
      expect(scheduledTask.endTime, block.endTime);
      expect(scheduledTask.blockType, block.blockType);
      expect(scheduledTask.isBreak, isTrue);
    });
  });
}
