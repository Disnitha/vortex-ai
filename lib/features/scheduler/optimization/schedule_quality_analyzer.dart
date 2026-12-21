import '../../../models/task.dart';
import '../time_blocking/time_block.dart';

class ScheduleQualityResult {
  final int taskCoverage;
  final int deadlineSafety;
  final int priorityFulfilment;
  final int conflictScore;
  final int workloadBalance;
  final int timeUtilization;
  final int overallScore;

  const ScheduleQualityResult({
    required this.taskCoverage,
    required this.deadlineSafety,
    required this.priorityFulfilment,
    required this.conflictScore,
    required this.workloadBalance,
    required this.timeUtilization,
    required this.overallScore,
  });
}

class ScheduleQualityAnalyzer {
  ScheduleQualityResult analyze({
    required List<Task> tasks,
    required List<TimeBlock> scheduledBlocks,
    required DateTime availableStart,
    required DateTime availableEnd,
  }) {
    final taskCoverage = _calculateTaskCoverage(
      tasks,
      scheduledBlocks,
      availableStart,
      availableEnd,
    );

    final deadlineSafety = _calculateDeadlineSafety(
      tasks,
      scheduledBlocks,
      availableStart,
      availableEnd,
    );

    final priorityFulfilment = _calculatePriorityFulfilment(
      tasks,
      scheduledBlocks,
      availableStart,
      availableEnd,
    );

    final conflictScore = _calculateConflictScore(
      scheduledBlocks,
      availableStart,
      availableEnd,
    );

    final workloadBalance = _calculateWorkloadBalance(
      scheduledBlocks,
      tasks,
      availableStart,
      availableEnd,
    );

    final timeUtilization = _calculateTimeUtilization(
      scheduledBlocks,
      availableStart,
      availableEnd,
    );

    final overallScore = _calculateOverallScore(
      taskCoverage: taskCoverage,
      deadlineSafety: deadlineSafety,
      conflictScore: conflictScore,
      workloadBalance: workloadBalance,
      timeUtilization: timeUtilization,
      priorityFulfilment: priorityFulfilment,
    );

    return ScheduleQualityResult(
      taskCoverage: taskCoverage,
      deadlineSafety: deadlineSafety,
      conflictScore: conflictScore,
      workloadBalance: workloadBalance,
      timeUtilization: timeUtilization,
      overallScore: overallScore,
      priorityFulfilment: priorityFulfilment,
    );
  }

  int _calculateTaskCoverage(
    List<Task> tasks,
    List<TimeBlock> scheduledBlocks,
    DateTime availableStart,
    DateTime availableEnd,
  ) {
    final activeTasks = tasks
        .where(
          (task) =>
              task.status == TaskStatus.pending ||
              task.status == TaskStatus.inProgress,
        )
        .toList();

    if (activeTasks.isEmpty) {
      return 100;
    }

    if (!availableEnd.isAfter(availableStart)) {
      return 0;
    }

    var totalCoverage = 0.0;

    for (final task in activeTasks) {
      final estimatedMinutes = task.estimatedMinutes;

      if (estimatedMinutes <= 0) {
        totalCoverage += 100;
        continue;
      }

      final taskBlocks =
          scheduledBlocks
              .where(
                (block) =>
                    block.taskId == task.id &&
                    !block.isBreak &&
                    !block.isExternal &&
                    block.duration.inMinutes > 0,
              )
              .toList()
            ..sort((a, b) => a.startTime.compareTo(b.startTime));

      var scheduledMinutes = 0;
      DateTime? occupiedEnd;

      for (final block in taskBlocks) {
        final clippedStart = block.startTime.isBefore(availableStart)
            ? availableStart
            : block.startTime;

        final clippedEnd = block.endTime.isAfter(availableEnd)
            ? availableEnd
            : block.endTime;

        if (!clippedEnd.isAfter(clippedStart)) {
          continue;
        }

        if (occupiedEnd == null || clippedStart.isAfter(occupiedEnd)) {
          scheduledMinutes += clippedEnd.difference(clippedStart).inMinutes;
          occupiedEnd = clippedEnd;
        } else if (clippedEnd.isAfter(occupiedEnd)) {
          scheduledMinutes += clippedEnd.difference(occupiedEnd).inMinutes;
          occupiedEnd = clippedEnd;
        }
      }

      final coverage = (scheduledMinutes / estimatedMinutes * 100).clamp(
        0,
        100,
      );

      totalCoverage += coverage;
    }

    return (totalCoverage / activeTasks.length).round().clamp(0, 100);
  }

