import '../../../core/services/schedule_repository.dart';
import '../../../models/task.dart';
import '../time_blocking/time_block.dart';
import 'daily_planning_service.dart';

class DailyPlanGenerationService {
  DailyPlanGenerationService({
    DailyPlanningService? planningService,
    ScheduleRepository? scheduleRepository,
  }) : _planningService = planningService ?? DailyPlanningService(),
       _scheduleRepository = scheduleRepository ?? ScheduleRepository.instance;

  final DailyPlanningService _planningService;
  final ScheduleRepository _scheduleRepository;

  Future<List<TimeBlock>> generateAndSaveDailyPlan({
    required List<Task> tasks,
    required DateTime availableStart,
    required DateTime availableEnd,
  }) async {
    final uniqueTasks = <String, Task>{};

    for (final task in tasks) {
      uniqueTasks.putIfAbsent(task.id, () => task);
    }
    final existingScheduledTasks = <String, TimeBlock>{};

var currentDate = DateTime(
  availableStart.year,
  availableStart.month,
  availableStart.day,
);

while (currentDate.isBefore(availableEnd)) {
  final scheduledTasks = _scheduleRepository.getScheduledTasksForDate(
    currentDate,
  );

  for (final scheduledTask in scheduledTasks) {
    existingScheduledTasks.putIfAbsent(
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

  currentDate = DateTime(
    currentDate.year,
    currentDate.month,
    currentDate.day + 1,
  );
}

final existingBlocks = existingScheduledTasks.values.toList();

    // Calculate how much work remains for each task.
    final remainingTasks = uniqueTasks.values
        .map((task) {
          final alreadyScheduledMinutes = _calculateScheduledMinutesForTask(
            existingBlocks,
            task.id,
            availableStart,
            availableEnd,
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

    if (remainingTasks.isEmpty) {
      return [];
    }

    final generatedPlan = _planningService.createDailyPlan(
      tasks: remainingTasks,
      availableStart: availableStart,
      availableEnd: availableEnd,
      existingBlocks: existingBlocks,
    );

    // Only reject duplicate block IDs. A task may legitimately have
    // multiple scheduled sessions with different IDs.
    final newBlocks = generatedPlan.where((block) {
      return !existingBlocks.any(
        (existingBlock) => existingBlock.id == block.id,
      );
    }).toList();

    await _scheduleRepository.addScheduledTasks(
      newBlocks.map((block) => block.toScheduledTask()).toList(),
    );

    return newBlocks;
  }

  int _calculateScheduledMinutesForTask(
    List<TimeBlock> blocks,
    String taskId,
    DateTime availableStart,
    DateTime availableEnd,
  ) {
    final taskBlocks =
        blocks
            .where(
              (block) =>
                  block.taskId == taskId &&
                  !block.isBreak &&
                  block.endTime.isAfter(block.startTime) &&
                  block.startTime.isBefore(availableEnd) &&
                  block.endTime.isAfter(availableStart),
            )
            .map(
              (block) => (
                start: block.startTime.isBefore(availableStart)
                    ? availableStart
                    : block.startTime,
                end: block.endTime.isAfter(availableEnd)
                    ? availableEnd
                    : block.endTime,
              ),
            )
            .toList()
          ..sort((a, b) => a.start.compareTo(b.start));

    if (taskBlocks.isEmpty) {
      return 0;
    }

    var mergedStart = taskBlocks.first.start;
    var mergedEnd = taskBlocks.first.end;
    var totalDuration = Duration.zero;

    for (final block in taskBlocks.skip(1)) {
      if (block.start.isAfter(mergedEnd)) {
        totalDuration += mergedEnd.difference(mergedStart);
        mergedStart = block.start;
        mergedEnd = block.end;
      } else if (block.end.isAfter(mergedEnd)) {
        mergedEnd = block.end;
      }
    }

    totalDuration += mergedEnd.difference(mergedStart);

    return totalDuration.inMinutes;
  }
}
