import 'package:flutter/material.dart';

import '../../core/services/task_repository.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../models/task.dart';
import '../tasks/create_task_screen.dart';
import '../tasks/task_details_screen.dart';
import '../scheduler/ai_scheduler/ai_scheduler.dart';
import '../insights/productivity_insights_screen.dart';

enum _TaskFilter { all, active, completed, missed }

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final TaskRepository _repository = TaskRepository.instance;
  final AiScheduler _aiScheduler = const AiScheduler();

  _TaskFilter _selectedTaskFilter = _TaskFilter.all;

  List<Task> get _filteredTasks {
    switch (_selectedTaskFilter) {
      case _TaskFilter.all:
        return _tasks;
      case _TaskFilter.active:
        return _tasks
            .where(
              (task) =>
                  task.status == TaskStatus.pending ||
                  task.status == TaskStatus.inProgress,
            )
            .toList();
      case _TaskFilter.completed:
        return _tasks
            .where((task) => task.status == TaskStatus.completed)
            .toList();
      case _TaskFilter.missed:
        return _tasks
            .where((task) => task.status == TaskStatus.missed)
            .toList();
    }
  }

  List<Task> get _tasks => _repository.tasks;

  int get _completedCount =>
      _tasks.where((task) => task.status == TaskStatus.completed).length;

  int get _activeCount => _tasks
      .where(
        (task) =>
            task.status == TaskStatus.pending ||
            task.status == TaskStatus.inProgress,
      )
      .length;

  int get _missedCount =>
      _tasks.where((task) => task.status == TaskStatus.missed).length;

  double get _completionProgress =>
      _tasks.isEmpty ? 0 : _completedCount / _tasks.length;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _repository.addListener(_onTasksChanged);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _repository.removeListener(_onTasksChanged);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      setState(() {});
    }
  }

  void _onTasksChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _openProductivityInsights() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ProductivityInsightsScreen()),
    );
  }

  Widget _buildInsightsEntry() {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const ValueKey('open-productivity-insights'),
        onTap: _openProductivityInsights,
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
                child: const Icon(
                  Icons.insights_rounded,
                  color: AppColors.primaryLight,
                  size: 25,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Productivity Insights', style: AppTextStyles.title),
                    SizedBox(height: 4),
                    Text(
                      'Explore your progress and productivity trends',
                      style: AppTextStyles.body,
                    ),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward_ios_rounded, size: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTaskFilters() {
    final filters = [
      (filter: _TaskFilter.all, label: 'All', count: _tasks.length),
      (filter: _TaskFilter.active, label: 'Active', count: _activeCount),
      (
        filter: _TaskFilter.completed,
        label: 'Completed',
        count: _completedCount,
      ),
      (filter: _TaskFilter.missed, label: 'Missed', count: _missedCount),
    ];

    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: filters.map((item) {
        final isSelected = _selectedTaskFilter == item.filter;

        return ChoiceChip(
          key: ValueKey('task-filter-${item.filter.name}'),
          label: Text('${item.label} (${item.count})'),
          selected: isSelected,
          onSelected: (_) {
            setState(() {
              _selectedTaskFilter = item.filter;
            });
          },
          selectedColor: AppColors.primary.withValues(alpha: 0.22),
          backgroundColor: AppColors.darkSurface,
          labelStyle: TextStyle(
            color: isSelected
                ? AppColors.primaryLight
                : AppColors.textSecondary,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
          ),
          side: BorderSide(
            color: isSelected ? AppColors.primary : AppColors.darkBorder,
          ),
          showCheckmark: false,
        );
      }).toList(),
    );
  }

  Widget _buildScoreBreakdown(Task task) {
    final breakdown = _aiScheduler.scoreBreakdownFor(task);

    return Container(
      margin: const EdgeInsets.only(top: AppSpacing.md),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: Material(
          color: Colors.transparent,
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            childrenPadding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              0,
              AppSpacing.md,
              AppSpacing.md,
            ),
            iconColor: Colors.white,
            collapsedIconColor: Colors.white,
            title: const Text(
              'Why this task?',
              style: TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: const Text(
              'View AI scoring breakdown',
              style: TextStyle(color: Colors.white70, fontSize: 12),
            ),
            children: [
              const Divider(color: Colors.white24),
              ...breakdown.reasons.map(
                (reason) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.check_circle_outline_rounded,
                        color: AppColors.cyan,
                        size: 17,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          reason,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Divider(color: Colors.white24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Total AI score',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  Text(
                    '${breakdown.score}',
                    style: const TextStyle(
                      color: AppColors.cyan,
                      fontWeight: FontWeight.w800,
                      fontSize: 20,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _getGreeting() {
    final hour = DateTime.now().hour;

    if (hour >= 5 && hour < 12) {
      return 'Good morning 👋';
    } else if (hour >= 12 && hour < 17) {
      return 'Good afternoon 👋';
    } else if (hour >= 17 && hour < 21) {
      return 'Good evening 👋';
    } else {
      return 'Working late? 👋';
    }
  }

  Task? get _recommendedTask {
    final prioritizedTasks = _aiScheduler.prioritizeTasks(_tasks);

    for (final task in prioritizedTasks) {
      if (task.status == TaskStatus.pending) {
        return task;
      }
    }

    return null;
  }

  Future<void> _openCreateTask() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const CreateTaskScreen()),
    );
  }

  Future<void> _startRecommendedTask(Task task) async {
    await _repository.startTask(task.id);

    if (!mounted) return;

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('"${task.title}" started.')));
  }

  String _recommendationReason(Task task) {
    const scheduler = AiScheduler();
    final breakdown = scheduler.scoreBreakdownFor(task);

    return '${breakdown.reasons.join(' • ')}. '
        'Task score: ${breakdown.score}. '
        'Other tasks may rank differently depending on their scores and tie-breakers.';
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

  @override
  Widget build(BuildContext context) {
    final recommendedTask = _recommendedTask;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Vortex AI', style: AppTextStyles.title),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.lg,
            112,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_getGreeting(), style: AppTextStyles.headline),
                  const SizedBox(height: AppSpacing.sm),
                  const Text(
                    'Make today productive, one task at a time.',
                    style: AppTextStyles.body,
                  ),
                  const SizedBox(height: AppSpacing.xl),

                  _buildOverviewCard(),

                  const SizedBox(height: AppSpacing.md),

                  _buildInsightsEntry(),

                  const SizedBox(height: AppSpacing.lg),

                  _buildRecommendationCard(recommendedTask),

                  const SizedBox(height: AppSpacing.xxl),

                  const Text('Your Tasks', style: AppTextStyles.title),

                  const SizedBox(height: AppSpacing.md),

                  if (_tasks.isEmpty)
                    _buildEmptyState()
                  else ...[
                    _buildTaskFilters(),

                    const SizedBox(height: AppSpacing.md),

                    if (_filteredTasks.isEmpty)
                      _buildFilteredEmptyState()
                    else
                      ..._filteredTasks.map(
                        (task) => Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                          child: _TaskItem(
                            task: task,
                            icon: _categoryIcon(task.category),
                          ),
                        ),
                      ),
                  ],

                  const SizedBox(height: AppSpacing.xxl),
                ],
              ),
            ),
          ),
        ),
      ),
      floatingActionButton: _tasks.isEmpty
          ? null
          : FloatingActionButton(
              onPressed: _openCreateTask,
              tooltip: 'Create task',
              child: const Icon(Icons.add_rounded),
            ),
    );
  }

  Widget _buildOverviewCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.darkSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.darkBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Your Overview', style: AppTextStyles.title),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                child: _OverviewStat(
                  label: 'Total',
                  value: _tasks.length,
                  icon: Icons.layers_rounded,
                  color: AppColors.primaryLight,
                ),
              ),
              Expanded(
                child: _OverviewStat(
                  label: 'Completed',
                  value: _completedCount,
                  icon: Icons.check_circle_rounded,
                  color: AppColors.success,
                ),
              ),
              Expanded(
                child: _OverviewStat(
                  label: 'Active',
                  value: _activeCount,
                  icon: Icons.pending_actions_rounded,
                  color: AppColors.cyan,
                ),
              ),
            ],
          ),
          if (_missedCount > 0) ...[
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  size: 16,
                  color: AppColors.warning,
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  '$_missedCount missed '
                  '${_missedCount == 1 ? 'task' : 'tasks'}',
                  style: AppTextStyles.body.copyWith(
                    color: AppColors.warning,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.xl),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Overall progress', style: AppTextStyles.label),
              Text(
                '${(_completionProgress * 100).round()}%',
                style: AppTextStyles.title.copyWith(
                  color: AppColors.primaryLight,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: LinearProgressIndicator(
              value: _completionProgress,
              minHeight: 9,
              backgroundColor: AppColors.darkBorder,
              valueColor: const AlwaysStoppedAnimation<Color>(
                AppColors.primary,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            '$_completedCount of ${_tasks.length} tasks completed',
            style: AppTextStyles.body.copyWith(fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildRecommendationCard(Task? task) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primaryDark, AppColors.primary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.auto_awesome_rounded,
                color: Colors.white,
                size: 23,
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                'AI Recommendation',
                style: AppTextStyles.label.copyWith(color: Colors.white),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          if (task == null) ...[
            const Text(
              'You’re all caught up!',
              style: TextStyle(
                color: Colors.white,
                fontSize: 21,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            const Text(
              'Add a new task when you’re ready. '
              'Vortex AI will help you prioritize it.',
              style: TextStyle(color: Colors.white70, height: 1.5),
            ),
            const SizedBox(height: AppSpacing.md),
            OutlinedButton.icon(
              onPressed: _openCreateTask,
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white70),
              ),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Create a task'),
            ),
          ] else ...[
            _buildScoreBreakdown(task),
            const Text(
              'Your next recommended task',
              style: TextStyle(color: Colors.white70, fontSize: 13),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              task.title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 21,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              '${task.priority.name.toUpperCase()} priority  •  '
              '${task.estimatedMinutes} minutes',
              style: const TextStyle(color: Colors.white70, fontSize: 13),
            ),
            const SizedBox(height: AppSpacing.md),

            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.lightbulb_outline_rounded,
                    color: Colors.white,
                    size: 19,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      _recommendationReason(task),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        height: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton.icon(
              onPressed: () => _startRecommendedTask(task),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: AppColors.primaryDark,
              ),
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Start recommended task'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: AppColors.darkSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.darkBorder),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.task_alt_rounded,
            size: 46,
            color: AppColors.primaryLight,
          ),
          const SizedBox(height: AppSpacing.md),
          const Text('No tasks yet', style: AppTextStyles.title),
          const SizedBox(height: AppSpacing.sm),
          const Text(
            'Create your first task and let Vortex AI '
            'help you organize your time.',
            style: AppTextStyles.body,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.lg),
          FilledButton.icon(
            onPressed: _openCreateTask,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Create your first task'),
          ),
        ],
      ),
    );
  }

  Widget _buildFilteredEmptyState() {
    final message = switch (_selectedTaskFilter) {
      _TaskFilter.all => 'No tasks found.',
      _TaskFilter.active => 'No active tasks.',
      _TaskFilter.completed => 'No completed tasks yet.',
      _TaskFilter.missed => 'No missed tasks. Great work!',
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: AppColors.darkSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.darkBorder),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.filter_list_rounded,
            size: 38,
            color: AppColors.primaryLight,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(message, style: AppTextStyles.title),
          const SizedBox(height: AppSpacing.sm),
          const Text(
            'Try another filter to see your tasks.',
            style: AppTextStyles.body,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.md),
          TextButton.icon(
            onPressed: () {
              setState(() {
                _selectedTaskFilter = _TaskFilter.all;
              });
            },
            icon: const Icon(Icons.clear_all_rounded),
            label: const Text('Show all tasks'),
          ),
        ],
      ),
    );
  }
}