  int _calculateDeadlineSafety(
    List<Task> tasks,
    List<TimeBlock> scheduledBlocks,
    DateTime availableStart,
    DateTime availableEnd,
  ) {
    final tasksWithDeadlines = tasks
        .where(
          (task) =>
              task.deadline != null &&
              (task.status == TaskStatus.pending ||
                  task.status == TaskStatus.inProgress),
        )
        .toList();

    if (tasksWithDeadlines.isEmpty) {
      return 100;
    }

    if (!availableEnd.isAfter(availableStart)) {
      return 0;
    }

    var safeTasks = 0;

    for (final task in tasksWithDeadlines) {
      final taskBlocks =
          scheduledBlocks
              .where(
                (block) =>
                    block.taskId == task.id &&
                    !block.isBreak &&
                    !block.isExternal &&
                    block.duration.inMinutes > 0 &&
                    block.startTime.isBefore(availableEnd) &&
                    block.endTime.isAfter(availableStart),
              )
              .map((block) {
                final clippedStart = block.startTime.isBefore(availableStart)
                    ? availableStart
                    : block.startTime;

                final clippedEnd = block.endTime.isAfter(availableEnd)
                    ? availableEnd
                    : block.endTime;

                return (start: clippedStart, end: clippedEnd);
              })
              .where((block) => block.end.isAfter(block.start))
              .toList()
            ..sort((a, b) => a.start.compareTo(b.start));

      if (taskBlocks.isEmpty) {
        continue;
      }

      var scheduledMinutes = 0;
      var occupiedStart = taskBlocks.first.start;
      var occupiedEnd = taskBlocks.first.end;

      for (final block in taskBlocks.skip(1)) {
        if (!block.start.isAfter(occupiedEnd)) {
          if (block.end.isAfter(occupiedEnd)) {
            occupiedEnd = block.end;
          }
        } else {
          scheduledMinutes += occupiedEnd.difference(occupiedStart).inMinutes;

          occupiedStart = block.start;
          occupiedEnd = block.end;
        }
      }

      scheduledMinutes += occupiedEnd.difference(occupiedStart).inMinutes;

      final fullyScheduled =
          task.estimatedMinutes <= 0 ||
          scheduledMinutes >= task.estimatedMinutes;

      final completedBeforeDeadline = !occupiedEnd.isAfter(task.deadline!);

      if (fullyScheduled && completedBeforeDeadline) {
        safeTasks++;
      }
    }

    return ((safeTasks / tasksWithDeadlines.length) * 100).round().clamp(
      0,
      100,
    );
  }

  int _calculatePriorityFulfilment(
    List<Task> tasks,
    List<TimeBlock> scheduledBlocks,
    DateTime availableStart,
    DateTime availableEnd,
  ) {
    if (!availableEnd.isAfter(availableStart)) {
      return 0;
    }

    final activeTasks = tasks
        .where(
          (task) =>
              task.status == TaskStatus.pending ||
              task.status == TaskStatus.inProgress,
        )
        .toList();

    if (activeTasks.length < 2) {
      return 100;
    }

    final taskStartTimes = <String, DateTime>{};

    for (final task in activeTasks) {
      final taskBlocks = scheduledBlocks.where((block) {
        return block.taskId == task.id &&
            !block.isBreak &&
            !block.isExternal &&
            block.duration.inMinutes > 0 &&
            block.startTime.isBefore(availableEnd) &&
            block.endTime.isAfter(availableStart);
      }).toList();

      if (taskBlocks.isEmpty) {
        continue;
      }

      final firstBlock = taskBlocks.reduce(
        (a, b) => a.startTime.isBefore(b.startTime) ? a : b,
      );

      taskStartTimes[task.id] = firstBlock.startTime.isBefore(availableStart)
          ? availableStart
          : firstBlock.startTime;
    }

    int calculateEffectivePriority(Task task) {
      var score = task.priority.index;

      if (task.deadline == null) {
        return score;
      }

      final estimatedCompletion = availableStart.add(
        Duration(minutes: task.estimatedMinutes),
      );

      final slack = task.deadline!.difference(estimatedCompletion);

      if (slack <= const Duration(hours: 1)) {
        score += 4;
      } else if (slack <= const Duration(hours: 6)) {
        score += 3;
      } else if (slack <= const Duration(hours: 24)) {
        score += 2;
      } else if (slack <= const Duration(hours: 72)) {
        score += 1;
      }

      return score;
    }

    var totalPairs = 0;
    var correctlyOrderedPairs = 0;

    for (var i = 0; i < activeTasks.length; i++) {
      for (var j = i + 1; j < activeTasks.length; j++) {
        final firstTask = activeTasks[i];
        final secondTask = activeTasks[j];

        final firstPriority = calculateEffectivePriority(firstTask);
        final secondPriority = calculateEffectivePriority(secondTask);

        if (firstPriority == secondPriority) {
          if (firstTask.deadline == null && secondTask.deadline == null) {
            continue;
          }

          if (firstTask.deadline != null &&
              secondTask.deadline != null &&
              firstTask.deadline!.isAtSameMomentAs(secondTask.deadline!)) {
            continue;
          }
        }

        totalPairs++;

        final firstDeadlineIsUrgent =
            firstTask.deadline != null &&
            !firstTask.deadline!.isAfter(availableEnd);

        final secondDeadlineIsUrgent =
            secondTask.deadline != null &&
            !secondTask.deadline!.isAfter(availableEnd);

        final Task higherPriorityTask;

        if (firstDeadlineIsUrgent &&
            secondDeadlineIsUrgent &&
            !firstTask.deadline!.isAtSameMomentAs(secondTask.deadline!)) {
          higherPriorityTask =
              firstTask.deadline!.isBefore(secondTask.deadline!)
              ? firstTask
              : secondTask;
        } else if (firstDeadlineIsUrgent != secondDeadlineIsUrgent) {
          higherPriorityTask = firstDeadlineIsUrgent ? firstTask : secondTask;
        } else if (firstPriority != secondPriority) {
          higherPriorityTask = firstPriority > secondPriority
              ? firstTask
              : secondTask;
        } else if (firstTask.deadline != null &&
            (secondTask.deadline == null ||
                firstTask.deadline!.isBefore(secondTask.deadline!))) {
          higherPriorityTask = firstTask;
        } else {
          higherPriorityTask = secondTask;
        }

        final lowerPriorityTask = identical(higherPriorityTask, firstTask)
            ? secondTask
            : firstTask;

        final higherStart = taskStartTimes[higherPriorityTask.id];
        final lowerStart = taskStartTimes[lowerPriorityTask.id];

        if (higherStart == null) {
          continue;
        }

        if (lowerStart == null || higherStart.isBefore(lowerStart)) {
          correctlyOrderedPairs++;
        }
      }
    }

    if (totalPairs == 0) {
      return 100;
    }

    return ((correctlyOrderedPairs / totalPairs) * 100).round().clamp(0, 100);
  }

