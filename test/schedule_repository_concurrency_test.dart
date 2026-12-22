import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'package:vortex_ai/core/services/schedule_repository.dart';
import 'package:vortex_ai/models/scheduled_task.dart';

void main() {
  late Directory tempDirectory;

  final repository = ScheduleRepository.instance;

  ScheduledTask createTask({
    required String id,
    String taskId = 'task-1',
    DateTime? startTime,
  }) {
    final start = startTime ?? DateTime(2026, 12, 21, 10);

    return ScheduledTask(
      id: id,
      taskId: taskId,
      startTime: start,
      endTime: start.add(const Duration(hours: 1)),
    );
  }

  setUpAll(() async {
    tempDirectory = await Directory.systemTemp.createTemp(
      'vortex_schedule_concurrency_test_',
    );

    Hive.init(tempDirectory.path);

    await repository.init();
  });

  setUp(() async {
    await repository.clearAll();
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDirectory.delete(recursive: true);
  });

  group('ScheduleRepository concurrency', () {
    test('concurrent inserts reject duplicate IDs', () async {
      final task = createTask(id: 'duplicate');

      final results = await Future.wait([
        repository
            .addScheduledTask(task)
            .then<Object?>((_) => null, onError: (Object error) => error),
        repository
            .addScheduledTask(task)
            .then<Object?>((_) => null, onError: (Object error) => error),
      ]);

      expect(results.where((result) => result == null), hasLength(1));
      expect(results.whereType<StateError>(), hasLength(1));

      expect(repository.scheduledTasks, hasLength(1));
      expect(Hive.box('scheduled_tasks').length, 1);
    });

    test('batch insertion holds the queue until writing completes', () async {
      final task = createTask(id: 'queued-block');
      final enteredWriter = Completer<void>();
      final releaseWriter = Completer<void>();
      final box = Hive.box('scheduled_tasks');

      final batchFuture = repository.addScheduledTasksWithWriterForTesting(
        [task],
        (scheduledTask) async {
          enteredWriter.complete();
          await releaseWriter.future;
          await box.put(scheduledTask.id, scheduledTask.toMap());
        },
      );

      await enteredWriter.future;

      final concurrentInsert = repository.addScheduledTask(task);

      releaseWriter.complete();

      await batchFuture;

      await expectLater(concurrentInsert, throwsA(isA<StateError>()));

      expect(repository.scheduledTasks, hasLength(1));
      expect(box.length, 1);
      expect(box.containsKey(task.id), isTrue);
    });

    test('rolls back a writer that persists and then throws', () async {
      final task = createTask(id: 'write-then-fail');
      final box = Hive.box('scheduled_tasks');

      await expectLater(
        repository.addScheduledTasksWithWriterForTesting([task], (
          scheduledTask,
        ) async {
          await box.put(scheduledTask.id, scheduledTask.toMap());
          throw StateError('Failure after persistence');
        }),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            'Failure after persistence',
          ),
        ),
      );

      expect(box.containsKey(task.id), isFalse);
      expect(repository.scheduledTasks, isEmpty);
    });

    test('queue recovers after a failed batch operation', () async {
      final failedTask = createTask(id: 'failed-block');
      final validTask = createTask(id: 'valid-block');

      await expectLater(
        repository.addScheduledTasksWithWriterForTesting([failedTask], (
          task,
        ) async {
          throw StateError('Simulated writer failure');
        }),
        throwsA(isA<StateError>()),
      );

      await repository.addScheduledTask(validTask);

      expect(repository.scheduledTasks, hasLength(1));
      expect(repository.scheduledTasks.single.id, validTask.id);
      expect(Hive.box('scheduled_tasks').containsKey(validTask.id), isTrue);
    });

    test('a queued update cannot recreate a block after deletion', () async {
      final task = createTask(id: 'remove-before-update');

      await repository.addScheduledTask(task);

      final updatedTask = task.copyWith(
        startTime: DateTime(2026, 12, 21, 14),
        endTime: DateTime(2026, 12, 21, 15),
      );

      final removal = repository.removeScheduledTask(task.id);
      final update = repository.updateScheduledTask(updatedTask);

      await Future.wait([removal, update]);

      expect(repository.scheduledTasks, isEmpty);
      expect(Hive.box('scheduled_tasks').containsKey(task.id), isFalse);
    });

    test(
      'concurrent task cleanup and date cleanup remain consistent',
      () async {
        final first = createTask(id: 'first-block', taskId: 'task-1');
        final second = createTask(
          id: 'second-block',
          taskId: 'task-1',
          startTime: DateTime(2026, 12, 21, 12),
        );
        final unrelated = createTask(
          id: 'unrelated-block',
          taskId: 'task-2',
          startTime: DateTime(2026, 12, 21, 14),
        );

        await repository.addScheduledTasks([first, second, unrelated]);

        await Future.wait([
          repository.removeScheduledTasksForTask('task-1'),
          repository.removeScheduledTasksForDate(DateTime(2026, 12, 21)),
        ]);

        expect(repository.scheduledTasks, isEmpty);
        expect(Hive.box('scheduled_tasks').isEmpty, isTrue);
      },
    );
  });
}
