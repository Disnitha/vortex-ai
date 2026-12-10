import '../../../models/task.dart';

class AiScheduler {
  const AiScheduler({this.clock});

  final DateTime Function()? clock;

  List<Task> prioritizeTasks(List<Task> tasks) {
    final now = clock?.call() ?? DateTime.now();

    final pendingTasks = tasks.where((task) {
      return task.status == TaskStatus.pending ||
          task.status == TaskStatus.inProgress;
    }).toList();

    final originalOrder = {
      for (var i = 0; i < pendingTasks.length; i++) pendingTasks[i].id: i,
    };

    pendingTasks.sort((a, b) {
      final aScore = _calculateTaskScore(a, now);
      final bScore = _calculateTaskScore(b, now);

      final scoreComparison = bScore.compareTo(aScore);

      if (scoreComparison != 0) {
        return scoreComparison;
      }

      // Earlier deadlines come first when scores are equal.
      if (a.deadline != null && b.deadline != null) {
        final deadlineComparison = a.deadline!.compareTo(b.deadline!);

        if (deadlineComparison != 0) {
          return deadlineComparison;
        }
      } else if (a.deadline != null) {
        return -1;
      } else if (b.deadline != null) {
        return 1;
      }

      final durationComparison = b.estimatedMinutes.compareTo(
        a.estimatedMinutes,
      );

      if (durationComparison != 0) {
        return durationComparison;
      }

      // Preserve the original order when all other comparisons tie.
      return originalOrder[a.id]!.compareTo(originalOrder[b.id]!);
    });

    return pendingTasks;
  }

  int _calculateTaskScore(Task task, DateTime now) {
    var score = _priorityScore(task.priority) * 100;

    if (task.deadline != null) {
      final timeUntilDeadline = task.deadline!.difference(now);

      if (timeUntilDeadline.isNegative || timeUntilDeadline == Duration.zero) {
        final overdueDuration = now.difference(task.deadline!);
        final overdueHours = overdueDuration.inHours;

        // Cap the overdue-duration bonus so it cannot overpower
        // the next priority level, even with the in-progress bonus.
        final overdueBonus = (overdueHours * 10).clamp(0, 80);

        score += 350 + overdueBonus;
      } else if (timeUntilDeadline <= const Duration(hours: 6)) {
        score += 80;
      } else if (timeUntilDeadline <= const Duration(hours: 24)) {
        score += 50;
      } else if (timeUntilDeadline <= const Duration(hours: 48)) {
        score += 25;
      }
    }

    if (task.status == TaskStatus.inProgress) {
      score += 10;
    }

    return score;
  }

  int _priorityScore(TaskPriority priority) {
    switch (priority) {
      case TaskPriority.low:
        return 1;
      case TaskPriority.medium:
        return 2;
      case TaskPriority.high:
        return 3;
      case TaskPriority.urgent:
        return 4;
    }
  }
}
