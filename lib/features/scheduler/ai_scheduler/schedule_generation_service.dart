import '../../../core/services/schedule_repository.dart';
import '../../../models/task.dart';
import '../time_blocking/time_block.dart';
import '../optimization/schedule_optimizer.dart';
import '../optimization/schedule_quality_analyzer.dart';

class ScheduleGenerationResult {
  final List<TimeBlock> blocks;
  final ScheduleQualityResult quality;

  const ScheduleGenerationResult({
    required this.blocks,
    required this.quality,
  });
}

class ScheduleGenerationService {
  ScheduleGenerationService({
    ScheduleRepository? scheduleRepository,
    ScheduleOptimizer? optimizer,
  })  : _scheduleRepository =
            scheduleRepository ?? ScheduleRepository.instance,
        _optimizer = optimizer ?? ScheduleOptimizer();

  final ScheduleRepository _scheduleRepository;
  final ScheduleOptimizer _optimizer;

  Future<List<TimeBlock>> generateAndSaveSchedule({
    required List<Task> tasks,
    required DateTime availableStart,
    required DateTime availableEnd,
  }) async {
    final result = await generateScheduleWithQuality(
      tasks: tasks,
      availableStart: availableStart,
      availableEnd: availableEnd,
    );

    return result.blocks;
  }

  Future<ScheduleGenerationResult> generateScheduleWithQuality({
    required List<Task> tasks,
    required DateTime availableStart,
    required DateTime availableEnd,
    bool enableBreaks = false,
  }) async {
    final existingScheduledTasks =
        _scheduleRepository.getScheduledTasksForDate(
      availableStart,
    );

    final protectedBlocks = existingScheduledTasks.map(
      (scheduledTask) {
        return TimeBlock(
          id: scheduledTask.id,
          taskId: scheduledTask.taskId,
          startTime: scheduledTask.startTime,
          endTime: scheduledTask.endTime,
          blockType: scheduledTask.blockType,
        );
      },
    ).toList();

    final scheduledTaskIds = protectedBlocks
        .where((block) => !block.isBreak)
        .map((block) => block.taskId)
        .toSet();

    final tasksToSchedule = tasks.where((task) {
      return task.status == TaskStatus.pending &&
          !scheduledTaskIds.contains(task.id);
    }).toList();

    final optimizationResult = _optimizer.optimize(
      tasks: tasksToSchedule,
      availableStart: availableStart,
      availableEnd: availableEnd,
      existingBlocks: protectedBlocks,
      enableBreaks: enableBreaks,
    );

    for (final block in optimizationResult.blocks) {
      await _scheduleRepository.addScheduledTask(
        block.toScheduledTask(),
      );
    }

    final quality = ScheduleQualityAnalyzer().analyze(
      tasks: tasks,
      scheduledBlocks: optimizationResult.allBlocks,
      availableStart: availableStart,
      availableEnd: availableEnd,
    );

    return ScheduleGenerationResult(
      blocks: optimizationResult.allBlocks,
      quality: quality,
    );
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

    if (generatedBlocks.isEmpty) {
      return null;
    }

    return generatedBlocks.first;
  }
}