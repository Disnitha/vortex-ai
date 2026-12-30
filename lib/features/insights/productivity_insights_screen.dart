import 'package:flutter/material.dart';

import '../../core/services/schedule_repository.dart';
import '../../core/services/task_repository.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';

import 'services/productivity_insights_service.dart';

class ProductivityInsightsScreen extends StatefulWidget {
  const ProductivityInsightsScreen({super.key});

  @override
  State<ProductivityInsightsScreen> createState() =>
      _ProductivityInsightsScreenState();
}

class _ProductivityInsightsScreenState
    extends State<ProductivityInsightsScreen> {
  final _taskRepository = TaskRepository.instance;
  final _scheduleRepository = ScheduleRepository.instance;
  final _service = const ProductivityInsightsService();

  @override
  void initState() {
    super.initState();
    _taskRepository.addListener(_refresh);
    _scheduleRepository.addListener(_refresh);
  }

  @override
  void dispose() {
    _taskRepository.removeListener(_refresh);
    _scheduleRepository.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  String _formatMinutes(int minutes) {
    final hours = minutes ~/ 60;
    final remaining = minutes % 60;

    if (hours == 0) return '$remaining min';
    if (remaining == 0) return '$hours hr';
    return '$hours hr $remaining min';
  }

  @override
  Widget build(BuildContext context) {
    final insights = _service.calculate(
      tasks: _taskRepository.tasks,
      scheduledTasks: _scheduleRepository.scheduledTasks,
      now: DateTime.now(),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Productivity Insights')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Understand your progress',
                    style: AppTextStyles.headline,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  const Text(
                    'A snapshot of your productivity and recent activity.',
                    style: AppTextStyles.body,
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  _buildCompletionCard(insights),
                  const SizedBox(height: AppSpacing.lg),
                  _buildStatusCard(insights),
                  const SizedBox(height: AppSpacing.lg),
                  _buildWeeklyCard(insights),
                  const SizedBox(height: AppSpacing.lg),
                  _buildCategoryCard(insights),
                  const SizedBox(height: AppSpacing.lg),
                  _buildFocusCard(insights),
                  const SizedBox(height: AppSpacing.xl),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCard({
    required String title,
    required Widget child,
    IconData? icon,
  }) {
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
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon, color: AppColors.primaryLight, size: 20),
                const SizedBox(width: AppSpacing.sm),
              ],
              Expanded(child: Text(title, style: AppTextStyles.title)),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          child,
        ],
      ),
    );
  }

  Widget _buildCompletionCard(ProductivityInsights insights) {
    final percentage = (insights.completionRate * 100).round();

    return _buildCard(
      title: 'Overall completion',
      icon: Icons.track_changes_rounded,
      child: Row(
        children: [
          SizedBox(
            width: 104,
            height: 104,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: insights.completionRate.clamp(0.0, 1.0),
                    strokeWidth: 10,
                    backgroundColor: AppColors.darkBorder,
                    valueColor: const AlwaysStoppedAnimation(AppColors.primary),
                  ),
                ),
                Text(
                  '$percentage%',
                  style: AppTextStyles.headline.copyWith(fontSize: 23),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.xl),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${insights.completedTasks} completed',
                  style: AppTextStyles.title,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  '${insights.totalTasks} total tasks',
                  style: AppTextStyles.body,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  '${insights.completedInPeriod} completed in the last 7 days',
                  style: AppTextStyles.body.copyWith(fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusCard(ProductivityInsights insights) {
    final stats = [
      (
        'Pending',
        insights.pendingTasks,
        AppColors.primaryLight,
        Icons.schedule_rounded,
      ),
      (
        'In progress',
        insights.inProgressTasks,
        AppColors.cyan,
        Icons.play_circle_outline_rounded,
      ),
      (
        'Completed',
        insights.completedTasks,
        AppColors.success,
        Icons.check_circle_outline_rounded,
      ),
      (
        'Missed',
        insights.missedTasks,
        AppColors.warning,
        Icons.warning_amber_rounded,
      ),
    ];

    return _buildCard(
      title: 'Task breakdown',
      icon: Icons.analytics_outlined,
      child: Column(
        children: stats.map((stat) {
          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: Row(
              children: [
                Icon(stat.$4, color: stat.$3, size: 20),
                const SizedBox(width: AppSpacing.md),
                Expanded(child: Text(stat.$1, style: AppTextStyles.body)),
                Text(
                  '${stat.$2}',
                  style: AppTextStyles.title.copyWith(color: stat.$3),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildWeeklyCard(ProductivityInsights insights) {
    final daily = insights.dailyCompletions;
    final maximum = daily.fold<int>(
      0,
      (value, item) =>
          item.completedTasks > value ? item.completedTasks : value,
    );

    return _buildCard(
      title: 'Last 7 days',
      icon: Icons.bar_chart_rounded,
      child: Column(
        children: [
          if (daily.every((item) => item.completedTasks == 0))
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
              child: Text(
                'No completed tasks recorded during this period yet.',
                style: AppTextStyles.body,
                textAlign: TextAlign.center,
              ),
            )
          else
            SizedBox(
              height: 160,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: daily.map((item) {
                  final ratio = maximum == 0
                      ? 0.0
                      : item.completedTasks / maximum;

                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(
                            '${item.completedTasks}',
                            style: AppTextStyles.body.copyWith(fontSize: 11),
                          ),
                          const SizedBox(height: 6),
                          Expanded(
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: FractionallySizedBox(
                                heightFactor: ratio == 0 ? 0.025 : ratio,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: AppColors.primary,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _weekday(item.date.weekday),
                            style: AppTextStyles.body.copyWith(fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
        ],
      ),
    );
  }

  String _weekday(int weekday) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return days[weekday - 1];
  }

  Widget _buildCategoryCard(ProductivityInsights insights) {
    final categories = insights.categoryCompletions.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return _buildCard(
      title: 'Completed by category',
      icon: Icons.category_outlined,
      child: categories.isEmpty
          ? const Text(
              'Complete tasks to see your category breakdown.',
              style: AppTextStyles.body,
            )
          : Column(
              children: categories.map((entry) {
                final ratio = insights.completedInPeriod == 0
                    ? 0.0
                    : entry.value / insights.completedInPeriod;

                return Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(entry.key, style: AppTextStyles.body),
                          ),
                          Text('${entry.value}', style: AppTextStyles.label),
                        ],
                      ),
                      const SizedBox(height: 7),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: LinearProgressIndicator(
                          value: ratio,
                          minHeight: 7,
                          backgroundColor: AppColors.darkBorder,
                          valueColor: const AlwaysStoppedAnimation(
                            AppColors.cyan,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
    );
  }

  Widget _buildFocusCard(ProductivityInsights insights) {
    return _buildCard(
      title: 'Scheduled focus time',
      icon: Icons.timer_outlined,
      child: Row(
        children: [
          const Icon(
            Icons.hourglass_bottom_rounded,
            color: AppColors.cyan,
            size: 34,
          ),
          const SizedBox(width: AppSpacing.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _formatMinutes(insights.scheduledMinutesInPeriod),
                  style: AppTextStyles.headline.copyWith(color: AppColors.cyan),
                ),
                const SizedBox(height: AppSpacing.sm),
                const Text(
                  'Task time scheduled in the last 7 days. Breaks are excluded.',
                  style: AppTextStyles.body,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
