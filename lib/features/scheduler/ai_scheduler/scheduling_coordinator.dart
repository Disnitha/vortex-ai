
import '../../../core/services/interval_settings_repository.dart';
import '../../../models/scheduled_task.dart';
import '../../../models/task.dart';
import '../time_blocking/time_block.dart';
import '../time_blocking/time_blocking_engine.dart';
import 'ai_scheduler.dart';

class SchedulingCoordinator {
  SchedulingCoordinator({
    AiScheduler? scheduler,
    TimeBlockingEngine? timeBlockingEngine,
  })  : _scheduler = scheduler ?? const AiScheduler(),
        _timeBlockingEngine =
            timeBlockingEngine ?? TimeBlockingEngine();

  final AiScheduler _scheduler;
  final TimeBlockingEngine _timeBlockingEngine;

  final IntervalSettingsRepository _intervalSettingsRepository =
      IntervalSettingsRepository.instance;

  List<TimeBlock> generateSchedule({
    bool enableBreaks = false,
    required List<Task> tasks,
    required DateTime availableStart,
    required DateTime availableEnd,
    List<TimeBlock> existingBlocks = const [],
    bool preserveTaskOrder = false,
  }) {
    final settings = _intervalSettingsRepository.settings;
    final shouldAddBreaks = enableBreaks && settings.breaksEnabled;

    final prioritizedTasks = preserveTaskOrder
        ? [...tasks]
        : _scheduler.prioritizeTasks(tasks);

    final scheduledBlocks = <TimeBlock>[
      ...existingBlocks,
    ];

    final remainingTasks = <Task>[
      ...prioritizedTasks,
    ];

    int? lastTaskDuration;
    var accumulatedWorkMinutes = 0;
    var completedSessions = 0;

    while (remainingTasks.isNotEmpty) {
      final task = _selectNextTask(
        remainingTasks: remainingTasks,
        lastTaskDuration: lastTaskDuration,
        preserveTaskOrder: preserveTaskOrder,
      );

      if (task == null) {
        break;
      }

      final timeBlock = _timeBlockingEngine.findAvailableSlot(
        task: task,
        availableStart: availableStart,
        availableEnd: availableEnd,
        existingBlocks: scheduledBlocks,
      );

      remainingTasks.remove(task);

      if (timeBlock == null) {
        continue;
      }

      // Never schedule a task beyond its deadline.
      if (task.deadline != null &&
          timeBlock.endTime.isAfter(task.deadline!)) {
        continue;
      }

      scheduledBlocks.add(timeBlock);
      accumulatedWorkMinutes += task.estimatedMinutes;
      lastTaskDuration = task.estimatedMinutes;

      if (!shouldAddBreaks ||
          remainingTasks.isEmpty ||
          accumulatedWorkMinutes < settings.workDurationMinutes) {
        continue;
      }

      final isLongBreak =
          (completedSessions + 1) %
                  settings.sessionsBeforeLongBreak ==
              0;

      final breakMinutes = isLongBreak
          ? settings.longBreakMinutes
          : settings.shortBreakMinutes;

      if (breakMinutes <= 0) {
        accumulatedWorkMinutes = 0;
        completedSessions++;
        continue;
      }

      final breakStart = timeBlock.endTime;
      final breakEnd = breakStart.add(
        Duration(minutes: breakMinutes),
      );

      final breakBlock = TimeBlock(
        id: 'break_${breakStart.millisecondsSinceEpoch}',
        taskId: '',
        startTime: breakStart,
        endTime: breakEnd,
        blockType: isLongBreak
            ? ScheduledBlockType.longBreak
            : ScheduledBlockType.shortBreak,
      );

      final fitsAvailableTime =
          !breakEnd.isAfter(availableEnd);

      final conflictsWithExistingBlock = scheduledBlocks.any(
        (block) => breakBlock.overlaps(block),
      );

      if (!fitsAvailableTime || conflictsWithExistingBlock) {
        continue;
      }

      scheduledBlocks.add(breakBlock);
      accumulatedWorkMinutes = 0;
      completedSessions++;
    }

    return scheduledBlocks;
  }

  Task? _selectNextTask({
    required List<Task> remainingTasks,
    required int? lastTaskDuration,
    required bool preserveTaskOrder,
  }) {
    if (remainingTasks.isEmpty) {
      return null;
    }

    if (preserveTaskOrder) {
      return remainingTasks.first;
    }

    // Deadline tasks always take priority.
    final deadlineTasks = remainingTasks.where(
      (task) => task.deadline != null,
    ).toList();

    if (deadlineTasks.isNotEmpty) {
      deadlineTasks.sort((a, b) {
        return a.deadline!.compareTo(b.deadline!);
      });

      return deadlineTasks.first;
    }

    // After a long task, prefer a shorter task.
    if (lastTaskDuration != null && lastTaskDuration >= 90) {
      final shorterTasks = remainingTasks.where((task) {
        return task.estimatedMinutes < lastTaskDuration;
      }).toList();

      if (shorterTasks.isNotEmpty) {
        shorterTasks.sort((a, b) {
          return a.estimatedMinutes.compareTo(
            b.estimatedMinutes,
          );
        });

        return shorterTasks.first;
      }
    }

    return remainingTasks.first;
  }
}