  int _calculateConflictScore(
    List<TimeBlock> scheduledBlocks,
    DateTime availableStart,
    DateTime availableEnd,
  ) {
    if (availableEnd.isAtSameMomentAs(availableStart) ||
        availableEnd.isBefore(availableStart)) {
      return 100;
    }

    if (scheduledBlocks.length < 2) {
      return 100;
    }

    final clippedBlocks = scheduledBlocks
        .map((block) {
          final start = block.startTime.isBefore(availableStart)
              ? availableStart
              : block.startTime;

          final end = block.endTime.isAfter(availableEnd)
              ? availableEnd
              : block.endTime;

          if (!end.isAfter(start)) {
            return null;
          }

          return (start: start, end: end);
        })
        .whereType<({DateTime start, DateTime end})>()
        .toList();

    var conflicts = 0;

    for (var i = 0; i < clippedBlocks.length; i++) {
      for (var j = i + 1; j < clippedBlocks.length; j++) {
        final first = clippedBlocks[i];
        final second = clippedBlocks[j];

        if (first.start.isBefore(second.end) &&
            first.end.isAfter(second.start)) {
          conflicts++;
        }
      }
    }

    return (100 - conflicts * 25).clamp(0, 100);
  }

  int _calculateWorkloadBalance(
    List<TimeBlock> scheduledBlocks,
    List<Task> tasks,
    DateTime availableStart,
    DateTime availableEnd,
  ) {
    if (!availableEnd.isAfter(availableStart)) {
      return 100;
    }

    final taskById = {for (final task in tasks) task.id: task};

    final relevantBlocks = scheduledBlocks.where((block) {
      return block.duration.inMinutes > 0 &&
          block.startTime.isBefore(availableEnd) &&
          block.endTime.isAfter(availableStart);
    }).toList()..sort((a, b) => a.startTime.compareTo(b.startTime));

    final hasBreaks = relevantBlocks.any((block) => block.isBreak);

    // Preserve the existing long-task sequence rule.
    var longTaskSequences = 0;
    Task? previousTask;

    for (final block in relevantBlocks) {
      if (block.isBreak) {
        previousTask = null;
        continue;
      }

      final currentTask = taskById[block.taskId];

      if (currentTask == null) {
        continue;
      }

      if (previousTask != null &&
          previousTask.id != currentTask.id &&
          previousTask.estimatedMinutes >= 90 &&
          currentTask.estimatedMinutes >= 90) {
        longTaskSequences++;
      }

      previousTask = currentTask;
    }

    if (longTaskSequences > 0) {
      return (100 - longTaskSequences * 20).clamp(0, 100);
    }

    final workBlocks = relevantBlocks
        .where((block) => !block.isBreak && !block.isExternal)
        .toList();

    if (workBlocks.isEmpty || hasBreaks) {
      return 100;
    }

    // A task split into sessions should not be penalized.
    final distinctTaskIds = workBlocks.map((block) => block.taskId).toSet();

    if (distinctTaskIds.length < 2) {
      return 100;
    }

    // Measure workload across four parts of the available day.
    final availableMinutes = availableEnd.difference(availableStart).inMinutes;
    const bucketCount = 4;
    final workload = List<double>.filled(bucketCount, 0);

    for (var i = 0; i < bucketCount; i++) {
      final bucketStart = availableStart.add(
        Duration(minutes: (availableMinutes * i / bucketCount).floor()),
      );
      final bucketEnd = availableStart.add(
        Duration(minutes: (availableMinutes * (i + 1) / bucketCount).floor()),
      );

      final intervals = <(DateTime, DateTime)>[];

      for (final block in workBlocks) {
        final start = block.startTime.isAfter(bucketStart)
            ? block.startTime
            : bucketStart;
        final end = block.endTime.isBefore(bucketEnd)
            ? block.endTime
            : bucketEnd;

        if (end.isAfter(start)) {
          intervals.add((start, end));
        }
      }

      intervals.sort((a, b) => a.$1.compareTo(b.$1));

      if (intervals.isEmpty) {
        continue;
      }

      var occupiedStart = intervals.first.$1;
      var occupiedEnd = intervals.first.$2;
      var occupiedMinutes = 0;

      for (final interval in intervals.skip(1)) {
        if (!interval.$1.isAfter(occupiedEnd)) {
          if (interval.$2.isAfter(occupiedEnd)) {
            occupiedEnd = interval.$2;
          }
        } else {
          occupiedMinutes += occupiedEnd.difference(occupiedStart).inMinutes;
          occupiedStart = interval.$1;
          occupiedEnd = interval.$2;
        }
      }

      occupiedMinutes += occupiedEnd.difference(occupiedStart).inMinutes;
      workload[i] = occupiedMinutes.toDouble();
    }

    final totalWorkload = workload.reduce((a, b) => a + b);

    if (totalWorkload == 0) {
      return 100;
    }

    final average = totalWorkload / bucketCount;

    final averageDeviation =
        workload
            .map((minutes) => (minutes - average).abs())
            .reduce((a, b) => a + b) /
        bucketCount;

    final imbalance = (averageDeviation / average) * 100;

    return (100 - imbalance).round().clamp(0, 100);
  }

