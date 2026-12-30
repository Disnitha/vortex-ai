import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../models/task.dart';
import 'schedule_repository.dart';
import 'deadline_reminder_scheduler.dart';

class TaskRepository extends ChangeNotifier {
  TaskRepository._();

  static final TaskRepository instance = TaskRepository._();

  static const String _boxName = 'tasks';

  final List<Task> _tasks = [];

  bool _initialized = false;

  Future<void> _operationQueue = Future<void>.value();
  DateTime Function() _clock = DateTime.now;

@visibleForTesting
void setClockForTesting(DateTime Function() clock) {
  _clock = clock;
}

  List<Task> get tasks => List.unmodifiable(_tasks);

  DeadlineReminderScheduler? _deadlineReminderScheduler;

  void configureDeadlineReminderScheduler(DeadlineReminderScheduler scheduler) {
    _deadlineReminderScheduler = scheduler;
  }

  @visibleForTesting
  Future<void> Function(Task task)? saveTaskOverrideForTesting;

  Future<T> _runSerialized<T>(Future<T> Function() operation) {
    final result = _operationQueue.then((_) => operation());

    // Keep the queue usable even when an individual operation fails.
    _operationQueue = result.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {},
    );

    return result;
  }

  @visibleForTesting
  Future<void> debugWaitForPendingOperations() async {
    await _operationQueue;
  }

  Future<void> _syncDeadlineReminder(Task task) async {
    final scheduler = _deadlineReminderScheduler;

    if (scheduler == null) return;

    try {
      await scheduler.syncTask(task);
    } catch (error, stackTrace) {
      debugPrint(
        'Could not synchronize deadline reminder for '
        '${task.id}: $error\n$stackTrace',
      );
    }
  }

  Future<void> _cancelDeadlineReminder(String taskId) async {
    final scheduler = _deadlineReminderScheduler;

    if (scheduler == null) return;

    try {
      await scheduler.cancelTask(taskId);
    } catch (error, stackTrace) {
      debugPrint(
        'Could not cancel deadline reminder for '
        '$taskId: $error\n$stackTrace',
      );
    }
  }

  Future<void> init() {
    return _runSerialized(() async {
      if (_initialized) return;

      final box = await Hive.openBox(_boxName);

      _tasks.clear();

      _tasks.addAll(
        box.values.map(
          (value) => Task.fromMap(Map<String, dynamic>.from(value as Map)),
        ),
      );

      _initialized = true;
      notifyListeners();
    });
  }

  Future<void> addTask(Task task) {
    return _runSerialized(() async {
      final index = _tasks.indexWhere(
        (existingTask) => existingTask.id == task.id,
      );

      await _saveTask(task);

      if (index == -1) {
        _tasks.add(task);
      } else {
        _tasks[index] = task;
      }

      await _syncDeadlineReminder(task);

      notifyListeners();
    });
  }

  /// Updates a complete task snapshot.
  ///
  /// The current repository status is preserved so an older screen snapshot
  /// cannot accidentally undo a newer task status transition.
  ///
  /// Prefer [updateTaskFields] when changing only selected task fields.
  Future<void> updateTask(Task updatedTask) {
    return _runSerialized(() async {
      final index = _tasks.indexWhere((task) => task.id == updatedTask.id);

      if (index == -1) return;

      final currentTask = _tasks[index];

      final safeUpdatedTask = updatedTask.copyWith(
  status: currentTask.status,
  completedAt: currentTask.completedAt,
  clearCompletedAt: currentTask.completedAt == null,
);

      await _saveTask(safeUpdatedTask);

      _tasks[index] = safeUpdatedTask;

      await _syncDeadlineReminder(safeUpdatedTask);

      notifyListeners();
    });
  }

  /// Applies only the supplied fields to the latest repository task.
  ///
  /// This prevents an old screen snapshot from overwriting unrelated changes
  /// made while that screen was open.
  Future<void> updateTaskFields({
    required String taskId,
    String? title,
    String? description,
    bool clearDescription = false,
    TaskPriority? priority,
    DateTime? deadline,
    bool clearDeadline = false,
    int? estimatedMinutes,
    String? category,
    bool? isRecurring,
  }) {
    return _runSerialized(() async {
      final index = _tasks.indexWhere((task) => task.id == taskId);

      if (index == -1) return;

      final currentTask = _tasks[index];

      final updatedTask = currentTask.copyWith(
        title: title,
        description: description,
        clearDescription: clearDescription,
        priority: priority,
        deadline: deadline,
        clearDeadline: clearDeadline,
        estimatedMinutes: estimatedMinutes,
        category: category,
        isRecurring: isRecurring,
      );

      await _saveTask(updatedTask);

      _tasks[index] = updatedTask;

      await _syncDeadlineReminder(updatedTask);

      notifyListeners();
    });
  }

  Future<void> removeTask(String taskId) {
    return _runSerialized(() async {
      final taskIndex = _tasks.indexWhere((task) => task.id == taskId);
      final task = taskIndex == -1 ? null : _tasks[taskIndex];

      final box = Hive.box(_boxName);

      await box.delete(taskId);

      try {
        await ScheduleRepository.instance.removeScheduledTasksForTask(taskId);
      } catch (error, stackTrace) {
        if (task != null) {
          try {
            await _saveTask(task);
          } catch (rollbackError, rollbackStackTrace) {
            await _throwRollbackFailure(
              'Task deletion',
              taskId,
              error,
              stackTrace,
              rollbackError,
              rollbackStackTrace,
            );
          }
        }
        Error.throwWithStackTrace(error, stackTrace);
      }

      _tasks.removeWhere((item) => item.id == taskId);

      await _cancelDeadlineReminder(taskId);

      notifyListeners();
    });
  }

  // Public task status operations.

  Future<void> startTask(String taskId) async {
    await _updateTaskStatus(taskId, TaskStatus.inProgress);
  }

  Future<void> completeTask(String taskId) async {
    await _updateTaskStatus(taskId, TaskStatus.completed);
  }

  Future<void> reopenTask(String taskId) async {
    await _updateTaskStatus(taskId, TaskStatus.pending);
  }

  Future<void> markTaskMissed(String taskId) async {
    await _updateTaskStatus(taskId, TaskStatus.missed);
  }

  Future<void> updateTaskStatus(String taskId, TaskStatus status) async {
    await _updateTaskStatus(taskId, status);
  }

  Future<void> _updateTaskStatus(String taskId, TaskStatus status) {
    return _runSerialized(() async {
      final index = _tasks.indexWhere((task) => task.id == taskId);

      if (index == -1) return;

      final currentTask = _tasks[index];

      if (currentTask.status == status) return;

      final requiresScheduleCleanup =
          status == TaskStatus.completed || status == TaskStatus.missed;

      final updatedTask = currentTask.copyWith(
  status: status,
  completedAt: status == TaskStatus.completed
      ? currentTask.completedAt ?? _clock()
      : null,
  clearCompletedAt: status != TaskStatus.completed,
  pendingScheduleCleanup: status == TaskStatus.missed,
);

      // Persist the status and recovery marker together.
      await _saveTask(updatedTask);

      try {
        if (requiresScheduleCleanup) {
          await ScheduleRepository.instance.removeFutureScheduledTasksForTask(
            taskId,
          );
        }
      } catch (error, stackTrace) {
        try {
          await _saveTask(currentTask);
        } catch (rollbackError, rollbackStackTrace) {
          await _throwRollbackFailure(
            'Task status update',
            taskId,
            error,
            stackTrace,
            rollbackError,
            rollbackStackTrace,
          );
        }

        Error.throwWithStackTrace(error, stackTrace);
      }

      // Cleanup succeeded. Clear the marker separately.
      if (updatedTask.pendingScheduleCleanup) {
        final cleanedTask = updatedTask.copyWith(pendingScheduleCleanup: false);

        try {
          await _saveTask(cleanedTask);
        } catch (error, stackTrace) {
          await _reconcileTaskFromStorage(taskId);
          Error.throwWithStackTrace(error, stackTrace);
        }

        _tasks[index] = cleanedTask;
      } else {
        _tasks[index] = updatedTask;
      }

      await _syncDeadlineReminder(_tasks[index]);

      notifyListeners();
    });
  }

  Future<void> _saveTask(Task task) async {
    final override = saveTaskOverrideForTesting;

    if (override != null) {
      await override(task);
      return;
    }

    final box = Hive.box(_boxName);
    await box.put(task.id, task.toMap());
  }

  Future<void> recoverPendingScheduleCleanups() {
    return _runSerialized(() async {
      final pendingTasks = _tasks
          .where((task) => task.pendingScheduleCleanup)
          .toList();

      for (final task in pendingTasks) {
        await ScheduleRepository.instance.removeFutureScheduledTasksForTask(
          task.id,
        );

        final cleanedTask = task.copyWith(pendingScheduleCleanup: false);

        await _saveTask(cleanedTask);

        final index = _tasks.indexWhere(
          (existingTask) => existingTask.id == task.id,
        );

        if (index != -1) {
          _tasks[index] = cleanedTask;
        }
      }

      if (pendingTasks.isNotEmpty) {
        notifyListeners();
      }
    });
  }

  Future<Never> _throwRollbackFailure(
    String operation,
    String taskId,
    Object originalError,
    StackTrace originalStackTrace,
    Object rollbackError,
    StackTrace rollbackStackTrace,
  ) async {
    Object? reconciliationError;
    StackTrace? reconciliationStackTrace;

    try {
      await _reconcileTaskFromStorage(taskId);
    } catch (error, stackTrace) {
      reconciliationError = error;
      reconciliationStackTrace = stackTrace;
    }

    final message = StringBuffer()
      ..writeln('$operation failed: $originalError')
      ..writeln('Rollback also failed: $rollbackError')
      ..writeln('Rollback stack trace: $rollbackStackTrace');

    if (reconciliationError != null) {
      message
        ..writeln(
          'In-memory reconciliation also failed: '
          '$reconciliationError',
        )
        ..writeln(
          'Reconciliation stack trace: '
          '$reconciliationStackTrace',
        );
    }

    Error.throwWithStackTrace(
      StateError(message.toString()),
      originalStackTrace,
    );
  }

  Future<void> _reconcileTaskFromStorage(String taskId) async {
    final box = Hive.box(_boxName);
    final persistedValue = box.get(taskId);

    if (persistedValue == null) {
      _tasks.removeWhere((task) => task.id == taskId);
      await _cancelDeadlineReminder(taskId);
    } else {
      final persistedTask = Task.fromMap(
        Map<String, dynamic>.from(persistedValue as Map),
      );

      final index = _tasks.indexWhere((task) => task.id == taskId);

      if (index == -1) {
        _tasks.add(persistedTask);
      } else {
        _tasks[index] = persistedTask;
      }

      await _syncDeadlineReminder(persistedTask);
    }

    notifyListeners();
  }
}
