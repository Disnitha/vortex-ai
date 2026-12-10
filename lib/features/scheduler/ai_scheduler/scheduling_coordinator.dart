import '../../../core/services/interval_settings_repository.dart';
import '../../../models/scheduled_task.dart';
import '../../../models/task.dart';
import '../time_blocking/time_block.dart';
import '../time_blocking/time_blocking_engine.dart';
import '../time_blocking/interval_engine.dart';
import 'ai_scheduler.dart';

class SchedulingCoordinator {
  SchedulingCoordinator({
    AiScheduler? scheduler,
    TimeBlockingEngine? timeBlockingEngine,
  }) : _scheduler = scheduler ?? const AiScheduler(),
       _timeBlockingEngine = timeBlockingEngine ?? TimeBlockingEngine();

  final IntervalEngine _intervalEngine = const IntervalEngine();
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

    final eligibleTasks = tasks
        .where(
          (task) =>
              task.status == TaskStatus.pending ||
              task.status == TaskStatus.inProgress,
        )
        .toList();

    final prioritizedTasks = preserveTaskOrder
        ? eligibleTasks
        : _scheduler.prioritizeTasks(eligibleTasks);

    final scheduledBlocks = <TimeBlock>[...existingBlocks];
    final remainingTasks = <Task>[...prioritizedTasks];

    int? lastTaskDuration;
    var completedSessions = 0;

    while (remainingTasks.isNotEmpty) {
      final task = _selectNextTask(
        remainingTasks: remainingTasks,
        lastTaskDuration: lastTaskDuration,
        preserveTaskOrder: preserveTaskOrder,
        availableStart: availableStart,
        availableEnd: availableEnd,
        scheduledBlocks: scheduledBlocks,
      );

      if (task == null) break;
      remainingTasks.remove(task);

      if (!shouldAddBreaks) {
        final block = _timeBlockingEngine.findAvailableSlot(
          task: task,
          availableStart: availableStart,
          availableEnd: availableEnd,
          existingBlocks: scheduledBlocks,
        );

        if (block == null ||
            (task.deadline != null && block.endTime.isAfter(task.deadline!))) {
          continue;
        }

        scheduledBlocks.add(block);
        lastTaskDuration = task.estimatedMinutes;
        continue;
      }

      var remainingWorkMinutes = task.estimatedMinutes;
      var segmentStart = availableStart;
      var taskWasScheduled = false;
      var taskCompletedSessions = completedSessions;
      final taskBlocks = <TimeBlock>[];

      while (remainingWorkMinutes > 0) {
        final sessionMinutes = _intervalEngine.nextWorkSessionMinutes(
          remainingWorkMinutes: remainingWorkMinutes,
          settings: settings,
        );

        final sessionTask = Task(
          id: task.id,
          title: task.title,
          estimatedMinutes: sessionMinutes,
          priority: task.priority,
          createdAt: task.createdAt,
          deadline: task.deadline,
          category: task.category,
          status: task.status,
        );

        final block = _timeBlockingEngine.findAvailableSlot(
          task: sessionTask,
          availableStart: segmentStart,
          availableEnd: availableEnd,
          existingBlocks: scheduledBlocks,
        );

        if (block == null ||
            (task.deadline != null && block.endTime.isAfter(task.deadline!))) {
          break;
        }

        final sessionBlock = block.copyWith(
          id: '${task.id}_${block.startTime.millisecondsSinceEpoch}',
        );
        taskBlocks.add(sessionBlock);
        taskWasScheduled = true;
        remainingWorkMinutes -= sessionMinutes;
        segmentStart = sessionBlock.endTime;

        if (remainingWorkMinutes <= 0) break;

        final isLongBreak =
            (taskCompletedSessions + 1) % settings.sessionsBeforeLongBreak == 0;
        final breakMinutes = isLongBreak
            ? settings.longBreakMinutes
            : settings.shortBreakMinutes;

        if (breakMinutes <= 0) {
          taskCompletedSessions++;
          continue;
        }

        final breakStart = sessionBlock.endTime;

        final breakTask = Task(
          id: 'break_${breakStart.millisecondsSinceEpoch}',
          title: 'Break',
          estimatedMinutes: breakMinutes,
          createdAt: breakStart,
        );

        final breakSlot = _timeBlockingEngine.findAvailableSlot(
          task: breakTask,
          availableStart: breakStart,
          availableEnd: availableEnd,
          existingBlocks: [...scheduledBlocks, ...taskBlocks],
        );

        if (breakSlot == null ||
            (task.deadline != null &&
                breakSlot.endTime.isAfter(task.deadline!))) {
          break;
        }

        final breakBlock = TimeBlock(
          id: 'break_${breakSlot.startTime.millisecondsSinceEpoch}',
          taskId: '',
          startTime: breakSlot.startTime,
          endTime: breakSlot.endTime,
          blockType: isLongBreak
              ? ScheduledBlockType.longBreak
              : ScheduledBlockType.shortBreak,
        );

        taskBlocks.add(breakBlock);
        taskCompletedSessions++;
        segmentStart = breakBlock.endTime;
      }

      if (taskWasScheduled && remainingWorkMinutes <= 0) {
        scheduledBlocks.addAll(taskBlocks);
        completedSessions = taskCompletedSessions;
        lastTaskDuration = task.estimatedMinutes;
      }
    }