  int _calculateTimeUtilization(
    List<TimeBlock> scheduledBlocks,
    DateTime availableStart,
    DateTime availableEnd,
  ) {
    final availableMinutes = availableEnd.difference(availableStart).inMinutes;

    if (availableMinutes <= 0) {
      return 0;
    }

    final clippedBlocks = <(DateTime, DateTime)>[];

    for (final block in scheduledBlocks) {
      if (block.isBreak || block.isExternal || block.duration.inMinutes <= 0) {
        continue;
      }

      final clippedStart = block.startTime.isAfter(availableStart)
          ? block.startTime
          : availableStart;

      final clippedEnd = block.endTime.isBefore(availableEnd)
          ? block.endTime
          : availableEnd;

      if (clippedStart.isBefore(clippedEnd)) {
        clippedBlocks.add((clippedStart, clippedEnd));
      }
    }

    if (clippedBlocks.isEmpty) {
      return 0;
    }

    clippedBlocks.sort((a, b) => a.$1.compareTo(b.$1));

    var occupiedStart = clippedBlocks.first.$1;
    var occupiedEnd = clippedBlocks.first.$2;
    var scheduledMinutes = 0;

    for (final block in clippedBlocks.skip(1)) {
      final blockStart = block.$1;
      final blockEnd = block.$2;

      if (!blockStart.isAfter(occupiedEnd)) {
        if (blockEnd.isAfter(occupiedEnd)) {
          occupiedEnd = blockEnd;
        }
      } else {
        scheduledMinutes += occupiedEnd.difference(occupiedStart).inMinutes;

        occupiedStart = blockStart;
        occupiedEnd = blockEnd;
      }
    }

    scheduledMinutes += occupiedEnd.difference(occupiedStart).inMinutes;

    return ((scheduledMinutes / availableMinutes) * 100).round().clamp(0, 100);
  }

  int _calculateOverallScore({
    required int taskCoverage,
    required int deadlineSafety,
    required int priorityFulfilment,
    required int conflictScore,
    required int workloadBalance,
    required int timeUtilization,
  }) {
    final score =
        (taskCoverage * 25) +
        (deadlineSafety * 25) +
        (priorityFulfilment * 20) +
        (conflictScore * 20) +
        (workloadBalance * 10) +
        (timeUtilization * 10);

    return (score / 110).round().clamp(0, 100);
  }
}
