import '../../../core/services/schedule_repository.dart';
import '../../../models/scheduled_task.dart';
import '../../../models/task.dart';
import 'time_block.dart';
import 'time_blocking_engine.dart';

class TimeBlockingService {
  TimeBlockingService._();

  static final TimeBlockingService instance = TimeBlockingService._();

  final TimeBlockingEngine _engine = TimeBlockingEngine();

  Future<TimeBlock?> scheduleTask({
    required Task task,
    required DateTime availableStart,
    required DateTime availableEnd,
  }) async {
    // Only pending and in-progress tasks can use normal scheduling.
    if (task.status != TaskStatus.pending &&
        task.status != TaskStatus.inProgress) {
      return null;
    }

    // Collect scheduled tasks across the entire available date range.
    final existingScheduledTasks = <String, ScheduledTask>{};

    var currentDate = DateTime(
      availableStart.year,
      availableStart.month,
      availableStart.day,
    );

    while (!currentDate.isAfter(availableEnd)) {
      final scheduledTasks = ScheduleRepository.instance
          .getScheduledTasksForDate(currentDate);

      for (final scheduledTask in scheduledTasks) {
        existingScheduledTasks[scheduledTask.id] = scheduledTask;
      }

      currentDate = currentDate.add(const Duration(days: 1));
    }

    final existingBlocks = existingScheduledTasks.values.map((scheduledTask) {
      return TimeBlock(
        id: scheduledTask.id,
        taskId: scheduledTask.taskId,
        startTime: scheduledTask.startTime,
        endTime: scheduledTask.endTime,
        blockType: scheduledTask.blockType,
      );
    }).toList();

    final timeBlock = _engine.findAvailableSlot(
      task: task,
      availableStart: availableStart,
      availableEnd: availableEnd,
      existingBlocks: existingBlocks,
    );

    if (timeBlock == null) {
      return null;
    }

    await ScheduleRepository.instance.addScheduledTask(
      timeBlock.toScheduledTask(),
    );

    return timeBlock;
  }
}