import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'package:vortex_ai/core/services/task_repository.dart';
import 'package:vortex_ai/features/tasks/task_details_screen.dart';
import 'package:vortex_ai/models/task.dart';

late Directory tempDir;

final repository = TaskRepository.instance;
int taskCounter = 0;

Task createTestTask({
  String? title,
  String? description = 'Test description',
  TaskPriority priority = TaskPriority.high,
  TaskStatus status = TaskStatus.pending,
  DateTime? deadline,
  int estimatedMinutes = 60,
  String category = 'Study',
}) {
  taskCounter++;

  return Task(
    id: 'details_test_$taskCounter',
    title: title ?? 'Details Test Task $taskCounter',
    description: description,
    priority: priority,
    status: status,
    deadline: deadline,
    estimatedMinutes: estimatedMinutes,
    category: category,
    isRecurring: true,
    createdAt: DateTime(2026, 1, 10),
  );
}

Future<void> saveTask(WidgetTester tester, Task task) async {
  await tester.runAsync(() async {
    await repository.addTask(task);
  });

  await tester.pump();
}

Future<void> settleAsync(WidgetTester tester) async {
  await tester.pump();

  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 150));
  });

  await tester.pumpAndSettle();
}

Future<void> tapStatusAction(WidgetTester tester, String label) async {
  final finder = find.widgetWithText(ElevatedButton, label);
  expect(finder, findsOneWidget);

  final onPressed = tester.widget<ElevatedButton>(finder).onPressed;
  expect(onPressed, isNotNull);

  await tester.runAsync(() async {
    onPressed!();
    await repository.debugWaitForPendingOperations();
  });

  await tester.pump();
  await tester.pumpAndSettle();
}

Future<void> tapSaveChanges(WidgetTester tester) async {
  final finder = find.widgetWithText(ElevatedButton, 'Save Changes');
  expect(finder, findsOneWidget);

  final onPressed = tester.widget<ElevatedButton>(finder).onPressed;
  expect(onPressed, isNotNull);

  await tester.runAsync(() async {
    onPressed!();
    await repository.debugWaitForPendingOperations();
  });

  await tester.pump();
  await tester.pumpAndSettle();
}

