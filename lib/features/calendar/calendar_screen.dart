import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/services/schedule_repository.dart';
import '../../core/services/task_repository.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../models/scheduled_task.dart';
import '../../models/task.dart';
import '../scheduler/ai_scheduler/schedule_generation_service.dart';
import '../scheduler/ai_scheduler/daily_plan_generation_service.dart';
import '../scheduler/optimization/schedule_quality_analyzer.dart';
import '../scheduler/time_blocking/time_block.dart';
import 'automatic_schedule_regeneration_coordinator.dart';
import 'google_calendar_section.dart';

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

typedef _TaskScheduleState = ({
  TaskStatus status,
  TaskPriority priority,
  int estimatedMinutes,
  DateTime? deadline,
  String title,
  String category,
});

class _CalendarScreenState extends State<CalendarScreen> {
  final ScheduleRepository _scheduleRepository = ScheduleRepository.instance;
  final TaskRepository _taskRepository = TaskRepository.instance;
  final ScheduleGenerationService _scheduleGenerationService =
      ScheduleGenerationService();

  Map<String, _TaskScheduleState> _lastTaskSnapshot = {};

  late final AutomaticScheduleRegenerationCoordinator
  _automaticRegenerationCoordinator;

  DateTime _selectedDate = DateTime.now();
  ScheduleQualityResult? _scheduleQuality;

  Map<String, _TaskScheduleState> _captureTaskSnapshot() {
    return {
      for (final task in _taskRepository.tasks)
        task.id: (
          status: task.status,
          priority: task.priority,
          estimatedMinutes: task.estimatedMinutes,
          deadline: task.deadline,
          title: task.title,
          category: task.category,
        ),
    };
  }

  void _onScheduleRepositoryChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _onTaskRepositoryChanged() {
    final previous = _lastTaskSnapshot;
    final current = _captureTaskSnapshot();

    final allTaskIds = {...previous.keys, ...current.keys};

    final changedTaskIds = allTaskIds.where((id) {
      return previous[id] != current[id];
    }).toSet();

    _lastTaskSnapshot = current;

    if (mounted) {
      setState(() {});
    }

    if (changedTaskIds.isNotEmpty) {
      _queueAutomaticRegeneration(changedTaskIds);
    }
  }

  void _queueAutomaticRegeneration(Set<String> taskIds) {
    _automaticRegenerationCoordinator.queueTaskChanges(
      taskIds: taskIds,
      selectedDate: _selectedDate,
    );
  }

  Future<void> _regenerateSelectedDayFor(
    Set<String> taskIds,
    DateTime selectedDate,
  ) async {
    final dayStart = DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
    );
    final dayEnd = dayStart.add(const Duration(days: 1));

    final now = DateTime.now();

    // Never modify schedules belonging to a past day.
    if (!dayEnd.isAfter(now)) return;

    final isToday =
        selectedDate.year == now.year &&
        selectedDate.month == now.month &&
        selectedDate.day == now.day;

    final availableStart = isToday
        ? now.add(const Duration(minutes: 10))
        : dayStart.add(const Duration(hours: 7));

    final cleanupStart = isToday ? now : dayStart;

    // Always remove obsolete future blocks, even if there is
    // insufficient time remaining to generate a replacement schedule.
    for (final taskId in taskIds) {
      await _scheduleRepository.removeFutureScheduledTasksForTask(
        taskId,
        from: cleanupStart,
        until: dayEnd,
      );
    }

    if (!mounted || !availableStart.isBefore(dayEnd)) return;

    final activeTasks = _taskRepository.tasks.where((task) {
      return task.status == TaskStatus.pending ||
          task.status == TaskStatus.inProgress;
    }).toList();

    final result = await _scheduleGenerationService.generateScheduleWithQuality(
      tasks: activeTasks,
      availableStart: availableStart,
      availableEnd: dayEnd,
      enableBreaks: true,
    );

    if (!mounted) return;

    setState(() {
      _scheduleQuality = result.quality;
    });
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _planMyDay() async {
    final tasks = _taskRepository.tasks.where((task) {
      return task.status == TaskStatus.pending ||
          task.status == TaskStatus.inProgress;
    }).toList();

    if (tasks.isEmpty) {
      _showMessage('No pending tasks to plan.');
      return;
    }

    final now = DateTime.now();

    final isToday =
        _selectedDate.year == now.year &&
        _selectedDate.month == now.month &&
        _selectedDate.day == now.day;

    final availableStart = isToday
        ? now.add(const Duration(minutes: 10))
        : DateTime(
            _selectedDate.year,
            _selectedDate.month,
            _selectedDate.day,
            7,
          );

    final availableEnd = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      23,
      59,
    );

