import '../../../models/scheduled_task.dart';
import '../../../models/task.dart';

class DailyProductivity {
  final DateTime date;
  final int completedTasks;

  const DailyProductivity({required this.date, required this.completedTasks});
}

class ProductivityInsights {
  final int totalTasks;
  final int completedTasks;
  final int pendingTasks;
  final int inProgressTasks;
  final int missedTasks;
  final double completionRate;
  final int completedInPeriod;
  final int scheduledMinutesInPeriod;
  final List<DailyProductivity> dailyCompletions;
  final Map<String, int> categoryCompletions;

  const ProductivityInsights({
    required this.totalTasks,
    required this.completedTasks,
    required this.pendingTasks,
    required this.inProgressTasks,
    required this.missedTasks,
    required this.completionRate,
    required this.completedInPeriod,
    required this.scheduledMinutesInPeriod,
    required this.dailyCompletions,
    required this.categoryCompletions,
  });
}

class ProductivityInsightsService {
  const ProductivityInsightsService();

  ProductivityInsights calculate({
    required List<Task> tasks,
    required List<ScheduledTask> scheduledTasks,
    required DateTime now,
    int periodDays = 7,
  }) {
    if (periodDays < 1) {
      throw ArgumentError.value(periodDays, 'periodDays', 'Must be positive.');
    }

    final today = DateTime(now.year, now.month, now.day);
    final periodStart = today.subtract(Duration(days: periodDays - 1));
    final periodEnd = today.add(const Duration(days: 1));

    final completed = tasks
        .where((task) => task.status == TaskStatus.completed)
        .length;
    final pending = tasks
        .where((task) => task.status == TaskStatus.pending)
        .length;
    final inProgress = tasks
        .where((task) => task.status == TaskStatus.inProgress)
        .length;
    final missed = tasks
        .where((task) => task.status == TaskStatus.missed)
        .length;

    final completedInPeriod = tasks.where((task) {
      final completedAt = task.completedAt;
      return task.status == TaskStatus.completed &&
          completedAt != null &&
          !completedAt.isBefore(periodStart) &&
          completedAt.isBefore(periodEnd);
    }).toList();

    final dailyCounts = <DateTime, int>{};
    for (var day = 0; day < periodDays; day++) {
      final date = periodStart.add(Duration(days: day));
      dailyCounts[date] = 0;
    }

    final categoryCounts = <String, int>{};

    for (final task in completedInPeriod) {
      final completedAt = task.completedAt!;
      final date = DateTime(
        completedAt.year,
        completedAt.month,
        completedAt.day,
      );

      dailyCounts[date] = (dailyCounts[date] ?? 0) + 1;
      categoryCounts[task.category] = (categoryCounts[task.category] ?? 0) + 1;
    }

    var scheduledMinutes = 0;

    for (final block in scheduledTasks) {
      if (block.blockType != ScheduledBlockType.task) continue;
      if (!block.endTime.isAfter(block.startTime)) continue;

      final clippedStart = block.startTime.isBefore(periodStart)
          ? periodStart
          : block.startTime;
      final clippedEnd = block.endTime.isAfter(periodEnd)
          ? periodEnd
          : block.endTime;

      if (clippedEnd.isAfter(clippedStart)) {
        scheduledMinutes += clippedEnd.difference(clippedStart).inMinutes;
      }
    }

    final total = tasks.length;

    return ProductivityInsights(
      totalTasks: total,
      completedTasks: completed,
      pendingTasks: pending,
      inProgressTasks: inProgress,
      missedTasks: missed,
      completionRate: total == 0 ? 0 : completed / total,
      completedInPeriod: completedInPeriod.length,
      scheduledMinutesInPeriod: scheduledMinutes,
      dailyCompletions: List.unmodifiable(
        dailyCounts.entries.map(
          (entry) =>
              DailyProductivity(date: entry.key, completedTasks: entry.value),
        ),
      ),
      categoryCompletions: Map.unmodifiable(categoryCounts),
    );
  }
}
