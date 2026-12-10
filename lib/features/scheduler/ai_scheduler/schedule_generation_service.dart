import '../../../core/services/schedule_repository.dart';
import '../../../models/task.dart';
import '../time_blocking/time_block.dart';
import '../optimization/schedule_optimizer.dart';
import '../optimization/schedule_quality_analyzer.dart';

class ScheduleGenerationResult {
  final List<TimeBlock> blocks;
  final ScheduleQualityResult quality;

  const ScheduleGenerationResult({required this.blocks, required this.quality});
}

class ScheduleGenerationService {
  ScheduleGenerationService({
    ScheduleRepository? scheduleRepository,
    ScheduleOptimizer? optimizer,
    ScheduleQualityAnalyzer? qualityAnalyzer,
  }) : _scheduleRepository = scheduleRepository ?? ScheduleRepository.instance,
       _optimizer = optimizer ?? ScheduleOptimizer(),
       _qualityAnalyzer = qualityAnalyzer ?? ScheduleQualityAnalyzer();

  final ScheduleRepository _scheduleRepository;
  final ScheduleOptimizer _optimizer;
  final ScheduleQualityAnalyzer _qualityAnalyzer;

  Future<List<TimeBlock>> generateAndSaveSchedule({
    required List<Task> tasks,
    required DateTime availableStart,
    required DateTime availableEnd,
    bool enableBreaks = false,
  }) async {
    final result = await generateScheduleWithQuality(
      tasks: tasks,
      availableStart: availableStart,
      availableEnd: availableEnd,
      enableBreaks: enableBreaks,
    );

    return result.blocks;
  }

  Future<ScheduleGenerationResult> generateScheduleWithQuality({
    required List<Task> tasks,
    required DateTime availableStart,
    required DateTime availableEnd,
    bool enableBreaks = false,
  }) async {
    final existingBlocksById = <String, TimeBlock>{};

    var date = DateTime(
      availableStart.year,
      availableStart.month,
      availableStart.day,
    );

    while (date.isBefore(availableEnd)) {
      final scheduledTasks = _scheduleRepository.getScheduledTasksForDate(date);

      for (final scheduledTask in scheduledTasks) {
        existingBlocksById.putIfAbsent(
          scheduledTask.id,
          () => TimeBlock(
            id: scheduledTask.id,
            taskId: scheduledTask.taskId,
            startTime: scheduledTask.startTime,
            endTime: scheduledTask.endTime,
            blockType: scheduledTask.blockType,
          ),
        );
      }

      date = date.add(const Duration(days: 1));
    }

    final protectedBlocks = existingBlocksById.values.toList();

    // Calculate the remaining work for pending and in-progress tasks.
    // Remove duplicate task IDs while preserving the first occurrence.
    final uniqueTasks = <String, Task>{};

    for (final task in tasks) {
      uniqueTasks.putIfAbsent(task.id, () => task);
    }

    // Calculate the remaining work for pending and in-progress tasks.
    final tasksToSchedule = uniqueTasks.values
        .where(
          (task) =>
              task.status == TaskStatus.pending ||
              task.status == TaskStatus.inProgress,
        )
        .map((task) {
          final alreadyScheduledMinutes = _calculateScheduledWorkMinutes(
            protectedBlocks
                .where((block) => block.taskId == task.id && !block.isBreak)
                .toList(),
          );

          final remainingMinutes =
              task.estimatedMinutes - alreadyScheduledMinutes;

          if (remainingMinutes <= 0) {
            return null;
          }

          return task.copyWith(estimatedMinutes: remainingMinutes);
        })
        .whereType<Task>()
        .toList();

    final optimizationResult = _optimizer.optimize(
      tasks: tasksToSchedule,
      availableStart: availableStart,
      availableEnd: availableEnd,
      existingBlocks: protectedBlocks,
      enableBreaks: enableBreaks,
    );

    await _scheduleRepository.addScheduledTasks(
      optimizationResult.blocks
          .map((block) => block.toScheduledTask())
          .toList(),
    );

    final quality = _qualityAnalyzer.analyze(
      tasks: uniqueTasks.values.toList(),
      scheduledBlocks: optimizationResult.allBlocks,
      availableStart: availableStart,
      availableEnd: availableEnd,
    );

    return ScheduleGenerationResult(
      blocks: optimizationResult.blocks,
      quality: quality,
    );
  }

  int _calculateScheduledWorkMinutes(List<TimeBlock> blocks) {
    if (blocks.isEmpty) return 0;

    final sortedBlocks = [...blocks]
      ..sort((a, b) => a.startTime.compareTo(b.startTime));

    var currentStart = sortedBlocks.first.startTime;
    var currentEnd = sortedBlocks.first.endTime;
    var totalMinutes = 0;

    for (final block in sortedBlocks.skip(1)) {
      if (!block.startTime.isAfter(currentEnd)) {
        if (block.endTime.isAfter(currentEnd)) {
          currentEnd = block.endTime;
        }
      } else {
        totalMinutes += currentEnd.difference(currentStart).inMinutes;
        currentStart = block.startTime;
        currentEnd = block.endTime;
      }
    }

    totalMinutes += currentEnd.difference(currentStart).inMinutes;

    return totalMinutes;
  }

  Future<TimeBlock?> scheduleTaskAutomatically({
    required Task task,
    required DateTime availableStart,
    required DateTime availableEnd,
  }) async {
    final generatedBlocks = await generateAndSaveSchedule(
      tasks: [task],
      availableStart: availableStart,
      availableEnd: availableEnd,
    );

    if (generatedBlocks.isEmpty) return null;

    return generatedBlocks.first;
  }
}
