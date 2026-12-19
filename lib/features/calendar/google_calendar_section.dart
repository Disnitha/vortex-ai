import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/services/google_calendar_service.dart';
import '../../core/theme/app_spacing.dart';
import '../../models/google_calendar_event.dart';

import 'google_sign_in_web_button_stub.dart'
    if (dart.library.js_interop) 'google_sign_in_web_button_web.dart';

class GoogleCalendarSection extends StatelessWidget {
  const GoogleCalendarSection({required this.selectedDate, super.key});

  final DateTime selectedDate;

  String _formatTime(DateTime time) {
    final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
    final minute = time.minute.toString().padLeft(2, '0');
    final period = time.hour >= 12 ? 'PM' : 'AM';

    return '$hour:$minute $period';
  }

  String _formatEventTime(GoogleCalendarEvent event) {
    if (event.isAllDay) return 'All day';

    return '${_formatTime(event.start)} – ${_formatTime(event.end)}';
  }

  Future<void> _run(Future<void> Function() action) async {
    await action();
  }

  @override
  Widget build(BuildContext context) {
    final service = GoogleCalendarService.instance;

    return AnimatedBuilder(
      animation: service,
      builder: (context, _) {
        final events = service.eventsForDate(selectedDate);

        final status = service.isConnected
            ? 'Connected · ${service.accountEmail ?? 'Google account'}'
            : service.isSignedIn
            ? 'Google account signed in · Calendar not connected'
            : 'Import events without changing Google Calendar';

        return Card(
          child: ExpansionTile(
            key: const ValueKey('google-calendar-section'),
            leading: const Icon(Icons.cloud_sync_outlined),
            title: const Text(
              'Google Calendar',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(status),
            childrenPadding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              0,
              AppSpacing.md,
              AppSpacing.md,
            ),
            children: [
              if (service.isInitializing || service.isSyncing)
                const Padding(
                  padding: EdgeInsets.all(AppSpacing.sm),
                  child: LinearProgressIndicator(),
                ),

              if (!service.isSignedIn && kIsWeb) ...[
                const Text('Sign in with Google to connect your calendar.'),
                const SizedBox(height: AppSpacing.sm),
                const GoogleSignInWebButton(),
              ],

              if (!service.isSignedIn && !kIsWeb)
                FilledButton.icon(
                  onPressed: service.isSyncing
                      ? null
                      : () => _run(service.connectAndSync),
                  icon: const Icon(Icons.login),
                  label: const Text('Connect Google Calendar'),
                ),

              if (service.isSignedIn && !service.hasCalendarAccess)
                FilledButton.icon(
                  onPressed: service.isSyncing
                      ? null
                      : () => _run(service.connectAndSync),
                  icon: const Icon(Icons.calendar_month),
                  label: const Text('Allow read-only Calendar access'),
                ),

              if (service.isConnected) ...[
                Wrap(
                  spacing: AppSpacing.sm,
                  children: [
                    OutlinedButton.icon(
                      onPressed: service.isSyncing
                          ? null
                          : () => _run(service.syncEvents),
                      icon: const Icon(Icons.sync),
                      label: const Text('Sync events'),
                    ),
                    TextButton.icon(
                      onPressed: service.isSyncing ? null : service.disconnect,
                      icon: const Icon(Icons.link_off),
                      label: const Text('Disconnect'),
                    ),
                  ],
                ),
                if (service.lastSyncAt != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Last synced: ${_formatTime(service.lastSyncAt!)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
              ],

              if (service.errorMessage != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  service.errorMessage!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],

              const Divider(),

              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Events for this day (${events.length})',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),

              if (events.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
                  child: Text(
                    'No imported Google Calendar events for this day.',
                  ),
                )
              else
                ...events.map(
                  (event) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.event_outlined),
                    title: Text(event.title),
                    subtitle: Text(
                      [
                        _formatEventTime(event),
                        if (event.location.isNotEmpty) event.location,
                      ].join(' · '),
                    ),
                    dense: true,
                  ),
                ),

              const SizedBox(height: AppSpacing.xs),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Read-only import. Events are cached locally and are never '
                  'edited or deleted in Google Calendar.',
                  style: TextStyle(fontSize: 11),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
