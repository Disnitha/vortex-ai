import 'package:flutter/material.dart';

import '../../core/services/task_repository.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../models/task.dart';
import 'create_task_screen.dart';
import 'task_details_screen.dart';
import '../../core/services/schedule_repository.dart';

class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  final TaskRepository _repository = TaskRepository.instance;
  final TextEditingController _searchController = TextEditingController();
  final ScheduleRepository _scheduleRepository = ScheduleRepository.instance;

  String _searchQuery = '';
  String _selectedStatus = 'All';
  String _selectedPriority = 'All';
  String _selectedCategory = 'All';
  String _selectedSort = 'Default order';
  bool _showFilters = false;

  List<Task> get _tasks => _repository.tasks;

  static const List<String> _statuses = [
    'All',
    'Pending',
    'In Progress',
    'Completed',
    'Missed',
  ];

  static const List<String> _priorities = [
    'All',
    'Low',
    'Medium',
    'High',
    'Urgent',
  ];

  static const List<String> _categories = [
    'All',
    'General',
    'Study',
    'Work',
    'Personal',
    'Health',
  ];

  static const List<String> _sortOptions = [
    'Default order',
    'Priority (highest first)',
    'Deadline (earliest first)',
    'Newest first',
    'Oldest first',
    'Shortest first',
    'Longest first',
  ];

  @override
  void initState() {
    super.initState();
    _repository.addListener(_onTasksChanged);
  }

  @override
  void dispose() {
    _repository.removeListener(_onTasksChanged);
    _searchController.dispose();
    super.dispose();
  }

  void _onTasksChanged() {
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _updateTaskStatus(Task task, TaskStatus status) async {
    await _repository.updateTaskStatus(task.id, status);
  }

  Future<void> _openCreateTask() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CreateTaskScreen()),
    );
  }

  Future<void> _openTask(Task task) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => TaskDetailsScreen(task: task)),
    );
  }

  Future<void> _deleteTask(Task task) async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Delete Task?'),
          content: Text('Are you sure you want to delete "${task.title}"?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (shouldDelete != true) return;

    await _scheduleRepository.removeScheduledTasksForTask(task.id);
    await _repository.removeTask(task.id);

    if (!mounted) return;

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Task "${task.title}" deleted.')));
  }

  String _priorityLabel(TaskPriority priority) {
    switch (priority) {
      case TaskPriority.low:
        return 'Low';
      case TaskPriority.medium:
        return 'Medium';
      case TaskPriority.high:
        return 'High';
      case TaskPriority.urgent:
        return 'Urgent';
    }
  }

  String _statusLabel(TaskStatus status) {
    switch (status) {
      case TaskStatus.pending:
        return 'Pending';
      case TaskStatus.inProgress:
        return 'In Progress';
      case TaskStatus.completed:
        return 'Completed';
      case TaskStatus.missed:
        return 'Missed';
    }
  }

  IconData _categoryIcon(String category) {
    switch (category) {
      case 'Study':
        return Icons.school_rounded;
      case 'Work':
        return Icons.work_rounded;
      case 'Personal':
        return Icons.person_rounded;
      case 'Health':
        return Icons.favorite_rounded;
      default:
        return Icons.task_alt_rounded;
    }
  }

  bool get _hasActiveCriteria {
    return _searchQuery.isNotEmpty ||
        _selectedStatus != 'All' ||
        _selectedPriority != 'All' ||
        _selectedCategory != 'All' ||
        _selectedSort != 'Default order';
  }

  List<Task> get _visibleTasks {
    final query = _searchQuery.trim().toLowerCase();

    final result = _tasks.where((task) {
      final matchesSearch =
          query.isEmpty ||
          task.title.toLowerCase().contains(query) ||
          (task.description?.toLowerCase().contains(query) ?? false);

      final matchesStatus =
          _selectedStatus == 'All' ||
          _statusLabel(task.status) == _selectedStatus;

      final matchesPriority =
          _selectedPriority == 'All' ||
          _priorityLabel(task.priority) == _selectedPriority;

      final matchesCategory =
          _selectedCategory == 'All' ||
          task.category.toLowerCase() == _selectedCategory.toLowerCase();

      return matchesSearch &&
          matchesStatus &&
          matchesPriority &&
          matchesCategory;
    }).toList();

    switch (_selectedSort) {
      case 'Priority (highest first)':
        const priorityOrder = {
          TaskPriority.urgent: 0,
          TaskPriority.high: 1,
          TaskPriority.medium: 2,
          TaskPriority.low: 3,
        };
        result.sort(
          (a, b) =>
              priorityOrder[a.priority]!.compareTo(priorityOrder[b.priority]!),
        );
        break;

      case 'Deadline (earliest first)':
        result.sort((a, b) {
          if (a.deadline == null && b.deadline == null) return 0;
          if (a.deadline == null) return 1;
          if (b.deadline == null) return -1;
          return a.deadline!.compareTo(b.deadline!);
        });
        break;

      case 'Newest first':
        result.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        break;

      case 'Oldest first':
        result.sort((a, b) => a.createdAt.compareTo(b.createdAt));
        break;

      case 'Shortest first':
        result.sort((a, b) => a.estimatedMinutes.compareTo(b.estimatedMinutes));
        break;

      case 'Longest first':
        result.sort((a, b) => b.estimatedMinutes.compareTo(a.estimatedMinutes));
        break;
    }

    return result;
  }

  void _clearFilters() {
    setState(() {
      _searchController.clear();
      _searchQuery = '';
      _selectedStatus = 'All';
      _selectedPriority = 'All';
      _selectedCategory = 'All';
      _selectedSort = 'Default order';
    });
  }

  Widget _buildFilterDropdown({
    required String label,
    required String value,
    required List<String> options,
    required ValueChanged<String?> onChanged,
    required Key key,
  }) {
    return DropdownButtonFormField<String>(
      key: key,
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
      ),
      items: options
          .map((option) => DropdownMenuItem(value: option, child: Text(option)))
          .toList(),
      onChanged: onChanged,
    );
  }

  Widget _buildFilters() {
    if (!_showFilters) return const SizedBox.shrink();

    return Card(
      key: const ValueKey('task_filters_panel'),
      margin: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Filter Tasks', style: AppTextStyles.title),
            const SizedBox(height: AppSpacing.md),
            _buildFilterDropdown(
              key: const ValueKey('status_filter'),
              label: 'Status',
              value: _selectedStatus,
              options: _statuses,
              onChanged: (value) {
                if (value != null) {
                  setState(() => _selectedStatus = value);
                }
              },
            ),
            const SizedBox(height: AppSpacing.md),
            _buildFilterDropdown(
              key: const ValueKey('priority_filter'),
              label: 'Priority',
              value: _selectedPriority,
              options: _priorities,
              onChanged: (value) {
                if (value != null) {
                  setState(() => _selectedPriority = value);
                }
              },
            ),
            const SizedBox(height: AppSpacing.md),
            _buildFilterDropdown(
              key: const ValueKey('category_filter'),
              label: 'Category',
              value: _selectedCategory,
              options: _categories,
              onChanged: (value) {
                if (value != null) {
                  setState(() => _selectedCategory = value);
                }
              },
            ),
            const SizedBox(height: AppSpacing.md),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                key: const ValueKey('clear_filters_button'),
                onPressed: _clearFilters,
                icon: const Icon(Icons.clear_all_rounded),
                label: const Text('Clear filters'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSortMenu() {
    return PopupMenuButton<String>(
      key: const ValueKey('task_sort_menu'),
      tooltip: 'Sort tasks',
      initialValue: _selectedSort,
      onSelected: (value) {
        setState(() => _selectedSort = value);
      },
      itemBuilder: (context) => _sortOptions
          .map(
            (option) =>
                PopupMenuItem<String>(value: option, child: Text(option)),
          )
          .toList(),
      icon: const Icon(Icons.sort_rounded),
    );
  }

  Widget _buildSearchField() {
    return TextField(
      key: const ValueKey('task_search_field'),
      controller: _searchController,
      onChanged: (value) {
        setState(() => _searchQuery = value);
      },
      decoration: InputDecoration(
        hintText: 'Search tasks...',
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: _searchQuery.isEmpty
            ? null
            : IconButton(
                key: const ValueKey('clear_search_button'),
                tooltip: 'Clear search',
                onPressed: () {
                  _searchController.clear();
                  setState(() => _searchQuery = '');
                },
                icon: const Icon(Icons.close_rounded),
              ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  Widget _buildEmptyState() {
    if (_tasks.isEmpty) {
      return const Padding(
        padding: EdgeInsets.only(top: AppSpacing.xxxl),
        child: Center(
          child: Column(
            children: [
              Icon(
                Icons.task_alt_rounded,
                size: 56,
                color: AppColors.textSecondary,
              ),
              SizedBox(height: AppSpacing.md),
              Text('No tasks yet.', style: AppTextStyles.title),
              SizedBox(height: AppSpacing.sm),
              Text(
                'Create your first task to get started.',
                style: AppTextStyles.body,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xxxl),
      child: Center(
        child: Column(
          children: [
            const Icon(
              Icons.search_off_rounded,
              size: 52,
              color: AppColors.textSecondary,
            ),
            const SizedBox(height: AppSpacing.md),
            const Text('No matching tasks.', style: AppTextStyles.title),
            const SizedBox(height: AppSpacing.sm),
            const Text(
              'Try changing your search or filters.',
              style: AppTextStyles.body,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.md),
            TextButton(
              onPressed: _clearFilters,
              child: const Text('Clear filters'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visibleTasks = _visibleTasks;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tasks', style: AppTextStyles.title),
        actions: [
          IconButton(
            key: const ValueKey('toggle_task_filters'),
            tooltip: 'Filter tasks',
            onPressed: () {
              setState(() => _showFilters = !_showFilters);
            },
            icon: Icon(
              _showFilters
                  ? Icons.filter_list_off_rounded
                  : Icons.filter_list_rounded,
            ),
          ),
          _buildSortMenu(),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCreateTask,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Task'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            const Text('Your Tasks', style: AppTextStyles.headline),
            const SizedBox(height: AppSpacing.sm),
            const Text(
              'Manage your tasks and let Vortex AI organize them.',
              style: AppTextStyles.body,
            ),
            const SizedBox(height: AppSpacing.lg),
            _buildSearchField(),
            const SizedBox(height: AppSpacing.md),
            _buildFilters(),
            if (_tasks.isNotEmpty && visibleTasks.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: Row(
                  children: [
                    Text(
                      '${visibleTasks.length} of ${_tasks.length} tasks',
                      style: AppTextStyles.body,
                    ),
                    const Spacer(),
                    if (_hasActiveCriteria)
                      TextButton(
                        onPressed: _clearFilters,
                        child: const Text('Reset'),
                      ),
                  ],
                ),
              ),
            if (visibleTasks.isEmpty)
              _buildEmptyState()
            else
              ...visibleTasks.map(
                (task) => Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.md),
                  child: _TaskCard(
                    task: task,
                    priority: _priorityLabel(task.priority),
                    icon: _categoryIcon(task.category),
                    onTap: () => _openTask(task),
                    onLongPress: () => _deleteTask(task),
                    onStatusChanged: (status) =>
                        _updateTaskStatus(task, status),
                  ),
                ),
              ),
            const SizedBox(height: 80),
          ],
        ),
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  final Task task;
  final String priority;
  final IconData icon;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final ValueChanged<TaskStatus> onStatusChanged;

  const _TaskCard({
    required this.task,
    required this.priority,
    required this.icon,
    required this.onTap,
    required this.onLongPress,
    required this.onStatusChanged,
  });

  String _statusLabel(TaskStatus status) {
    switch (status) {
      case TaskStatus.pending:
        return 'Pending';
      case TaskStatus.inProgress:
        return 'In Progress';
      case TaskStatus.completed:
        return 'Completed';
      case TaskStatus.missed:
        return 'Missed';
    }
  }

  Color _statusColor(TaskStatus status) {
    switch (status) {
      case TaskStatus.pending:
        return AppColors.primaryLight;
      case TaskStatus.inProgress:
        return Colors.orange;
      case TaskStatus.completed:
        return Colors.green;
      case TaskStatus.missed:
        return Colors.red;
    }
  }

  @override
  Widget build(BuildContext context) {
    final statusColor = _statusColor(task.status);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: AppColors.primaryLight, size: 24),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(task.title, style: AppTextStyles.title),
                    const SizedBox(height: 6),
                    Text(
                      '${task.category} • ${task.estimatedMinutes} min',
                      style: AppTextStyles.body.copyWith(fontSize: 13),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            priority,
                            style: const TextStyle(
                              color: AppColors.primaryLight,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            _statusLabel(task.status),
                            key: ValueKey('task_status_${task.id}'),
                            style: TextStyle(
                              color: statusColor,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              PopupMenuButton<TaskStatus>(
                key: ValueKey('task_status_menu_${task.id}'),
                tooltip: 'Change task status',
                icon: const Icon(Icons.more_vert_rounded),
                onSelected: onStatusChanged,
                itemBuilder: (context) => TaskStatus.values
                    .map(
                      (status) => PopupMenuItem<TaskStatus>(
                        value: status,
                        child: Text(_statusLabel(status)),
                      ),
                    )
                    .toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
