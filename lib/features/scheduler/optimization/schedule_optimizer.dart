import '../../../models/task.dart';
import '../ai_scheduler/scheduling_coordinator.dart';
import '../time_blocking/time_block.dart';
import 'schedule_quality_analyzer.dart';

class ScheduleOptimizationResult {
  final List<TimeBlock> blocks;
  final List<TimeBlock> protectedBlocks;
  final ScheduleQualityResult quality;

  const ScheduleOptimizationResult({
    required this.blocks,
    required this.protectedBlocks,
    required this.quality,
  });

  List<TimeBlock> get allBlocks => [...protectedBlocks, ...blocks];
}

class ScheduleOptimizer {
  int _comparePriority(Task a, Task b) {
    int rank(TaskPriority priority) {
      return switch (priority) {
        TaskPriority.urgent => 4,
        TaskPriority.high => 3,
        TaskPriority.medium => 2,
        TaskPriority.low => 1,
      };
    }

    final priorityComparison = rank(b.priority).compareTo(rank(a.priority));

    if (priorityComparison != 0) return priorityComparison;

    return a.id.compareTo(b.id);
  }

  ScheduleOptimizer({
    SchedulingCoordinator? coordinator,
    ScheduleQualityAnalyzer? qualityAnalyzer,
  }) : _coordinator = coordinator ?? SchedulingCoordinator(),
       _qualityAnalyzer = qualityAnalyzer ?? ScheduleQualityAnalyzer();

  final SchedulingCoordinator _coordinator;
  final ScheduleQualityAnalyzer _qualityAnalyzer;

  ScheduleOptimizationResult optimize({
    required List<Task> tasks,
    required DateTime availableStart,
    required DateTime availableEnd,
    List<TimeBlock> existingBlocks = const [],
    bool enableBreaks = false,
  }) {
    // Only active tasks should participate in optimization.
    final eligibleTasks = tasks
        .where(
          (task) =>
              task.status == TaskStatus.pending ||
              task.status == TaskStatus.inProgress,
        )
        .toList();

    final candidates = <List<TimeBlock>>[];

    // Candidate 1: normal AI priority schedule.
    candidates.add(
      _coordinator.generateSchedule(
        tasks: eligibleTasks,
        availableStart: availableStart,
        availableEnd: availableEnd,
        existingBlocks: existingBlocks,
        enableBreaks: enableBreaks,
      ),
    );

    // Candidate 2: shortest tasks first.
    final shortestFirstTasks = [...eligibleTasks]
      ..sort((a, b) => a.estimatedMinutes.compareTo(b.estimatedMinutes));

    candidates.add(
      _coordinator.generateSchedule(
        tasks: shortestFirstTasks,
        availableStart: availableStart,
        availableEnd: availableEnd,
        existingBlocks: existingBlocks,
        enableBreaks: enableBreaks,
        preserveTaskOrder: true,
      ),
    );

    // Candidate 3: longest tasks first.
    final longestFirstTasks = [...eligibleTasks]
      ..sort((a, b) => b.estimatedMinutes.compareTo(a.estimatedMinutes));

    candidates.add(
      _coordinator.generateSchedule(
        tasks: longestFirstTasks,
        availableStart: availableStart,
        availableEnd: availableEnd,
        existingBlocks: existingBlocks,
        enableBreaks: enableBreaks,
        preserveTaskOrder: true,
      ),
    );

    // Candidate 4: earliest deadline first.
    final earliestDeadlineTasks = [...eligibleTasks]
      ..sort((a, b) {
        if (a.deadline == null && b.deadline == null) return 0;
        if (a.deadline == null) return 1;
        if (b.deadline == null) return -1;

        return a.deadline!.compareTo(b.deadline!);
      });

    // Candidate 5: least deadline slack first.
    // This considers both deadline proximity and task duration.
    final leastSlackTasks = [...eligibleTasks]
      ..sort((a, b) {
        if (a.deadline == null && b.deadline == null) {
          return _comparePriority(a, b);
        }
        if (a.deadline == null) return 1;
        if (b.deadline == null) return -1;

        final aSlack =
            a.deadline!.difference(availableStart).inMinutes -
            a.estimatedMinutes;

        final bSlack =
            b.deadline!.difference(availableStart).inMinutes -
            b.estimatedMinutes;

        final slackComparison = aSlack.compareTo(bSlack);

        if (slackComparison != 0) return slackComparison;

        return _comparePriority(a, b);
      });

    // Add Candidate 4: earliest deadline first.
    candidates.add(
      _coordinator.generateSchedule(
        tasks: earliestDeadlineTasks,
        availableStart: availableStart,
        availableEnd: availableEnd,
        existingBlocks: existingBlocks,
        enableBreaks: enableBreaks,
        preserveTaskOrder: true,
      ),
    );

    // Add Candidate 5: least deadline slack first.
    candidates.add(
      _coordinator.generateSchedule(
        tasks: leastSlackTasks,
        availableStart: availableStart,
        availableEnd: availableEnd,
        existingBlocks: existingBlocks,
        enableBreaks: enableBreaks,
        preserveTaskOrder: true,
      ),
    );

    List<TimeBlock>? bestBlocks;
    ScheduleQualityResult? bestQuality;

    for (final candidate in candidates) {
      final quality = _qualityAnalyzer.analyze(
        tasks: eligibleTasks,
        scheduledBlocks: candidate,
        availableStart: availableStart,
        availableEnd: availableEnd,
      );

      if (bestQuality == null ||
          quality.overallScore > bestQuality.overallScore) {
        bestBlocks = candidate;
        bestQuality = quality;
      }
    }

    final selectedBlocks = bestBlocks ?? existingBlocks;

    final protectedIds = existingBlocks.map((block) => block.id).toSet();

    final newBlocks = selectedBlocks.where((block) {
      return !protectedIds.contains(block.id);
    }).toList();

    return ScheduleOptimizationResult(
      blocks: newBlocks,
      protectedBlocks: existingBlocks,
      quality:
          bestQuality ??
          _qualityAnalyzer.analyze(
            tasks: eligibleTasks,
            scheduledBlocks: existingBlocks,
            availableStart: availableStart,
            availableEnd: availableEnd,
          ),
    );
  }
}
