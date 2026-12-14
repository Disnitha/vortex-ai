import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'package:vortex_ai/core/services/schedule_repository.dart';
import 'package:vortex_ai/core/services/task_repository.dart';
import 'package:vortex_ai/models/scheduled_task.dart';
import 'package:vortex_ai/models/task.dart';

void main() {
  late Directory tempDirectory;

  final taskRepository = TaskRepository.instance;
  final scheduleRepository = ScheduleRepository.instance;

  setUpAll(() async {
    tempDirectory = await Directory.systemTemp.createTemp(
      'vortex_status_schedule_tests_',
    );

    Hive.init(tempDirectory.path);

    await taskRepository.init();
    await scheduleRepository.init();
  });

  setUp(() async {
    await scheduleRepository.clearAll();
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDirectory.delete(recursive: true);
  });

  Future<void> addTestTask(
    String taskId, {
    TaskStatus status = TaskStatus.pending,
  }) async {
    await taskRepository.addTask(
      Task(
        id: taskId,
        title: 'Test task',
        status: status,
        createdAt: DateTime.now(),
      ),
    );
  }

  Future<void> addTestSchedule(String taskId) async {
    final now = DateTime.now();

    final blocks = [
      ScheduledTask(
        id: '${taskId}_past',
        taskId: taskId,
        startTime: now.subtract(const Duration(hours: 2)),
        endTime: now.subtract(const Duration(hours: 1)),
      ),
      ScheduledTask(
        id: '${taskId}_ongoing',
        taskId: taskId,
        startTime: now.subtract(const Duration(minutes: 30)),
        endTime: now.add(const Duration(minutes: 30)),
      ),
      ScheduledTask(
        id: '${taskId}_future',
        taskId: taskId,
        startTime: now.add(const Duration(hours: 1)),
        endTime: now.add(const Duration(hours: 2)),
      ),
      ScheduledTask(
        id: '${taskId}_future_break',
        taskId: taskId,
        startTime: now.add(const Duration(hours: 2)),
        endTime: now.add(const Duration(hours: 2, minutes: 10)),
        blockType: ScheduledBlockType.shortBreak,
      ),
      ScheduledTask(
        id: '${taskId}_other_future',
        taskId: 'another_task',
        startTime: now.add(const Duration(hours: 3)),
        endTime: now.add(const Duration(hours: 4)),
      ),
    ];

    for (final block in blocks) {
      await scheduleRepository.addScheduledTask(block);
    }
  }

  Future<void> expectTransition({
    required String taskId,
    required TaskStatus initialStatus,
    required TaskStatus expectedStatus,
    required Future<void> Function(String) transition,
    required bool removesFutureBlocks,
  }) async {
    await addTestTask(taskId, status: initialStatus);
    await addTestSchedule(taskId);

    await transition(taskId);

    final updatedTask = taskRepository.tasks.firstWhere(
      (task) => task.id == taskId,
    );

    expect(updatedTask.status, expectedStatus);

    final remainingIds = scheduleRepository.scheduledTasks
        .map((block) => block.id)
        .toSet();

    final expectedIds = <String>{
      '${taskId}_past',
      '${taskId}_ongoing',
      '${taskId}_other_future',
    };

    if (!removesFutureBlocks) {
      expectedIds
        ..add('${taskId}_future')
        ..add('${taskId}_future_break');
    }

    expect(remainingIds, expectedIds);

    final box = Hive.box('scheduled_tasks');

    expect(box.containsKey('${taskId}_future'), !removesFutureBlocks);
    expect(box.containsKey('${taskId}_future_break'), !removesFutureBlocks);
    expect(box.containsKey('${taskId}_past'), isTrue);
    expect(box.containsKey('${taskId}_ongoing'), isTrue);
    expect(box.containsKey('${taskId}_other_future'), isTrue);
  }

  group('TaskRepository status and schedule synchronization', () {
    test('starting a task preserves its future schedule blocks', () async {
      await expectTransition(
        taskId: 'start_test',
        initialStatus: TaskStatus.pending,
        expectedStatus: TaskStatus.inProgress,
        transition: taskRepository.startTask,
        removesFutureBlocks: false,
      );
    });

    test('completing a task removes its future schedule blocks', () async {
      await expectTransition(
        taskId: 'complete_test',
        initialStatus: TaskStatus.inProgress,
        expectedStatus: TaskStatus.completed,
        transition: taskRepository.completeTask,
        removesFutureBlocks: true,
      );
    });

    test('marking a task missed removes its future schedule blocks', () async {
      await expectTransition(
        taskId: 'missed_test',
        initialStatus: TaskStatus.pending,
        expectedStatus: TaskStatus.missed,
        transition: taskRepository.markTaskMissed,
        removesFutureBlocks: true,
      );
    });

    test('reopening a task preserves its future schedule blocks', () async {
      await expectTransition(
        taskId: 'reopen_test',
        initialStatus: TaskStatus.completed,
        expectedStatus: TaskStatus.pending,
        transition: taskRepository.reopenTask,
        removesFutureBlocks: false,
      );
    });

    test(
      'generic missed status update removes future schedule blocks',
      () async {
        await expectTransition(
          taskId: 'generic_status_test',
          initialStatus: TaskStatus.pending,
          expectedStatus: TaskStatus.missed,
          transition: (id) =>
              taskRepository.updateTaskStatus(id, TaskStatus.missed),
          removesFutureBlocks: true,
        );
      },
    );

    test('unchanged status preserves future schedule blocks', () async {
      const taskId = 'unchanged_status_test';

      await addTestTask(taskId);
      await addTestSchedule(taskId);

      await taskRepository.updateTaskStatus(taskId, TaskStatus.pending);

      final remainingIds = scheduleRepository.scheduledTasks
          .map((block) => block.id)
          .toSet();

      expect(remainingIds, contains('${taskId}_future'));
      expect(remainingIds, contains('${taskId}_future_break'));
      expect(remainingIds, contains('${taskId}_past'));
      expect(remainingIds, contains('${taskId}_ongoing'));
      expect(remainingIds, contains('${taskId}_other_future'));
    });

    test(
      'updating a nonexistent task does not remove schedule blocks',
      () async {
        await addTestSchedule('missing_task');

        await taskRepository.completeTask('missing_task');

        final remainingIds = scheduleRepository.scheduledTasks
            .map((block) => block.id)
            .toSet();

        expect(remainingIds.length, 5);
      },
    );
  });
}
