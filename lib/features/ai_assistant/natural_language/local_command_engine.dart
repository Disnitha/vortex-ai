import '../../../core/services/task_repository.dart';
import '../../../models/task.dart';

class LocalCommandEngine {
  LocalCommandEngine({TaskRepository? taskRepository})
    : _taskRepository = taskRepository ?? TaskRepository.instance;

  final TaskRepository _taskRepository;

  Future<String> respondTo(String input) async {
    final text = input.trim();

    if (text.isEmpty) {
      return 'Type a message and I will try to help.';
    }

    final normalized = text.toLowerCase();

    if (_isGreeting(normalized)) {
      return 'Hey! I am Vortex AI. I can manage your saved tasks locally. '
          'Try asking me to show your pending tasks or create a new task.';
    }

    if (_asksForPendingTasks(normalized)) {
      return _listPendingTasks();
    }

    final createMatch = RegExp(
      r'^(?:please\s+)?(?:create|add|make)\s+(?:a\s+)?task\s+(?:called|named)\s+(.+)$',
      caseSensitive: false,
    ).firstMatch(text);

    if (createMatch != null) {
      return _createTask(createMatch.group(1)!.trim());
    }

    final completeMatch = RegExp(
      r'^(?:please\s+)?(?:mark|set)\s+(.+?)\s+as\s+completed[.!]?$',
      caseSensitive: false,
    ).firstMatch(text);

    if (completeMatch != null) {
      return _completeTask(completeMatch.group(1)!.trim());
    }

    if (_asksWhatToDoNext(normalized)) {
      return _recommendNextTask();
    }

    if (normalized == 'help' ||
        normalized.contains('what can you do') ||
        normalized.contains('how do i use you')) {
      return 'Here is what I can do right now:\n\n'
          '• Show my pending tasks\n'
          '• Create a task called Study Physics\n'
          '• Mark Study Physics as completed\n'
          '• What should I do next?\n\n'
          'These commands run locally using your saved Vortex tasks.';
    }

    return 'I am using Vortex AI’s free local command engine, not a '
        'connected generative AI model yet. Try “help” to see the commands '
        'I currently understand.';
  }

  bool _isGreeting(String text) {
    return RegExp(
      r'^(hello|hi|hey|good morning|good afternoon|good evening)[!. ]*$',
    ).hasMatch(text);
  }

  bool _asksForPendingTasks(String text) {
    return text.contains('pending tasks') ||
        text.contains('show my tasks') ||
        text.contains('organize') ||
        text.contains('organise') ||
        text.contains('list my tasks') ||
        text.contains('show tasks') ||
        text.contains('my to-do list') ||
        text.contains('my todo list');
  }

  bool _asksWhatToDoNext(String text) {
    return text.contains('what should i do next') ||
        text.contains('what do i do next') ||
        text.contains('next task') ||
        text.contains('recommend a task');
  }

  String _listPendingTasks() {
    final tasks =
        _taskRepository.tasks
            .where(
              (task) =>
                  task.status == TaskStatus.pending ||
                  task.status == TaskStatus.inProgress,
            )
            .toList()
          ..sort(_compareTasks);

    if (tasks.isEmpty) {
      return 'You have no pending tasks right now. Nice work! '
          'You can create one by saying “Create a task called Study Physics”.';
    }

    final lines = tasks
        .map((task) {
          final status = task.status == TaskStatus.inProgress
              ? 'In progress'
              : 'Pending';
          return '• ${task.title} — $status '
              '(${task.estimatedMinutes} min, ${task.priority.name} priority)';
        })
        .join('\n');

    return 'Here are your outstanding tasks:\n\n$lines';
  }

  Future<String> _createTask(String title) async {
    final cleanTitle = title.replaceFirst(RegExp(r'[.!?]+$'), '').trim();

    if (cleanTitle.isEmpty) {
      return 'Please provide a title for your new task.';
    }

    final existing = _taskRepository.tasks.where(
      (task) => task.title.toLowerCase() == cleanTitle.toLowerCase(),
    );

    if (existing.isNotEmpty) {
      return 'A task named "$cleanTitle" already exists. '
          'You can use its existing task instead.';
    }

    final task = Task(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      title: cleanTitle,
      createdAt: DateTime.now(),
    );

    await _taskRepository.addTask(task);

    return 'Task created and saved: "$cleanTitle". '
        'It is now in your pending tasks.';
  }

  Future<String> _completeTask(String title) async {
    final query = title.toLowerCase().trim();
    final tasks = _taskRepository.tasks;

    final matches = tasks.where((task) => task.title.toLowerCase() == query);

    final task = matches.isNotEmpty
        ? matches.first
        : _findPartialMatch(tasks, query);

    if (task == null) {
      return 'I could not find a task named "$title". '
          'Check the task title and try again.';
    }

    if (task.status == TaskStatus.completed) {
      return '"${task.title}" is already completed.';
    }

    await _taskRepository.updateTask(
      task.copyWith(status: TaskStatus.completed),
    );

    return 'Done! "${task.title}" has been marked as completed.';
  }

  Task? _findPartialMatch(List<Task> tasks, String query) {
    final matches = tasks.where(
      (task) => task.title.toLowerCase().contains(query),
    );

    // Avoid updating the wrong task when multiple titles match.
    return matches.length == 1 ? matches.first : null;
  }

  String _recommendNextTask() {
    final tasks =
        _taskRepository.tasks
            .where((task) => task.status == TaskStatus.pending)
            .toList()
          ..sort(_compareTasks);

    if (tasks.isEmpty) {
      return 'You have no pending tasks to recommend. '
          'Create a task whenever you are ready.';
    }

    final task = tasks.first;
    final deadlineText = task.deadline == null
        ? ''
        : ' Its deadline is ${task.deadline!.toLocal()}.';

    return 'I recommend starting with "${task.title}". '
        'It has ${task.priority.name} priority and should take about '
        '${task.estimatedMinutes} minutes.$deadlineText';
  }

  int _compareTasks(Task a, Task b) {
    int priorityRank(TaskPriority priority) {
      switch (priority) {
        case TaskPriority.urgent:
          return 0;
        case TaskPriority.high:
          return 1;
        case TaskPriority.medium:
          return 2;
        case TaskPriority.low:
          return 3;
      }
    }

    final priorityComparison = priorityRank(a.priority)
        .compareTo(priorityRank(b.priority));

    if (priorityComparison != 0) {
      return priorityComparison;
    }

    if (a.deadline != null && b.deadline != null) {
      return a.deadline!.compareTo(b.deadline!);
    }

    if (a.deadline != null) return -1;
    if (b.deadline != null) return 1;

    return a.createdAt.compareTo(b.createdAt);
  }
}
