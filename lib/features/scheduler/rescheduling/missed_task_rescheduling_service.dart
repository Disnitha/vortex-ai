import '../../../core/services/schedule_repository.dart';
import '../../../models/task.dart';
import '../time_blocking/time_block.dart';
import '../time_blocking/time_blocking_engine.dart';
import '../../../models/scheduled_task.dart';

class MissedTaskReschedulingService {
  MissedTaskReschedulingService._();

  static final MissedTaskReschedulingService instance =
      MissedTaskReschedulingService._();

  final TimeBlockingEngine _timeBlockingEngine = TimeBlockingEngine();

  Future<TimeBlock?> rescheduleTask({
    required Task task,
    required DateTime availableStart,
    required DateTime availableEnd,
  }) async {
    if (task.status != TaskStatus.missed) {
      return null;
    }

    // Prevent duplicate scheduling of an already-rescheduled task.
    final hasExistingTaskBlock = ScheduleRepository.instance.scheduledTasks.any(
      (block) => !block.isBreak && block.taskId == task.id,
    );

    if (hasExistingTaskBlock) {
      return null;
    }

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

    final timeBlock = _timeBlockingEngine.findAvailableSlot(
      task: task,
      availableStart: availableStart,
      availableEnd: availableEnd,
      existingBlocks: existingBlocks,
    );

    if (timeBlock == null) {
      return null;
    }

    // Never reschedule a task beyond its deadline.
    if (task.deadline != null && timeBlock.endTime.isAfter(task.deadline!)) {
      return null;
    }

    await ScheduleRepository.instance.addScheduledTask(
      timeBlock.toScheduledTask(),
    );

    return timeBlock;
  }

  Future<TimeBlock?> rescheduleTaskAutomatically(
    Task task, {
    DateTime? now,
  }) async {
    if (task.status != TaskStatus.missed) {
      return null;
    }

    final currentTime = now ?? DateTime.now();

    final availableStart = currentTime.add(const Duration(minutes: 15));

    final availableEnd = DateTime(
      currentTime.year,
      currentTime.month,
      currentTime.day,
      23,
      59,
    );

    if (!availableStart.isBefore(availableEnd)) {
      return null;
    }

    return rescheduleTask(
      task: task,
      availableStart: availableStart,
      availableEnd: availableEnd,
    );
  }
}
