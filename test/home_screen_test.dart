import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'package:vortex_ai/core/services/task_repository.dart';
import 'package:vortex_ai/features/home/home_screen.dart';
import 'package:vortex_ai/models/task.dart';

void main() {
  late Directory hiveDirectory;

  final repository = TaskRepository.instance;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();

    hiveDirectory = await Directory.systemTemp.createTemp(
      'vortex_home_screen_tests_',
    );

    Hive.init(hiveDirectory.path);
    await Hive.openBox('tasks');
    await repository.init();
  });

  tearDownAll(() async {});

  Task createTestTask({
    String id = 'home_task_1',
    String title = 'Physics Revision',
    TaskPriority priority = TaskPriority.medium,
    TaskStatus status = TaskStatus.pending,
    String category = 'Study',
    int estimatedMinutes = 45,
    DateTime? deadline,
  }) {
    return Task(
      id: id,
      title: title,
      priority: priority,
      status: status,
      category: category,
      estimatedMinutes: estimatedMinutes,
      deadline: deadline,
      createdAt: DateTime(2026, 11, 20),
    );
  }

  Future<void> runRepositoryOperation(
    WidgetTester tester,
    Future<void> Function() operation,
  ) async {
    await tester.runAsync(operation);
  }

  Future<void> flushTasksBox(WidgetTester tester) async {
    await tester.runAsync(() async {
      await Hive.box('tasks').flush();
    });
  }

  Future<void> clearRepository(WidgetTester tester) async {
    final tasks = repository.tasks.toList();
    debugPrint('DIAG 1: ${tasks.length} tasks to remove');

    for (final task in tasks) {
      debugPrint('DIAG 2: removing ${task.id}');

      await runRepositoryOperation(
        tester,
        () => repository.removeTask(task.id),
      );

      debugPrint('DIAG 3: removed ${task.id}');
    }

    debugPrint('DIAG 4: cleanup finished');
  }

  Future<void> addTasks(WidgetTester tester, List<Task> tasks) async {
    for (final task in tasks) {
      await runRepositoryOperation(tester, () => repository.addTask(task));
    }
  }

  Future<void> pumpHomeScreen(WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await tester.pumpAndSettle();
  }

  Future<void> selectFilter(WidgetTester tester, String filter) async {
    final chip = find.byKey(ValueKey('task-filter-$filter'));

    await tester.ensureVisible(chip);
    await tester.pumpAndSettle();
    await tester.tap(chip);
    await tester.pumpAndSettle();
  }

  Finder findTaskCard(String title) {
    return find.ancestor(of: find.text(title), matching: find.byType(Card));
  }

  group('HomeScreen', () {
    // ------------------------------------------------------------
    // Empty state
    // ------------------------------------------------------------

    testWidgets('displays the empty state when there are no tasks', (
      tester,
    ) async {
      await clearRepository(tester);
      await pumpHomeScreen(tester);

      expect(find.text('Vortex AI'), findsOneWidget);
      expect(find.text('Your Overview'), findsOneWidget);
      expect(find.text('Your Tasks'), findsOneWidget);
      expect(find.text('No tasks yet'), findsOneWidget);
      expect(find.text('Create your first task'), findsOneWidget);

      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.text('You’re all caught up!'), findsOneWidget);
      expect(find.text('0%'), findsOneWidget);
    });

    // ------------------------------------------------------------
    // Overview
    // ------------------------------------------------------------

    testWidgets('displays correct overview counts and progress', (
      tester,
    ) async {
      await clearRepository(tester);

      await addTasks(tester, [
        createTestTask(
          id: 'overview_1',
          title: 'Pending Task',
          status: TaskStatus.pending,
        ),
        createTestTask(
          id: 'overview_2',
          title: 'Active Task',
          status: TaskStatus.inProgress,
        ),
        createTestTask(
          id: 'overview_3',
          title: 'Completed Task',
          status: TaskStatus.completed,
        ),
        createTestTask(
          id: 'overview_4',
          title: 'Missed Task',
          status: TaskStatus.missed,
        ),
      ]);

      await pumpHomeScreen(tester);

      expect(find.text('Total'), findsOneWidget);
      expect(find.text('Completed'), findsWidgets);
      expect(find.text('Active'), findsOneWidget);

      expect(find.text('1 of 4 tasks completed'), findsOneWidget);
      expect(find.text('25%'), findsOneWidget);
      expect(find.text('1 missed task'), findsOneWidget);

      expect(find.byType(FloatingActionButton), findsOneWidget);
    });

    testWidgets('updates dashboard when a task is added', (tester) async {
      await clearRepository(tester);
      await pumpHomeScreen(tester);

      expect(find.text('No tasks yet'), findsOneWidget);

      await runRepositoryOperation(
        tester,
        () => repository.addTask(
          createTestTask(id: 'live_home_1', title: 'Mathematics Practice'),
        ),
      );

      await tester.pumpAndSettle();

      expect(findTaskCard('Mathematics Practice'), findsOneWidget);
      expect(find.text('No tasks yet'), findsNothing);
      expect(find.text('0 of 1 tasks completed'), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsOneWidget);
    });

    // ------------------------------------------------------------
    // Task filters
    // ------------------------------------------------------------

    testWidgets('displays the correct task filter counts', (tester) async {
      await clearRepository(tester);

      await addTasks(tester, [
        createTestTask(id: 'counts_1', status: TaskStatus.pending),
        createTestTask(
          id: 'counts_2',
          title: 'Active Task',
          status: TaskStatus.inProgress,
        ),
        createTestTask(
          id: 'counts_3',
          title: 'Completed Task',
          status: TaskStatus.completed,
        ),
        createTestTask(
          id: 'counts_4',
          title: 'Missed Task',
          status: TaskStatus.missed,
        ),
      ]);

      await pumpHomeScreen(tester);

      expect(find.text('All (4)'), findsOneWidget);
      expect(find.text('Active (2)'), findsOneWidget);
      expect(find.text('Completed (1)'), findsOneWidget);
      expect(find.text('Missed (1)'), findsOneWidget);
    });

    testWidgets('filters tasks by active status', (tester) async {
      await clearRepository(tester);

      await addTasks(tester, [
        createTestTask(
          id: 'active_1',
          title: 'Pending Assignment',
          status: TaskStatus.pending,
        ),
        createTestTask(
          id: 'active_2',
          title: 'Running Assignment',
          status: TaskStatus.inProgress,
        ),
        createTestTask(
          id: 'active_3',
          title: 'Finished Assignment',
          status: TaskStatus.completed,
        ),
      ]);

      await pumpHomeScreen(tester);
      await selectFilter(tester, 'active');

      expect(findTaskCard('Pending Assignment'), findsOneWidget);
      expect(findTaskCard('Running Assignment'), findsOneWidget);
      expect(findTaskCard('Finished Assignment'), findsNothing);
    });

    testWidgets('filters tasks by completed status', (tester) async {
      await clearRepository(tester);

      await addTasks(tester, [
        createTestTask(
          id: 'completed_1',
          title: 'Pending Assignment',
          status: TaskStatus.pending,
        ),
        createTestTask(
          id: 'completed_2',
          title: 'Finished Assignment',
          status: TaskStatus.completed,
        ),
      ]);

      await pumpHomeScreen(tester);
      await selectFilter(tester, 'completed');

      expect(findTaskCard('Finished Assignment'), findsOneWidget);
      expect(findTaskCard('Pending Assignment'), findsNothing);
    });

    testWidgets('filters tasks by missed status', (tester) async {
      await clearRepository(tester);

      await addTasks(tester, [
        createTestTask(
          id: 'missed_1',
          title: 'Pending Assignment',
          status: TaskStatus.pending,
        ),
        createTestTask(
          id: 'missed_2',
          title: 'Missed Assignment',
          status: TaskStatus.missed,
        ),
      ]);

      await pumpHomeScreen(tester);
      await selectFilter(tester, 'missed');

      expect(findTaskCard('Missed Assignment'), findsOneWidget);
      expect(findTaskCard('Pending Assignment'), findsNothing);
    });

    testWidgets('shows filtered empty state and restores all tasks', (
      tester,
    ) async {
      await clearRepository(tester);

      await addTasks(tester, [
        createTestTask(
          id: 'empty_filter_1',
          title: 'Pending Assignment',
          status: TaskStatus.pending,
        ),
      ]);

      await pumpHomeScreen(tester);
      await selectFilter(tester, 'completed');

      expect(find.text('No completed tasks yet.'), findsOneWidget);
      expect(findTaskCard('Pending Assignment'), findsNothing);
      await tester.tap(find.text('Show all tasks'));
      await tester.pumpAndSettle();

      expect(findTaskCard('Pending Assignment'), findsOneWidget);
      expect(find.text('No completed tasks yet.'), findsNothing);
    });

    // ------------------------------------------------------------
    // AI recommendation
    // ------------------------------------------------------------

    testWidgets('recommends the highest-priority pending task', (tester) async {
      await runRepositoryOperation(tester, () async {
        await repository.removeTask('start_recommended_1');
      });

      await clearRepository(tester);

      await addTasks(tester, [
        createTestTask(
          id: 'recommend_1',
          title: 'Low Priority Task',
          priority: TaskPriority.low,
        ),
        createTestTask(
          id: 'recommend_2',
          title: 'Urgent Priority Task',
          priority: TaskPriority.urgent,
        ),
        createTestTask(
          id: 'recommend_3',
          title: 'Completed Task',
          status: TaskStatus.completed,
          priority: TaskPriority.high,
        ),
      ]);

      await pumpHomeScreen(tester);

      expect(find.text('Your next recommended task'), findsOneWidget);
      expect(find.text('Urgent Priority Task'), findsWidgets);
      expect(find.text('Low Priority Task'), findsOneWidget);
      expect(find.text('Completed Task'), findsOneWidget);

      expect(find.text('Start recommended task'), findsOneWidget);
    });

    testWidgets('starts the recommended task', (tester) async {
      await clearRepository(tester);

      await addTasks(tester, [
        createTestTask(
          id: 'start_recommended_1',
          title: 'Recommended Assignment',
          priority: TaskPriority.urgent,
        ),
      ]);

      await pumpHomeScreen(tester);

      final recommendedButton = find.text('Start recommended task');

      await tester.ensureVisible(recommendedButton);
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Start recommended task'),
            )
            .onPressed!();

        await repository.debugWaitForPendingOperations();
      });

      await tester.pump();
      await tester.pumpAndSettle();

      final updatedTask = repository.tasks.firstWhere(
        (task) => task.id == 'start_recommended_1',
      );

      expect(updatedTask.status, TaskStatus.inProgress);
      expect(find.text('You’re all caught up!'), findsOneWidget);

      await flushTasksBox(tester);
      debugPrint('DIAG: checking repository queue');
      await tester.runAsync(() => repository.debugWaitForPendingOperations());
      debugPrint('DIAG: repository queue settled');
      await tester.pump();
      await tester.idle();

      debugPrint('DIAG: recommended-task test fully settled');
    });

    // ------------------------------------------------------------
    // Task card actions
    // ------------------------------------------------------------

    testWidgets('starts a pending task from its task card', (tester) async {
      const taskId = 'card_start_1';

      debugPrint('DIAG 5: before cleanup');
      await clearRepository(tester);
      debugPrint('DIAG 6: after cleanup');

      await addTasks(tester, [
        createTestTask(
          id: taskId,
          title: 'Card Start Assignment',
          status: TaskStatus.pending,
        ),
      ]);
      debugPrint('DIAG 7: after add');

      await flushTasksBox(tester);
      debugPrint('DIAG 8: after flush');

      await pumpHomeScreen(tester);
      debugPrint('DIAG 9: after pump');

      final taskCard = findTaskCard('Card Start Assignment');
      expect(taskCard, findsOneWidget);

      final startButton = find.descendant(
        of: taskCard,
        matching: find.widgetWithText(FilledButton, 'Start'),
      );

      expect(startButton, findsOneWidget);

      await tester.ensureVisible(startButton);
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        tester.widget<FilledButton>(startButton).onPressed!();

        await repository.debugWaitForPendingOperations();
      });

      await tester.pump();
      await tester.pumpAndSettle();

      final updatedTask = repository.tasks.firstWhere(
        (task) => task.id == taskId,
      );

      expect(updatedTask.status, TaskStatus.inProgress);

      await flushTasksBox(tester);
    });

    testWidgets('completes an in-progress task from its task card', (
      tester,
    ) async {
      const taskId = 'card_complete_1';

      await clearRepository(tester);

      await addTasks(tester, [
        createTestTask(
          id: taskId,
          title: 'Card Complete Assignment',
          status: TaskStatus.inProgress,
        ),
      ]);

      await flushTasksBox(tester);
      await pumpHomeScreen(tester);

      final completeButton = find.widgetWithText(FilledButton, 'Complete');

      expect(completeButton, findsOneWidget);

      await tester.ensureVisible(completeButton);
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        tester.widget<FilledButton>(completeButton).onPressed!();
        await repository.debugWaitForPendingOperations();
      });

      await tester.pump();
      await tester.pumpAndSettle();

      final updatedTask = repository.tasks.firstWhere(
        (task) => task.id == taskId,
      );

      expect(updatedTask.status, TaskStatus.completed);
      expect(find.text('1 of 1 tasks completed'), findsOneWidget);

      await flushTasksBox(tester);
    });
  });
}
