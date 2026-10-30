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
  ScheduleOptimizer({
    SchedulingCoordinator? coordinator,
    ScheduleQualityAnalyzer? qualityAnalyzer,
  }) : _coordinator = coordinator ?? SchedulingCoordinator(),
       _qualityAnalyzer = qualityAnalyzer ?? ScheduleQualityAnalyzer();

  final SchedulingCoordinator _coordinator;
  final ScheduleQualityAnalyzer _qualityAnalyzer;

  int _calculateEffectivePriority(Task task, DateTime availableStart) {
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

  ScheduleOptimizationResult optimize({
    required List<Task> tasks,
    required DateTime availableStart,
    required DateTime availableEnd,
    List<TimeBlock> existingBlocks = const [],
    bool enableBreaks = false,
  }) {
    final candidates = <List<TimeBlock>>[];

    // Candidate 1: normal AI priority schedule.
    candidates.add(
      _coordinator.generateSchedule(
        tasks: tasks,
        availableStart: availableStart,
        availableEnd: availableEnd,
        existingBlocks: existingBlocks,
        enableBreaks: enableBreaks,
      ),
    );

    // Candidate 2: shortest tasks first.
    final shortestFirstTasks = [...tasks]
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
    final longestFirstTasks = [...tasks]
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

    // Candidate 4: deadline-aware priority first.
    final deadlineAwareTasks = [...tasks]
      ..sort((a, b) {
        final aScore = _calculateEffectivePriority(a, availableStart);
        final bScore = _calculateEffectivePriority(b, availableStart);

        return bScore.compareTo(aScore);
      });

    candidates.add(
      _coordinator.generateSchedule(
        tasks: deadlineAwareTasks,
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
        tasks: tasks,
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
            tasks: tasks,
            scheduledBlocks: existingBlocks,
            availableStart: availableStart,
            availableEnd: availableEnd,
          ),
    );
  }
}