class _OverviewStat extends StatelessWidget {
  final String label;
  final int value;
  final IconData icon;
  final Color color;

  const _OverviewStat({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, color: color, size: 21),
        const SizedBox(height: AppSpacing.sm),
        Text('$value', style: AppTextStyles.headline.copyWith(fontSize: 22)),
        const SizedBox(height: 4),
        Text(
          label,
          style: AppTextStyles.body.copyWith(fontSize: 11),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class _TaskItem extends StatelessWidget {
  final Task task;
  final IconData icon;

  const _TaskItem({required this.task, required this.icon});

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

  IconData _statusIcon(TaskStatus status) {
    switch (status) {
      case TaskStatus.pending:
        return Icons.schedule_rounded;
      case TaskStatus.inProgress:
        return Icons.play_circle_outline_rounded;
      case TaskStatus.completed:
        return Icons.check_circle_rounded;
      case TaskStatus.missed:
        return Icons.warning_amber_rounded;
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

  Color _priorityColor(TaskPriority priority) {
    switch (priority) {
      case TaskPriority.urgent:
        return AppColors.error;
      case TaskPriority.high:
        return AppColors.warning;
      case TaskPriority.medium:
        return AppColors.primaryLight;
      case TaskPriority.low:
        return AppColors.textSecondary;
    }
  }

  String _deadlineLabel(DateTime deadline) {
    final today = DateUtils.dateOnly(DateTime.now());
    final dueDate = DateUtils.dateOnly(deadline);
    final tomorrow = today.add(const Duration(days: 1));

    if (dueDate.isBefore(today)) {
      return 'Overdue';
    }

    if (dueDate.isAtSameMomentAs(today)) {
      return 'Due today';
    }

    if (dueDate.isAtSameMomentAs(tomorrow)) {
      return 'Due tomorrow';
    }

    return 'Due ${deadline.day}/${deadline.month}';
  }

  Color _deadlineColor(DateTime deadline) {
    final today = DateUtils.dateOnly(DateTime.now());
    final dueDate = DateUtils.dateOnly(deadline);
    final tomorrow = today.add(const Duration(days: 1));

    if (dueDate.isBefore(today)) {
      return AppColors.error;
    }

    if (dueDate.isAtSameMomentAs(today) || dueDate.isAtSameMomentAs(tomorrow)) {
      return AppColors.warning;
    }

    return AppColors.textSecondary;
  }

  void _openTaskDetails(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => TaskDetailsScreen(task: task)),
    );
  }

  Future<void> _handleStatusAction(BuildContext context) async {
    final repository = TaskRepository.instance;

    switch (task.status) {
      case TaskStatus.pending:
        await repository.startTask(task.id);
        break;
      case TaskStatus.inProgress:
        await repository.completeTask(task.id);
        break;
      case TaskStatus.completed:
        await repository.reopenTask(task.id);
        break;
      case TaskStatus.missed:
        await repository.reopenTask(task.id);
        break;
    }
  }

  String _actionLabel() {
    switch (task.status) {
      case TaskStatus.pending:
        return 'Start';
      case TaskStatus.inProgress:
        return 'Complete';
      case TaskStatus.completed:
        return 'Reopen';
      case TaskStatus.missed:
        return 'Reopen';
    }
  }

  IconData _actionIcon() {
    switch (task.status) {
      case TaskStatus.pending:
        return Icons.play_arrow_rounded;
      case TaskStatus.inProgress:
        return Icons.check_rounded;
      case TaskStatus.completed:
        return Icons.replay_rounded;
      case TaskStatus.missed:
        return Icons.replay_rounded;
    }
  }

  Future<void> _editTask(BuildContext context) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => CreateTaskScreen(task: task)),
    );
  }

