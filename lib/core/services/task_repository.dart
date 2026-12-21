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

  List<Task> get tasks => List.unmodifiable(_tasks);

  DeadlineReminderScheduler? _deadlineReminderScheduler;

  void configureDeadlineReminderScheduler(DeadlineReminderScheduler scheduler) {
    _deadlineReminderScheduler = scheduler;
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

  Future<void> init() async {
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
  }

  Future<void> addTask(Task task) async {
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
  }

  Future<void> updateTask(Task updatedTask) async {
    final index = _tasks.indexWhere((task) => task.id == updatedTask.id);

    if (index == -1) return;

    await _saveTask(updatedTask);

    _tasks[index] = updatedTask;
    await _syncDeadlineReminder(updatedTask);
    notifyListeners();
  }

  Future<void> removeTask(String taskId) async {
    final taskIndex = _tasks.indexWhere((task) => task.id == taskId);
    final task = taskIndex == -1 ? null : _tasks[taskIndex];

    final box = Hive.box(_boxName);

    // Delete the task from Hive before touching its scheduled blocks.
    await box.delete(taskId);

    try {
      await ScheduleRepository.instance.removeScheduledTasksForTask(taskId);
    } catch (error, stackTrace) {
      // Restore the task if schedule cleanup fails.
      if (task != null) {
        try {
          await _saveTask(task);
        } catch (rollbackError, rollbackStackTrace) {
          debugPrint(
            'Could not restore deleted task $taskId: '
            '$rollbackError\n$rollbackStackTrace',
          );
        }
      }

      Error.throwWithStackTrace(error, stackTrace);
    }

    // Update memory only after both persistence operations succeed.
    _tasks.removeWhere((item) => item.id == taskId);

    await _cancelDeadlineReminder(taskId);

    notifyListeners();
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

  Future<void> _updateTaskStatus(String taskId, TaskStatus status) async {
    final index = _tasks.indexWhere((task) => task.id == taskId);

    if (index == -1) return;

    final currentTask = _tasks[index];

    if (currentTask.status == status) return;

    final updatedTask = currentTask.copyWith(status: status);

    // Persist the status before touching the schedule.
    await _saveTask(updatedTask);

    final shouldRemoveFutureBlocks =
        status == TaskStatus.completed || status == TaskStatus.missed;

    try {
      if (shouldRemoveFutureBlocks) {
        await ScheduleRepository.instance.removeFutureScheduledTasksForTask(
          taskId,
        );
      }
    } catch (error, stackTrace) {
      // Restore the original status if schedule cleanup fails.
      try {
        await _saveTask(currentTask);
      } catch (rollbackError, rollbackStackTrace) {
        debugPrint(
          'Could not roll back task status for $taskId: '
          '$rollbackError\n$rollbackStackTrace',
        );
      }

      Error.throwWithStackTrace(error, stackTrace);
    }

    _tasks[index] = updatedTask;

    await _syncDeadlineReminder(updatedTask);

    notifyListeners();
  }

  Future<void> _saveTask(Task task) async {
    final box = Hive.box(_boxName);
    await box.put(task.id, task.toMap());
  }
}
