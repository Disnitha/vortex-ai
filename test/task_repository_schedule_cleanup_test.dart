import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:vortex_ai/core/services/schedule_repository.dart';
import 'package:vortex_ai/core/services/task_repository.dart';
import 'package:vortex_ai/models/task.dart';
import 'package:vortex_ai/models/scheduled_task.dart';

void main() {
  late Directory testDirectory;
  final taskRepository = TaskRepository.instance;
  final scheduleRepository = ScheduleRepository.instance;

  setUpAll(() async {
    testDirectory = await Directory.systemTemp.createTemp(
      'vortex_task_lifecycle_test_',
    );

    Hive.init(testDirectory.path);

    await taskRepository.init();
    await scheduleRepository.init();
  });

  setUp(() async {
    await scheduleRepository.clearAll();
  });

  tearDownAll(() async {
    await Hive.close();

    if (await testDirectory.exists()) {
      await testDirectory.delete(recursive: true);
    }
  });

  Task createTask(String id) {
    return Task(
      id: id,
      title: 'Test Task',
      priority: TaskPriority.medium,
      status: TaskStatus.pending,
      estimatedMinutes: 60,
      deadline: DateTime.now().add(const Duration(days: 5)),
      createdAt: DateTime.now(),
    );
  }

  Future<void> addFutureBlock(String taskId) async {
    final start = DateTime.now().add(const Duration(days: 1));

    await scheduleRepository.addScheduledTask(
      ScheduledTask(
        id: '${taskId}_future_block',
        taskId: taskId,
        startTime: start,
        endTime: start.add(const Duration(minutes: 60)),
      ),
    );
  }

  Future<void> addPastBlock(String taskId) async {
    final end = DateTime.now().subtract(const Duration(days: 1));

    await scheduleRepository.addScheduledTask(
      ScheduledTask(
        id: '${taskId}_past_block',
        taskId: taskId,
        startTime: end.subtract(const Duration(minutes: 60)),
        endTime: end,
      ),
    );
  }

  group('TaskRepository schedule cleanup', () {
    test('starting a task preserves its future scheduled blocks', () async {
      final task = createTask('start_preserves_schedule');

      await taskRepository.addTask(task);
      await addFutureBlock(task.id);

      await taskRepository.updateTaskStatus(task.id, TaskStatus.inProgress);

      final blocks = scheduleRepository.getScheduledTasksForDate(
        DateTime.now().add(const Duration(days: 1)),
      );

      expect(blocks.any((block) => block.taskId == task.id), isTrue);
    });

    test('reopening a task preserves its future scheduled blocks', () async {
      final task = createTask('reopen_preserves_schedule');

      await taskRepository.addTask(task.copyWith(status: TaskStatus.completed));

      await addFutureBlock(task.id);

      await taskRepository.updateTaskStatus(task.id, TaskStatus.pending);

      final blocks = scheduleRepository.getScheduledTasksForDate(
        DateTime.now().add(const Duration(days: 1)),
      );

      expect(blocks.any((block) => block.taskId == task.id), isTrue);
    });

    test('completing a task removes its future scheduled blocks', () async {
      final task = createTask('complete_removes_schedule');

      await taskRepository.addTask(task);
      await addFutureBlock(task.id);

      await taskRepository.updateTaskStatus(task.id, TaskStatus.completed);

      final blocks = scheduleRepository.getScheduledTasksForDate(
        DateTime.now().add(const Duration(days: 1)),
      );

      expect(blocks.any((block) => block.taskId == task.id), isFalse);
    });

    test('marking a task missed removes its future scheduled blocks', () async {
      final task = createTask('missed_removes_schedule');

      await taskRepository.addTask(task);
      await addFutureBlock(task.id);

      await taskRepository.updateTaskStatus(task.id, TaskStatus.missed);

      final blocks = scheduleRepository.getScheduledTasksForDate(
        DateTime.now().add(const Duration(days: 1)),
      );

      expect(blocks.any((block) => block.taskId == task.id), isFalse);
    });

    test('editing priority preserves future scheduled blocks', () async {
      final task = createTask('priority_edit_cleanup');

      await taskRepository.addTask(task);
      await addFutureBlock(task.id);

      await taskRepository.updateTask(
        task.copyWith(priority: TaskPriority.high),
      );

      final blocks = scheduleRepository.getScheduledTasksForDate(
        DateTime.now().add(const Duration(days: 1)),
      );

      expect(blocks.any((block) => block.taskId == task.id), isTrue);
    });

    test(
      'editing estimated duration preserves future scheduled blocks',
      () async {
        final task = createTask('duration_edit_cleanup');

        await taskRepository.addTask(task);
        await addFutureBlock(task.id);

        await taskRepository.updateTask(task.copyWith(estimatedMinutes: 120));

        final blocks = scheduleRepository.getScheduledTasksForDate(
          DateTime.now().add(const Duration(days: 1)),
        );

        expect(blocks.any((block) => block.taskId == task.id), isTrue);
      },
    );

    test('editing deadline preserves future scheduled blocks', () async {
      final task = createTask('deadline_edit_cleanup');

      await taskRepository.addTask(task);
      await addFutureBlock(task.id);

      await taskRepository.updateTask(
        task.copyWith(deadline: DateTime.now().add(const Duration(days: 10))),
      );

      final blocks = scheduleRepository.getScheduledTasksForDate(
        DateTime.now().add(const Duration(days: 1)),
      );

      expect(blocks.any((block) => block.taskId == task.id), isTrue);
    });

    test(
      'editing non-scheduling details preserves future scheduled blocks',
      () async {
        final task = createTask('ordinary_edit_preserves_schedule');

        await taskRepository.addTask(task);
        await addFutureBlock(task.id);

        await taskRepository.updateTask(
          task.copyWith(title: 'Updated Task Title'),
        );

        final blocks = scheduleRepository.getScheduledTasksForDate(
          DateTime.now().add(const Duration(days: 1)),
        );

        expect(blocks.any((block) => block.taskId == task.id), isTrue);
      },
    );

    test(
      'deleting a task removes all its associated scheduled blocks',
      () async {
        final task = createTask('delete_removes_all_schedule');

        await taskRepository.addTask(task);

        await addPastBlock(task.id);
        await addFutureBlock(task.id);

        await taskRepository.removeTask(task.id);

        final allBlocks = scheduleRepository.getScheduledTasksForDate(
          DateTime.now().subtract(const Duration(days: 1)),
        );

        final futureBlocks = scheduleRepository.getScheduledTasksForDate(
          DateTime.now().add(const Duration(days: 1)),
        );

        expect(allBlocks.any((block) => block.taskId == task.id), isFalse);

        expect(futureBlocks.any((block) => block.taskId == task.id), isFalse);

        expect(taskRepository.tasks.any((item) => item.id == task.id), isFalse);
      },
    );
    test(
      'preserves the future schedule when saving a completed status fails',
      () async {
        final task = createTask('complete_save_failure');

        await taskRepository.addTask(task);
        await addFutureBlock(task.id);

        await Hive.box('tasks').close();

        await expectLater(
          taskRepository.completeTask(task.id),
          throwsA(anything),
        );

        // Reopen Hive so the test suite can continue using the repository.
        final taskBox = await Hive.openBox('tasks');

        final storedTask = Task.fromMap(
          Map<String, dynamic>.from(taskBox.get(task.id) as Map),
        );

        expect(storedTask.status, TaskStatus.pending);

        expect(
          taskRepository.tasks.firstWhere((item) => item.id == task.id).status,
          TaskStatus.pending,
        );

        final blocks = scheduleRepository.getScheduledTasksForDate(
          DateTime.now().add(const Duration(days: 1)),
        );

        expect(blocks.any((block) => block.taskId == task.id), isTrue);
      },
    );
    test('rolls back the task status when schedule cleanup fails', () async {
      final task = createTask('cleanup_failure_rollback');

      await taskRepository.addTask(task);
      await addFutureBlock(task.id);

      // Force schedule cleanup to fail.
      await Hive.box('scheduled_tasks').close();

      try {
        await expectLater(
          taskRepository.completeTask(task.id),
          throwsA(anything),
        );
      } finally {
        // Reopen the box so the remaining tests can continue.
        await Hive.openBox('scheduled_tasks');
      }

      final storedTask = Task.fromMap(
        Map<String, dynamic>.from(Hive.box('tasks').get(task.id) as Map),
      );

      expect(storedTask.status, TaskStatus.pending);

      expect(
        taskRepository.tasks.firstWhere((item) => item.id == task.id).status,
        TaskStatus.pending,
      );

      final blocks = scheduleRepository.getScheduledTasksForDate(
        DateTime.now().add(const Duration(days: 1)),
      );

      expect(blocks.any((block) => block.taskId == task.id), isTrue);
    });
    test(
      'preserves scheduled blocks when deleting a task from Hive fails',
      () async {
        final task = createTask('delete_task_save_failure');

        await taskRepository.addTask(task);
        await addFutureBlock(task.id);

        await Hive.box('tasks').close();

        try {
          await expectLater(
            taskRepository.removeTask(task.id),
            throwsA(anything),
          );
        } finally {
          await Hive.openBox('tasks');
        }

        expect(taskRepository.tasks.any((item) => item.id == task.id), isTrue);

        final storedTask = Task.fromMap(
          Map<String, dynamic>.from(Hive.box('tasks').get(task.id) as Map),
        );

        expect(storedTask.id, task.id);

        final blocks = scheduleRepository.getScheduledTasksForDate(
          DateTime.now().add(const Duration(days: 1)),
        );

        expect(blocks.any((block) => block.taskId == task.id), isTrue);
      },
    );
    test(
      'restores the task when schedule cleanup fails during deletion',
      () async {
        final task = createTask('delete_schedule_cleanup_failure');

        await taskRepository.addTask(task);
        await addFutureBlock(task.id);

        // Force schedule cleanup to fail.
        await Hive.box('scheduled_tasks').close();

        try {
          await expectLater(
            taskRepository.removeTask(task.id),
            throwsA(anything),
          );
        } finally {
          // Reopen the box so the remaining tests can continue.
          await Hive.openBox('scheduled_tasks');
        }

        // The task must remain in memory.
        expect(taskRepository.tasks.any((item) => item.id == task.id), isTrue);

        // The task must be restored in Hive.
        final storedTask = Task.fromMap(
          Map<String, dynamic>.from(Hive.box('tasks').get(task.id) as Map),
        );

        expect(storedTask.id, task.id);

        // Its scheduled blocks must remain intact.
        final blocks = scheduleRepository.getScheduledTasksForDate(
          DateTime.now().add(const Duration(days: 1)),
        );

        expect(blocks.any((block) => block.taskId == task.id), isTrue);
      },
    );
  });
}
