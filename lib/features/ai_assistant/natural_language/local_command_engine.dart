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

    if (_asksForCompletedTasks(normalized)) {
      return _listCompletedTasks();
    }

    if (_asksForPendingTasks(normalized)) {
      return _listPendingTasks();
    }

    final startMatch = RegExp(
      r'^(?:please\s+)?(?:start|begin)\s+(.+?)[.!]?$',
      caseSensitive: false,
    ).firstMatch(text);

    if (startMatch != null) {
      return _startTask(startMatch.group(1)!.trim());
    }

    final reopenMatch = RegExp(
      r'^(?:please\s+)?(?:reopen|re-open)\s+(.+?)[.!]?$',
      caseSensitive: false,
    ).firstMatch(text);

    if (reopenMatch != null) {
      return _reopenTask(reopenMatch.group(1)!.trim());
    }

    final statusMatch =
        RegExp(
          r"^(?:(?:what is|what's)\s+the\s+status\s+of|status\s+of)\s+(.+?)[?.!]*$",
          caseSensitive: false,
        ).firstMatch(text) ??
        RegExp(
          r'^(?:is)\s+(.+?)\s+(?:completed|done|finished|pending|in progress|missed)[?.!]*$',
          caseSensitive: false,
        ).firstMatch(text);

    if (statusMatch != null) {
      return _getTaskStatus(statusMatch.group(1)!.trim());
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

  bool _asksForCompletedTasks(String text) {
    return text.contains('completed tasks') ||
        text.contains('finished tasks') ||
        text.contains('done tasks') ||
        text.contains('show completed') ||
        text.contains('list completed');
  }

  String _listCompletedTasks() {
    final tasks =
        _taskRepository.tasks
            .where((task) => task.status == TaskStatus.completed)
            .toList()
          ..sort(_compareTasks);

    if (tasks.isEmpty) {
      return 'You have no completed tasks yet.';
    }

    return 'Here are your completed tasks:\n\n${tasks.map((task) => '• ${task.title}').join('\n')}';
  }

  Task? _findTask(String title) {
    final query = title.trim().toLowerCase();

    if (query.isEmpty) return null;

    final tasks = _taskRepository.tasks;

    final exactMatches = tasks.where(
      (task) => task.title.toLowerCase() == query,
    );

    if (exactMatches.length == 1) return exactMatches.first;
    if (exactMatches.length > 1) return null;

    return _findPartialMatch(tasks, query);
  }

  String _getTaskStatus(String title) {
    final task = _findTask(title);

    if (task == null) {
      return 'I could not identify one matching task named "$title". '
          'Please check the title and try again.';
    }

    final status = switch (task.status) {
      TaskStatus.pending => 'pending',
      TaskStatus.inProgress => 'in progress',
      TaskStatus.completed => 'completed',
      TaskStatus.missed => 'missed',
    };

    return '"${task.title}" is currently $status.';
  }

  Future<String> _startTask(String title) async {
    final task = _findTask(title);

    if (task == null) {
      return 'I could not identify one matching task named "$title". '
          'Please check the title and try again.';
    }

    if (task.status == TaskStatus.completed) {
      return '"${task.title}" is already completed. Reopen it first if needed.';
    }

    if (task.status == TaskStatus.inProgress) {
      return '"${task.title}" is already in progress.';
    }

    await _taskRepository.startTask(task.id);

    return 'Started "${task.title}". Good luck!';
  }

  Future<String> _reopenTask(String title) async {
    final task = _findTask(title);

    if (task == null) {
      return 'I could not identify one matching task named "$title". '
          'Please check the title and try again.';
    }

    if (task.status == TaskStatus.pending) {
      return '"${task.title}" is already pending.';
    }

    await _taskRepository.reopenTask(task.id);

    return '"${task.title}" has been reopened and is now pending.';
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