    if (!availableStart.isBefore(availableEnd)) {
      _showMessage('No planning time remaining for this day.');
      return;
    }

    final plan = await DailyPlanGenerationService().generateAndSaveDailyPlan(
      tasks: tasks,
      availableStart: availableStart,
      availableEnd: availableEnd,
    );

    if (!mounted) return;

    if (plan.isEmpty) {
      _showMessage('No available time slots found.');
      return;
    }

    final scheduledTasks = _scheduleRepository.getScheduledTasksForDate(
      _selectedDate,
    );

    final scheduledBlocks = scheduledTasks.map((scheduledTask) {
      return TimeBlock(
        id: scheduledTask.id,
        taskId: scheduledTask.taskId,
        startTime: scheduledTask.startTime,
        endTime: scheduledTask.endTime,
        blockType: scheduledTask.blockType,
      );
    }).toList();

    final quality = ScheduleQualityAnalyzer().analyze(
      tasks: tasks,
      scheduledBlocks: scheduledBlocks,
      availableStart: availableStart,
      availableEnd: availableEnd,
    );

    setState(() {
      _scheduleQuality = quality;
    });

    _showMessage(
      'Planned ${plan.length} task${plan.length == 1 ? '' : 's'} for this day.',
    );
  }

  Future<void> _clearSchedule() async {
    final hasSchedule = _scheduledTasks.isNotEmpty;

    if (!hasSchedule) {
      _showMessage('No scheduled tasks to clear.');
      return;
    }

    final shouldClear = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Clear Schedule?'),
          content: const Text(
            'This will remove the scheduled time blocks for this day. '
            'Your tasks will not be deleted.',
          ),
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
              child: const Text('Clear'),
            ),
          ],
        );
      },
    );

    if (shouldClear != true || !mounted) return;

    final dateToClear = _selectedDate;

    setState(() {
      _scheduleQuality = null;
    });

    await _scheduleRepository.removeScheduledTasksForDate(dateToClear);

    if (!mounted) return;

    _showMessage('Schedule cleared.');
  }

  Future<void> _generateSchedule() async {
    final tasks = _taskRepository.tasks.where((task) {
      return task.status == TaskStatus.pending ||
          task.status == TaskStatus.inProgress;
    }).toList();

    if (tasks.isEmpty) {
      _showMessage('No pending tasks to schedule.');
      return;
    }

    final selected = _selectedDate;
    final now = DateTime.now();

    final dayStart = DateTime(selected.year, selected.month, selected.day);
    final dayEnd = dayStart.add(const Duration(days: 1));

    if (!dayEnd.isAfter(now)) {
      _showMessage('Cannot generate a schedule for a past date.');
      return;
    }

    final availableStart = DateUtils.isSameDay(selected, now)
        ? now.add(const Duration(minutes: 10))
        : dayStart.add(const Duration(hours: 7));

    final availableEnd = dayEnd.subtract(const Duration(minutes: 1));

    if (!availableEnd.isAfter(availableStart)) {
      _showMessage('No available time remaining today.');
      return;
    }

    final generationResult = await _scheduleGenerationService
        .generateScheduleWithQuality(
          tasks: tasks,
          availableStart: availableStart,
          availableEnd: availableEnd,
          enableBreaks: true,
        );

    if (!mounted) return;

    final generatedBlocks = generationResult.blocks;

    setState(() {
      _scheduleQuality = generationResult.quality;
    });

    if (generatedBlocks.isEmpty) {
      _showMessage('No available time slots found.');
      return;
    }

    _showMessage('${generatedBlocks.length} task(s) scheduled.');
  }

  @override
  void initState() {
    super.initState();

    _automaticRegenerationCoordinator =
        AutomaticScheduleRegenerationCoordinator(
          regenerate: _regenerateSelectedDayFor,
          isActive: () => mounted,
          onError: (error, stackTrace) {
            if (mounted) {
              _showMessage('Could not update the schedule. Please try again.');
            }
          },
        );

    _lastTaskSnapshot = _captureTaskSnapshot();

    _scheduleRepository.addListener(_onScheduleRepositoryChanged);
    _taskRepository.addListener(_onTaskRepositoryChanged);
  }

  @override
  void dispose() {
    _scheduleRepository.removeListener(_onScheduleRepositoryChanged);
    _taskRepository.removeListener(_onTaskRepositoryChanged);
    _automaticRegenerationCoordinator.dispose();

    super.dispose();
  }

  List<ScheduledTask> get _scheduledTasks {
    final tasks = _scheduleRepository.getScheduledTasksForDate(_selectedDate);

    tasks.sort((a, b) => a.startTime.compareTo(b.startTime));

    return tasks;
  }

  Task? _findTask(String taskId) {
    for (final task in _taskRepository.tasks) {
      if (task.id == taskId) {
        return task;
      }
    }

    return null;
  }

  void _selectDate(DateTime date) {
    setState(() {
      _selectedDate = date;
      _scheduleQuality = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheduledTasks = _scheduledTasks;

    return Scaffold(
      appBar: AppBar(title: const Text('Calendar')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _DateSelector(
                      selectedDate: _selectedDate,
                      onDateSelected: _selectDate,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    GoogleCalendarSection(selectedDate: _selectedDate),
                    const SizedBox(height: AppSpacing.lg),
                    const Text(
                      'Schedule',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          OutlinedButton.icon(
                            onPressed: _clearSchedule,
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                            ),
                            label: const Text('Clear'),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          OutlinedButton.icon(
                            onPressed: _planMyDay,
                            icon: const Icon(Icons.auto_awesome, size: 18),
                            label: const Text('Plan My Day'),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          FilledButton.icon(
                            onPressed: _generateSchedule,
                            icon: const Icon(
                              Icons.auto_awesome_rounded,
                              size: 18,
                            ),
                            label: const Text('Generate'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    if (_scheduleQuality != null) ...[
                      _ScheduleQualityCard(quality: _scheduleQuality!),
                      const SizedBox(height: AppSpacing.md),
                    ],
                  ],
                ),
              ),
              if (scheduledTasks.isEmpty)
                const SliverToBoxAdapter(
                  child: SizedBox(height: 180, child: _EmptySchedule()),
                )
              else
                SliverList(
                  delegate: SliverChildBuilderDelegate((context, index) {
                    final scheduledTask = scheduledTasks[index];

                    return Padding(
                      padding: EdgeInsets.only(
                        bottom: index == scheduledTasks.length - 1
                            ? 0
                            : AppSpacing.sm,
                      ),
                      child: _ScheduleCard(
                        scheduledTask: scheduledTask,
                        task: scheduledTask.isBreak
                            ? null
                            : _findTask(scheduledTask.taskId),
                      ),
                    );
                  }, childCount: scheduledTasks.length),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DateSelector extends StatelessWidget {
  const _DateSelector({
    required this.selectedDate,
    required this.onDateSelected,
  });

  final DateTime selectedDate;
  final ValueChanged<DateTime> onDateSelected;

  @override
  Widget build(BuildContext context) {
    final today = DateUtils.dateOnly(DateTime.now());

    // Display the complete Monday–Sunday week containing the selected date.
    final weekStart = DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day - (selectedDate.weekday - 1),
    );

    final dates = List.generate(
      7,
      (index) => weekStart.add(Duration(days: index)),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                MaterialLocalizations.of(context).formatMonthYear(selectedDate),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            IconButton(
              key: const ValueKey('calendar-previous-week'),
              tooltip: 'Previous week',
              onPressed: () {
                onDateSelected(selectedDate.subtract(const Duration(days: 7)));
              },
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            IconButton(
              key: const ValueKey('calendar-date-picker'),
              tooltip: 'Choose date',
              onPressed: () async {
                final pickedDate = await showDatePicker(
                  context: context,
                  initialDate: selectedDate,
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100),
                );

                if (pickedDate != null) {
                  onDateSelected(pickedDate);
                }
              },
              icon: const Icon(Icons.calendar_month_rounded),
            ),
            IconButton(
              key: const ValueKey('calendar-next-week'),
              tooltip: 'Next week',
              onPressed: () {
                onDateSelected(selectedDate.add(const Duration(days: 7)));
              },
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        SizedBox(
          height: 76,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: dates.length,
            separatorBuilder: (_, _) {
              return const SizedBox(width: AppSpacing.sm);
            },
            itemBuilder: (context, index) {
              final date = dates[index];

              final isSelected = DateUtils.isSameDay(date, selectedDate);

              final isToday = DateUtils.isSameDay(date, today);

              return GestureDetector(
                onTap: () => onDateSelected(date),
                child: Container(
                  key: isSelected
                      ? const ValueKey('calendar-selected-date')
                      : ValueKey(
                          'calendar-date-${date.year}-${date.month}-${date.day}',
                        ),
                  width: 64,
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppColors.primary
                        : Theme.of(context).cardColor,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isToday && !isSelected
                          ? AppColors.primary
                          : Colors.transparent,
                      width: 1.5,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        _weekdayLabel(date.weekday),
                        style: TextStyle(
                          fontSize: 12,
                          color: isSelected
                              ? Colors.white
                              : Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${date.day}',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                          color: isSelected
                              ? Colors.white
                              : Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  String _weekdayLabel(int weekday) {
    const labels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    return labels[weekday - 1];
  }
}

class _ScheduleCard extends StatelessWidget {
  const _ScheduleCard({required this.scheduledTask, required this.task});

  final ScheduledTask scheduledTask;
  final Task? task;

  bool get _isCurrent {
    final now = DateTime.now();
    return !now.isBefore(scheduledTask.startTime) &&
        now.isBefore(scheduledTask.endTime);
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

  String _priorityLabel(TaskPriority priority) {
    switch (priority) {
      case TaskPriority.urgent:
        return 'Urgent';
      case TaskPriority.high:
        return 'High';
      case TaskPriority.medium:
        return 'Medium';
      case TaskPriority.low:
        return 'Low';
    }
  }

  String _formatTime(DateTime time) {
    final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
    final minute = time.minute.toString().padLeft(2, '0');
    final period = time.hour >= 12 ? 'PM' : 'AM';

    return '$hour:$minute $period';
  }

  String _formatDuration(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);

    if (hours > 0 && minutes > 0) {
      return '$hours h $minutes min';
    }

    if (hours > 0) return '$hours h';

    return '$minutes min';
  }

  @override
  Widget build(BuildContext context) {
    final isBreak = scheduledTask.isBreak;
    final isCurrent = _isCurrent;
    final accentColor = isBreak
        ? Colors.orange
        : isCurrent
        ? AppColors.success
        : AppColors.primary;

    final title = switch (scheduledTask.blockType) {
      ScheduledBlockType.shortBreak => 'Short Break',
      ScheduledBlockType.longBreak => 'Long Break',
      ScheduledBlockType.task => task?.title ?? 'Unknown task',
    };

    return Card(
      elevation: isCurrent ? 2 : 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isCurrent
              ? AppColors.success.withValues(alpha: 0.55)
              : Theme.of(context).dividerColor.withValues(alpha: 0.25),
          width: isCurrent ? 1.3 : 0.7,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 4,
              decoration: BoxDecoration(
                color: accentColor,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        isBreak ? Icons.coffee_rounded : Icons.schedule_rounded,
                        size: 15,
                        color: accentColor,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${_formatTime(scheduledTask.startTime)}'
                          ' – ${_formatTime(scheduledTask.endTime)}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ),
                      if (isCurrent)
                        _buildBadge(label: 'NOW', color: AppColors.success),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (isBreak)
                        _buildBadge(
                          label:
                              scheduledTask.blockType ==
                                  ScheduledBlockType.longBreak
                              ? 'Long break'
                              : 'Short break',
                          color: Colors.orange,
                        )
                      else if (task != null) ...[
                        _buildBadge(
                          label: task!.category,
                          color: AppColors.primary,
                        ),
                        _buildBadge(
                          label: _priorityLabel(task!.priority),
                          color: _priorityColor(task!.priority),
                        ),
                      ] else
                        _buildBadge(
                          label: 'Task unavailable',
                          color: AppColors.textSecondary,
                        ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.timelapse_rounded,
                            size: 14,
                            color: AppColors.textSecondary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _formatDuration(scheduledTask.duration),
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBadge({required String label, required Color color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _ScheduleQualityCard extends StatelessWidget {
  const _ScheduleQualityCard({required this.quality});

  final ScheduleQualityResult quality;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Schedule Quality',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
                Text(
                  '${quality.overallScore}/100',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            _QualityRow(label: 'Task coverage', value: quality.taskCoverage),
            _QualityRow(
              label: 'Deadline safety',
              value: quality.deadlineSafety,
            ),
            _QualityRow(label: 'Conflict-free', value: quality.conflictScore),
            _QualityRow(
              label: 'Workload balance',
              value: quality.workloadBalance,
            ),
            _QualityRow(
              label: 'Time utilization',
              value: quality.timeUtilization,
            ),
          ],
        ),
      ),
    );
  }
}

class _QualityRow extends StatelessWidget {
  const _QualityRow({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 12)),
          Text(
            '$value%',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }
}

class _EmptySchedule extends StatelessWidget {
  const _EmptySchedule();

  @override
  Widget build(BuildContext context) {
    return const Center(child: Text('No scheduled tasks for this day.'));
  }
}
