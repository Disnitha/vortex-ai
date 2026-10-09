
enum ScheduledBlockType {
  task,
  shortBreak,
  longBreak,
}

class ScheduledTask {
  final String id;
  final String taskId;
  final DateTime startTime;
  final DateTime endTime;
  final ScheduledBlockType blockType;

  const ScheduledTask({
    required this.id,
    required this.taskId,
    required this.startTime,
    required this.endTime,
    this.blockType = ScheduledBlockType.task,
  });

  Duration get duration => endTime.difference(startTime);

  bool get isBreak => blockType != ScheduledBlockType.task;

  ScheduledTask copyWith({
    String? id,
    String? taskId,
    DateTime? startTime,
    DateTime? endTime,
    ScheduledBlockType? blockType,
  }) {
    return ScheduledTask(
      id: id ?? this.id,
      taskId: taskId ?? this.taskId,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      blockType: blockType ?? this.blockType,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'taskId': taskId,
      'startTime': startTime.toIso8601String(),
      'endTime': endTime.toIso8601String(),
      'blockType': blockType.name,
    };
  }

  factory ScheduledTask.fromMap(Map<String, dynamic> map) {
    final savedBlockType = map['blockType'];

    final blockType = ScheduledBlockType.values.firstWhere(
      (type) => type.name == savedBlockType,
      orElse: () => ScheduledBlockType.task,
    );

    return ScheduledTask(
      id: map['id'] as String,
      taskId: map['taskId'] as String,
      startTime: DateTime.parse(map['startTime'] as String),
      endTime: DateTime.parse(map['endTime'] as String),
      blockType: blockType,
    );
  }
}