Future<void> openTaskDetails(WidgetTester tester, Task task) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) {
          return Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => TaskDetailsScreen(task: task),
                    ),
                  );
                },
                child: const Text('Open Details'),
              ),
            ),
          );
        },
      ),
    ),
  );

  await tester.tap(find.text('Open Details'));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'vortex_task_details_tests_',
    );

    Hive.init(tempDir.path);
    await repository.init();
  });

  // Hive.close() is intentionally skipped because it currently hangs
  // in this project's Flutter widget-test teardown.
  tearDownAll(() async {});

  group('TaskDetailsScreen', () {
    testWidgets('displays all task information', (tester) async {
      final task = createTestTask(
        title: 'Physics Revision',
        description: 'Revise mechanics and waves',
        deadline: DateTime(2026, 12, 15, 14, 30),
      );

      await saveTask(tester, task);
      await openTaskDetails(tester, task);

      expect(find.text('Physics Revision'), findsOneWidget);
      expect(find.text('Revise mechanics and waves'), findsOneWidget);
      expect(find.text('High'), findsOneWidget);
      expect(find.text('Study'), findsOneWidget);
      expect(find.text('60 minutes'), findsOneWidget);
      expect(find.text('15/12/2026 • 2:30 PM'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);
      expect(find.text('Start Task'), findsOneWidget);
    });

    testWidgets('handles missing description and deadline', (tester) async {
      final task = createTestTask(description: null, deadline: null);

      await saveTask(tester, task);
      await openTaskDetails(tester, task);

      expect(find.text('No deadline'), findsOneWidget);
      expect(find.text('Test description'), findsNothing);
    });

    testWidgets('updates the displayed status through all normal transitions', (
      tester,
    ) async {
      final task = createTestTask();

      await saveTask(tester, task);
      await openTaskDetails(tester, task);

      expect(find.text('Pending'), findsOneWidget);
      expect(find.text('Start Task'), findsOneWidget);

      await tapStatusAction(tester, 'Start Task');

      expect(find.text('In Progress'), findsOneWidget);
      expect(find.text('Complete Task'), findsOneWidget);

      await tapStatusAction(tester, 'Complete Task');

      expect(find.text('Completed'), findsOneWidget);
      expect(find.text('Reopen Task'), findsOneWidget);

      await tapStatusAction(tester, 'Reopen Task');

      expect(find.text('Pending'), findsOneWidget);
      expect(find.text('Start Task'), findsOneWidget);

      final updatedTask = repository.tasks.firstWhere(
        (item) => item.id == task.id,
      );

      expect(updatedTask.status, TaskStatus.pending);

      await tester.runAsync(() async {
        await Hive.box('tasks')
            .put('probe_after_test_3', {'id': 'probe_after_test_3'})
            .timeout(const Duration(seconds: 3));
      });
    });

    testWidgets('displays missed status and allows reopening', (tester) async {
      final task = createTestTask(status: TaskStatus.missed);

      await saveTask(tester, task);
      await openTaskDetails(tester, task);

      expect(find.text('Missed'), findsOneWidget);
      expect(find.text('Reopen Task'), findsOneWidget);

      await tapStatusAction(tester, 'Reopen Task');

      expect(find.text('Pending'), findsOneWidget);
      expect(find.text('Start Task'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());

      await tester.runAsync(() async {
        await Hive.box('tasks')
            .put('probe_after_test_4', {'id': 'probe_after_test_4'})
            .timeout(const Duration(seconds: 3));
      });
    });

    testWidgets('opens the edit screen', (tester) async {
      final task = createTestTask();

      await saveTask(tester, task);
      await openTaskDetails(tester, task);

      await tester.tap(find.byTooltip('Edit task'));
      await tester.pumpAndSettle();

      expect(find.text('Edit Task'), findsWidgets);
      expect(find.text('Save Changes'), findsOneWidget);
    });

    testWidgets('keeps details open when editing is cancelled', (tester) async {
      final task = createTestTask();

      await saveTask(tester, task);
      await openTaskDetails(tester, task);

      await tester.tap(find.byTooltip('Edit task'));
      await tester.pumpAndSettle();

      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(find.text('Task Details'), findsOneWidget);
      expect(find.text(task.title), findsOneWidget);
    });

    testWidgets('saves edits and preserves task properties', (tester) async {
      final task = createTestTask(status: TaskStatus.inProgress);

      await saveTask(tester, task);
      await openTaskDetails(tester, task);

      await tester.tap(find.byTooltip('Edit task'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextField).first,
        'Updated Physics Revision',
      );

      await tapSaveChanges(tester);

      final updatedTask = repository.tasks.firstWhere(
        (item) => item.id == task.id,
      );

      expect(updatedTask.title, 'Updated Physics Revision');
      expect(updatedTask.id, task.id);
      expect(updatedTask.status, TaskStatus.inProgress);
      expect(updatedTask.createdAt, task.createdAt);
      expect(updatedTask.isRecurring, task.isRecurring);

      expect(find.text('Open Details'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());

      await tester.runAsync(() async {
        await Hive.box('tasks')
            .put('probe_after_test_7', {'id': 'probe_after_test_7'})
            .timeout(const Duration(seconds: 3));
      });
    });

    testWidgets('allows clearing description and deadline', (tester) async {
      final task = createTestTask(
        description: 'Description to remove',
        deadline: DateTime(2026, 12, 20, 10),
      );

      await saveTask(tester, task);
      await openTaskDetails(tester, task);

      await tester.tap(find.byTooltip('Edit task'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(1), '');

      await tester.ensureVisible(find.text('Remove deadline'));
      await tester.tap(find.text('Remove deadline'));
      await tester.pumpAndSettle();

      await tapSaveChanges(tester);
      final updatedTask = repository.tasks.firstWhere(
        (item) => item.id == task.id,
      );

      expect(updatedTask.description, isNull);
      expect(updatedTask.deadline, isNull);

      await tester.runAsync(() async {
        await Hive.box('tasks')
            .put('probe_after_test_8', {'id': 'probe_after_test_8'})
            .timeout(const Duration(seconds: 3));
      });
    });

    testWidgets('does not delete when deletion is cancelled', (tester) async {
      final task = createTestTask();

      await saveTask(tester, task);
      await openTaskDetails(tester, task);

      await tester.tap(find.byTooltip('Delete task'));
      await tester.pumpAndSettle();

      expect(find.text('Delete Task?'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.text(task.title), findsOneWidget);

      final storedTask = repository.tasks.firstWhere(
        (item) => item.id == task.id,
      );

      expect(storedTask.id, task.id);
    });

    testWidgets('deletes the task after confirmation', (tester) async {
      final task = createTestTask();

      await saveTask(tester, task);
      await openTaskDetails(tester, task);

      final deleteButton = find.byWidgetPredicate(
        (widget) => widget is IconButton && widget.tooltip == 'Delete task',
      );

      expect(deleteButton, findsOneWidget);

      final onPressed = tester.widget<IconButton>(deleteButton).onPressed;
      expect(onPressed, isNotNull);

      // Start the actual UI callback outside the fake async zone.
      await tester.runAsync(() async {
        onPressed!();
      });

      await tester.pumpAndSettle();

      expect(find.text('Delete Task?'), findsOneWidget);

      await tester.tap(find.text('Delete'));
      await tester.pump();

      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await repository.debugWaitForPendingOperations();
      });

      await tester.pumpAndSettle();

      expect(find.text('Open Details'), findsOneWidget);
      expect(repository.tasks.any((item) => item.id == task.id), isFalse);
    });
  });
}
