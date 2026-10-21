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
  });
}
