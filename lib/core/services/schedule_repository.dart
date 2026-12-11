import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../models/scheduled_task.dart';

class ScheduleRepository extends ChangeNotifier {
  ScheduleRepository._();

  static final ScheduleRepository instance = ScheduleRepository._();

  static const String _boxName = 'scheduled_tasks';

  final List<ScheduledTask> _scheduledTasks = [];

  bool _initialized = false;

  List<ScheduledTask> get scheduledTasks => List.unmodifiable(_scheduledTasks);

  Future<void> init() async {
    if (_initialized) {
      return;
    }

    final box = await Hive.openBox(_boxName);

    _scheduledTasks.clear();

    for (final value in box.values) {
      _scheduledTasks.add(
        ScheduledTask.fromMap(Map<String, dynamic>.from(value as Map)),
      );
    }

    _initialized = true;

    notifyListeners();
  }

  Future<void> addScheduledTask(ScheduledTask scheduledTask) async {
    final alreadyExists = _scheduledTasks.any(
      (task) => task.id == scheduledTask.id,
    );

    if (alreadyExists) {
      throw StateError(
        'A scheduled task with ID "${scheduledTask.id}" already exists.',
      );
    }

    // Save first. Only update memory after Hive succeeds.
    await _saveScheduledTask(scheduledTask);

    _scheduledTasks.add(scheduledTask);

    notifyListeners();
  }

  Future<void> addScheduledTasks(List<ScheduledTask> scheduledTasks) async {
    final box = Hive.box(_boxName);

    await _addScheduledTasks(
      scheduledTasks,
      (task) => box.put(task.id, task.toMap()),
      (id) => box.delete(id),
    );
  }

  @visibleForTesting
  Future<void> addScheduledTasksWithWriterForTesting(
    List<ScheduledTask> scheduledTasks,
    Future<void> Function(ScheduledTask task) writer, {
    Future<void> Function(String id)? rollbackDeleter,
  }) async {
    final box = Hive.box(_boxName);

    await _addScheduledTasks(
      scheduledTasks,
      writer,
      rollbackDeleter ?? (id) => box.delete(id),
    );
  }

  Future<void> _addScheduledTasks(
    List<ScheduledTask> scheduledTasks,
    Future<void> Function(ScheduledTask task) writer,
    Future<void> Function(String id) rollbackDeleter,
  ) async {
    if (scheduledTasks.isEmpty) {
      return;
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

    final savedIds = <String>[];

    try {
      for (final task in scheduledTasks) {
        await writer(task);
        savedIds.add(task.id);
      }
    } catch (error, stackTrace) {
      final rollbackErrors = <Object>[];

      for (final id in savedIds.reversed) {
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

  Future<void> updateScheduledTask(ScheduledTask updatedTask) async {
    final index = _scheduledTasks.indexWhere(
      (task) => task.id == updatedTask.id,
    );

    if (index == -1) {
      return;
    }

    // Save first. Only update memory after Hive succeeds.
    await _saveScheduledTask(updatedTask);

    _scheduledTasks[index] = updatedTask;

    notifyListeners();
  }

  Future<void> removeScheduledTask(String scheduledTaskId) async {
    final box = Hive.box(_boxName);

    await box.delete(scheduledTaskId);

    _scheduledTasks.removeWhere((task) => task.id == scheduledTaskId);

    notifyListeners();
  }

  Future<void> removeScheduledTasksForTask(String taskId) async {
    final matchingTasks = _scheduledTasks
        .where((task) => task.taskId == taskId)
        .toList();

    if (matchingTasks.isEmpty) {
      return;
    }

    final ids = matchingTasks.map((task) => task.id).toList();

    final box = Hive.box(_boxName);
    await box.deleteAll(ids);

    _scheduledTasks.removeWhere((task) => task.taskId == taskId);

    notifyListeners();
  }

  List<ScheduledTask> getScheduledTasksForDate(DateTime date) {
    final dayStart = DateTime(date.year, date.month, date.day);
    final dayEnd = dayStart.add(const Duration(days: 1));

    return _scheduledTasks.where((scheduledTask) {
      // Include blocks that overlap the requested day,
      // including sessions that continue past midnight.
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

  Future<void> removeScheduledTasksForDate(DateTime date) async {
    final tasksForDate = getScheduledTasksForDate(date);

    final box = Hive.box(_boxName);

    for (final scheduledTask in tasksForDate) {
      await box.delete(scheduledTask.id);
    }

    final idsToRemove = tasksForDate.map((task) => task.id).toSet();

    _scheduledTasks.removeWhere((task) => idsToRemove.contains(task.id));

    notifyListeners();
  }

  Future<void> clearAll() async {
    final box = Hive.box(_boxName);

    await box.clear();

    _scheduledTasks.clear();

    notifyListeners();
  }

  Future<void> _saveScheduledTask(ScheduledTask scheduledTask) async {
    final box = Hive.box(_boxName);

    await box.put(scheduledTask.id, scheduledTask.toMap());
  }

  Future<void> removeFutureScheduledTasksForTask(
    String taskId, {
    DateTime? from,
    DateTime? until,
  }) async {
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

    _scheduledTasks.removeWhere((task) {
      if (task.taskId != taskId || !task.startTime.isAfter(cutoff)) {
        return false;
      }

      return until == null || task.startTime.isBefore(until);
    });

    notifyListeners();
  }
}
