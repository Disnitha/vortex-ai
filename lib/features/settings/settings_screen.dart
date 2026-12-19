import 'package:flutter/material.dart';

import '../notifications/notification_settings_screen.dart';
import 'interval_settings_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  void _openIntervalSettings(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const IntervalSettingsScreen()),
    );
  }

  void _openNotificationSettings(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const NotificationSettingsScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Customize how Vortex AI works for you.',
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: 20),
          Card(
            child: ListTile(
              key: const Key('open-interval-settings'),
              leading: const Icon(Icons.timer_outlined),
              title: const Text('Interval Settings'),
              subtitle: const Text('Customize focus sessions and breaks.'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _openIntervalSettings(context),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              key: const Key('open-notification-settings'),
              leading: const Icon(Icons.notifications_outlined),
              title: const Text('Notification Settings'),
              subtitle: const Text(
                'Manage task, deadline and schedule reminders.',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _openNotificationSettings(context),
            ),
          ),
        ],
      ),
    );
  }
}
