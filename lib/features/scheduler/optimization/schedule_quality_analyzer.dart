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
    final taskCoverage = _calculateTaskCoverage(tasks, scheduledBlocks);

    final deadlineSafety = _calculateDeadlineSafety(tasks, scheduledBlocks);

    final priorityFulfilment = _calculatePriorityFulfilment(
      tasks,
      scheduledBlocks,
      availableStart,
    );

    final conflictScore = _calculateConflictScore(scheduledBlocks);

    final workloadBalance = _calculateWorkloadBalance(scheduledBlocks, tasks);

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
  ) {
    if (tasks.isEmpty) {
      return 100;
    }

    var totalCoverage = 0.0;

    for (final task in tasks) {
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
                    block.duration.inMinutes > 0,
              )
              .toList()
            ..sort((a, b) => a.startTime.compareTo(b.startTime));

      var scheduledMinutes = 0;
      DateTime? occupiedEnd;

      for (final block in taskBlocks) {
        if (occupiedEnd == null || block.startTime.isAfter(occupiedEnd)) {
          scheduledMinutes += block.duration.inMinutes;
          occupiedEnd = block.endTime;
        } else if (block.endTime.isAfter(occupiedEnd)) {
          scheduledMinutes += block.endTime.difference(occupiedEnd).inMinutes;
          occupiedEnd = block.endTime;
        }
      }

      final taskCoverage = (scheduledMinutes / estimatedMinutes * 100).clamp(
        0,
        100,
      );

      totalCoverage += taskCoverage;
    }

    return (totalCoverage / tasks.length).round().clamp(0, 100);
  }

  int _calculateDeadlineSafety(
    List<Task> tasks,
    List<TimeBlock> scheduledBlocks,
  ) {
    final tasksWithDeadlines = tasks
        .where((task) => task.deadline != null)
        .toList();

    if (tasksWithDeadlines.isEmpty) {
      return 100;
    }

    var safeTasks = 0;

    for (final task in tasksWithDeadlines) {
      final taskBlocks = scheduledBlocks
          .where((block) => block.taskId == task.id && !block.isBreak)
          .toList();

      if (taskBlocks.isEmpty) {
        continue;
      }

      taskBlocks.sort((a, b) => a.endTime.compareTo(b.endTime));

      final finalBlock = taskBlocks.last;

      if (!finalBlock.endTime.isAfter(task.deadline!)) {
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
  ) {
    final taskStartTimes = <String, DateTime>{};

    for (final task in tasks) {
      final taskBlocks = scheduledBlocks
          .where((block) => block.taskId == task.id && !block.isBreak)
          .toList();

      if (taskBlocks.isEmpty) {
        continue;
      }

      final firstBlock = taskBlocks.reduce(
        (a, b) => a.startTime.isBefore(b.startTime) ? a : b,
      );

      taskStartTimes[task.id] = firstBlock.startTime;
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

    for (var i = 0; i < tasks.length; i++) {
      for (var j = i + 1; j < tasks.length; j++) {
        final firstTask = tasks[i];
        final secondTask = tasks[j];

        final firstPriority = calculateEffectivePriority(firstTask);
        final secondPriority = calculateEffectivePriority(secondTask);

        if (firstPriority == secondPriority) {
          continue;
        }

        totalPairs++;

        final higherPriorityTask = firstPriority > secondPriority
            ? firstTask
            : secondTask;

        final lowerPriorityTask = firstPriority > secondPriority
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

  int _calculateConflictScore(List<TimeBlock> scheduledBlocks) {
    if (scheduledBlocks.length < 2) {
      return 100;
    }

    var conflicts = 0;

    for (var i = 0; i < scheduledBlocks.length; i++) {
      for (var j = i + 1; j < scheduledBlocks.length; j++) {
        if (scheduledBlocks[i].overlaps(scheduledBlocks[j])) {
          conflicts++;
        }
      }
    }

    if (conflicts == 0) {
      return 100;
    }

    final score = 100 - (conflicts * 25);

    return score.clamp(0, 100);
  }

  int _calculateWorkloadBalance(
    List<TimeBlock> scheduledBlocks,
    List<Task> tasks,
  ) {
    if (scheduledBlocks.length < 2) {
      return 100;
    }

    final taskById = {for (final task in tasks) task.id: task};

    final sortedBlocks =
        scheduledBlocks.where((block) => !block.isBreak).toList()
          ..sort((a, b) => a.startTime.compareTo(b.startTime));

    var longTaskSequences = 0;

    for (var i = 1; i < sortedBlocks.length; i++) {
      final previousTask = taskById[sortedBlocks[i - 1].taskId];
      final currentTask = taskById[sortedBlocks[i].taskId];

      if (previousTask == null || currentTask == null) {
        continue;
      }

      if (previousTask.estimatedMinutes >= 90 &&
          currentTask.estimatedMinutes >= 90) {
        longTaskSequences++;
      }
    }

    if (longTaskSequences == 0) {
      return 100;
    }

    final score = 100 - (longTaskSequences * 20);

    return score.clamp(0, 100);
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
      if (block.isBreak || block.duration.inMinutes <= 0) {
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

    return (score / 100).round().clamp(0, 100);
  }
}
