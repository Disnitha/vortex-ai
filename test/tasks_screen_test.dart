import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'package:vortex_ai/core/services/task_repository.dart';
import 'package:vortex_ai/features/tasks/tasks_screen.dart';
import 'package:vortex_ai/models/task.dart';

void main() {
  late Directory hiveDirectory;

  final repository = TaskRepository.instance;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();

    hiveDirectory = await Directory.systemTemp.createTemp(
      'vortex_tasks_screen_tests_',
    );

    Hive.init(hiveDirectory.path);
    await Hive.openBox('tasks');
    await repository.init();
  });

  tearDownAll(() async {});

  Task createTestTask({
    String id = 'task_1',
    String title = 'Physics Revision',
    String? description = 'Revise mechanics',
    TaskPriority priority = TaskPriority.medium,
    TaskStatus status = TaskStatus.pending,
    String category = 'Study',
    int estimatedMinutes = 45,
    DateTime? deadline,
    DateTime? createdAt,
  }) {
    return Task(
      id: id,
      title: title,
      description: description,
      priority: priority,
      status: status,
      category: category,
      estimatedMinutes: estimatedMinutes,
      deadline: deadline,
      createdAt: createdAt ?? DateTime(2026, 11, 20),
    );
  }

  Future<void> runRepositoryOperation(
    WidgetTester tester,
    Future<void> Function() operation,
  ) async {
    await tester.runAsync(operation);
  }

  Future<void> clearRepository(WidgetTester tester) async {
    for (final task in repository.tasks.toList()) {
      await runRepositoryOperation(
        tester,
        () => repository.removeTask(task.id),
      );
    }
  }

  Future<void> waitForAsyncOperation(WidgetTester tester) async {
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });

    await tester.pumpAndSettle();
  }

  Future<void> pumpTasksScreen(WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: TasksScreen()));
    await tester.pumpAndSettle();
  }

  Future<void> addTasks(WidgetTester tester, List<Task> tasks) async {
    for (final task in tasks) {
      await runRepositoryOperation(tester, () => repository.addTask(task));
    }
  }

  Future<void> selectDropdownOption(
    WidgetTester tester,
    String key,
    String option,
  ) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();

    await tester.tap(find.text(option).last);
    await tester.pumpAndSettle();
  }

  Future<void> openFilters(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('toggle_task_filters')));
    await tester.pumpAndSettle();
  }

  Future<void> selectSortOption(WidgetTester tester, String option) async {
    await tester.tap(find.byKey(const ValueKey('task_sort_menu')));
    await tester.pumpAndSettle();

    await tester.tap(find.text(option).last);
    await tester.pumpAndSettle();
  }

  group('TasksScreen', () {
    // ------------------------------------------------------------
    // Search tests
    // ------------------------------------------------------------

    testWidgets('searches tasks by title', (tester) async {
      await clearRepository(tester);

      await addTasks(tester, [
        createTestTask(id: 'search_1', title: 'Physics Revision'),
        createTestTask(id: 'search_2', title: 'Mathematics Practice'),
      ]);

      await pumpTasksScreen(tester);

      await tester.enterText(
        find.byKey(const ValueKey('task_search_field')),
        'physics',
      );
      await tester.pumpAndSettle();

      expect(find.text('Physics Revision'), findsOneWidget);
      expect(find.text('Mathematics Practice'), findsNothing);
    });

    // ------------------------------------------------------------
    // Original tests
    // ------------------------------------------------------------

    testWidgets('displays the empty state when there are no tasks', (
      tester,
    ) async {
      await clearRepository(tester);
      await pumpTasksScreen(tester);

      expect(find.text('Your Tasks'), findsOneWidget);
      expect(find.text('No tasks yet.'), findsOneWidget);
      expect(
        find.text('Create your first task to get started.'),
        findsOneWidget,
      );
      expect(find.byType(FloatingActionButton), findsOneWidget);
    });

    testWidgets('displays tasks from the repository', (tester) async {
      await clearRepository(tester);

      await runRepositoryOperation(
        tester,
        () => repository.addTask(createTestTask()),
      );

      await pumpTasksScreen(tester);

      expect(find.text('Physics Revision'), findsOneWidget);
      expect(find.text('Study • 45 min'), findsOneWidget);
      expect(find.text('Medium'), findsOneWidget);
    });

    testWidgets('updates the screen when a task is added to the repository', (
      tester,
    ) async {
      await clearRepository(tester);
      await pumpTasksScreen(tester);

      expect(find.text('No tasks yet.'), findsOneWidget);

      await runRepositoryOperation(
        tester,
        () => repository.addTask(createTestTask(title: 'Mathematics Practice')),
      );

      await tester.pumpAndSettle();

      expect(find.text('Mathematics Practice'), findsOneWidget);
      expect(find.text('No tasks yet.'), findsNothing);
    });

    testWidgets(
      'updates the screen when a task is removed from the repository',
      (tester) async {
        await clearRepository(tester);

        await runRepositoryOperation(
          tester,
          () => repository.addTask(createTestTask(id: '1795785198975')),
        );

        await pumpTasksScreen(tester);

        expect(find.text('Physics Revision'), findsOneWidget);

        await runRepositoryOperation(
          tester,
          () => repository.removeTask('1795785198975'),
        );

        await tester.pumpAndSettle();

        expect(find.text('Physics Revision'), findsNothing);
        expect(find.text('No tasks yet.'), findsOneWidget);
      },
    );

    testWidgets('opens the create task screen', (tester) async {
      await clearRepository(tester);
      await pumpTasksScreen(tester);

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();

      expect(find.text('Create Task'), findsWidgets);
      expect(find.text('New Task'), findsOneWidget);
      expect(find.text('Task title'), findsOneWidget);
      expect(find.text('Description'), findsOneWidget);
    });

    testWidgets('creates a task through the create task screen', (
      tester,
    ) async {
      await clearRepository(tester);

      await pumpTasksScreen(tester);

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'ICT Assignment');

      await tester.enterText(
        find.byType(TextField).last,
        'Complete the programming assignment',
      );

      final createButton = find.widgetWithText(ElevatedButton, 'Create Task');

      await tester.ensureVisible(createButton);

      final createButtonWidget = tester.widget<ElevatedButton>(createButton);
      final onPressed = createButtonWidget.onPressed;

      expect(onPressed, isNotNull);

      await tester.runAsync(() async {
        onPressed!();
        await repository.debugWaitForPendingOperations();
      });

      await tester.pump();
      await tester.pumpAndSettle();

      expect(repository.tasks, hasLength(1));

      expect(repository.tasks.first.title, 'ICT Assignment');
      expect(
        repository.tasks.first.description,
        'Complete the programming assignment',
      );
      expect(find.text('ICT Assignment'), findsOneWidget);

      await tester.runAsync(() async {
        await Hive.box('tasks').flush();
      });
    });

    testWidgets('does not create a task with an empty title', (tester) async {
      await clearRepository(tester);

      await pumpTasksScreen(tester);

      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();

      final createButton = find.widgetWithText(ElevatedButton, 'Create Task');

      await tester.ensureVisible(createButton);

      await tester.tap(createButton);

      await tester.pump();

      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Please enter a task title.'), findsOneWidget);

      expect(repository.tasks, isEmpty);
    });

    testWidgets('opens the task details screen when a task is tapped', (
      tester,
    ) async {
      await clearRepository(tester);

      await runRepositoryOperation(
        tester,
        () => repository.addTask(createTestTask()),
      );

      await pumpTasksScreen(tester);

      await tester.tap(find.text('Physics Revision'));
      await tester.pumpAndSettle();

      expect(find.text('Task Details'), findsOneWidget);
      expect(find.text('Physics Revision'), findsOneWidget);
      expect(find.text('Revise mechanics'), findsOneWidget);
      expect(find.text('Start Task'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('task_details_status_dropdown')),
        findsOneWidget,
      );
    });

    testWidgets('updates an existing task through the edit screen', (
      tester,
    ) async {
      await clearRepository(tester);

      await runRepositoryOperation(
        tester,
        () => repository.addTask(createTestTask()),
      );

      await pumpTasksScreen(tester);

      // Open task details.
      await tester.tap(find.text('Physics Revision'));
      await tester.pumpAndSettle();

      // Open edit screen using the AppBar edit icon.
      final editButton = find.byTooltip('Edit task');

      expect(editButton, findsOneWidget);

      await tester.tap(editButton);
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsWidgets);

      await tester.enterText(find.byType(TextField).first, 'Physics Practice');

      final saveButton = find.widgetWithText(ElevatedButton, 'Save Changes');

      await tester.ensureVisible(saveButton);
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      await waitForAsyncOperation(tester);

      expect(repository.tasks, hasLength(1));
      expect(repository.tasks.first.title, 'Physics Practice');

      final editedTaskId = repository.tasks.first.id;

      await tester.runAsync(() async {
        await Hive.box('tasks').flush();
      });

      await runRepositoryOperation(
        tester,
        () => repository.removeTask(editedTaskId),
      );

      expect(repository.tasks, isEmpty);
    });

    testWidgets('shows a confirmation dialog when a task is long-pressed', (
      tester,
    ) async {
      await clearRepository(tester);

      await runRepositoryOperation(
        tester,
        () => repository.addTask(createTestTask()),
      );

      await pumpTasksScreen(tester);

      await tester.longPress(find.text('Physics Revision'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Delete Task?'), findsOneWidget);
      expect(
        find.text('Are you sure you want to delete "Physics Revision"?'),
        findsOneWidget,
      );
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Delete Task?'), findsNothing);
    });

    testWidgets('does not delete a task when deletion is cancelled', (
      tester,
    ) async {
      await clearRepository(tester);

      await runRepositoryOperation(
        tester,
        () => repository.addTask(createTestTask()),
      );

      await pumpTasksScreen(tester);

      await tester.longPress(find.text('Physics Revision'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.text('Cancel'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(repository.tasks, hasLength(1));
      expect(find.text('Physics Revision'), findsOneWidget);
      expect(find.text('Delete Task?'), findsNothing);
    });

    testWidgets('deletes a task after confirmation', (tester) async {
      await clearRepository(tester);

      await runRepositoryOperation(
        tester,
        () => repository.addTask(createTestTask()),
      );

      await pumpTasksScreen(tester);

      final taskCard = find.ancestor(
        of: find.text('Physics Revision'),
        matching: find.byType(InkWell),
      );

      expect(taskCard, findsOneWidget);

      final onLongPress = tester.widget<InkWell>(taskCard).onLongPress;
      expect(onLongPress, isNotNull);

      await tester.runAsync(() async {
        onLongPress!();
      });

      await tester.pumpAndSettle();
      expect(find.text('Delete'), findsOneWidget);

      await tester.tap(find.text('Delete'));
      await tester.pump();

      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await repository.debugWaitForPendingOperations();
      });

      await tester.pumpAndSettle();

      expect(repository.tasks, isEmpty);
      expect(find.text('Physics Revision'), findsNothing);
      expect(find.text('No tasks yet.'), findsOneWidget);
      expect(find.text('Task "Physics Revision" deleted.'), findsOneWidget);

      await tester.runAsync(() async {
        await Hive.box('tasks').flush();
      });
    });

    // ------------------------------------------------------------
    // Remaining search tests
    // ------------------------------------------------------------

    testWidgets('searches tasks by description', (tester) async {
      await clearRepository(tester);

      await addTasks(tester, [
        createTestTask(
          id: 'description_1',
          title: 'Task One',
          description: 'Complete programming assignment',
        ),
        createTestTask(
          id: 'description_2',
          title: 'Task Two',
          description: 'Read physics notes',
        ),
      ]);

      await pumpTasksScreen(tester);

      await tester.enterText(
        find.byKey(const ValueKey('task_search_field')),
        'programming',
      );

      await tester.pumpAndSettle();

      expect(find.text('Task One'), findsOneWidget);
      expect(find.text('Task Two'), findsNothing);
    });

    testWidgets('search is case-insensitive', (tester) async {
      await clearRepository(tester);

      await addTasks(tester, [createTestTask(title: 'Physics Revision')]);

      await pumpTasksScreen(tester);

      await tester.enterText(
        find.byKey(const ValueKey('task_search_field')),
        'PHYSICS',
      );
      await tester.pumpAndSettle();

      expect(find.text('Physics Revision'), findsOneWidget);
    });

    testWidgets('shows no matching tasks when search has no result', (
      tester,
    ) async {
      await clearRepository(tester);

      await addTasks(tester, [createTestTask()]);

      await pumpTasksScreen(tester);

      await tester.enterText(
        find.byKey(const ValueKey('task_search_field')),
        'something unavailable',
      );
      await tester.pumpAndSettle();

      expect(find.text('No matching tasks.'), findsOneWidget);
      expect(find.text('Physics Revision'), findsNothing);
    });

    testWidgets('clears the search query', (tester) async {
      await clearRepository(tester);

      await addTasks(tester, [
        createTestTask(id: 'clear_1', title: 'Physics Revision'),
        createTestTask(id: 'clear_2', title: 'Math Practice'),
      ]);

      await pumpTasksScreen(tester);

      await tester.enterText(
        find.byKey(const ValueKey('task_search_field')),
        'physics',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('clear_search_button')));
      await tester.pumpAndSettle();

      expect(find.text('Physics Revision'), findsOneWidget);
      expect(find.text('Math Practice'), findsOneWidget);
    });

    // ------------------------------------------------------------
    // Filter tests
    // ------------------------------------------------------------

    testWidgets('filters tasks by status', (tester) async {
      await clearRepository(tester);

      await addTasks(tester, [
        createTestTask(
          id: 'status_1',
          title: 'Pending Task',
          status: TaskStatus.pending,
        ),
        createTestTask(
          id: 'status_2',
          title: 'Completed Task',
          status: TaskStatus.completed,
        ),
      ]);

      await pumpTasksScreen(tester);
      await openFilters(tester);

      await selectDropdownOption(tester, 'status_filter', 'Completed');

      expect(find.text('Completed Task'), findsOneWidget);
      expect(find.text('Pending Task'), findsNothing);
    });

    testWidgets('filters tasks by priority', (tester) async {
      await clearRepository(tester);

      await addTasks(tester, [
        createTestTask(
          id: 'priority_1',
          title: 'Urgent Task',
          priority: TaskPriority.urgent,
        ),
        createTestTask(
          id: 'priority_2',
          title: 'Low Task',
          priority: TaskPriority.low,
        ),
      ]);

      await pumpTasksScreen(tester);
      await openFilters(tester);

      await selectDropdownOption(tester, 'priority_filter', 'Urgent');

      expect(find.text('Urgent Task'), findsOneWidget);
      expect(find.text('Low Task'), findsNothing);
    });

    testWidgets('filters tasks by category', (tester) async {
      await clearRepository(tester);

      await addTasks(tester, [
        createTestTask(
          id: 'category_1',
          title: 'Study Task',
          category: 'Study',
        ),
        createTestTask(id: 'category_2', title: 'Work Task', category: 'Work'),
      ]);

      await pumpTasksScreen(tester);
      await openFilters(tester);

      await selectDropdownOption(tester, 'category_filter', 'Work');

      expect(find.text('Work Task'), findsOneWidget);
      expect(find.text('Study Task'), findsNothing);
    });

    testWidgets('combines search and filters', (tester) async {
      await clearRepository(tester);

      await addTasks(tester, [
        createTestTask(
          id: 'combined_1',
          title: 'Physics Assignment',
          category: 'Study',
          priority: TaskPriority.high,
        ),
        createTestTask(
          id: 'combined_2',
          title: 'Physics Work',
          category: 'Work',
          priority: TaskPriority.high,
        ),
        createTestTask(
          id: 'combined_3',
          title: 'Math Assignment',
          category: 'Study',
          priority: TaskPriority.low,
        ),
      ]);

      await pumpTasksScreen(tester);

      await tester.enterText(
        find.byKey(const ValueKey('task_search_field')),
        'physics',
      );
      await tester.pumpAndSettle();

      await openFilters(tester);

      await selectDropdownOption(tester, 'category_filter', 'Study');

      expect(find.text('Physics Assignment'), findsOneWidget);
      expect(find.text('Physics Work'), findsNothing);
      expect(find.text('Math Assignment'), findsNothing);
    });

    testWidgets('clear filters resets search and filter selections', (
      tester,
    ) async {
      await clearRepository(tester);

      await addTasks(tester, [
        createTestTask(
          id: 'reset_1',
          title: 'Physics Study',
          category: 'Study',
          priority: TaskPriority.high,
        ),
        createTestTask(
          id: 'reset_2',
          title: 'Work Assignment',
          category: 'Work',
          priority: TaskPriority.low,
        ),
      ]);

      await pumpTasksScreen(tester);

      await tester.enterText(
        find.byKey(const ValueKey('task_search_field')),
        'physics',
      );
      await tester.pumpAndSettle();

      await openFilters(tester);

      await selectDropdownOption(tester, 'category_filter', 'Study');

      await tester.tap(find.byKey(const ValueKey('clear_filters_button')));
      await tester.pumpAndSettle();

      // Verify that the search field was cleared before scrolling.
      final searchField = tester.widget<TextField>(
        find.byKey(const ValueKey('task_search_field')),
      );

      expect(searchField.controller!.text, isEmpty);

      // Verify the first task.
      expect(find.text('Physics Study'), findsOneWidget);

      // Scroll to the second task.
      await tester.scrollUntilVisible(
        find.text('Work Assignment'),
        300,
        scrollable: find.byType(Scrollable).first,
      );

      expect(find.text('Work Assignment'), findsOneWidget);
    });

    // ------------------------------------------------------------
    // Sorting tests
    // ------------------------------------------------------------

    testWidgets('sorts tasks by priority from highest to lowest', (
      tester,
    ) async {
      await clearRepository(tester);

      tester.view.physicalSize = const Size(800, 2000);
      tester.view.devicePixelRatio = 1;

      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await addTasks(tester, [
        createTestTask(
          id: 'sort_1',
          title: 'Low Task',
          priority: TaskPriority.low,
        ),
        createTestTask(
          id: 'sort_2',
          title: 'Urgent Task',
          priority: TaskPriority.urgent,
        ),
        createTestTask(
          id: 'sort_3',
          title: 'High Task',
          priority: TaskPriority.high,
        ),
        createTestTask(
          id: 'sort_4',
          title: 'Medium Task',
          priority: TaskPriority.medium,
        ),
      ]);

      await pumpTasksScreen(tester);

      await selectSortOption(tester, 'Priority (highest first)');

      final titles = tester
          .widgetList<Text>(
            find.byWidgetPredicate(
              (widget) =>
                  widget is Text &&
                  [
                    'Urgent Task',
                    'High Task',
                    'Medium Task',
                    'Low Task',
                  ].contains(widget.data),
            ),
          )
          .map((widget) => widget.data!)
          .toList();

      expect(titles, ['Urgent Task', 'High Task', 'Medium Task', 'Low Task']);
    });

    testWidgets('sorts tasks by deadline with null deadlines last', (
      tester,
    ) async {
      await clearRepository(tester);

      await addTasks(tester, [
        createTestTask(id: 'deadline_1', title: 'No Deadline'),
        createTestTask(
          id: 'deadline_2',
          title: 'Later Deadline',
          deadline: DateTime(2026, 12, 20),
        ),
        createTestTask(
          id: 'deadline_3',
          title: 'Earlier Deadline',
          deadline: DateTime(2026, 12, 10),
        ),
      ]);

      await pumpTasksScreen(tester);

      await selectSortOption(tester, 'Deadline (earliest first)');

      final titles = tester
          .widgetList<Text>(find.byType(Text))
          .map((widget) => widget.data)
          .where((value) => value != null)
          .toList();

      expect(
        titles.indexOf('Earlier Deadline'),
        lessThan(titles.indexOf('Later Deadline')),
      );
      expect(
        titles.indexOf('Later Deadline'),
        lessThan(titles.indexOf('No Deadline')),
      );
    });

    testWidgets('sorts tasks by estimated duration', (tester) async {
      await clearRepository(tester);

      await addTasks(tester, [
        createTestTask(
          id: 'duration_1',
          title: 'Long Task',
          estimatedMinutes: 120,
        ),
        createTestTask(
          id: 'duration_2',
          title: 'Short Task',
          estimatedMinutes: 15,
        ),
        createTestTask(
          id: 'duration_3',
          title: 'Medium Task',
          estimatedMinutes: 60,
        ),
      ]);

      await pumpTasksScreen(tester);

      await selectSortOption(tester, 'Shortest first');

      final titles = tester
          .widgetList<Text>(find.byType(Text))
          .map((widget) => widget.data)
          .where((value) => value != null)
          .toList();

      expect(
        titles.indexOf('Short Task'),
        lessThan(titles.indexOf('Medium Task')),
      );
      expect(
        titles.indexOf('Medium Task'),
        lessThan(titles.indexOf('Long Task')),
      );
    });

    testWidgets('sorts tasks by creation date', (tester) async {
      await clearRepository(tester);

      await addTasks(tester, [
        createTestTask(
          id: 'created_1',
          title: 'Older Task',
          createdAt: DateTime(2026, 10, 1),
        ),
        createTestTask(
          id: 'created_2',
          title: 'Newer Task',
          createdAt: DateTime(2026, 11, 25),
        ),
      ]);

      await pumpTasksScreen(tester);

      await selectSortOption(tester, 'Newest first');

      final titles = tester
          .widgetList<Text>(find.byType(Text))
          .map((widget) => widget.data)
          .where((value) => value != null)
          .toList();

      expect(
        titles.indexOf('Newer Task'),
        lessThan(titles.indexOf('Older Task')),
      );
    });

    // ------------------------------------------------------------
    // Repository integration tests
    // ------------------------------------------------------------

    testWidgets('updates filtered results when a matching task is added', (
      tester,
    ) async {
      await clearRepository(tester);

      await addTasks(tester, [
        createTestTask(id: 'live_1', title: 'Physics Revision'),
      ]);

      await pumpTasksScreen(tester);

      await tester.enterText(
        find.byKey(const ValueKey('task_search_field')),
        'physics',
      );
      await tester.pumpAndSettle();

      expect(find.text('Physics Revision'), findsOneWidget);

      await runRepositoryOperation(
        tester,
        () => repository.addTask(
          createTestTask(id: 'live_2', title: 'Physics Assignment'),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Physics Revision'), findsOneWidget);
      expect(find.text('Physics Assignment'), findsOneWidget);
    });

    testWidgets('does not modify repository tasks when filtering', (
      tester,
    ) async {
      await clearRepository(tester);

      await addTasks(tester, [
        createTestTask(
          id: 'unchanged_1',
          title: 'Study Task',
          category: 'Study',
        ),
        createTestTask(id: 'unchanged_2', title: 'Work Task', category: 'Work'),
      ]);

      await pumpTasksScreen(tester);
      await openFilters(tester);

      await selectDropdownOption(tester, 'category_filter', 'Study');

      expect(repository.tasks, hasLength(2));
      expect(find.text('Study Task'), findsOneWidget);
      expect(find.text('Work Task'), findsNothing);
    });
    // ------------------------------------------------------------
    // Task status management tests
    // ------------------------------------------------------------

    testWidgets('displays the current status on a task card', (tester) async {
      await clearRepository(tester);

      await addTasks(tester, [
        createTestTask(
          id: 'card_status_1',
          title: 'Completed Assignment',
          status: TaskStatus.completed,
        ),
      ]);

      await pumpTasksScreen(tester);

      expect(
        find.byKey(const ValueKey('task_status_card_status_1')),
        findsOneWidget,
      );
      expect(find.text('Completed'), findsOneWidget);
    });

    testWidgets('changes task status from the task card', (tester) async {
      await clearRepository(tester);

      await addTasks(tester, [
        createTestTask(
          id: 'card_change_1',
          title: 'Physics Revision',
          status: TaskStatus.pending,
        ),
      ]);

      await pumpTasksScreen(tester);

      final statusMenu = tester.widget<PopupMenuButton<TaskStatus>>(
        find.byKey(const ValueKey('task_status_menu_card_change_1')),
      );

      expect(statusMenu.onSelected, isNotNull);

      await tester.runAsync(() async {
        statusMenu.onSelected!(TaskStatus.completed);
        await repository.debugWaitForPendingOperations();
      });

      await tester.pumpAndSettle();

      expect(repository.tasks.first.status, TaskStatus.completed);
      expect(find.text('Completed'), findsOneWidget);

      await tester.runAsync(() async {
        await Hive.box('tasks').flush();
      });

      await runRepositoryOperation(
        tester,
        () => repository.removeTask('card_change_1'),
      );
    });

    testWidgets('updates status from task details screen', (tester) async {
      await clearRepository(tester);

      final testTask = createTestTask(
        id: 'details_status_test_1',
        title: 'Mathematics Practice',
        status: TaskStatus.pending,
      );

      await runRepositoryOperation(tester, () => repository.addTask(testTask));

      await pumpTasksScreen(tester);

      await tester.tap(find.text('Mathematics Practice'));
      await tester.pumpAndSettle();

      final statusDropdown = find.byKey(
        const ValueKey('task_details_status_dropdown'),
      );

      expect(statusDropdown, findsOneWidget);

      final dropdown = tester.widget<DropdownButton<TaskStatus>>(
        statusDropdown,
      );

      expect(dropdown.onChanged, isNotNull);

      await tester.runAsync(() async {
        dropdown.onChanged!(TaskStatus.missed);
        await repository.debugWaitForPendingOperations();
      });

      await tester.pumpAndSettle();

      final updatedTask = repository.tasks.firstWhere(
        (task) => task.id == 'details_status_test_1',
      );

      expect(updatedTask.status, TaskStatus.missed);
      expect(find.text('Missed'), findsOneWidget);

      await tester.runAsync(() async {
        await Hive.box('tasks').flush();
      });

      await runRepositoryOperation(
        tester,
        () => repository.removeTask('details_status_test_1'),
      );
    });

    testWidgets('updates task list when status changes while filtered', (
      tester,
    ) async {
      await clearRepository(tester);

      final testTask = createTestTask(
        id: 'filter_status_test_1',
        title: 'Pending Assignment',
        status: TaskStatus.pending,
      );

      await runRepositoryOperation(tester, () => repository.addTask(testTask));

      await pumpTasksScreen(tester);

      await openFilters(tester);

      await selectDropdownOption(tester, 'status_filter', 'Pending');

      expect(find.text('Pending Assignment'), findsOneWidget);

      final statusMenu = find.byKey(
        const ValueKey('task_status_menu_filter_status_test_1'),
      );

      await tester.ensureVisible(statusMenu);
      await tester.pumpAndSettle();

      final menu = tester.widget<PopupMenuButton<TaskStatus>>(statusMenu);

      expect(menu.onSelected, isNotNull);

      await tester.runAsync(() async {
        menu.onSelected!(TaskStatus.completed);
        await repository.debugWaitForPendingOperations();
      });

      await tester.pumpAndSettle();

      final updatedTask = repository.tasks.firstWhere(
        (task) => task.id == 'filter_status_test_1',
      );

      expect(updatedTask.status, TaskStatus.completed);
      expect(find.text('Pending Assignment'), findsNothing);
      expect(find.text('No matching tasks.'), findsOneWidget);

      await tester.runAsync(() async {
        await Hive.box('tasks').flush();
      });

      await runRepositoryOperation(
        tester,
        () => repository.removeTask('filter_status_test_1'),
      );
    });

    testWidgets('persists status changes in Hive', (tester) async {
      await clearRepository(tester);

      await addTasks(tester, [
        createTestTask(id: 'persist_status_1', title: 'ICT Assignment'),
      ]);

      await tester.runAsync(() async {
        await repository.updateTaskStatus(
          'persist_status_1',
          TaskStatus.inProgress,
        );

        await repository.debugWaitForPendingOperations();
        await Hive.box('tasks').flush();
      });

      final savedTask = Hive.box('tasks').get('persist_status_1');

      expect(savedTask, isNotNull);
      expect(savedTask['status'], 'inProgress');

      final updatedTask = repository.tasks.firstWhere(
        (task) => task.id == 'persist_status_1',
      );

      expect(updatedTask.status, TaskStatus.inProgress);

      await runRepositoryOperation(
        tester,
        () => repository.removeTask('persist_status_1'),
      );
    });
  });
}
