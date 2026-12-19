import '../../../models/task.dart';

class AiTaskScoreBreakdown {
  const AiTaskScoreBreakdown({required this.score, required this.reasons});

  final int score;
  final List<String> reasons;
}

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
      final aScore = _calculateTaskScore(a, now).score;
      final bScore = _calculateTaskScore(b, now).score;

      final scoreComparison = bScore.compareTo(aScore);

      if (scoreComparison != 0) {
        return scoreComparison;
      }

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

      return originalOrder[a.id]!.compareTo(originalOrder[b.id]!);
    });

    return pendingTasks;
  }

  /// Returns the exact score and scoring factors used by the scheduler.
  ///
  /// This method does not determine whether the task is the highest-ranked
  /// task. Ranking also depends on the other tasks and tie-breakers.
  AiTaskScoreBreakdown scoreBreakdownFor(Task task) {
    final now = clock?.call() ?? DateTime.now();
    return _calculateTaskScore(task, now);
  }

  AiTaskScoreBreakdown _calculateTaskScore(Task task, DateTime now) {
    var score = _priorityScore(task.priority) * 100;
    final reasons = <String>[
      '${_priorityLabel(task.priority)} priority (+${_priorityScore(task.priority) * 100})',
    ];

    if (task.deadline != null) {
      final timeUntilDeadline = task.deadline!.difference(now);

      if (timeUntilDeadline.isNegative || timeUntilDeadline == Duration.zero) {
        final overdueDuration = now.difference(task.deadline!);
        final overdueHours = overdueDuration.inHours;
        final overdueBonus = (overdueHours * 10).clamp(0, 80).toInt();
        final deadlineBonus = 350 + overdueBonus;

        score += deadlineBonus;
        reasons.add('Overdue (+$deadlineBonus)');
      } else if (timeUntilDeadline <= const Duration(hours: 6)) {
        score += 80;
        reasons.add('Due within 6 hours (+80)');
      } else if (timeUntilDeadline <= const Duration(hours: 24)) {
        score += 50;
        reasons.add('Due within 24 hours (+50)');
      } else if (timeUntilDeadline <= const Duration(hours: 48)) {
        score += 25;
        reasons.add('Due within 48 hours (+25)');
      }
    }

    if (task.status == TaskStatus.inProgress) {
      score += 10;
      reasons.add('Already in progress (+10)');
    }

    return AiTaskScoreBreakdown(
      score: score,
      reasons: List.unmodifiable(reasons),
    );
  }

  String _priorityLabel(TaskPriority priority) {
    switch (priority) {
      case TaskPriority.low:
        return 'Low';
      case TaskPriority.medium:
        return 'Medium';
      case TaskPriority.high:
        return 'High';
      case TaskPriority.urgent:
        return 'Urgent';
    }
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
