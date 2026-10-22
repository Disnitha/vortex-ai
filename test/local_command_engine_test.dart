import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:vortex_ai/features/ai_assistant/natural_language/local_command_engine.dart';
import 'package:vortex_ai/core/services/task_repository.dart';
import 'package:vortex_ai/models/task.dart';

void main() {
  late LocalCommandEngine engine;
  final repository = TaskRepository.instance;
  Directory? testDirectory;

  setUpAll(() async {
    testDirectory = await Directory.systemTemp.createTemp(
      'vortex_local_command_tests_',
    );
    Hive.init(testDirectory!.path);
    await repository.init();
  });

  setUp(() async {
    for (final task in repository.tasks.toList()) {
      await repository.removeTask(task.id);
    }
    engine = LocalCommandEngine(taskRepository: repository);
  });

  tearDownAll(() async {
    if (Hive.isBoxOpen('tasks')) {
      await Hive.box('tasks').close();
    }
    if (testDirectory != null && await testDirectory!.exists()) {
      await testDirectory!.delete(recursive: true);
    }
  });

  group('LocalCommandEngine', () {
    test('creates and saves a task', () async {
      final reply = await engine.respondTo(
        'Create a task called Study Physics',
      );

      expect(reply, contains('Task created and saved'));
      expect(repository.tasks, hasLength(1));
      expect(repository.tasks.single.title, 'Study Physics');
      expect(repository.tasks.single.status, TaskStatus.pending);
    });

    test('lists outstanding tasks', () async {
      await repository.addTask(
        Task(
          id: 'test-task-1',
          title: 'Study Physics',
          createdAt: DateTime(2026, 1, 1),
        ),
      );

      final reply = await engine.respondTo('Show my pending tasks');

      expect(reply, contains('outstanding tasks'));
      expect(reply, contains('Study Physics'));
    });

    test('marks a matching task completed', () async {
      await repository.addTask(
        Task(
          id: 'test-task-2',
          title: 'Study Physics',
          createdAt: DateTime(2026, 1, 1),
        ),
      );

      final reply = await engine.respondTo('Mark Study Physics as completed');

      expect(reply, contains('marked as completed'));
      expect(repository.tasks.single.status, TaskStatus.completed);
    });

    test('does not modify data for an unknown task', () async {
      await repository.addTask(
        Task(
          id: 'test-task-3',
          title: 'Study Physics',
          createdAt: DateTime(2026, 1, 1),
        ),
      );

      final reply = await engine.respondTo('Mark Unknown Subject as completed');

      expect(reply, contains('could not find a task'));
      expect(repository.tasks.single.status, TaskStatus.pending);
    });

    test('lists completed tasks', () async {
      await repository.addTask(
        Task(
          id: 'test-completed-1',
          title: 'Finish Maths Paper',
          status: TaskStatus.completed,
          createdAt: DateTime(2026, 1, 1),
        ),
      );

      final reply = await engine.respondTo('Show completed tasks');

      expect(reply, contains('Finish Maths Paper'));
    });

    test('reports a task status', () async {
      await repository.addTask(
        Task(
          id: 'test-status-1',
          title: 'Study Physics',
          status: TaskStatus.inProgress,
          createdAt: DateTime(2026, 1, 1),
        ),
      );

      final reply = await engine.respondTo(
        'What is the status of Study Physics?',
      );

      expect(reply, contains('Study Physics'));
      expect(reply, contains('in progress'));
    });

    test('starts a pending task', () async {
      await repository.addTask(
        Task(
          id: 'test-start-1',
          title: 'Study Chemistry',
          createdAt: DateTime(2026, 1, 1),
        ),
      );

      final reply = await engine.respondTo('Start Study Chemistry');

      expect(reply, contains('Started'));
      expect(repository.tasks.single.status, TaskStatus.inProgress);
    });

    test('reopens a completed task', () async {
      await repository.addTask(
        Task(
          id: 'test-reopen-1',
          title: 'Finish Assignment',
          status: TaskStatus.completed,
          createdAt: DateTime(2026, 1, 1),
        ),
      );

      final reply = await engine.respondTo('Reopen Finish Assignment');

      expect(reply, contains('reopened'));
      expect(repository.tasks.single.status, TaskStatus.pending);
    });

    test('does not start a task when the title is ambiguous', () async {
      await repository.addTask(
        Task(
          id: 'test-ambiguous-1',
          title: 'Study Physics',
          createdAt: DateTime(2026, 1, 1),
        ),
      );
      await repository.addTask(
        Task(
          id: 'test-ambiguous-2',
          title: 'Study Chemistry',
          createdAt: DateTime(2026, 1, 1),
        ),
      );

      final reply = await engine.respondTo('Start Study');

      expect(reply, contains('could not identify one matching task'));
      expect(
        repository.tasks.every((task) => task.status == TaskStatus.pending),
        isTrue,
      );
    });

    test('understands the complete command', () async {
      await repository.addTask(
        Task(
          id: 'test-natural-complete-1',
          title: 'Study Biology',
          createdAt: DateTime(2026, 1, 1),
        ),
      );

      final reply = await engine.respondTo('Complete Study Biology');

      expect(reply, contains('marked as completed'));
      expect(repository.tasks.single.status, TaskStatus.completed);
    });

    test(
      'does not complete a task when duplicate titles are ambiguous',
      () async {
        await repository.addTask(
          Task(
            id: 'test-duplicate-1',
            title: 'Study Physics',
            createdAt: DateTime(2026, 1, 1),
          ),
        );
        await repository.addTask(
          Task(
            id: 'test-duplicate-2',
            title: 'Study Physics',
            createdAt: DateTime(2026, 1, 2),
          ),
        );

        final reply = await engine.respondTo('Mark Study Physics as completed');

        expect(reply, contains('unique match'));
        expect(
          repository.tasks.every((task) => task.status == TaskStatus.pending),
          isTrue,
        );
      },
    );

    test(
      'lists tasks without treating organize as a task-list command',
      () async {
        await repository.addTask(
          Task(
            id: 'test-organize-1',
            title: 'Study Chemistry',
            createdAt: DateTime(2026, 1, 1),
          ),
        );

        final reply = await engine.respondTo('Help me organize my week');

        expect(reply, contains('not a connected generative AI model'));
        expect(reply, isNot(contains('Here are your outstanding tasks')));
      },
    );
  });
}
