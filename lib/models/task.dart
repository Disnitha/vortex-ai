enum TaskPriority { low, medium, high, urgent }

enum TaskStatus { pending, inProgress, completed, missed }

class Task {
  final String id;
  final String title;
  final String? description;
  final TaskPriority priority;
  final TaskStatus status;
  final DateTime? deadline;
  final int estimatedMinutes;
  final String category;
  final bool isRecurring;
  final DateTime createdAt;
  final DateTime? completedAt;
  final bool pendingScheduleCleanup;

  const Task({
    required this.id,
    required this.title,
    this.description,
    this.priority = TaskPriority.medium,
    this.status = TaskStatus.pending,
    this.deadline,
    this.estimatedMinutes = 30,
    this.category = 'General',
    this.isRecurring = false,
    required this.createdAt,
    this.completedAt,
    this.pendingScheduleCleanup = false,
  });

  Task copyWith({
    String? id,
    String? title,
    String? description,
    bool clearDescription = false,
    TaskPriority? priority,
    TaskStatus? status,
    DateTime? deadline,
    bool clearDeadline = false,
    int? estimatedMinutes,
    String? category,
    bool? isRecurring,
    DateTime? createdAt,
    DateTime? completedAt,
    bool clearCompletedAt = false,
    bool? pendingScheduleCleanup,
  }) {
    return Task(
      id: id ?? this.id,
      title: title ?? this.title,
      description: clearDescription ? null : description ?? this.description,
      priority: priority ?? this.priority,
      status: status ?? this.status,
      deadline: clearDeadline ? null : deadline ?? this.deadline,
      estimatedMinutes: estimatedMinutes ?? this.estimatedMinutes,
      category: category ?? this.category,
      isRecurring: isRecurring ?? this.isRecurring,
      createdAt: createdAt ?? this.createdAt,
      completedAt: clearCompletedAt
          ? null
          : completedAt ?? this.completedAt,
      pendingScheduleCleanup:
          pendingScheduleCleanup ?? this.pendingScheduleCleanup,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'priority': priority.name,
      'status': status.name,
      'deadline': deadline?.toIso8601String(),
      'estimatedMinutes': estimatedMinutes,
      'category': category,
      'isRecurring': isRecurring,
      'createdAt': createdAt.toIso8601String(),
      'completedAt': completedAt?.toIso8601String(),
      'pendingScheduleCleanup': pendingScheduleCleanup,
    };
  }

  factory Task.fromMap(Map<String, dynamic> map) {
    return Task(
      id: map['id'] as String,
      title: map['title'] as String,
      description: map['description'] as String?,
      priority: TaskPriority.values.firstWhere(
        (value) => value.name == map['priority'],
        orElse: () => TaskPriority.medium,
      ),
      status: TaskStatus.values.firstWhere(
        (value) => value.name == map['status'],
        orElse: () => TaskStatus.pending,
      ),
      deadline: map['deadline'] != null
          ? DateTime.parse(map['deadline'] as String)
          : null,
      estimatedMinutes: map['estimatedMinutes'] as int? ?? 30,
      category: map['category'] as String? ?? 'General',
      isRecurring: map['isRecurring'] as bool? ?? false,
      createdAt: DateTime.parse(map['createdAt'] as String),
      completedAt: map['completedAt'] == null
          ? null
          : DateTime.parse(map['completedAt'] as String),
      pendingScheduleCleanup: map['pendingScheduleCleanup'] as bool? ?? false,
    );
  }
}