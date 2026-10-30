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

    test('lists only tasks currently in progress', () async {
      await repository.addTask(
        Task(
          id: 'test-working-1',
          title: 'Study Physics',
          status: TaskStatus.inProgress,
          createdAt: DateTime(2026, 1, 1),
        ),
      );
      await repository.addTask(
        Task(
          id: 'test-working-2',
          title: 'Finish ICT Assignment',
          status: TaskStatus.pending,
          createdAt: DateTime(2026, 1, 2),
        ),
      );
      await repository.addTask(
        Task(
          id: 'test-working-3',
          title: 'Read Chemistry Notes',
          status: TaskStatus.completed,
          createdAt: DateTime(2026, 1, 3),
        ),
      );

      final reply = await engine.respondTo('What am I working on?');

      expect(reply, contains('Study Physics'));
      expect(reply, isNot(contains('Finish ICT Assignment')));
      expect(reply, isNot(contains('Read Chemistry Notes')));
    });

    test('reports when no tasks are in progress', () async {
      final reply = await engine.respondTo('What am I working on?');

      expect(reply, contains('no tasks currently in progress'));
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

      expect(reply, contains('Which one'));
      expect(reply, contains('Study Physics'));
      expect(reply, contains('Study Chemistry'));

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

    test('renames a task and preserves its other details', () async {
      await repository.addTask(
        Task(
          id: 'test-rename-1',
          title: 'Study Physics',
          priority: TaskPriority.high,
          estimatedMinutes: 45,
          createdAt: DateTime(2026, 1, 1),
        ),
      );

      final reply = await engine.respondTo(
        'Rename Study Physics to Revise Mechanics',
      );

      final task = repository.tasks.single;

      expect(reply, contains('Renamed'));
      expect(task.title, 'Revise Mechanics');
      expect(task.priority, TaskPriority.high);
      expect(task.estimatedMinutes, 45);
    });

    test('supports change task title phrasing', () async {
      await repository.addTask(
        Task(
          id: 'flex-rename-1',
          title: 'Physics Revision',
          createdAt: DateTime(2026, 1, 1),
        ),
      );

      final reply = await engine.respondTo(
        'Change Physics Revision to Physics Past Papers',
      );

      expect(reply, contains('Physics Past Papers'));
      expect(
        repository.tasks.any((task) => task.title == 'Physics Past Papers'),
        isTrue,
      );
    });

    test('supports make task high priority phrasing', () async {
      await repository.addTask(
        Task(
          id: 'flex-priority-1',
          title: 'ICT Assignment',
          createdAt: DateTime(2026, 1, 1),
        ),
      );

      final reply = await engine.respondTo('Make ICT Assignment high priority');

      expect(reply, contains('high priority'));
      expect(
        repository.tasks
            .firstWhere((task) => task.id == 'flex-priority-1')
            .priority,
        TaskPriority.high,
      );
    });

    test('supports give task urgent priority phrasing', () async {
      await repository.addTask(
        Task(
          id: 'flex-priority-2',
          title: 'Physics Revision',
          createdAt: DateTime(2026, 1, 1),
        ),
      );

      final reply = await engine.respondTo(
        'Give Physics Revision urgent priority',
      );

      expect(reply, contains('urgent priority'));
      expect(
        repository.tasks
            .firstWhere((task) => task.id == 'flex-priority-2')
            .priority,
        TaskPriority.urgent,
      );
    });

    test('changes a task priority', () async {
      await repository.addTask(
        Task(
          id: 'test-priority-1',
          title: 'Study Physics',
          createdAt: DateTime(2026, 1, 1),
        ),
      );

      final reply = await engine.respondTo(
        'Set Study Physics to urgent priority',
      );

      expect(reply, contains('urgent priority'));
      expect(repository.tasks.single.priority, TaskPriority.urgent);
    });

    test('does not rename a task when its title is ambiguous', () async {
      await repository.addTask(
        Task(
          id: 'test-rename-ambiguous-1',
          title: 'Study Physics Advanced',
          createdAt: DateTime(2026, 1, 1),
        ),
      );
      await repository.addTask(
        Task(
          id: 'test-rename-ambiguous-2',
          title: 'Study Physics Theory',
          createdAt: DateTime(2026, 1, 2),
        ),
      );

      final reply = await engine.respondTo(
        'Rename Study Physics to Revise Mechanics',
      );

      expect(reply, contains('identify one matching task'));
      expect(
        repository.tasks.every((task) => task.title != 'Revise Mechanics'),
        isTrue,
      );
    });

    test('sets a task deadline to tomorrow', () async {
      await repository.addTask(
        Task(
          id: 'test-deadline-tomorrow',
          title: 'Study Physics',
          createdAt: DateTime(2026, 1, 1),
        ),
      );

      final reply = await engine.respondTo(
        'Set Study Physics deadline to tomorrow',
      );

      final deadline = repository.tasks.single.deadline!;
      final tomorrow = DateTime.now().add(const Duration(days: 1));

      expect(reply, contains('Set the deadline'));
      expect(deadline.year, tomorrow.year);
      expect(deadline.month, tomorrow.month);
      expect(deadline.day, tomorrow.day);
    });

    test('sets a task deadline to a specific date', () async {
      await repository.addTask(
        Task(
          id: 'test-deadline-date',
          title: 'Study Chemistry',
          createdAt: DateTime(2026, 1, 1),
        ),
      );

      final reply = await engine.respondTo(
        'Set Study Chemistry deadline to October 25, 2026',
      );

      final deadline = repository.tasks.single.deadline!;

      expect(reply, contains('2026-10-25'));
      expect(deadline.year, 2026);
      expect(deadline.month, 10);
      expect(deadline.day, 25);
    });

    test('rejects an invalid deadline date', () async {
      await repository.addTask(
        Task(
          id: 'test-deadline-invalid',
          title: 'Study Biology',
          createdAt: DateTime(2026, 1, 1),
        ),
      );

      final reply = await engine.respondTo(
        'Set Study Biology deadline to February 30, 2027',
      );

      expect(reply, contains('could not understand the deadline'));
      expect(repository.tasks.single.deadline, isNull);
    });

    test('removes an existing task deadline', () async {
      await repository.addTask(
        Task(
          id: 'test-deadline-remove',
          title: 'Finish Assignment',
          deadline: DateTime(2026, 11, 1),
          createdAt: DateTime(2026, 1, 1),
        ),
      );

      final reply = await engine.respondTo('Remove Finish Assignment deadline');

      expect(reply, contains('Removed the deadline'));
      expect(repository.tasks.single.deadline, isNull);
    });

    test('changes task duration in minutes', () async {
      await repository.addTask(
        Task(
          id: 'test-duration-minutes',
          title: 'Study Physics',
          estimatedMinutes: 30,
          createdAt: DateTime(2026, 1, 1),
        ),
      );

      final reply = await engine.respondTo(
        'Change Study Physics duration to 60 minutes',
      );

      expect(reply, contains('60 minutes'));
      expect(repository.tasks.single.estimatedMinutes, 60);
    });

    test('converts a duration in hours to minutes', () async {
      await repository.addTask(
        Task(
          id: 'test-duration-hours',
          title: 'Revise Mathematics',
          estimatedMinutes: 30,
          createdAt: DateTime(2026, 1, 1),
        ),
      );

      final reply = await engine.respondTo(
        'Set Revise Mathematics duration to 2 hours',
      );

      expect(reply, contains('120 minutes'));
      expect(repository.tasks.single.estimatedMinutes, 120);
    });

    test('does not set a deadline when the task name is ambiguous', () async {
      await repository.addTask(
        Task(
          id: 'test-deadline-ambiguous-1',
          title: 'Study Physics Advanced',
          createdAt: DateTime(2026, 1, 1),
        ),
      );
      await repository.addTask(
        Task(
          id: 'test-deadline-ambiguous-2',
          title: 'Study Physics Theory',
          createdAt: DateTime(2026, 1, 2),
        ),
      );

      final reply = await engine.respondTo(
        'Set Study Physics deadline to tomorrow',
      );

      expect(reply, contains('identify one matching task'));
      expect(repository.tasks.every((task) => task.deadline == null), isTrue);
    });

    test('recognizes different next-task recommendation phrases', () async {
      await repository.addTask(
        Task(
          id: 'recommend-flex-1',
          title: 'Physics Revision',
          priority: TaskPriority.high,
          createdAt: DateTime(2026, 1, 1),
        ),
      );

      for (final phrase in [
        'What should I work on?',
        "What's my next task?",
        'Help me decide what to do',
        'Which task should I start?',
      ]) {
        final reply = await engine.respondTo(phrase);

        expect(reply, contains('Physics Revision'), reason: phrase);
      }
    });

    test(
      'recommends the highest-priority pending task as most urgent',
      () async {
        await repository.addTask(
          Task(
            id: 'urgent-test-low',
            title: 'Read Notes',
            priority: TaskPriority.low,
            createdAt: DateTime(2026, 1, 1),
          ),
        );

        await repository.addTask(
          Task(
            id: 'urgent-test-high',
            title: 'Finish Physics',
            priority: TaskPriority.high,
            createdAt: DateTime(2026, 1, 2),
          ),
        );

        await repository.addTask(
          Task(
            id: 'urgent-test-urgent',
            title: 'Submit Assignment',
            priority: TaskPriority.urgent,
            createdAt: DateTime(2026, 1, 3),
          ),
        );

        final reply = await engine.respondTo('What is my most urgent task?');

        expect(reply, contains('Submit Assignment'));
        expect(reply, contains('urgent priority'));
      },
    );

    test('does not recommend completed tasks as most urgent', () async {
      await repository.addTask(
        Task(
          id: 'urgent-test-completed',
          title: 'Completed Revision',
          priority: TaskPriority.urgent,
          status: TaskStatus.completed,
          createdAt: DateTime(2026, 1, 1),
        ),
      );

      await repository.addTask(
        Task(
          id: 'urgent-test-pending',
          title: 'Study Mathematics',
          priority: TaskPriority.high,
          createdAt: DateTime(2026, 1, 2),
        ),
      );

      final reply = await engine.respondTo('What is my most urgent task?');

      expect(reply, contains('Study Mathematics'));
      expect(reply, isNot(contains('Completed Revision')));
    });

    test('lists pending tasks with upcoming deadlines', () async {
      final now = DateTime.now();

      await repository.addTask(
        Task(
          id: 'deadline-test-soon',
          title: 'Submit Physics Assignment',
          priority: TaskPriority.high,
          deadline: now.add(const Duration(hours: 2)),
          createdAt: now,
        ),
      );

      await repository.addTask(
        Task(
          id: 'deadline-test-later',
          title: 'Revise ICT',
          priority: TaskPriority.medium,
          deadline: now.add(const Duration(days: 5)),
          createdAt: now,
        ),
      );

      final reply = await engine.respondTo('What deadlines are coming up?');

      expect(reply, contains('Submit Physics Assignment'));
      expect(reply, contains('Revise ICT'));
    });

    test('does not list completed tasks in upcoming deadlines', () async {
      final now = DateTime.now();

      await repository.addTask(
        Task(
          id: 'deadline-test-completed',
          title: 'Finished Mathematics',
          priority: TaskPriority.urgent,
          status: TaskStatus.completed,
          deadline: now.add(const Duration(hours: 1)),
          createdAt: now,
        ),
      );

      await repository.addTask(
        Task(
          id: 'deadline-test-pending',
          title: 'Study Physics',
          priority: TaskPriority.high,
          deadline: now.add(const Duration(hours: 3)),
          createdAt: now,
        ),
      );

      final reply = await engine.respondTo('What deadlines are coming up?');

      expect(reply, contains('Study Physics'));
      expect(reply, isNot(contains('Finished Mathematics')));
    });

    test('recommends a pending task that fits the available time', () async {
      final now = DateTime.now();

      await repository.addTask(
        Task(
          id: 'time-test-short',
          title: 'Review ICT Notes',
          estimatedMinutes: 20,
          priority: TaskPriority.medium,
          createdAt: now,
        ),
      );

      await repository.addTask(
        Task(
          id: 'time-test-long',
          title: 'Complete Physics Paper',
          estimatedMinutes: 90,
          priority: TaskPriority.high,
          createdAt: now,
        ),
      );

      final reply = await engine.respondTo('I have 30 minutes. What can I do?');

      expect(reply, contains('Review ICT Notes'));
      expect(reply, isNot(contains('Complete Physics Paper')));
    });

    test('does not recommend completed tasks for available time', () async {
      final now = DateTime.now();

      await repository.addTask(
        Task(
          id: 'time-test-completed',
          title: 'Finished ICT Revision',
          estimatedMinutes: 15,
          priority: TaskPriority.urgent,
          status: TaskStatus.completed,
          createdAt: now,
        ),
      );

      await repository.addTask(
        Task(
          id: 'time-test-pending',
          title: 'Practice Mathematics',
          estimatedMinutes: 25,
          priority: TaskPriority.medium,
          createdAt: now,
        ),
      );

      final reply = await engine.respondTo('I have 30 minutes. What can I do?');

      expect(reply, contains('Practice Mathematics'));
      expect(reply, isNot(contains('Finished ICT Revision')));
    });

    test(
      'understands half an hour for available-time recommendations',
      () async {
        final now = DateTime.now();

        await repository.addTask(
          Task(
            id: 'time-test-half-hour-fit',
            title: 'Review ICT Notes',
            estimatedMinutes: 25,
            priority: TaskPriority.medium,
            createdAt: now,
          ),
        );

        await repository.addTask(
          Task(
            id: 'time-test-half-hour-too-long',
            title: 'Complete Physics Paper',
            estimatedMinutes: 45,
            priority: TaskPriority.high,
            createdAt: now,
          ),
        );

        final reply = await engine.respondTo(
          'I have half an hour. What can I do?',
        );

        expect(reply, contains('Review ICT Notes'));
        expect(reply, isNot(contains('Complete Physics Paper')));
      },
    );

    test('understands an hour for available-time recommendations', () async {
      final now = DateTime.now();

      await repository.addTask(
        Task(
          id: 'time-test-hour-fit',
          title: 'Study Mathematics',
          estimatedMinutes: 50,
          priority: TaskPriority.medium,
          createdAt: now,
        ),
      );

      await repository.addTask(
        Task(
          id: 'time-test-hour-too-long',
          title: 'Complete Physics Paper',
          estimatedMinutes: 90,
          priority: TaskPriority.high,
          createdAt: now,
        ),
      );

      final reply = await engine.respondTo('I have an hour. What can I do?');

      expect(reply, contains('Study Mathematics'));
      expect(reply, isNot(contains('Complete Physics Paper')));
    });

    test('understands half an hour phrased as I have got', () async {
      final now = DateTime.now();

      await repository.addTask(
        Task(
          id: 'time-test-got-half-hour',
          title: 'Review ICT Notes',
          estimatedMinutes: 25,
          priority: TaskPriority.medium,
          createdAt: now,
        ),
      );

      final reply = await engine.respondTo(
        "I've got half an hour. What can I do?",
      );

      expect(reply, contains('Review ICT Notes'));
    });

    test('understands an hour to spare', () async {
      final now = DateTime.now();

      await repository.addTask(
        Task(
          id: 'time-test-hour-to-spare',
          title: 'Study Mathematics',
          estimatedMinutes: 50,
          priority: TaskPriority.medium,
          createdAt: now,
        ),
      );

      final reply = await engine.respondTo("I've got an hour to spare.");

      expect(reply, contains('Study Mathematics'));
      expect(reply, contains('60 minutes'));
    });

    test('understands minutes available phrasing', () async {
      final now = DateTime.now();

      await repository.addTask(
        Task(
          id: 'time-test-available-fit',
          title: 'Review ICT Notes',
          estimatedMinutes: 40,
          priority: TaskPriority.medium,
          createdAt: now,
        ),
      );

      await repository.addTask(
        Task(
          id: 'time-test-available-too-long',
          title: 'Complete Physics Paper',
          estimatedMinutes: 60,
          priority: TaskPriority.high,
          createdAt: now,
        ),
      );

      final reply = await engine.respondTo('I have 45 minutes available.');

      expect(reply, contains('Review ICT Notes'));
      expect(reply, isNot(contains('Complete Physics Paper')));
      expect(reply, contains('45 minutes'));
    });

    test('understands what can I finish in a time limit', () async {
      final now = DateTime.now();

      await repository.addTask(
        Task(
          id: 'time-test-finish-fit',
          title: 'Practice Mathematics',
          estimatedMinutes: 25,
          priority: TaskPriority.medium,
          createdAt: now,
        ),
      );

      await repository.addTask(
        Task(
          id: 'time-test-finish-too-long',
          title: 'Complete Physics Paper',
          estimatedMinutes: 90,
          priority: TaskPriority.high,
          createdAt: now,
        ),
      );

      final reply = await engine.respondTo('What can I finish in 30 minutes?');

      expect(reply, contains('Practice Mathematics'));
      expect(reply, isNot(contains('Complete Physics Paper')));
      expect(reply, contains('30 minutes'));
    });

    test('understands thirty minutes written as words', () async {
      final now = DateTime.now();

      await repository.addTask(
        Task(
          id: 'time-test-thirty-words',
          title: 'Review ICT Notes',
          estimatedMinutes: 25,
          priority: TaskPriority.medium,
          createdAt: now,
        ),
      );

      await repository.addTask(
        Task(
          id: 'time-test-thirty-words-too-long',
          title: 'Complete Physics Paper',
          estimatedMinutes: 45,
          priority: TaskPriority.high,
          createdAt: now,
        ),
      );

      final reply = await engine.respondTo('I have thirty minutes available.');

      expect(reply, contains('Review ICT Notes'));
      expect(reply, isNot(contains('Complete Physics Paper')));
      expect(reply, contains('30 minutes'));
    });

    test('understands fifteen minutes written as words', () async {
      final now = DateTime.now();

      await repository.addTask(
        Task(
          id: 'time-test-fifteen-words',
          title: 'Quick Vocabulary Review',
          estimatedMinutes: 10,
          priority: TaskPriority.medium,
          createdAt: now,
        ),
      );

      await repository.addTask(
        Task(
          id: 'time-test-fifteen-words-too-long',
          title: 'Study Mathematics',
          estimatedMinutes: 30,
          priority: TaskPriority.high,
          createdAt: now,
        ),
      );

      final reply = await engine.respondTo('I have fifteen minutes available.');

      expect(reply, contains('Quick Vocabulary Review'));
      expect(reply, isNot(contains('Study Mathematics')));
      expect(reply, contains('15 minutes'));
    });

    test('understands twenty-five minutes written as words', () async {
      final now = DateTime.now();

      await repository.addTask(
        Task(
          id: 'time-test-twenty-five',
          title: 'Quick ICT Review',
          estimatedMinutes: 20,
          priority: TaskPriority.medium,
          createdAt: now,
        ),
      );

      await repository.addTask(
        Task(
          id: 'time-test-twenty-five-too-long',
          title: 'Physics Revision',
          estimatedMinutes: 40,
          priority: TaskPriority.high,
          createdAt: now,
        ),
      );

      final reply = await engine.respondTo(
        'I have twenty-five minutes available.',
      );

      expect(reply, contains('Quick ICT Review'));
      expect(reply, isNot(contains('Physics Revision')));
      expect(reply, contains('25 minutes'));
    });

    test('understands forty-five minutes written as words', () async {
      final now = DateTime.now();

      await repository.addTask(
        Task(
          id: 'time-test-forty-five',
          title: 'Maths Practice',
          estimatedMinutes: 40,
          priority: TaskPriority.medium,
          createdAt: now,
        ),
      );

      await repository.addTask(
        Task(
          id: 'time-test-forty-five-too-long',
          title: 'Complete Physics Paper',
          estimatedMinutes: 60,
          priority: TaskPriority.high,
          createdAt: now,
        ),
      );

      final reply = await engine.respondTo(
        'I have forty-five minutes to spare.',
      );

      expect(reply, contains('Maths Practice'));
      expect(reply, isNot(contains('Complete Physics Paper')));
      expect(reply, contains('45 minutes'));
    });

    test('understands an hour and a half', () async {
      final now = DateTime.now();

      await repository.addTask(
        Task(
          id: 'time-test-hour-and-half',
          title: 'Complete ICT Assignment',
          estimatedMinutes: 80,
          priority: TaskPriority.medium,
          createdAt: now,
        ),
      );

      await repository.addTask(
        Task(
          id: 'time-test-hour-and-half-too-long',
          title: 'Full Physics Paper',
          estimatedMinutes: 100,
          priority: TaskPriority.high,
          createdAt: now,
        ),
      );

      final reply = await engine.respondTo(
        'I have an hour and a half available.',
      );

      expect(reply, contains('Complete ICT Assignment'));
      expect(reply, isNot(contains('Full Physics Paper')));
      expect(reply, contains('90 minutes'));
    });

    test('understands two hours available', () async {
      final now = DateTime.now();

      await repository.addTask(
        Task(
          id: 'time-test-two-hours',
          title: 'Study Physics',
          estimatedMinutes: 110,
          priority: TaskPriority.medium,
          createdAt: now,
        ),
      );

      final reply = await engine.respondTo('I have two hours available.');

      expect(reply, contains('Study Physics'));
      expect(reply, contains('120 minutes'));
    });

    test('understands an hour and twenty minutes', () async {
      final now = DateTime.now();

      await repository.addTask(
        Task(
          id: 'time-test-hour-twenty',
          title: 'Revise Mathematics',
          estimatedMinutes: 75,
          priority: TaskPriority.medium,
          createdAt: now,
        ),
      );

      await repository.addTask(
        Task(
          id: 'time-test-hour-twenty-too-long',
          title: 'Complete Full Paper',
          estimatedMinutes: 90,
          priority: TaskPriority.high,
          createdAt: now,
        ),
      );

      final reply = await engine.respondTo(
        'I have an hour and twenty minutes.',
      );

      expect(reply, contains('Revise Mathematics'));
      expect(reply, isNot(contains('Complete Full Paper')));
      expect(reply, contains('80 minutes'));
    });

    test('understands available time before class', () async {
      final now = DateTime.now();

      await repository.addTask(
        Task(
          id: 'time-test-before-class',
          title: 'Quick ICT Review',
          estimatedMinutes: 30,
          priority: TaskPriority.medium,
          createdAt: now,
        ),
      );

      await repository.addTask(
        Task(
          id: 'time-test-before-class-too-long',
          title: 'Complete Physics Paper',
          estimatedMinutes: 90,
          priority: TaskPriority.high,
          createdAt: now,
        ),
      );

      final reply = await engine.respondTo(
        "I've got 90 minutes before class. What can I do?",
      );

      expect(reply, contains('Quick ICT Review'));
      expect(reply, isNot(contains('Complete Physics Paper')));
      expect(reply, contains('90 minutes'));
    });

    test('understands a request for something quick to work on', () async {
      final now = DateTime.now();

      await repository.addTask(
        Task(
          id: 'time-test-quick-task',
          title: 'Quick Mathematics Review',
          estimatedMinutes: 15,
          priority: TaskPriority.medium,
          createdAt: now,
        ),
      );

      await repository.addTask(
        Task(
          id: 'time-test-quick-task-too-long',
          title: 'Complete Physics Paper',
          estimatedMinutes: 90,
          priority: TaskPriority.high,
          createdAt: now,
        ),
      );

      final reply = await engine.respondTo(
        'I need something quick to work on.',
      );

      expect(reply, contains('Quick Mathematics Review'));
      expect(reply, isNot(contains('Complete Physics Paper')));
    });

    test('understands natural requests to see outstanding tasks', () async {
      await repository.addTask(
        Task(
          id: 'natural-language-task',
          title: 'Review Physics',
          createdAt: DateTime.now(),
        ),
      );

      final response = await engine.respondTo("What's on my plate?");

      expect(response, contains('outstanding tasks'));
      expect(response, contains('Review Physics'));
    });

    test('understands informal requests to see unfinished tasks', () async {
      await repository.addTask(
        Task(
          id: 'unfinished-language-task',
          title: 'Finish ICT Assignment',
          createdAt: DateTime.now(),
        ),
      );

      final response = await engine.respondTo("What's left on my list?");

      expect(response, contains('Finish ICT Assignment'));
    });

    test('understands informal task completion requests', () async {
      await repository.addTask(
        Task(
          id: 'informal-completion-task',
          title: 'Study Physics',
          createdAt: DateTime.now(),
        ),
      );

      final response = await engine.respondTo('I finished Physics');

      expect(response, contains('Study Physics'));

      final task = repository.tasks.firstWhere(
        (task) => task.id == 'informal-completion-task',
      );

      expect(task.status, TaskStatus.completed);
    });

    test(
      'asks for clarification when informal completion is ambiguous',
      () async {
        await repository.addTask(
          Task(
            id: 'maths-study',
            title: 'Study Maths',
            createdAt: DateTime.now(),
          ),
        );

        await repository.addTask(
          Task(
            id: 'maths-assignment',
            title: 'Maths Assignment',
            createdAt: DateTime.now(),
          ),
        );

        final response = await engine.respondTo('I finished Maths');

        expect(response, contains('Study Maths'));
        expect(response, contains('Maths Assignment'));

        final studyTask = repository.tasks.firstWhere(
          (task) => task.id == 'maths-study',
        );
        final assignmentTask = repository.tasks.firstWhere(
          (task) => task.id == 'maths-assignment',
        );

        expect(studyTask.status, TaskStatus.pending);
        expect(assignmentTask.status, TaskStatus.pending);
      },
    );

    test('completes the selected task after clarification', () async {
      await repository.addTask(
        Task(
          id: 'maths-study',
          title: 'Study Maths',
          createdAt: DateTime.now(),
        ),
      );

      await repository.addTask(
        Task(
          id: 'maths-assignment',
          title: 'Maths Assignment',
          createdAt: DateTime.now(),
        ),
      );

      final firstResponse = await engine.respondTo('I finished Maths');

      expect(firstResponse, contains('Study Maths'));
      expect(firstResponse, contains('Maths Assignment'));

      final secondResponse = await engine.respondTo('The assignment');

      expect(secondResponse, contains('Maths Assignment'));
      expect(secondResponse, contains('marked as completed'));

      final studyTask = repository.tasks.firstWhere(
        (task) => task.id == 'maths-study',
      );
      final assignmentTask = repository.tasks.firstWhere(
        (task) => task.id == 'maths-assignment',
      );

      expect(studyTask.status, TaskStatus.pending);
      expect(assignmentTask.status, TaskStatus.completed);
    });

    test('completes the second task when selected by number', () async {
      await repository.addTask(
        Task(
          id: 'maths-study',
          title: 'Study Maths',
          createdAt: DateTime.now(),
        ),
      );

      await repository.addTask(
        Task(
          id: 'maths-assignment',
          title: 'Maths Assignment',
          createdAt: DateTime.now(),
        ),
      );

      final firstResponse = await engine.respondTo('I finished Maths');

      expect(firstResponse, contains('Study Maths'));
      expect(firstResponse, contains('Maths Assignment'));

      final secondResponse = await engine.respondTo('the second one');

      expect(secondResponse, contains('Maths Assignment'));
      expect(secondResponse, contains('marked as completed'));

      final studyTask = repository.tasks.firstWhere(
        (task) => task.id == 'maths-study',
      );
      final assignmentTask = repository.tasks.firstWhere(
        (task) => task.id == 'maths-assignment',
      );

      expect(studyTask.status, TaskStatus.pending);
      expect(assignmentTask.status, TaskStatus.completed);
    });

    test(
      'cancels task completion clarification without changing tasks',
      () async {
        await repository.addTask(
          Task(
            id: 'maths-study',
            title: 'Study Maths',
            createdAt: DateTime.now(),
          ),
        );

        await repository.addTask(
          Task(
            id: 'maths-assignment',
            title: 'Maths Assignment',
            createdAt: DateTime.now(),
          ),
        );

        final firstResponse = await engine.respondTo('I finished Maths');

        expect(firstResponse, contains('Study Maths'));
        expect(firstResponse, contains('Maths Assignment'));

        final cancelResponse = await engine.respondTo('never mind');

        expect(cancelResponse.toLowerCase(), contains('cancel'));

        final studyTask = repository.tasks.firstWhere(
          (task) => task.id == 'maths-study',
        );
        final assignmentTask = repository.tasks.firstWhere(
          (task) => task.id == 'maths-assignment',
        );

        expect(studyTask.status, TaskStatus.pending);
        expect(assignmentTask.status, TaskStatus.pending);
      },
    );

    test('handles a new command while task clarification is pending', () async {
      await repository.addTask(
        Task(
          id: 'maths-study',
          title: 'Study Maths',
          createdAt: DateTime.now(),
        ),
      );

      await repository.addTask(
        Task(
          id: 'maths-assignment',
          title: 'Maths Assignment',
          createdAt: DateTime.now(),
        ),
      );

      await engine.respondTo('I finished Maths');

      final response = await engine.respondTo('Show my pending tasks');

      expect(response, contains('Study Maths'));
      expect(response, contains('Maths Assignment'));
      expect(response.toLowerCase(), contains('pending'));

      final studyTask = repository.tasks.firstWhere(
        (task) => task.id == 'maths-study',
      );
      final assignmentTask = repository.tasks.firstWhere(
        (task) => task.id == 'maths-assignment',
      );

      expect(studyTask.status, TaskStatus.pending);
      expect(assignmentTask.status, TaskStatus.pending);
    });

    test('starts the selected task after clarification', () async {
      await repository.addTask(
        Task(
          id: 'start-physics',
          title: 'Study Physics',
          createdAt: DateTime(2026, 1, 1),
        ),
      );

      await repository.addTask(
        Task(
          id: 'start-chemistry',
          title: 'Study Chemistry',
          createdAt: DateTime(2026, 1, 2),
        ),
      );

      final firstResponse = await engine.respondTo('Start Study');

      expect(firstResponse, contains('Study Physics'));
      expect(firstResponse, contains('Study Chemistry'));

      final secondResponse = await engine.respondTo('Physics');

      expect(secondResponse, contains('Started'));
      expect(secondResponse, contains('Study Physics'));

      final physicsTask = repository.tasks.firstWhere(
        (task) => task.id == 'start-physics',
      );
      final chemistryTask = repository.tasks.firstWhere(
        (task) => task.id == 'start-chemistry',
      );

      expect(physicsTask.status, TaskStatus.inProgress);
      expect(chemistryTask.status, TaskStatus.pending);
    });

    test(
      'handles a new command while start clarification is pending',
      () async {
        await repository.addTask(
          Task(
            id: 'start-physics',
            title: 'Study Physics',
            createdAt: DateTime(2026, 1, 1),
          ),
        );

        await repository.addTask(
          Task(
            id: 'start-chemistry',
            title: 'Study Chemistry',
            createdAt: DateTime(2026, 1, 2),
          ),
        );

        final clarification = await engine.respondTo('Start Study');

        expect(clarification, contains('Study Physics'));
        expect(clarification, contains('Study Chemistry'));

        final response = await engine.respondTo('Show my pending tasks');

        expect(response, contains('Study Physics'));
        expect(response, contains('Study Chemistry'));
        expect(response.toLowerCase(), contains('pending'));

        final physicsTask = repository.tasks.firstWhere(
          (task) => task.id == 'start-physics',
        );
        final chemistryTask = repository.tasks.firstWhere(
          (task) => task.id == 'start-chemistry',
        );

        expect(physicsTask.status, TaskStatus.pending);
        expect(chemistryTask.status, TaskStatus.pending);
      },
    );

    test(
      'handles a start command while completion clarification is pending',
      () async {
        await repository.addTask(
          Task(
            id: 'maths-study',
            title: 'Study Maths',
            createdAt: DateTime(2026, 1, 1),
          ),
        );

        await repository.addTask(
          Task(
            id: 'maths-assignment',
            title: 'Maths Assignment',
            createdAt: DateTime(2026, 1, 2),
          ),
        );

        await repository.addTask(
          Task(
            id: 'physics-study',
            title: 'Study Physics',
            createdAt: DateTime(2026, 1, 3),
          ),
        );

        final clarification = await engine.respondTo('I finished Maths');

        expect(clarification, contains('Study Maths'));
        expect(clarification, contains('Maths Assignment'));

        final response = await engine.respondTo('Start Study Physics');

        expect(response, contains('Started'));
        expect(response, contains('Study Physics'));

        final mathsTask = repository.tasks.firstWhere(
          (task) => task.id == 'maths-study',
        );
        final assignmentTask = repository.tasks.firstWhere(
          (task) => task.id == 'maths-assignment',
        );
        final physicsTask = repository.tasks.firstWhere(
          (task) => task.id == 'physics-study',
        );

        expect(mathsTask.status, TaskStatus.pending);
        expect(assignmentTask.status, TaskStatus.pending);
        expect(physicsTask.status, TaskStatus.inProgress);
      },
    );

    test(
      'clears completion clarification after starting another task',
      () async {
        await repository.addTask(
          Task(
            id: 'maths-study',
            title: 'Study Maths',
            createdAt: DateTime(2026, 1, 1),
          ),
        );
        await repository.addTask(
          Task(
            id: 'maths-assignment',
            title: 'Maths Assignment',
            createdAt: DateTime(2026, 1, 2),
          ),
        );
        await repository.addTask(
          Task(
            id: 'physics-study',
            title: 'Study Physics',
            createdAt: DateTime(2026, 1, 3),
          ),
        );

        await engine.respondTo('I finished Maths');

        await engine.respondTo('Start Study Physics');

        final response = await engine.respondTo('The assignment');

        final mathsAssignment = repository.tasks.firstWhere(
          (task) => task.id == 'maths-assignment',
        );
        final physicsTask = repository.tasks.firstWhere(
          (task) => task.id == 'physics-study',
        );

        expect(mathsAssignment.status, TaskStatus.pending);
        expect(physicsTask.status, TaskStatus.inProgress);
        expect(response, isNotEmpty);
      },
    );

    test('handles completion while start clarification is pending', () async {
      await repository.addTask(
        Task(
          id: 'maths-study',
          title: 'Study Maths',
          createdAt: DateTime(2026, 1, 1),
        ),
      );
      await repository.addTask(
        Task(
          id: 'maths-assignment',
          title: 'Maths Assignment',
          createdAt: DateTime(2026, 1, 2),
        ),
      );
      await repository.addTask(
        Task(
          id: 'physics-study',
          title: 'Study Physics',
          createdAt: DateTime(2026, 1, 3),
        ),
      );

      final clarification = await engine.respondTo('Start Maths');

      expect(clarification, contains('Study Maths'));
      expect(clarification, contains('Maths Assignment'));

      final response = await engine.respondTo('Complete Study Maths');

      expect(response, contains('completed'));

      final mathsTask = repository.tasks.firstWhere(
        (task) => task.id == 'maths-study',
      );
      final assignmentTask = repository.tasks.firstWhere(
        (task) => task.id == 'maths-assignment',
      );
      final physicsTask = repository.tasks.firstWhere(
        (task) => task.id == 'physics-study',
      );

      expect(mathsTask.status, TaskStatus.completed);
      expect(assignmentTask.status, TaskStatus.pending);
      expect(physicsTask.status, TaskStatus.pending);
    });

    test('handles a new start command during start clarification', () async {
      await repository.addTask(
        Task(
          id: 'maths-study',
          title: 'Study Maths',
          createdAt: DateTime(2026, 1, 1),
        ),
      );
      await repository.addTask(
        Task(
          id: 'maths-assignment',
          title: 'Maths Assignment',
          createdAt: DateTime(2026, 1, 2),
        ),
      );
      await repository.addTask(
        Task(
          id: 'physics-study',
          title: 'Study Physics',
          createdAt: DateTime(2026, 1, 3),
        ),
      );

      final clarification = await engine.respondTo('Start Maths');

      expect(clarification, contains('Study Maths'));
      expect(clarification, contains('Maths Assignment'));

      final response = await engine.respondTo('Start Study Physics');

      expect(response, contains('Started'));
      expect(response, contains('Study Physics'));

      final mathsTask = repository.tasks.firstWhere(
        (task) => task.id == 'maths-study',
      );
      final assignmentTask = repository.tasks.firstWhere(
        (task) => task.id == 'maths-assignment',
      );
      final physicsTask = repository.tasks.firstWhere(
        (task) => task.id == 'physics-study',
      );

      expect(mathsTask.status, TaskStatus.pending);
      expect(assignmentTask.status, TaskStatus.pending);
      expect(physicsTask.status, TaskStatus.inProgress);
    });

    test(
      'handles a new completion command during completion clarification',
      () async {
        await repository.addTask(
          Task(
            id: 'maths-study',
            title: 'Study Maths',
            createdAt: DateTime(2026, 1, 1),
          ),
        );
        await repository.addTask(
          Task(
            id: 'maths-assignment',
            title: 'Maths Assignment',
            createdAt: DateTime(2026, 1, 2),
          ),
        );
        await repository.addTask(
          Task(
            id: 'physics-study',
            title: 'Study Physics',
            createdAt: DateTime(2026, 1, 3),
          ),
        );

        final clarification = await engine.respondTo('I finished Maths');

        expect(clarification, contains('Study Maths'));
        expect(clarification, contains('Maths Assignment'));

        final response = await engine.respondTo('I finished Physics');

        expect(response.toLowerCase(), contains('completed'));

        final mathsTask = repository.tasks.firstWhere(
          (task) => task.id == 'maths-study',
        );
        final assignmentTask = repository.tasks.firstWhere(
          (task) => task.id == 'maths-assignment',
        );
        final physicsTask = repository.tasks.firstWhere(
          (task) => task.id == 'physics-study',
        );

        expect(mathsTask.status, TaskStatus.pending);
        expect(assignmentTask.status, TaskStatus.pending);
        expect(physicsTask.status, TaskStatus.completed);
      },
    );

    test('gives a helpful response to an unrecognized message', () async {
      final response = await engine.respondTo(
        'Tell me a joke about a purple elephant',
      );

      expect(response, isNotEmpty);
      expect(response.toLowerCase(), contains('local command engine'));
      expect(response.toLowerCase(), contains('help'));
    });

    test('creates a task from a natural language request', () async {
      final reply = await engine.respondTo('I need to study Physics');

      expect(reply, contains('Task created and saved'));
      expect(repository.tasks, hasLength(1));
      expect(repository.tasks.single.title, 'Study Physics');
      expect(repository.tasks.single.status, TaskStatus.pending);
    });
    test('does not create a task when asking to show pending tasks', () async {
      final reply = await engine.respondTo('I need to show my pending tasks');

      expect(reply, isNot(contains('Task created and saved')));
      expect(repository.tasks, isEmpty);
    });
    test('creates a task from an I have to request', () async {
      final reply = await engine.respondTo(
        'I have to finish my ICT assignment',
      );

      expect(reply, contains('Task created and saved'));
      expect(repository.tasks, hasLength(1));
      expect(repository.tasks.single.title, 'Finish my ICT assignment');
    });
    test('creates a task from an I want to request', () async {
      final reply = await engine.respondTo('I want to practise Combined Maths');

      expect(reply, contains('Task created and saved'));
      expect(repository.tasks, hasLength(1));
      expect(repository.tasks.single.title, 'Practise Combined Maths');
    });
    test('does not create a task from an unrelated question', () async {
      final reply = await engine.respondTo(
        'Why is my Physics assignment difficult?',
      );

      expect(reply, isNot(contains('Task created and saved')));
      expect(repository.tasks, isEmpty);
    });
    test('creates a task with a requested duration', () async {
      final reply = await engine.respondTo(
        'Create a task called Study Physics for 2 hours',
      );

      expect(reply, contains('Task created and saved'));
      expect(repository.tasks, hasLength(1));
      expect(repository.tasks.single.title, 'Study Physics');
      expect(repository.tasks.single.estimatedMinutes, 120);
    });
    test('creates a task with a requested duration in minutes', () async {
      final reply = await engine.respondTo(
        'Create a task called Read Physics for 45 minutes',
      );

      expect(reply, contains('Task created and saved'));
      expect(repository.tasks.single.title, 'Read Physics');
      expect(repository.tasks.single.estimatedMinutes, 45);
    });
    test('converts an abbreviated hour duration to minutes', () async {
      final reply = await engine.respondTo(
        'Create a task called Study ICT for 2 hrs',
      );

      expect(reply, contains('Task created and saved'));
      expect(repository.tasks.single.title, 'Study ICT');
      expect(repository.tasks.single.estimatedMinutes, 120);
    });
    test('creates a task with a deadline tomorrow', () async {
      final reply = await engine.respondTo(
        'Create a task called Finish ICT assignment tomorrow',
      );

      expect(reply, contains('Task created and saved'));
      expect(repository.tasks, hasLength(1));
      expect(repository.tasks.single.title, 'Finish ICT assignment');

      final deadline = repository.tasks.single.deadline;
      expect(deadline, isNotNull);

      final tomorrow = DateTime.now().add(const Duration(days: 1));
      expect(deadline!.year, tomorrow.year);
      expect(deadline.month, tomorrow.month);
      expect(deadline.day, tomorrow.day);
    });

    test('creates a task with both duration and deadline', () async {
      final reply = await engine.respondTo(
        'Create a task called Study Physics for 2 hours tomorrow',
      );

      expect(reply, contains('Task created and saved'));
      expect(repository.tasks, hasLength(1));

      final task = repository.tasks.single;
      expect(task.title, 'Study Physics');
      expect(task.estimatedMinutes, 120);
      expect(task.deadline, isNotNull);

      final tomorrow = DateTime.now().add(const Duration(days: 1));
      expect(task.deadline!.year, tomorrow.year);
      expect(task.deadline!.month, tomorrow.month);
      expect(task.deadline!.day, tomorrow.day);
    });

    test('creates a task when deadline comes before duration', () async {
      final reply = await engine.respondTo(
        'Create a task called Study Physics tomorrow for 2 hours',
      );

      expect(reply, contains('Task created and saved'));
      expect(repository.tasks, hasLength(1));

      final task = repository.tasks.single;
      expect(task.title, 'Study Physics');
      expect(task.estimatedMinutes, 120);
      expect(task.deadline, isNotNull);

      final tomorrow = DateTime.now().add(const Duration(days: 1));
      expect(task.deadline!.year, tomorrow.year);
      expect(task.deadline!.month, tomorrow.month);
      expect(task.deadline!.day, tomorrow.day);
    });

    test('creates a task with a specific calendar date', () async {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);

      var expectedDeadline = DateTime(today.year, 10, 30);

      if (expectedDeadline.isBefore(today)) {
        expectedDeadline = DateTime(today.year + 1, 10, 30);
      }

      final response = await engine.respondTo(
        'Create a task called Finish ICT assignment on October 30',
      );

      expect(
        repository.tasks.any(
          (task) =>
              task.title == 'Finish ICT assignment' &&
              task.deadline == expectedDeadline,
        ),
        isTrue,
        reason:
            'The task should have the correct title and October 30 deadline.',
      );

      expect(response, contains('Task created and saved'));
    });

    test('creates a task with a weekday deadline', () async {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);

      // Find the next Friday, including today if today is Friday.
      final daysUntilFriday = (DateTime.friday - today.weekday + 7) % 7;
      final expectedDeadline = today.add(
        Duration(days: daysUntilFriday == 0 ? 7 : daysUntilFriday),
      );

      final response = await engine.respondTo(
        'Create a task called Study Physics by Friday',
      );

      expect(
        repository.tasks.any(
          (task) =>
              task.title == 'Study Physics' &&
              task.deadline == expectedDeadline,
        ),
        isTrue,
        reason:
            'The task should have the correct title and next Friday deadline.',
      );

      expect(response, contains('Task created and saved'));
    });

    test('creates a task with a deadline time', () async {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);

      var daysUntilFriday = (DateTime.friday - today.weekday + 7) % 7;

      if (daysUntilFriday == 0) {
        daysUntilFriday = 7;
      }

      final expectedDate = today.add(Duration(days: daysUntilFriday));
      final expectedDeadline = DateTime(
        expectedDate.year,
        expectedDate.month,
        expectedDate.day,
        17,
      );

      final response = await engine.respondTo(
        'Create a task called Finish ICT by Friday at 5 PM',
      );

      final createdTask = repository.tasks.where(
        (task) => task.title == 'Finish ICT',
      );

      expect(createdTask, hasLength(1));
      expect(createdTask.first.deadline, expectedDeadline);
      expect(response, contains('Task created and saved'));
    });

    test('creates a task with a deadline tomorrow at 8 AM', () async {
      final now = DateTime.now();
      final expectedDeadline = DateTime(now.year, now.month, now.day + 1, 8);

      final response = await engine.respondTo(
        'Create a task called Physics revision tomorrow at 8 AM',
      );

      final createdTask = repository.tasks.where(
        (task) => task.title == 'Physics revision',
      );

      expect(createdTask, hasLength(1));
      expect(createdTask.first.deadline, expectedDeadline);
      expect(response, contains('Task created and saved'));
    });

    test('creates a task with a 24-hour deadline time', () async {
      final now = DateTime.now();
      final expectedDeadline = DateTime(
        now.year,
        now.month,
        now.day + 1,
        14,
        30,
      );

      final response = await engine.respondTo(
        'Create a task called Study Physics tomorrow at 14:30',
      );

      final createdTask = repository.tasks.where(
        (task) => task.title == 'Study Physics',
      );

      expect(createdTask, hasLength(1));
      expect(createdTask.first.deadline, expectedDeadline);
      expect(response, contains('Task created and saved'));
    });

    test('creates a task with an evening deadline', () async {
      final now = DateTime.now();
      final expectedDeadline = DateTime(now.year, now.month, now.day + 1, 18);

      final response = await engine.respondTo(
        'Create a task called Maths practice tomorrow evening',
      );

      final createdTask = repository.tasks.where(
        (task) => task.title == 'Maths practice',
      );

      expect(createdTask, hasLength(1));
      expect(createdTask.first.deadline, expectedDeadline);
      expect(response, contains('Task created and saved'));
    });
    test('creates a task with urgent priority', () async {
      final reply = await engine.respondTo(
        'Create a task called Fix assignment urgent',
      );

      expect(reply, contains('Task created and saved'));
      expect(repository.tasks, hasLength(1));
      expect(repository.tasks.single.title, 'Fix assignment');
      expect(repository.tasks.single.priority, TaskPriority.urgent);
    });

    test('creates a task with high priority', () async {
      final reply = await engine.respondTo(
        'Create a task called Physics revision high priority',
      );

      expect(reply, contains('Task created and saved'));
      expect(repository.tasks, hasLength(1));
      expect(repository.tasks.single.title, 'Physics revision');
      expect(repository.tasks.single.priority, TaskPriority.high);
    });

    test('creates a task with low priority', () async {
      final reply = await engine.respondTo(
        'Create a task called Maths practice priority: low',
      );

      expect(reply, contains('Task created and saved'));
      expect(repository.tasks, hasLength(1));
      expect(repository.tasks.single.title, 'Maths practice');
      expect(repository.tasks.single.priority, TaskPriority.low);
    });

    test('defaults new tasks to medium priority', () async {
      final reply = await engine.respondTo('Create a task called Study ICT');

      expect(reply, contains('Task created and saved'));
      expect(repository.tasks, hasLength(1));
      expect(repository.tasks.single.title, 'Study ICT');
      expect(repository.tasks.single.priority, TaskPriority.medium);
    });
    test('supports making a task urgent without saying priority', () async {
      await repository.addTask(
        Task(
          id: 'priority-urgent-plain',
          title: 'Physics Revision',
          createdAt: DateTime(2026, 1, 1),
        ),
      );

      final reply = await engine.respondTo('Make my Physics revision urgent');

      expect(reply, contains('urgent priority'));
      expect(
        repository.tasks
            .firstWhere((task) => task.id == 'priority-urgent-plain')
            .priority,
        TaskPriority.urgent,
      );
    });

    test('supports setting a task to high priority with my phrasing', () async {
      await repository.addTask(
        Task(
          id: 'priority-high-my',
          title: 'ICT Assignment',
          createdAt: DateTime(2026, 1, 1),
        ),
      );

      final reply = await engine.respondTo(
        'Set my ICT assignment to high priority',
      );

      expect(reply, contains('high priority'));
      expect(
        repository.tasks
            .firstWhere((task) => task.id == 'priority-high-my')
            .priority,
        TaskPriority.high,
      );
    });

    test('lists tasks with urgent priority', () async {
      await repository.addTask(
        Task(
          id: 'priority-list-urgent',
          title: 'Finish Physics',
          priority: TaskPriority.urgent,
          createdAt: DateTime(2026, 1, 1),
        ),
      );

      await repository.addTask(
        Task(
          id: 'priority-list-medium',
          title: 'Read ICT',
          priority: TaskPriority.medium,
          createdAt: DateTime(2026, 1, 1),
        ),
      );

      final reply = await engine.respondTo('Which of my tasks are urgent?');

      expect(reply, contains('Finish Physics'));
      expect(reply, isNot(contains('Read ICT')));
    });

    group('advanced task filtering', () {
      test('lists only high-priority pending tasks', () async {
        await engine.respondTo(
          'Create a task called Physics revision high priority',
        );
        await engine.respondTo(
          'Create a task called ICT assignment high priority',
        );

        await engine.respondTo('Mark Physics revision as completed');

        final response = await engine.respondTo(
          'Show my high-priority pending tasks',
        );

        expect(response, contains('ICT assignment'));
        expect(response, isNot(contains('Physics revision')));
      });

      test('lists urgent tasks that are not completed', () async {
        await engine.respondTo('Create a task called Finish assignment urgent');
        await engine.respondTo('Create a task called Complete project urgent');

        await engine.respondTo('Mark Finish assignment as completed');

        final response = await engine.respondTo(
          'Show my urgent tasks that are not completed',
        );

        expect(response, contains('Complete project'));
        expect(response, isNot(contains('Finish assignment')));
      });

      test('recommends the urgent task over a low-priority task', () async {
        await engine.respondTo(
          'Create a task called Organize my desk low priority',
        );

        await engine.respondTo(
          'Create a task called Finish Physics assignment urgent',
        );

        final response = await engine.respondTo('What should I work on next?');

        expect(response, contains('Finish Physics assignment'));
      });
      test(
        'considers overdue deadlines when recommending the next task',
        () async {
          final now = DateTime.now();

          await repository.addTask(
            Task(
              id: 'overdue-high',
              title: 'Submit overdue Physics assignment',
              priority: TaskPriority.high,
              status: TaskStatus.pending,
              deadline: now.subtract(const Duration(days: 1)),
              estimatedMinutes: 30,
              createdAt: now.subtract(const Duration(days: 2)),
            ),
          );

          await repository.addTask(
            Task(
              id: 'urgent-no-deadline',
              title: 'Organize study desk',
              priority: TaskPriority.urgent,
              status: TaskStatus.pending,
              estimatedMinutes: 20,
              createdAt: now,
            ),
          );

          final response = await engine.respondTo(
            'What should I work on next?',
          );

          expect(response, contains('Submit overdue Physics assignment'));
        },
      );
      test('does not recommend completed overdue tasks', () async {
        final now = DateTime.now();

        await repository.addTask(
          Task(
            id: 'completed-overdue',
            title: 'Completed Physics assignment',
            priority: TaskPriority.high,
            status: TaskStatus.completed,
            deadline: now.subtract(const Duration(days: 1)),
            estimatedMinutes: 30,
            createdAt: now.subtract(const Duration(days: 2)),
          ),
        );

        await repository.addTask(
          Task(
            id: 'pending-task',
            title: 'Study Mathematics',
            priority: TaskPriority.medium,
            status: TaskStatus.pending,
            estimatedMinutes: 40,
            createdAt: now,
          ),
        );

        final response = await engine.respondTo('What should I work on next?');

        expect(response, contains('Study Mathematics'));
        expect(response, isNot(contains('Completed Physics assignment')));
      });
      test('explains when the recommended task is overdue', () async {
        final now = DateTime.now();

        await repository.addTask(
          Task(
            id: 'overdue-task',
            title: 'Submit Physics assignment',
            priority: TaskPriority.high,
            status: TaskStatus.pending,
            deadline: now.subtract(const Duration(days: 1)),
            estimatedMinutes: 30,
            createdAt: now.subtract(const Duration(days: 2)),
          ),
        );

        final response = await engine.respondTo('What should I work on next?');

        expect(response, contains('Submit Physics assignment'));
        expect(response.toLowerCase(), contains('overdue'));
      });
    });
  });
}