    return scheduledBlocks;
  }

  Task? _selectNextTask({
    required List<Task> remainingTasks,
    required int? lastTaskDuration,
    required bool preserveTaskOrder,
    required DateTime availableStart,
    required DateTime availableEnd,
    required List<TimeBlock> scheduledBlocks,
  }) {
    if (remainingTasks.isEmpty) return null;
    if (preserveTaskOrder) return remainingTasks.first;

    Task? bestTask;
    var bestScore = -1;
    DateTime? bestProjectedEnd;

    for (final task in remainingTasks) {
      final projectedBlock = _timeBlockingEngine.findAvailableSlot(
        task: task,
        availableStart: availableStart,
        availableEnd: availableEnd,
        existingBlocks: scheduledBlocks,
      );

      final projectedEnd = projectedBlock?.endTime;

      var score = task.priority.index;

      if (task.deadline != null && projectedEnd != null) {
        final slack = task.deadline!.difference(projectedEnd);

        if (!slack.isNegative) {
          if (slack <= const Duration(hours: 1)) {
            score += 4;
          } else if (slack <= const Duration(hours: 6)) {
            score += 3;
          } else if (slack <= const Duration(hours: 24)) {
            score += 2;
          } else if (slack <= const Duration(hours: 72)) {
            score += 1;
          }
        }
      }

      if (bestTask == null ||
          score > bestScore ||
          (score == bestScore &&
              projectedEnd != null &&
              (bestProjectedEnd == null ||
                  projectedEnd.isBefore(bestProjectedEnd)))) {
        bestTask = task;
        bestScore = score;
        bestProjectedEnd = projectedEnd;
      }
    }

    if (bestTask == null) return null;

    if (lastTaskDuration != null && lastTaskDuration >= 90) {
      final equallyScoredShorterTasks = remainingTasks.where((task) {
        if (task.estimatedMinutes >= lastTaskDuration) return false;

        final block = _timeBlockingEngine.findAvailableSlot(
          task: task,
          availableStart: availableStart,
          availableEnd: availableEnd,
          existingBlocks: scheduledBlocks,
        );

        final end = block?.endTime;
        var score = task.priority.index;

        if (task.deadline != null && end != null) {
          final slack = task.deadline!.difference(end);

          if (!slack.isNegative) {
            if (slack <= const Duration(hours: 1)) {
              score += 4;
            } else if (slack <= const Duration(hours: 6)) {
              score += 3;
            } else if (slack <= const Duration(hours: 24)) {
              score += 2;
            } else if (slack <= const Duration(hours: 72)) {
              score += 1;
            }
          }
        }

        return score == bestScore;
      }).toList();

      if (equallyScoredShorterTasks.isNotEmpty) {
        equallyScoredShorterTasks.sort(
          (a, b) => a.estimatedMinutes.compareTo(b.estimatedMinutes),
        );
        return equallyScoredShorterTasks.first;
      }
    }

    return bestTask;
  }
}
