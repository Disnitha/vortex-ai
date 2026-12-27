import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'package:vortex_ai/core/services/schedule_repository.dart';
import 'package:vortex_ai/models/scheduled_task.dart';
import 'package:vortex_ai/models/task.dart';

void main() {
  late Directory tempDir;

  final repository = ScheduleRepository.instance;

  final cutoff = DateTime(2026, 12, 27, 12);

  ScheduledTask block(
    String id,
    String taskId,
    DateTime start,
    DateTime end, {
    ScheduledBlockType type = ScheduledBlockType.task,
  }) {
    return ScheduledTask(
      id: id,
      taskId: taskId,
      startTime: start,
      endTime: end,
      blockType: type,
    );
  }

  Future<void> addBlocks(List<ScheduledTask> blocks) async {
    await repository.addScheduledTasks(blocks);
  }

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'schedule_reconciliation_test_',
    );

    Hive.init(tempDir.path);
    await repository.init();
  });

  setUp(() async {
    await repository.clearAll();
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  group('Startup schedule reconciliation', () {
    test('removes every block belonging to missing tasks', () async {
      await addBlocks([
        block(
          'orphan_past',
          'deleted_task',
          cutoff.subtract(const Duration(hours: 3)),
          cutoff.subtract(const Duration(hours: 2)),
        ),
        block(
          'orphan_current',
          'deleted_task',
          cutoff.subtract(const Duration(minutes: 30)),
          cutoff.add(const Duration(minutes: 30)),
        ),
        block(
          'orphan_future',
          'deleted_task',
          cutoff.add(const Duration(hours: 1)),
          cutoff.add(const Duration(hours: 2)),
        ),
        block(
          'orphan_break',
          'deleted_task',
          cutoff.add(const Duration(hours: 2)),
          cutoff.add(const Duration(hours: 2, minutes: 10)),
          type: ScheduledBlockType.shortBreak,
        ),
        block(
          'valid_block',
          'existing_task',
          cutoff.add(const Duration(hours: 3)),
          cutoff.add(const Duration(hours: 4)),
        ),
      ]);

      await repository.reconcileTaskSchedules({
        'existing_task': TaskStatus.pending,
      }, from: cutoff);

      expect(repository.scheduledTasks.map((task) => task.id).toSet(), {
        'valid_block',
      });

      final box = Hive.box('scheduled_tasks');

      expect(box.containsKey('orphan_past'), isFalse);
      expect(box.containsKey('orphan_current'), isFalse);
      expect(box.containsKey('orphan_future'), isFalse);
      expect(box.containsKey('orphan_break'), isFalse);
      expect(box.containsKey('valid_block'), isTrue);
    });

    test('removes only future blocks belonging to completed tasks', () async {
      await addBlocks([
        block(
          'completed_past',
          'completed_task',
          cutoff.subtract(const Duration(hours: 3)),
          cutoff.subtract(const Duration(hours: 2)),
        ),
        block(
          'completed_current',
          'completed_task',
          cutoff.subtract(const Duration(minutes: 30)),
          cutoff.add(const Duration(minutes: 30)),
        ),
        block(
          'completed_at_cutoff',
          'completed_task',
          cutoff,
          cutoff.add(const Duration(minutes: 30)),
        ),
        block(
          'completed_future',
          'completed_task',
          cutoff.add(const Duration(hours: 1)),
          cutoff.add(const Duration(hours: 2)),
        ),
      ]);

      await repository.reconcileTaskSchedules({
        'completed_task': TaskStatus.completed,
      }, from: cutoff);

      expect(repository.scheduledTasks.map((task) => task.id).toSet(), {
        'completed_past',
        'completed_current',
        'completed_at_cutoff',
      });

      expect(
        Hive.box('scheduled_tasks').containsKey('completed_future'),
        isFalse,
      );
    });

    test('preserves future blocks belonging to missed tasks', () async {
      await addBlocks([
        block(
          'missed_rescheduled',
          'missed_task',
          cutoff.add(const Duration(hours: 1)),
          cutoff.add(const Duration(hours: 2)),
        ),
      ]);

      await repository.reconcileTaskSchedules({
        'missed_task': TaskStatus.missed,
      }, from: cutoff);

      expect(repository.scheduledTasks, hasLength(1));
      expect(repository.scheduledTasks.single.id, 'missed_rescheduled');

      expect(
        Hive.box('scheduled_tasks').containsKey('missed_rescheduled'),
        isTrue,
      );
    });

    test('preserves pending and in-progress task schedules', () async {
      await addBlocks([
        block(
          'pending_future',
          'pending_task',
          cutoff.add(const Duration(hours: 1)),
          cutoff.add(const Duration(hours: 2)),
        ),
        block(
          'in_progress_future',
          'in_progress_task',
          cutoff.add(const Duration(hours: 2)),
          cutoff.add(const Duration(hours: 3)),
        ),
      ]);

      await repository.reconcileTaskSchedules({
        'pending_task': TaskStatus.pending,
        'in_progress_task': TaskStatus.inProgress,
      }, from: cutoff);

      expect(repository.scheduledTasks, hasLength(2));
      expect(Hive.box('scheduled_tasks').length, 2);
    });

    test('reconciliation is safe to run more than once', () async {
      await addBlocks([
        block(
          'orphan_future',
          'missing_task',
          cutoff.add(const Duration(hours: 1)),
          cutoff.add(const Duration(hours: 2)),
        ),
      ]);

      await repository.reconcileTaskSchedules({}, from: cutoff);

      await repository.reconcileTaskSchedules({}, from: cutoff);

      expect(repository.scheduledTasks, isEmpty);
      expect(Hive.box('scheduled_tasks').isEmpty, isTrue);
    });
  });
}