  Future<void> _deleteTask(BuildContext context) async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Delete Task?'),
          content: Text('Are you sure you want to delete "${task.title}"?'),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    if (shouldDelete != true) {
      return;
    }

    await TaskRepository.instance.removeTask(task.id);

    if (!context.mounted) return;

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Task "${task.title}" deleted.')));
  }

  @override
  Widget build(BuildContext context) {
    final statusColor = _statusColor(task.status);
    final isCompleted = task.status == TaskStatus.completed;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openTaskDetails(context),
        onLongPress: () => _deleteTask(context),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(icon, color: AppColors.primaryLight),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          task.title,
                          style: AppTextStyles.title.copyWith(
                            decoration: isCompleted
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${task.category} • '
                          '${task.estimatedMinutes} min',
                          style: AppTextStyles.body.copyWith(fontSize: 13),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: _priorityColor(task.priority)
                                .withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: _priorityColor(task.priority)
                                  .withValues(alpha: 0.35),
                            ),
                          ),
                          child: Text(
                            '${_priorityLabel(task.priority)} Priority',
                            style: TextStyle(
                              color: _priorityColor(task.priority),
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (task.deadline != null) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Icon(
                                Icons.schedule_rounded,
                                size: 14,
                                color: _deadlineColor(task.deadline!),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                _deadlineLabel(task.deadline!),
                                style: TextStyle(
                                  color: _deadlineColor(task.deadline!),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  Icon(_statusIcon(task.status), color: statusColor),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                runSpacing: AppSpacing.sm,
                spacing: AppSpacing.sm,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _statusIcon(task.status),
                          size: 15,
                          color: statusColor,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          _statusLabel(task.status),
                          style: TextStyle(
                            color: statusColor,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        onPressed: () => _editTask(context),
                        tooltip: 'Edit task',
                        icon: const Icon(Icons.edit_rounded),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      FilledButton.icon(
                        onPressed: () => _handleStatusAction(context),
                        icon: Icon(_actionIcon(), size: 18),
                        label: Text(_actionLabel()),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
