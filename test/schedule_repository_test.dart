import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:vortex_ai/core/services/schedule_repository.dart';
import 'package:vortex_ai/models/scheduled_task.dart';

void main() {
  late Directory tempDirectory;

  final repository = ScheduleRepository.instance;

  final day = DateTime(2026, 11, 23);

  ScheduledTask createTask({
    required String id,
    required String taskId,
    required DateTime startTime,
    required DateTime endTime,
    ScheduledBlockType blockType = ScheduledBlockType.task,
  }) {
    return ScheduledTask(
      id: id,
      taskId: taskId,
      startTime: startTime,
      endTime: endTime,
      blockType: blockType,
    );
  }

  setUpAll(() async {
    tempDirectory = await Directory.systemTemp.createTemp(
      'vortex_schedule_repository_test_',
    );

    Hive.init(tempDirectory.path);
  });

  setUp(() async {
    await repository.init();
    await repository.clearAll();
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDirectory.delete(recursive: true);
  });

  group('ScheduleRepository', () {
    test('adds and retrieves a scheduled task', () async {
      final scheduledTask = createTask(
        id: 'block_1',
        taskId: 'physics',
        startTime: DateTime(2026, 11, 23, 8),
        endTime: DateTime(2026, 11, 23, 9),
      );

      await repository.addScheduledTask(scheduledTask);

      expect(repository.scheduledTasks, hasLength(1));
      expect(repository.scheduledTasks.first.id, 'block_1');
      expect(repository.scheduledTasks.first.taskId, 'physics');
    });

    test('persists scheduled tasks in Hive', () async {
      final scheduledTask = createTask(
        id: 'block_1',
        taskId: 'physics',
        startTime: DateTime(2026, 11, 23, 8),
        endTime: DateTime(2026, 11, 23, 9),
      );

      await repository.addScheduledTask(scheduledTask);

      final box = Hive.box('scheduled_tasks');
      final savedTask = ScheduledTask.fromMap(
        Map<String, dynamic>.from(box.get('block_1') as Map),
      );

      expect(savedTask.id, scheduledTask.id);
      expect(savedTask.taskId, scheduledTask.taskId);
      expect(savedTask.startTime, scheduledTask.startTime);
      expect(savedTask.endTime, scheduledTask.endTime);
    });

    test('rejects duplicate scheduled task IDs', () async {
      final scheduledTask = createTask(
        id: 'block_1',
        taskId: 'physics',
        startTime: DateTime(2026, 11, 23, 8),
        endTime: DateTime(2026, 11, 23, 9),
      );

      await repository.addScheduledTask(scheduledTask);

      await expectLater(
        repository.addScheduledTask(scheduledTask),
        throwsA(isA<StateError>()),
      );

      expect(repository.scheduledTasks, hasLength(1));
    });

    test('updates an existing scheduled task', () async {
      final originalTask = createTask(
        id: 'block_1',
        taskId: 'physics',
        startTime: DateTime(2026, 11, 23, 8),
        endTime: DateTime(2026, 11, 23, 9),
      );

      await repository.addScheduledTask(originalTask);

      final updatedTask = originalTask.copyWith(
        startTime: DateTime(2026, 11, 23, 10),
        endTime: DateTime(2026, 11, 23, 11),
      );

      await repository.updateScheduledTask(updatedTask);

      expect(repository.scheduledTasks, hasLength(1));
      expect(repository.scheduledTasks.first.startTime, updatedTask.startTime);
      expect(repository.scheduledTasks.first.endTime, updatedTask.endTime);
    });

    test('does nothing when updating a nonexistent scheduled task', () async {
      final task = createTask(
        id: 'missing_block',
        taskId: 'physics',
        startTime: DateTime(2026, 11, 23, 8),
        endTime: DateTime(2026, 11, 23, 9),
      );

      await repository.updateScheduledTask(task);

      expect(repository.scheduledTasks, isEmpty);
    });

    test('removes a scheduled task', () async {
      final task = createTask(
        id: 'block_1',
        taskId: 'physics',
        startTime: DateTime(2026, 11, 23, 8),
        endTime: DateTime(2026, 11, 23, 9),
      );

      await repository.addScheduledTask(task);
      await repository.removeScheduledTask('block_1');

      expect(repository.scheduledTasks, isEmpty);
      expect(Hive.box('scheduled_tasks').containsKey('block_1'), isFalse);
    });

    test('returns tasks overlapping the requested date', () async {
      await repository.addScheduledTask(
        createTask(
          id: 'block_1',
          taskId: 'physics',
          startTime: DateTime(2026, 11, 23, 8),
          endTime: DateTime(2026, 11, 23, 9),
        ),
      );

      await repository.addScheduledTask(
        createTask(
          id: 'block_2',
          taskId: 'ict',
          startTime: DateTime(2026, 11, 22, 23, 30),
          endTime: DateTime(2026, 11, 23, 0, 30),
        ),
      );

      await repository.addScheduledTask(
        createTask(
          id: 'block_3',
          taskId: 'maths',
          startTime: DateTime(2026, 11, 24, 0, 0),
          endTime: DateTime(2026, 11, 24, 1),
        ),
      );

      final tasks = repository.getScheduledTasksForDate(day);

      expect(tasks.map((task) => task.id).toSet(), {'block_1', 'block_2'});
    });

    test('finds a scheduled block for a task ID', () async {
      await repository.addScheduledTask(
        createTask(
          id: 'block_1',
          taskId: 'physics',
          startTime: DateTime(2026, 11, 23, 8),
          endTime: DateTime(2026, 11, 23, 9),
        ),
      );

      final result = repository.getScheduledTaskForTask('physics');

      expect(result, isNotNull);
      expect(result!.id, 'block_1');
    });

    test('returns null when no block exists for a task ID', () {
      expect(repository.getScheduledTaskForTask('missing'), isNull);
    });

    test('removes all scheduled blocks overlapping a date', () async {
      await repository.addScheduledTask(
        createTask(
          id: 'block_1',
          taskId: 'physics',
          startTime: DateTime(2026, 11, 23, 8),
          endTime: DateTime(2026, 11, 23, 9),
        ),
      );

      await repository.addScheduledTask(
        createTask(
          id: 'block_2',
          taskId: 'ict',
          startTime: DateTime(2026, 11, 22, 23, 30),
          endTime: DateTime(2026, 11, 23, 0, 30),
        ),
      );

      await repository.addScheduledTask(
        createTask(
          id: 'block_3',
          taskId: 'maths',
          startTime: DateTime(2026, 11, 24, 8),
          endTime: DateTime(2026, 11, 24, 9),
        ),
      );

      await repository.removeScheduledTasksForDate(day);

      expect(repository.scheduledTasks.map((task) => task.id).toSet(), {
        'block_3',
      });

      expect(Hive.box('scheduled_tasks').length, 1);
    });

    test('removes every scheduled block belonging to a task', () async {
      await repository.addScheduledTasks([
        createTask(
          id: 'physics_work_1',
          taskId: 'physics',
          startTime: DateTime(2026, 11, 23, 8),
          endTime: DateTime(2026, 11, 23, 9),
        ),
        createTask(
          id: 'physics_break',
          taskId: 'physics',
          startTime: DateTime(2026, 11, 23, 9),
          endTime: DateTime(2026, 11, 23, 9, 10),
          blockType: ScheduledBlockType.shortBreak,
        ),
        createTask(
          id: 'physics_work_2',
          taskId: 'physics',
          startTime: DateTime(2026, 11, 24, 8),
          endTime: DateTime(2026, 11, 24, 9),
        ),
        createTask(
          id: 'ict_work',
          taskId: 'ict',
          startTime: DateTime(2026, 11, 23, 10),
          endTime: DateTime(2026, 11, 23, 11),
        ),
      ]);

      await repository.removeScheduledTasksForTask('physics');

      expect(repository.scheduledTasks.map((task) => task.id).toList(), [
        'ict_work',
      ]);

      final box = Hive.box('scheduled_tasks');

      expect(box.containsKey('physics_work_1'), isFalse);
      expect(box.containsKey('physics_break'), isFalse);
      expect(box.containsKey('physics_work_2'), isFalse);
      expect(box.containsKey('ict_work'), isTrue);
    });

    test('does nothing when removing blocks for a nonexistent task', () async {
      final task = createTask(
        id: 'ict_work',
        taskId: 'ict',
        startTime: DateTime(2026, 11, 23, 8),
        endTime: DateTime(2026, 11, 23, 9),
      );

      await repository.addScheduledTask(task);

      await repository.removeScheduledTasksForTask('missing_task');

      expect(repository.scheduledTasks, hasLength(1));
      expect(repository.scheduledTasks.first.id, 'ict_work');
      expect(Hive.box('scheduled_tasks').containsKey('ict_work'), isTrue);
    });

    test('removes only blocks matching the exact task ID', () async {
      await repository.addScheduledTasks([
        createTask(
          id: 'physics_work',
          taskId: 'physics',
          startTime: DateTime(2026, 11, 23, 8),
          endTime: DateTime(2026, 11, 23, 9),
        ),
        createTask(
          id: 'physics_extra',
          taskId: 'physics_extra',
          startTime: DateTime(2026, 11, 23, 9),
          endTime: DateTime(2026, 11, 23, 10),
        ),
      ]);

      await repository.removeScheduledTasksForTask('physics');

      expect(repository.scheduledTasks.map((task) => task.id).toList(), [
        'physics_extra',
      ]);
    });

    test('clears all scheduled tasks', () async {
      await repository.addScheduledTask(
        createTask(
          id: 'block_1',
          taskId: 'physics',
          startTime: DateTime(2026, 11, 23, 8),
          endTime: DateTime(2026, 11, 23, 9),
        ),
      );

      await repository.clearAll();

      expect(repository.scheduledTasks, isEmpty);
      expect(Hive.box('scheduled_tasks').isEmpty, isTrue);
    });

    test('scheduled task duration and break status are correct', () {
      final task = createTask(
        id: 'block_1',
        taskId: 'physics',
        startTime: DateTime(2026, 11, 23, 8),
        endTime: DateTime(2026, 11, 23, 9),
      );

      final breakTask = createTask(
        id: 'break_1',
        taskId: 'physics',
        startTime: DateTime(2026, 11, 23, 9),
        endTime: DateTime(2026, 11, 23, 9, 10),
        blockType: ScheduledBlockType.shortBreak,
      );

      expect(task.duration, const Duration(hours: 1));
      expect(task.isBreak, isFalse);
      expect(breakTask.duration, const Duration(minutes: 10));
      expect(breakTask.isBreak, isTrue);
    });

    test('adds multiple scheduled tasks in one batch', () async {
      final tasks = [
        createTask(
          id: 'block_1',
          taskId: 'physics',
          startTime: DateTime(2026, 11, 23, 8),
          endTime: DateTime(2026, 11, 23, 9),
        ),
        createTask(
          id: 'block_2',
          taskId: 'ict',
          startTime: DateTime(2026, 11, 23, 9),
          endTime: DateTime(2026, 11, 23, 10),
        ),
      ];

      await repository.addScheduledTasks(tasks);

      expect(repository.scheduledTasks, hasLength(2));
      expect(repository.scheduledTasks.map((task) => task.id).toSet(), {
        'block_1',
        'block_2',
      });

      final box = Hive.box('scheduled_tasks');

      expect(box.containsKey('block_1'), isTrue);
      expect(box.containsKey('block_2'), isTrue);
    });

    test(
      'rejects duplicate IDs within a batch without saving anything',
      () async {
        final tasks = [
          createTask(
            id: 'duplicate_block',
            taskId: 'physics',
            startTime: DateTime(2026, 11, 23, 8),
            endTime: DateTime(2026, 11, 23, 9),
          ),
          createTask(
            id: 'duplicate_block',
            taskId: 'ict',
            startTime: DateTime(2026, 11, 23, 9),
            endTime: DateTime(2026, 11, 23, 10),
          ),
        ];

        await expectLater(
          repository.addScheduledTasks(tasks),
          throwsA(isA<StateError>()),
        );

        expect(repository.scheduledTasks, isEmpty);
        expect(Hive.box('scheduled_tasks').isEmpty, isTrue);
      },
    );

    test('rejects batch IDs that already exist in Hive', () async {
      final existingTask = createTask(
        id: 'existing_block',
        taskId: 'physics',
        startTime: DateTime(2026, 11, 23, 8),
        endTime: DateTime(2026, 11, 23, 9),
      );

      await repository.addScheduledTask(existingTask);

      // Simulate a Hive entry that is not present in the repository's memory.
      await Hive.box('scheduled_tasks').put(
        'external_block',
        createTask(
          id: 'external_block',
          taskId: 'ict',
          startTime: DateTime(2026, 11, 23, 9),
          endTime: DateTime(2026, 11, 23, 10),
        ).toMap(),
      );

      final batch = [
        createTask(
          id: 'new_block',
          taskId: 'maths',
          startTime: DateTime(2026, 11, 23, 10),
          endTime: DateTime(2026, 11, 23, 11),
        ),
        createTask(
          id: 'external_block',
          taskId: 'ict',
          startTime: DateTime(2026, 11, 23, 11),
          endTime: DateTime(2026, 11, 23, 12),
        ),
      ];

      await expectLater(
        repository.addScheduledTasks(batch),
        throwsA(isA<StateError>()),
      );

      expect(repository.scheduledTasks, hasLength(1));
      expect(Hive.box('scheduled_tasks').containsKey('new_block'), isFalse);
      expect(Hive.box('scheduled_tasks').containsKey('external_block'), isTrue);
    });

    test('continues rollback when one deletion fails', () async {
      final firstTask = createTask(
        id: 'rollback_first',
        taskId: 'physics',
        startTime: DateTime(2026, 11, 23, 8),
        endTime: DateTime(2026, 11, 23, 9),
      );

      final secondTask = createTask(
        id: 'rollback_second',
        taskId: 'ict',
        startTime: DateTime(2026, 11, 23, 9),
        endTime: DateTime(2026, 11, 23, 10),
      );

      final thirdTask = createTask(
        id: 'rollback_third',
        taskId: 'maths',
        startTime: DateTime(2026, 11, 23, 10),
        endTime: DateTime(2026, 11, 23, 11),
      );

      final box = Hive.box('scheduled_tasks');
      final rollbackAttempts = <String>[];

      await expectLater(
        repository.addScheduledTasksWithWriterForTesting(
          [firstTask, secondTask, thirdTask],
          (task) async {
            if (task.id == 'rollback_third') {
              throw StateError('Simulated write failure');
            }

            await box.put(task.id, task.toMap());
          },
          rollbackDeleter: (id) async {
            rollbackAttempts.add(id);

            if (id == 'rollback_second') {
              throw StateError('Simulated rollback deletion failure');
            }

            await box.delete(id);
          },
        ),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains('Simulated rollback deletion failure'),
          ),
        ),
      );

      expect(rollbackAttempts, [
        'rollback_third',
        'rollback_second',
        'rollback_first',
      ]);

      expect(box.containsKey('rollback_first'), isFalse);
      expect(box.containsKey('rollback_second'), isTrue);
      expect(box.containsKey('rollback_third'), isFalse);

      expect(repository.scheduledTasks, isEmpty);
    });
    test('removes only future scheduled blocks for a task', () async {
      final now = DateTime(2026, 12, 11, 10);

      final blocks = [
        ScheduledTask(
          id: 'past',
          taskId: 'task-1',
          startTime: now.subtract(const Duration(hours: 2)),
          endTime: now.subtract(const Duration(hours: 1)),
        ),
        ScheduledTask(
          id: 'ongoing',
          taskId: 'task-1',
          startTime: now.subtract(const Duration(minutes: 30)),
          endTime: now.add(const Duration(minutes: 30)),
        ),
        ScheduledTask(
          id: 'future-work',
          taskId: 'task-1',
          startTime: now.add(const Duration(hours: 1)),
          endTime: now.add(const Duration(hours: 2)),
        ),
        ScheduledTask(
          id: 'future-break',
          taskId: 'task-1',
          startTime: now.add(const Duration(hours: 2)),
          endTime: now.add(const Duration(hours: 2, minutes: 10)),
          blockType: ScheduledBlockType.shortBreak,
        ),
        ScheduledTask(
          id: 'other-task',
          taskId: 'task-2',
          startTime: now.add(const Duration(hours: 1)),
          endTime: now.add(const Duration(hours: 2)),
        ),
      ];

      for (final block in blocks) {
        await repository.addScheduledTask(block);
      }

      await repository.removeFutureScheduledTasksForTask('task-1', from: now);

      final remaining = repository.scheduledTasks;

      expect(remaining.map((task) => task.id).toSet(), {
        'past',
        'ongoing',
        'other-task',
      });

      final box = Hive.box('scheduled_tasks');

      expect(box.containsKey('future-work'), isFalse);
      expect(box.containsKey('future-break'), isFalse);
      expect(box.containsKey('past'), isTrue);
      expect(box.containsKey('ongoing'), isTrue);
    });
    test('preserves blocks exactly at future cleanup boundaries', () async {
      final from = DateTime(2026, 12, 11, 10);
      final until = from.add(const Duration(hours: 3));

      final blocks = [
        ScheduledTask(
          id: 'at_from',
          taskId: 'task-1',
          startTime: from,
          endTime: from.add(const Duration(minutes: 30)),
        ),
        ScheduledTask(
          id: 'inside_range',
          taskId: 'task-1',
          startTime: from.add(const Duration(hours: 1)),
          endTime: from.add(const Duration(hours: 1, minutes: 30)),
        ),
        ScheduledTask(
          id: 'at_until',
          taskId: 'task-1',
          startTime: until,
          endTime: until.add(const Duration(minutes: 30)),
        ),
        ScheduledTask(
          id: 'other_task',
          taskId: 'task-2',
          startTime: from.add(const Duration(hours: 1)),
          endTime: from.add(const Duration(hours: 1, minutes: 30)),
        ),
      ];

      await repository.addScheduledTasks(blocks);

      await repository.removeFutureScheduledTasksForTask(
        'task-1',
        from: from,
        until: until,
      );

      expect(repository.scheduledTasks.map((task) => task.id).toSet(), {
        'at_from',
        'at_until',
        'other_task',
      });

      final box = Hive.box('scheduled_tasks');

      expect(box.containsKey('inside_range'), isFalse);
      expect(box.containsKey('at_from'), isTrue);
      expect(box.containsKey('at_until'), isTrue);
      expect(box.containsKey('other_task'), isTrue);
    });
  });
}
