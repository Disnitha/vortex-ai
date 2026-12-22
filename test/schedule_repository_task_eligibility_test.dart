import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:vortex_ai/core/services/schedule_repository.dart';
import 'package:vortex_ai/models/scheduled_task.dart';

void main() {
  late Directory tempDirectory;
  late Box tasksBox;

  final repository = ScheduleRepository.instance;

  ScheduledTask createBlock({
    required String id,
    required String taskId,
    DateTime? startTime,
  }) {
    final start = startTime ?? DateTime.now().add(const Duration(hours: 2));

    return ScheduledTask(
      id: id,
      taskId: taskId,
      startTime: start,
      endTime: start.add(const Duration(minutes: 30)),
    );
  }

  void saveTask(String id, String status) {
    tasksBox.put(id, {'id': id, 'status': status});
  }

  Future<void> configureValidator() async {
    repository.configureTaskEligibilityValidator((taskId) async {
      final taskData = tasksBox.get(taskId);

      if (taskData is! Map) {
        throw StateError('Task "$taskId" does not exist.');
      }

      if (taskData['status'] == 'completed') {
        throw StateError('Task "$taskId" is completed.');
      }
    });
  }

  setUpAll(() async {
    tempDirectory = await Directory.systemTemp.createTemp(
      'vortex_schedule_eligibility_test_',
    );

    Hive.init(tempDirectory.path);
  });

  setUp(() async {
    await repository.init();

    tasksBox = await Hive.openBox('tasks');

    await repository.clearAll();
    await tasksBox.clear();

    await configureValidator();
  });

  tearDown(() {
    repository.configureTaskEligibilityValidator(null);
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDirectory.delete(recursive: true);
  });

  group('ScheduleRepository task eligibility', () {
    test('allows pending tasks', () async {
      saveTask('task-1', 'pending');

      await repository.addScheduledTask(
        createBlock(id: 'block-1', taskId: 'task-1'),
      );

      expect(repository.scheduledTasks, hasLength(1));
    });

    test('allows in-progress tasks', () async {
      saveTask('task-1', 'inProgress');

      await repository.addScheduledTask(
        createBlock(id: 'block-1', taskId: 'task-1'),
      );

      expect(repository.scheduledTasks, hasLength(1));
    });

    test('allows missed tasks for rescheduling', () async {
      saveTask('task-1', 'missed');

      await repository.addScheduledTask(
        createBlock(id: 'block-1', taskId: 'task-1'),
      );

      expect(repository.scheduledTasks, hasLength(1));
    });

    test('rejects completed tasks', () async {
      saveTask('task-1', 'completed');

      await expectLater(
        repository.addScheduledTask(
          createBlock(id: 'block-1', taskId: 'task-1'),
        ),
        throwsA(isA<StateError>()),
      );

      expect(repository.scheduledTasks, isEmpty);
      expect(Hive.box('scheduled_tasks').containsKey('block-1'), isFalse);
    });

    test('rejects deleted or missing tasks', () async {
      await expectLater(
        repository.addScheduledTask(
          createBlock(id: 'block-1', taskId: 'deleted-task'),
        ),
        throwsA(isA<StateError>()),
      );

      expect(repository.scheduledTasks, isEmpty);
    });

    test('rejects an entire batch if one task is completed', () async {
      saveTask('task-1', 'pending');
      saveTask('task-2', 'completed');

      final blocks = [
        createBlock(id: 'block-1', taskId: 'task-1'),
        createBlock(id: 'block-2', taskId: 'task-2'),
      ];

      await expectLater(
        repository.addScheduledTasks(blocks),
        throwsA(isA<StateError>()),
      );

      expect(repository.scheduledTasks, isEmpty);

      final scheduleBox = Hive.box('scheduled_tasks');

      expect(scheduleBox.containsKey('block-1'), isFalse);
      expect(scheduleBox.containsKey('block-2'), isFalse);
    });

    test('rejects updating a block to a completed task', () async {
      saveTask('task-1', 'pending');
      saveTask('task-2', 'pending');

      final original = createBlock(id: 'block-1', taskId: 'task-1');

      await repository.addScheduledTask(original);

      saveTask('task-2', 'completed');

      final updated = original.copyWith(taskId: 'task-2');

      await expectLater(
        repository.updateScheduledTask(updated),
        throwsA(isA<StateError>()),
      );

      expect(repository.scheduledTasks.single.taskId, 'task-1');

      final saved = ScheduledTask.fromMap(
        Map<String, dynamic>.from(
          Hive.box('scheduled_tasks').get('block-1') as Map,
        ),
      );

      expect(saved.taskId, 'task-1');
    });

    test('a queued cleanup removes an insertion that started first', () async {
      saveTask('task-1', 'pending');

      final validationStarted = Completer<void>();
      final allowValidationToFinish = Completer<void>();

      repository.configureTaskEligibilityValidator((taskId) async {
        final taskData = tasksBox.get(taskId);

        if (taskData is! Map || taskData['status'] == 'completed') {
          throw StateError('Task is not eligible.');
        }

        validationStarted.complete();
        await allowValidationToFinish.future;
      });

      final block = createBlock(id: 'block-1', taskId: 'task-1');

      final insertion = repository.addScheduledTask(block);

      await validationStarted.future;

      // Simulate the task status being persisted before cleanup is queued.
      saveTask('task-1', 'completed');

      final cleanup = repository.removeScheduledTasksForTask('task-1');

      allowValidationToFinish.complete();

      await insertion;
      await cleanup;

      expect(repository.scheduledTasks, isEmpty);
      expect(Hive.box('scheduled_tasks').containsKey('block-1'), isFalse);
    });
  });
}
