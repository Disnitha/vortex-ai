import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/services/notification_service.dart';
import '../../core/services/notification_settings_repository.dart';
import '../../models/notification_reminder_settings.dart';

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({
    super.key,
    this.requestPermission,
    this.settingsStore,
  });

  final Future<bool> Function()? requestPermission;
  final NotificationSettingsStore? settingsStore;

  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends State<NotificationSettingsScreen> {
  NotificationSettingsStore get _repository =>
      widget.settingsStore ?? NotificationSettingsRepository.instance;

  late NotificationReminderSettings _settings;

  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _settings = _repository.settings;
  }

  Future<bool> _requestPermission() async {
    if (kIsWeb) {
      return false;
    }

    final request =
        widget.requestPermission ??
        NotificationService.instance.requestPermission;

    return request();
  }

  Future<void> _saveSettings(NotificationReminderSettings updated) async {
    setState(() {
      _saving = true;
    });

    try {
      await _repository.saveSettings(updated);

      if (!mounted) return;

      setState(() {
        _settings = updated;
      });
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save settings: $error')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  Future<void> _changeReminder({
    required bool enabled,
    required NotificationReminderSettings Function(bool enabled) update,
  }) async {
    if (_saving) return;

    if (enabled) {
      try {
        final permissionGranted = await _requestPermission();

        if (!mounted) return;

        if (!permissionGranted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Notification permission is required to enable reminders.',
              ),
            ),
          );
          return;
        }
      } catch (error) {
        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not request permission: $error')),
        );
        return;
      }
    }

    await _saveSettings(update(enabled));
  }

  Future<void> _selectDailyReminderTime() async {
    if (_saving) return;

    final selectedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: _settings.dailyReminderHour,
        minute: _settings.dailyReminderMinute,
      ),
    );

    if (!mounted || selectedTime == null) return;

    await _saveSettings(
      _settings.copyWith(
        dailyReminderHour: selectedTime.hour,
        dailyReminderMinute: selectedTime.minute,
      ),
    );
  }

  Future<void> _selectDeadlineReminderTime(int? minutes) async {
    if (_saving || minutes == null) return;

    await _saveSettings(
      _settings.copyWith(deadlineReminderMinutesBefore: minutes),
    );
  }

  String _formatDailyReminderTime() {
    final time = TimeOfDay(
      hour: _settings.dailyReminderHour,
      minute: _settings.dailyReminderMinute,
    );

    return time.format(context);
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8, left: 4),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleMedium
            ?.copyWith(fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _reminderSwitch({
    required Key key,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return SwitchListTile(
      key: key,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      title: Text(title),
      subtitle: Text(subtitle),
      value: value,
      onChanged: _saving ? null : onChanged,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Notification Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Choose when Vortex AI should remind you.',
            style: Theme.of(context).textTheme.bodyLarge,
          ),

          _sectionTitle('Task Reminders'),

          Card(
            child: _reminderSwitch(
              key: const Key('task-reminders-switch'),
              title: 'Task reminders',
              subtitle: 'Receive reminders about your tasks.',
              value: _settings.taskRemindersEnabled,
              onChanged: (enabled) {
                _changeReminder(
                  enabled: enabled,
                  update: (value) =>
                      _settings.copyWith(taskRemindersEnabled: value),
                );
              },
            ),
          ),

          _sectionTitle('Deadline Reminders'),

          Card(
            child: Column(
              children: [
                _reminderSwitch(
                  key: const Key('deadline-reminders-switch'),
                  title: 'Deadline reminders',
                  subtitle: 'Get notified before a task deadline.',
                  value: _settings.deadlineRemindersEnabled,
                  onChanged: (enabled) {
                    _changeReminder(
                      enabled: enabled,
                      update: (value) =>
                          _settings.copyWith(deadlineRemindersEnabled: value),
                    );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  title: const Text('Remind me before'),
                  subtitle: const Text(
                    'Choose how early to receive a deadline reminder.',
                  ),
                  trailing: DropdownButton<int>(
                    key: const Key('deadline-reminder-time'),
                    value: _settings.deadlineReminderMinutesBefore,
                    items: const [
                      DropdownMenuItem(value: 15, child: Text('15 min')),
                      DropdownMenuItem(value: 30, child: Text('30 min')),
                      DropdownMenuItem(value: 60, child: Text('1 hour')),
                      DropdownMenuItem(value: 120, child: Text('2 hours')),
                      DropdownMenuItem(value: 1440, child: Text('1 day')),
                    ],
                    onChanged: _saving ? null : _selectDeadlineReminderTime,
                  ),
                ),
              ],
            ),
          ),

          _sectionTitle('Schedule Reminders'),

          Card(
            child: _reminderSwitch(
              key: const Key('schedule-start-reminders-switch'),
              title: 'Schedule-start reminders',
              subtitle: 'Get notified when a scheduled task is about to start.',
              value: _settings.scheduleStartRemindersEnabled,
              onChanged: (enabled) {
                _changeReminder(
                  enabled: enabled,
                  update: (value) =>
                      _settings.copyWith(scheduleStartRemindersEnabled: value),
                );
              },
            ),
          ),

          _sectionTitle('Daily Planning'),

          Card(
            child: Column(
              children: [
                _reminderSwitch(
                  key: const Key('daily-planning-reminders-switch'),
                  title: 'Daily planning reminder',
                  subtitle: 'Receive a reminder to plan your day.',
                  value: _settings.dailyPlanningReminderEnabled,
                  onChanged: (enabled) {
                    _changeReminder(
                      enabled: enabled,
                      update: (value) => _settings.copyWith(
                        dailyPlanningReminderEnabled: value,
                      ),
                    );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  key: const Key('daily-reminder-time'),
                  leading: const Icon(Icons.access_time_rounded),
                  title: const Text('Reminder time'),
                  subtitle: const Text('Choose when to plan your day.'),
                  trailing: Text(
                    _formatDailyReminderTime(),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  onTap: _saving ? null : _selectDailyReminderTime,
                ),
              ],
            ),
          ),

          if (_saving) ...[
            const SizedBox(height: 20),
            const Center(child: CircularProgressIndicator()),
          ],

          const SizedBox(height: 24),
          Text(
            'Reminder preferences are stored locally on your device.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
