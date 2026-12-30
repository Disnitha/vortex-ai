import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'package:vortex_ai/core/services/schedule_repository.dart';
import 'package:vortex_ai/core/services/task_repository.dart';
import 'package:vortex_ai/models/task.dart';
import 'package:vortex_ai/models/scheduled_task.dart';

void main() {
  late Directory tempDir;

  final taskRepository = TaskRepository.instance;
  final scheduleRepository = ScheduleRepository.instance;

  late Task testTask;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'vortex_task_concurrency_test_',
    );

    Hive.init(tempDir.path);

    await taskRepository.init();
    await scheduleRepository.init();
  });

  setUp(() async {
    taskRepository.setClockForTesting(DateTime.now);
    taskRepository.saveTaskOverrideForTesting = null;
    testTask = Task(
      id: 'concurrency-${DateTime.now().microsecondsSinceEpoch}',
      title: 'Original task',
      description: 'Original description',
      priority: TaskPriority.medium,
      status: TaskStatus.pending,
      deadline: DateTime.now().add(const Duration(days: 2)),
      estimatedMinutes: 60,
      category: 'Study',
      createdAt: DateTime.now(),
    );

    await taskRepository.addTask(testTask);
  });

  tearDown(() async {
    taskRepository.setClockForTesting(DateTime.now);
    taskRepository.saveTaskOverrideForTesting = null;
    await taskRepository.removeTask(testTask.id);
  });

  tearDownAll(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  Task currentTask() {
    return taskRepository.tasks.firstWhere((task) => task.id == testTask.id);
  }

  test('stale full-task update cannot revert a newer status', () async {
    final staleSnapshot = currentTask();

    await taskRepository.completeTask(testTask.id);

    await taskRepository.updateTask(
      staleSnapshot.copyWith(title: 'Updated title'),
    );

    expect(currentTask().title, 'Updated title');
    expect(currentTask().status, TaskStatus.completed);
  });

  test(
    'field update preserves a status changed after screen loading',
    () async {
      final staleSnapshot = currentTask();

      await taskRepository.completeTask(testTask.id);

      await taskRepository.updateTaskFields(
        taskId: staleSnapshot.id,
        title: 'Edited while completed',
        priority: TaskPriority.high,
      );

      expect(currentTask().title, 'Edited while completed');
      expect(currentTask().priority, TaskPriority.high);
      expect(currentTask().status, TaskStatus.completed);
    },
  );

  test('concurrent field updates preserve both changes', () async {
    await Future.wait([
      taskRepository.updateTaskFields(
        taskId: testTask.id,
        title: 'Updated title',
      ),
      taskRepository.updateTaskFields(taskId: testTask.id, category: 'Work'),
    ]);

    expect(currentTask().title, 'Updated title');
    expect(currentTask().category, 'Work');
    expect(currentTask().status, TaskStatus.pending);
  });

  test('concurrent status transitions execute in invocation order', () async {
    await Future.wait([
      taskRepository.startTask(testTask.id),
      taskRepository.completeTask(testTask.id),
    ]);

    expect(currentTask().status, TaskStatus.completed);

    await Future.wait([
      taskRepository.reopenTask(testTask.id),
      taskRepository.markTaskMissed(testTask.id),
    ]);

    expect(currentTask().status, TaskStatus.missed);
  });

  test('field updates preserve fields they do not modify', () async {
    await taskRepository.updateTaskFields(
      taskId: testTask.id,
      title: 'New title',
    );

    expect(currentTask().title, 'New title');
    expect(currentTask().description, 'Original description');
    expect(currentTask().priority, TaskPriority.medium);
    expect(currentTask().estimatedMinutes, 60);
    expect(currentTask().category, 'Study');
    expect(currentTask().createdAt, testTask.createdAt);
    expect(currentTask().status, TaskStatus.pending);
  });

  test('clearing optional fields works with field updates', () async {
    await taskRepository.updateTaskFields(
      taskId: testTask.id,
      clearDescription: true,
      clearDeadline: true,
    );

    expect(currentTask().description, isNull);
    expect(currentTask().deadline, isNull);
  });
  test('deletion reports task restoration failure', () async {
    final scheduledTask = ScheduledTask(
      id: 'schedule-${testTask.id}',
      taskId: testTask.id,
      startTime: DateTime.now().add(const Duration(hours: 2)),
      endTime: DateTime.now().add(const Duration(hours: 3)),
      blockType: ScheduledBlockType.task,
    );

    await scheduleRepository.addScheduledTasks([scheduledTask]);

    taskRepository.saveTaskOverrideForTesting = (_) async {
      throw StateError('Simulated task restoration failure');
    };

    final scheduleBox = Hive.box('scheduled_tasks');
    await scheduleBox.close();

    try {
      await expectLater(
        taskRepository.removeTask(testTask.id),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            allOf(
              contains('Task deletion failed'),
              contains('Rollback also failed'),
              contains('Simulated task restoration failure'),
            ),
          ),
        ),
      );

      // Memory still contains the task, but Hive deletion succeeded.
      expect(
        taskRepository.tasks.any((task) => task.id == testTask.id),
        isFalse,
      );
      expect(Hive.box('tasks').containsKey(testTask.id), isFalse);
    } finally {
      taskRepository.saveTaskOverrideForTesting = null;
      await Hive.openBox('scheduled_tasks');
    }
  });

  test('status update reports task restoration failure', () async {
    final scheduledTask = ScheduledTask(
      id: 'schedule-${testTask.id}',
      taskId: testTask.id,
      startTime: DateTime.now().add(const Duration(hours: 2)),
      endTime: DateTime.now().add(const Duration(hours: 3)),
      blockType: ScheduledBlockType.task,
    );

    await scheduleRepository.addScheduledTasks([scheduledTask]);

    var saveAttempts = 0;

    taskRepository.saveTaskOverrideForTesting = (task) async {
      saveAttempts++;

      if (saveAttempts == 1) {
        await Hive.box('tasks').put(task.id, task.toMap());
        return;
      }

      throw StateError('Simulated status restoration failure');
    };

    final scheduleBox = Hive.box('scheduled_tasks');
    await scheduleBox.close();

    try {
      await expectLater(
        taskRepository.completeTask(testTask.id),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            allOf(
              contains('Task status update failed'),
              contains('Rollback also failed'),
              contains('Simulated status restoration failure'),
            ),
          ),
        ),
      );

      // The in-memory state remains pending, but Hive contains completed.
      expect(currentTask().status, TaskStatus.completed);

      final persistedTask = Task.fromMap(
        Map<String, dynamic>.from(Hive.box('tasks').get(testTask.id) as Map),
      );

      expect(persistedTask.status, TaskStatus.completed);
      expect(saveAttempts, 2);
    } finally {
      taskRepository.saveTaskOverrideForTesting = null;
      await Hive.openBox('scheduled_tasks');
    }
  });
  test('startup recovery removes stale missed-task schedules', () async {
    final pendingCleanupTask = testTask.copyWith(
      status: TaskStatus.missed,
      pendingScheduleCleanup: true,
    );

    await taskRepository.addTask(pendingCleanupTask);

    final scheduledTask = ScheduledTask(
      id: 'recovery-${testTask.id}',
      taskId: testTask.id,
      startTime: DateTime.now().add(const Duration(hours: 2)),
      endTime: DateTime.now().add(const Duration(hours: 3)),
      blockType: ScheduledBlockType.task,
    );

    await scheduleRepository.addScheduledTasks([scheduledTask]);

    await taskRepository.recoverPendingScheduleCleanups();

    expect(
      scheduleRepository.scheduledTasks.any(
        (block) => block.id == scheduledTask.id,
      ),
      isFalse,
    );

    expect(currentTask().pendingScheduleCleanup, isFalse);

    final persisted = Task.fromMap(
      Map<String, dynamic>.from(Hive.box('tasks').get(testTask.id) as Map),
    );

    expect(persisted.pendingScheduleCleanup, isFalse);
  });
  test('startup recovery preserves valid missed-task schedules', () async {
    final missedTask = testTask.copyWith(status: TaskStatus.missed);

    await taskRepository.addTask(missedTask);

    final scheduledTask = ScheduledTask(
      id: 'valid-missed-${testTask.id}',
      taskId: testTask.id,
      startTime: DateTime.now().add(const Duration(hours: 2)),
      endTime: DateTime.now().add(const Duration(hours: 3)),
      blockType: ScheduledBlockType.task,
    );

    await scheduleRepository.addScheduledTasks([scheduledTask]);

    await taskRepository.recoverPendingScheduleCleanups();

    expect(
      scheduleRepository.scheduledTasks.any(
        (block) => block.id == scheduledTask.id,
      ),
      isTrue,
    );
  });
  test('failed startup cleanup preserves its recovery marker', () async {
    final pendingCleanupTask = testTask.copyWith(
      status: TaskStatus.missed,
      pendingScheduleCleanup: true,
    );

    await taskRepository.addTask(pendingCleanupTask);

    final scheduleBox = Hive.box('scheduled_tasks');
    final scheduledTask = ScheduledTask(
      id: 'failed-recovery-${testTask.id}',
      taskId: testTask.id,
      startTime: DateTime.now().add(const Duration(hours: 2)),
      endTime: DateTime.now().add(const Duration(hours: 3)),
      blockType: ScheduledBlockType.task,
    );

    await scheduleRepository.addScheduledTasks([scheduledTask]);
    await scheduleBox.close();

    try {
      await expectLater(
        taskRepository.recoverPendingScheduleCleanups(),
        throwsA(anything),
      );

      final persisted = Task.fromMap(
        Map<String, dynamic>.from(Hive.box('tasks').get(testTask.id) as Map),
      );

      expect(persisted.pendingScheduleCleanup, isTrue);
    } finally {
      await Hive.openBox('scheduled_tasks');
    }
  });

  test('completion records and persists the completion timestamp', () async {
    final fixedTime = DateTime(2026, 12, 29, 18, 30);
    taskRepository.setClockForTesting(() => fixedTime);

    await taskRepository.completeTask(testTask.id);

    final completed = currentTask();

    expect(completed.status, TaskStatus.completed);
    expect(completed.completedAt, fixedTime);

    final persisted = Task.fromMap(
      Map<String, dynamic>.from(Hive.box('tasks').get(testTask.id) as Map),
    );

    expect(persisted.completedAt, fixedTime);
  });

  test('reopening a completed task clears completedAt', () async {
    taskRepository.setClockForTesting(() => DateTime(2026, 12, 29, 18));

    await taskRepository.completeTask(testTask.id);
    expect(currentTask().completedAt, isNotNull);

    await taskRepository.reopenTask(testTask.id);

    expect(currentTask().status, TaskStatus.pending);
    expect(currentTask().completedAt, isNull);
  });

  test('marking a completed task missed clears completedAt', () async {
    taskRepository.setClockForTesting(() => DateTime(2026, 12, 29, 18));

    await taskRepository.completeTask(testTask.id);
    expect(currentTask().completedAt, isNotNull);

    await taskRepository.markTaskMissed(testTask.id);

    expect(currentTask().status, TaskStatus.missed);
    expect(currentTask().completedAt, isNull);
  });

  test('ordinary edits preserve completedAt', () async {
    final fixedTime = DateTime(2026, 12, 29, 18);
    taskRepository.setClockForTesting(() => fixedTime);

    await taskRepository.completeTask(testTask.id);

    await taskRepository.updateTaskFields(
      taskId: testTask.id,
      title: 'Edited completed task',
    );

    expect(currentTask().title, 'Edited completed task');
    expect(currentTask().completedAt, fixedTime);
  });
}
