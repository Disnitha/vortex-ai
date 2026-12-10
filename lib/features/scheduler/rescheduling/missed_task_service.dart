
import '../../../core/services/task_repository.dart';
import '../../../core/services/schedule_repository.dart';
import '../../../models/task.dart';
import 'missed_task_rescheduling_service.dart';

class MissedTaskService {
  MissedTaskService._();

  static final MissedTaskService instance = MissedTaskService._();

  Future<int> detectMissedTasks({DateTime? now}) async {
    final currentTime = now ?? DateTime.now();

    final taskRepository = TaskRepository.instance;
    final scheduleRepository = ScheduleRepository.instance;

    // Only inspect expired task blocks. Breaks do not represent tasks.
    final expiredBlocks = scheduleRepository.scheduledTasks
        .where(
          (block) =>
              !block.isBreak && block.endTime.isBefore(currentTime),
        )
        .toList();

    // Group expired blocks by task so a task is processed only once.
    final expiredTaskIds = expiredBlocks
        .map((block) => block.taskId)
        .toSet();

    var missedCount = 0;

    for (final taskId in expiredTaskIds) {
      final task = taskRepository.tasks.firstWhere(
        (task) => task.id == taskId,
        orElse: () => throw StateError('Task not found: $taskId'),
      );

      // Remove expired sessions, but preserve future or active sessions.
      final taskExpiredBlocks = expiredBlocks.where(
        (block) => block.taskId == taskId,
      );

      for (final block in taskExpiredBlocks) {
        await scheduleRepository.removeScheduledTask(block.id);
      }

      // Completed and already-missed tasks must not be processed again.
      if (task.status == TaskStatus.completed ||
          task.status == TaskStatus.missed) {
        continue;
      }

      // If another session is still active or scheduled in the future,
      // the task itself must not be marked as missed.
      final hasRemainingSession = scheduleRepository.scheduledTasks.any(
        (block) =>
            !block.isBreak &&
            block.taskId == taskId &&
            !block.endTime.isBefore(currentTime),
      );

      if (hasRemainingSession) {
        continue;
      }

      await taskRepository.markTaskMissed(taskId);

      missedCount++;

      final missedTask = task.copyWith(status: TaskStatus.missed);

      await MissedTaskReschedulingService.instance
          .rescheduleTaskAutomatically(
        missedTask,
        now: currentTime,
      );
    }

    return missedCount;
  }
}
