import '../../../models/scheduled_task.dart';

class TimeBlock {
  final String id;
  final String taskId;
  final DateTime startTime;
  final DateTime endTime;
  final ScheduledBlockType blockType;
  final bool isExternal;

  const TimeBlock({
    required this.id,
    required this.taskId,
    required this.startTime,
    required this.endTime,
    this.blockType = ScheduledBlockType.task,
    this.isExternal = false,
  });

  Duration get duration {
    return endTime.difference(startTime);
  }

  bool get isBreak => blockType != ScheduledBlockType.task;

  TimeBlock copyWith({
    String? id,
    String? taskId,
    DateTime? startTime,
    DateTime? endTime,
    ScheduledBlockType? blockType,
    bool? isExternal,
  }) {
    return TimeBlock(
      id: id ?? this.id,
      taskId: taskId ?? this.taskId,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      blockType: blockType ?? this.blockType,
      isExternal: isExternal ?? this.isExternal,
    );
  }

  bool overlaps(TimeBlock other) {
    return startTime.isBefore(other.endTime) &&
        endTime.isAfter(other.startTime);
  }

  ScheduledTask toScheduledTask() {
    if (isExternal) {
      throw StateError(
        'External calendar events cannot be saved as Vortex scheduled tasks.',
      );
    }

    return ScheduledTask(
      id: id,
      taskId: taskId,
      startTime: startTime,
      endTime: endTime,
      blockType: blockType,
    );
  }
}
