import '../../../core/services/interval_settings_repository.dart';
import '../../../models/interval_settings.dart';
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
    if (!availableEnd.isAfter(availableStart)) {
      return [...existingBlocks];
    }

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
        enableBreaks: shouldAddBreaks,
        settings: settings,
        completedSessions: completedSessions,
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

      if (task.estimatedMinutes <= 0) {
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
          existingBlocks: [...scheduledBlocks, ...taskBlocks],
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

        // Every completed work session advances the interval counter,
        // including the final session of this task.
        taskCompletedSessions++;

        // Do not add a break after the final work session of this task.
        if (remainingWorkMinutes <= 0) {
          break;
        }

        final isLongBreak =
            taskCompletedSessions % settings.sessionsBeforeLongBreak == 0;

        final breakMinutes = isLongBreak
            ? settings.longBreakMinutes
            : settings.shortBreakMinutes;

        if (breakMinutes <= 0) {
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
          taskId: task.id,
          startTime: breakSlot.startTime,
          endTime: breakSlot.endTime,
          blockType: isLongBreak
              ? ScheduledBlockType.longBreak
              : ScheduledBlockType.shortBreak,
        );

        taskBlocks.add(breakBlock);
        segmentStart = breakBlock.endTime;
      }

      // Keep the task's work and breaks only when all its work is scheduled.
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
    required bool enableBreaks,
    required IntervalSettings settings,
    required int completedSessions,
  }) {
    if (remainingTasks.isEmpty) return null;
    if (preserveTaskOrder) return remainingTasks.first;

    Task? bestTask;
    var bestScore = -1;
    DateTime? bestProjectedEnd;

    for (final task in remainingTasks) {
      final projectedEnd = _projectTaskEndTime(
        task: task,
        availableStart: availableStart,
        availableEnd: availableEnd,
        existingBlocks: scheduledBlocks,
        enableBreaks: enableBreaks,
        settings: settings,
        completedSessions: completedSessions,
      );

      var score = task.priority.index;

      if (task.deadline != null && projectedEnd != null) {
        score += _deadlineUrgencyBonus(
          deadline: task.deadline!,
          projectedEnd: projectedEnd,
        );
      }

      final sameScore = score == bestScore;
      final betterScore = score > bestScore;

      final slackComparison = bestTask == null
          ? 0
          : _compareDeadlineSlack(
              candidate: task,
              candidateProjectedEnd: projectedEnd,
              current: bestTask,
              currentProjectedEnd: bestProjectedEnd,
            );

      final tighterDeadline = sameScore && slackComparison < 0;

      final sameSlack = sameScore && slackComparison == 0;

      final earlierCompletion =
          sameSlack &&
          projectedEnd != null &&
          (bestProjectedEnd == null || projectedEnd.isBefore(bestProjectedEnd));

      if (bestTask == null ||
          betterScore ||
          tighterDeadline ||
          earlierCompletion) {
        bestTask = task;
        bestScore = score;
        bestProjectedEnd = projectedEnd;
      }
    }

    if (bestTask == null) return null;

    // Balance long work sessions without overriding priority or deadline slack.
    if (lastTaskDuration != null && lastTaskDuration >= 90) {
      final shorterTasks = <Task>[];

      for (final task in remainingTasks) {
        if (task.estimatedMinutes >= lastTaskDuration) continue;

        final projectedEnd = _projectTaskEndTime(
          task: task,
          availableStart: availableStart,
          availableEnd: availableEnd,
          existingBlocks: scheduledBlocks,
          enableBreaks: enableBreaks,
          settings: settings,
          completedSessions: completedSessions,
        );

        // Never choose an infeasible task through workload balancing.
        if (projectedEnd == null) continue;

        var score = task.priority.index;

        if (task.deadline != null) {
          score += _deadlineUrgencyBonus(
            deadline: task.deadline!,
            projectedEnd: projectedEnd,
          );
        }

        if (score != bestScore) continue;

        final slackComparison = _compareDeadlineSlack(
          candidate: task,
          candidateProjectedEnd: projectedEnd,
          current: bestTask,
          currentProjectedEnd: bestProjectedEnd,
        );

        if (slackComparison == 0) {
          shorterTasks.add(task);
        }
      }

      if (shorterTasks.isNotEmpty) {
        shorterTasks.sort(
          (a, b) => a.estimatedMinutes.compareTo(b.estimatedMinutes),
        );

        return shorterTasks.first;
      }
    }

    return bestTask;
  }

  DateTime? _projectTaskEndTime({
    required Task task,
    required DateTime availableStart,
    required DateTime availableEnd,
    required List<TimeBlock> existingBlocks,
    required bool enableBreaks,
    required IntervalSettings settings,
    required int completedSessions,
  }) {
    if (task.estimatedMinutes <= 0) return null;

    if (!enableBreaks) {
      final block = _timeBlockingEngine.findAvailableSlot(
        task: task,
        availableStart: availableStart,
        availableEnd: availableEnd,
        existingBlocks: existingBlocks,
      );

      if (block == null ||
          (task.deadline != null && block.endTime.isAfter(task.deadline!))) {
        return null;
      }

      return block.endTime;
    }

    var remainingWorkMinutes = task.estimatedMinutes;
    var segmentStart = availableStart;
    var projectedSessions = completedSessions;
    final projectedBlocks = <TimeBlock>[];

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
        existingBlocks: [...existingBlocks, ...projectedBlocks],
      );

      if (block == null ||
          (task.deadline != null && block.endTime.isAfter(task.deadline!))) {
        return null;
      }

      final sessionBlock = block.copyWith(
        id: '${task.id}_${block.startTime.millisecondsSinceEpoch}',
      );

      projectedBlocks.add(sessionBlock);
      remainingWorkMinutes -= sessionMinutes;
      segmentStart = sessionBlock.endTime;
      projectedSessions++;

      if (remainingWorkMinutes <= 0) {
        return sessionBlock.endTime;
      }

      final isLongBreak =
          projectedSessions % settings.sessionsBeforeLongBreak == 0;

      final breakMinutes = isLongBreak
          ? settings.longBreakMinutes
          : settings.shortBreakMinutes;

      if (breakMinutes <= 0) {
        continue;
      }

      final breakStart = sessionBlock.endTime;

      final breakTask = Task(
        id: 'projected_break_${breakStart.millisecondsSinceEpoch}',
        title: 'Break',
        estimatedMinutes: breakMinutes,
        createdAt: breakStart,
      );

      final breakSlot = _timeBlockingEngine.findAvailableSlot(
        task: breakTask,
        availableStart: breakStart,
        availableEnd: availableEnd,
        existingBlocks: [...existingBlocks, ...projectedBlocks],
      );

      if (breakSlot == null ||
          (task.deadline != null &&
              breakSlot.endTime.isAfter(task.deadline!))) {
        return null;
      }

      projectedBlocks.add(
        TimeBlock(
          id: 'projected_break_${breakSlot.startTime.millisecondsSinceEpoch}',
          taskId: task.id,
          startTime: breakSlot.startTime,
          endTime: breakSlot.endTime,
          blockType: isLongBreak
              ? ScheduledBlockType.longBreak
              : ScheduledBlockType.shortBreak,
        ),
      );

      segmentStart = breakSlot.endTime;
    }

    return null;
  }

  int _compareDeadlineSlack({
    required Task candidate,
    required DateTime? candidateProjectedEnd,
    required Task current,
    required DateTime? currentProjectedEnd,
  }) {
    final candidateDeadline = candidate.deadline;
    final currentDeadline = current.deadline;

    // A task without a deadline has no deadline urgency.
    if (candidateDeadline == null && currentDeadline == null) {
      return 0;
    }
    if (candidateDeadline != null && currentDeadline == null) {
      return -1;
    }
    if (candidateDeadline == null && currentDeadline != null) {
      return 1;
    }

    // Only compare slack when both tasks have feasible projections.
    if (candidateProjectedEnd == null || currentProjectedEnd == null) {
      return 0;
    }

    final candidateSlack = candidateDeadline!.difference(candidateProjectedEnd);
    final currentSlack = currentDeadline!.difference(currentProjectedEnd);

    // Negative means the candidate has less remaining slack.
    return candidateSlack.compareTo(currentSlack);
  }

  int _deadlineUrgencyBonus({
    required DateTime deadline,
    required DateTime projectedEnd,
  }) {
    final slack = deadline.difference(projectedEnd);

    if (slack.isNegative) return 0;

    if (slack <= const Duration(hours: 1)) {
      return 4;
    } else if (slack <= const Duration(hours: 6)) {
      return 3;
    } else if (slack <= const Duration(hours: 24)) {
      return 2;
    } else if (slack <= const Duration(hours: 72)) {
      return 1;
    }

    return 0;
  }
}
