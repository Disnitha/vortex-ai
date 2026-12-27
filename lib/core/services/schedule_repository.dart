import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../models/scheduled_task.dart';
import '../../models/task.dart';

class ScheduleRepository extends ChangeNotifier {
  ScheduleRepository._();

  static final ScheduleRepository instance = ScheduleRepository._();

  static const String _boxName = 'scheduled_tasks';

  final List<ScheduledTask> _scheduledTasks = [];

  bool _initialized = false;

  Future<void> _operationQueue = Future<void>.value();
  Future<void> Function(String taskId)? _taskEligibilityValidator;

  void configureTaskEligibilityValidator(
    Future<void> Function(String taskId)? validator,
  ) {
    _taskEligibilityValidator = validator;
  }

  Future<void> _validateTaskEligibility(String taskId) async {
    await _taskEligibilityValidator?.call(taskId);
  }

  List<ScheduledTask> get scheduledTasks => List.unmodifiable(_scheduledTasks);

  Future<T> _runSerialized<T>(Future<T> Function() operation) {
    final result = _operationQueue.then((_) => operation());

    // Recover the queue after a failed operation while preserving the
    // original error for the caller.
    _operationQueue = result.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {},
    );

    return result;
  }

  Future<void> init() {
    return _runSerialized(() async {
      if (_initialized) return;

      final box = await Hive.openBox(_boxName);

      _scheduledTasks.clear();

      for (final value in box.values) {
        _scheduledTasks.add(
          ScheduledTask.fromMap(Map<String, dynamic>.from(value as Map)),
        );
      }

      _initialized = true;

      notifyListeners();
    });
  }

  Future<void> reconcileTaskSchedules(
    Map<String, TaskStatus> taskStatuses, {
    DateTime? from,
  }) {
    final statusSnapshot = Map<String, TaskStatus>.of(taskStatuses);

    return _runSerialized(() async {
      final cutoff = from ?? DateTime.now();

      final matchingTasks = _scheduledTasks.where((scheduledTask) {
        final status = statusSnapshot[scheduledTask.taskId];

        // Remove every block belonging to a missing task.
        if (status == null) return true;

        // Completed tasks retain past and ongoing blocks.
        // Missed tasks may have deliberately rescheduled blocks.
        if (status != TaskStatus.completed) return false;

        return scheduledTask.startTime.isAfter(cutoff);
      }).toList();

      if (matchingTasks.isEmpty) return;

      final ids = matchingTasks.map((task) => task.id).toList();

      await Hive.box(_boxName).deleteAll(ids);

      final idsToRemove = ids.toSet();
      _scheduledTasks.removeWhere((task) => idsToRemove.contains(task.id));

      notifyListeners();
    });
  }

  Future<void> addScheduledTask(ScheduledTask scheduledTask) {
    return _runSerialized(() async {
      await _validateTaskEligibility(scheduledTask.taskId);

      final alreadyExists = _scheduledTasks.any(
        (task) => task.id == scheduledTask.id,
      );

      if (alreadyExists || Hive.box(_boxName).containsKey(scheduledTask.id)) {
        throw StateError(
          'A scheduled task with ID "${scheduledTask.id}" already exists.',
        );
      }

      await _saveScheduledTask(scheduledTask);

      _scheduledTasks.add(scheduledTask);

      notifyListeners();
    });
  }

  Future<void> addScheduledTasks(List<ScheduledTask> scheduledTasks) {
    final tasksToAdd = List<ScheduledTask>.of(scheduledTasks);

    return _runSerialized(() async {
      final box = Hive.box(_boxName);

      await _addScheduledTasks(
        tasksToAdd,
        (task) => box.put(task.id, task.toMap()),
        (id) => box.delete(id),
      );
    });
  }

  @visibleForTesting
  Future<void> addScheduledTasksWithWriterForTesting(
    List<ScheduledTask> scheduledTasks,
    Future<void> Function(ScheduledTask task) writer, {
    Future<void> Function(String id)? rollbackDeleter,
  }) {
    final tasksToAdd = List<ScheduledTask>.of(scheduledTasks);

    return _runSerialized(() async {
      final box = Hive.box(_boxName);

      await _addScheduledTasks(
        tasksToAdd,
        writer,
        rollbackDeleter ?? (id) => box.delete(id),
      );
    });
  }

  Future<void> _addScheduledTasks(
    List<ScheduledTask> scheduledTasks,
    Future<void> Function(ScheduledTask task) writer,
    Future<void> Function(String id) rollbackDeleter,
  ) async {
    if (scheduledTasks.isEmpty) return;
    for (final task in scheduledTasks) {
      await _validateTaskEligibility(task.taskId);
    }

    final box = Hive.box(_boxName);
    final existingIds = _scheduledTasks.map((task) => task.id).toSet();
    final batchIds = <String>{};

    for (final task in scheduledTasks) {
      if (existingIds.contains(task.id) ||
          box.containsKey(task.id) ||
          !batchIds.add(task.id)) {
        throw StateError(
          'A scheduled task with ID "${task.id}" already exists.',
        );
      }
    }

    final attemptedIds = <String>[];

    try {
      for (final task in scheduledTasks) {
        // Record before writing: a writer may persist and then throw.
        attemptedIds.add(task.id);
        await writer(task);
      }
    } catch (error, stackTrace) {
      final rollbackErrors = <Object>[];

      for (final id in attemptedIds.reversed) {
        try {
          await rollbackDeleter(id);
        } catch (rollbackError) {
          rollbackErrors.add(rollbackError);
        }
      }

      if (rollbackErrors.isNotEmpty) {
        Error.throwWithStackTrace(
          StateError(
            'Batch saving failed. Some rollback operations also failed: '
            '${rollbackErrors.join('; ')}. Original error: $error',
          ),
          stackTrace,
        );
      }

      Error.throwWithStackTrace(error, stackTrace);
    }

    _scheduledTasks.addAll(scheduledTasks);

    notifyListeners();
  }

  Future<void> updateScheduledTask(ScheduledTask updatedTask) {
    return _runSerialized(() async {
      final index = _scheduledTasks.indexWhere(
        (task) => task.id == updatedTask.id,
      );

      if (index == -1) return;

      await _validateTaskEligibility(updatedTask.taskId);

      await _saveScheduledTask(updatedTask);

      _scheduledTasks[index] = updatedTask;

      notifyListeners();
    });
  }

  Future<void> removeScheduledTask(String scheduledTaskId) {
    return _runSerialized(() async {
      final box = Hive.box(_boxName);

      await box.delete(scheduledTaskId);

      _scheduledTasks.removeWhere((task) => task.id == scheduledTaskId);

      notifyListeners();
    });
  }

  Future<void> removeScheduledTasksForTask(String taskId) {
    return _runSerialized(() async {
      final matchingTasks = _scheduledTasks
          .where((task) => task.taskId == taskId)
          .toList();

      if (matchingTasks.isEmpty) return;

      final ids = matchingTasks.map((task) => task.id).toList();
      final box = Hive.box(_boxName);

      await box.deleteAll(ids);

      _scheduledTasks.removeWhere((task) => task.taskId == taskId);

      notifyListeners();
    });
  }

  List<ScheduledTask> getScheduledTasksForDate(DateTime date) {
    final dayStart = DateTime(date.year, date.month, date.day);
    final dayEnd = dayStart.add(const Duration(days: 1));

    return _scheduledTasks.where((scheduledTask) {
      return scheduledTask.startTime.isBefore(dayEnd) &&
          scheduledTask.endTime.isAfter(dayStart);
    }).toList();
  }

  ScheduledTask? getScheduledTaskForTask(String taskId) {
    for (final scheduledTask in _scheduledTasks) {
      if (scheduledTask.taskId == taskId) {
        return scheduledTask;
      }
    }

    return null;
  }

  Future<void> removeScheduledTasksForDate(DateTime date) {
    return _runSerialized(() async {
      final tasksForDate = getScheduledTasksForDate(date);

      if (tasksForDate.isEmpty) return;

      final ids = tasksForDate.map((task) => task.id).toList();
      final box = Hive.box(_boxName);

      await box.deleteAll(ids);

      final idsToRemove = ids.toSet();

      _scheduledTasks.removeWhere((task) => idsToRemove.contains(task.id));

      notifyListeners();
    });
  }

  Future<void> clearAll() {
    return _runSerialized(() async {
      final box = Hive.box(_boxName);

      await box.clear();

      _scheduledTasks.clear();

      notifyListeners();
    });
  }

  Future<void> _saveScheduledTask(ScheduledTask scheduledTask) async {
    final box = Hive.box(_boxName);

    await box.put(scheduledTask.id, scheduledTask.toMap());
  }

  Future<void> removeFutureScheduledTasksForTask(
    String taskId, {
    DateTime? from,
    DateTime? until,
  }) {
    return _runSerialized(() async {
      final cutoff = from ?? DateTime.now();

      final matchingTasks = _scheduledTasks.where((task) {
        if (task.taskId != taskId || !task.startTime.isAfter(cutoff)) {
          return false;
        }

        return until == null || task.startTime.isBefore(until);
      }).toList();

      if (matchingTasks.isEmpty) return;

      final ids = matchingTasks.map((task) => task.id).toList();
      final box = Hive.box(_boxName);

      await box.deleteAll(ids);

      final idsToRemove = ids.toSet();

      _scheduledTasks.removeWhere((task) => idsToRemove.contains(task.id));

      notifyListeners();
    });
  }
}
