import '../../../core/services/schedule_repository.dart';
import '../../../core/services/google_calendar_service.dart';
import '../../../models/google_calendar_event.dart';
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
    List<GoogleCalendarEvent> Function()? calendarEventsProvider,
  }) : _scheduleRepository = scheduleRepository ?? ScheduleRepository.instance,
       _optimizer = optimizer ?? ScheduleOptimizer(),
       _qualityAnalyzer = qualityAnalyzer ?? ScheduleQualityAnalyzer(),
       _calendarEventsProvider =
           calendarEventsProvider ??
           (() => GoogleCalendarService.instance.events);

  final ScheduleRepository _scheduleRepository;
  final ScheduleOptimizer _optimizer;
  final ScheduleQualityAnalyzer _qualityAnalyzer;
  final List<GoogleCalendarEvent> Function() _calendarEventsProvider;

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

    // Add cached Google Calendar events as temporary protected intervals.
    // These are never saved to the Vortex schedule repository.
    final calendarBlocksById = <String, TimeBlock>{};
    final usedBlockIds = existingBlocksById.keys.toSet();
    final seenCalendarEventIds = <String>{};

    for (final event in _calendarEventsProvider()) {
      final eventId = event.id.trim();

      if (eventId.isEmpty ||
          !seenCalendarEventIds.add(eventId) ||
          !event.end.isAfter(event.start) ||
          !event.start.isBefore(availableEnd) ||
          !event.end.isAfter(availableStart)) {
        continue;
      }

      var blockId = 'google_calendar_$eventId';
      var suffix = 1;

      // Avoid collisions with existing Vortex blocks or other protected IDs.
      while (usedBlockIds.contains(blockId)) {
        blockId = 'google_calendar_${eventId}_$suffix';
        suffix++;
      }

      usedBlockIds.add(blockId);

      calendarBlocksById[blockId] = TimeBlock(
        id: blockId,
        taskId: 'external_calendar_$eventId',
        startTime: event.start,
        endTime: event.end,
        isExternal: true,
      );
    }

    final protectedBlocks = [
      ...existingBlocksById.values,
      ...calendarBlocksById.values,
    ];

    // Remove duplicate task IDs while preserving the first occurrence.
    final uniqueTasks = <String, Task>{};

    for (final task in tasks) {
      uniqueTasks.putIfAbsent(task.id, () => task);
    }

    // Calculate remaining work for pending and in-progress tasks.
    final tasksToSchedule = uniqueTasks.values
        .where(
          (task) =>
              task.status == TaskStatus.pending ||
              task.status == TaskStatus.inProgress,
        )
        .map((task) {
          final alreadyScheduledMinutes = _calculateScheduledWorkMinutes(
            protectedBlocks
                .where(
                  (block) =>
                      block.taskId == task.id &&
                      !block.isBreak &&
                      !block.isExternal,
                )
                .toList(),
            availableStart: availableStart,
            availableEnd: availableEnd,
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

    // Only optimizer-generated Vortex blocks are persisted.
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

  int _calculateScheduledWorkMinutes(
    List<TimeBlock> blocks, {
    required DateTime availableStart,
    required DateTime availableEnd,
  }) {
    final intervals =
        blocks
            .where((block) => !block.isExternal && !block.isBreak)
            .map((block) {
              final start = block.startTime.isBefore(availableStart)
                  ? availableStart
                  : block.startTime;

              final end = block.endTime.isAfter(availableEnd)
                  ? availableEnd
                  : block.endTime;

              return (start: start, end: end);
            })
            .where((block) => block.end.isAfter(block.start))
            .toList()
          ..sort((a, b) => a.start.compareTo(b.start));

    if (intervals.isEmpty) {
      return 0;
    }

    var totalMinutes = 0;
    var occupiedStart = intervals.first.start;
    var occupiedEnd = intervals.first.end;

    for (final block in intervals.skip(1)) {
      if (!block.start.isAfter(occupiedEnd)) {
        if (block.end.isAfter(occupiedEnd)) {
          occupiedEnd = block.end;
        }
      } else {
        totalMinutes += occupiedEnd.difference(occupiedStart).inMinutes;
        occupiedStart = block.start;
        occupiedEnd = block.end;
      }
    }

    totalMinutes += occupiedEnd.difference(occupiedStart).inMinutes;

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
