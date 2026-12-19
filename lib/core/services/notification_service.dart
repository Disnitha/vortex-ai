import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// Platform-independent interface so notification scheduling can be tested
/// without invoking the native notification plugin.
abstract interface class NotificationClient {
  Future<void> initialize();

  Future<bool> requestPermission();

  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledAt,
    String? payload,
  });

  Future<void> cancel(int id);

  Future<void> cancelAll();

  Future<List<PendingNotificationInfo>> pendingNotifications();
}

class PendingNotificationInfo {
  const PendingNotificationInfo({
    required this.id,
    this.title,
    this.body,
    this.payload,
  });

  final int id;
  final String? title;
  final String? body;
  final String? payload;
}

/// Production implementation backed by flutter_local_notifications.
class PluginNotificationClient implements NotificationClient {
  PluginNotificationClient({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;

  @override
  Future<void> initialize() async {
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );

    await _plugin.initialize(settings: settings);
  }

  @override
  Future<bool> requestPermission() async {
    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    if (androidPlugin == null) {
      return false;
    }

    return await androidPlugin.requestNotificationsPermission() ?? false;
  }

  @override
  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledAt,
    String? payload,
  }) async {
    // Convert to UTC so the scheduled instant remains correct regardless
    // of the device's local time-zone offset.
    final utcDate = tz.TZDateTime.from(scheduledAt.toUtc(), tz.UTC);

    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: utcDate,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'vortex_reminders',
          'Vortex AI reminders',
          channelDescription: 'Task and schedule reminders from Vortex AI.',
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      payload: payload,
    );
  }

  @override
  Future<void> cancel(int id) {
    return _plugin.cancel(id: id);
  }

  @override
  Future<void> cancelAll() {
    return _plugin.cancelAll();
  }

  @override
  Future<List<PendingNotificationInfo>> pendingNotifications() async {
    final requests = await _plugin.pendingNotificationRequests();

    return requests
        .map(
          (request) => PendingNotificationInfo(
            id: request.id,
            title: request.title,
            body: request.body,
            payload: request.payload,
          ),
        )
        .toList(growable: false);
  }
}

/// Main notification service used by Vortex AI.
class NotificationService {
  NotificationService({
    required NotificationClient client,
    DateTime Function()? clock,
  }) : this._(client, clock ?? DateTime.now);

  NotificationService._(this._client, this._clock);

  static final NotificationService instance = NotificationService(
    client: PluginNotificationClient(),
  );

  static const int maximumNotificationId = 0x7fffffff;

  final NotificationClient _client;
  final DateTime Function() _clock;

  bool _initialized = false;

  bool get isInitialized => _initialized;

  Future<void> initialize() async {
    if (_initialized) {
      return;
    }

    tz_data.initializeTimeZones();
    await _client.initialize();

    _initialized = true;
  }

  Future<bool> requestPermission() async {
    await initialize();
    return _client.requestPermission();
  }

  Future<void> scheduleNotification({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledAt,
    String? payload,
  }) async {
    _validateNotification(id: id, title: title, body: body);

    if (!scheduledAt.isAfter(_clock())) {
      throw ArgumentError.value(
        scheduledAt,
        'scheduledAt',
        'Notification time must be in the future.',
      );
    }

    await initialize();

    await _client.schedule(
      id: id,
      title: title.trim(),
      body: body.trim(),
      scheduledAt: scheduledAt,
      payload: payload,
    );
  }

  Future<void> cancelNotification(int id) async {
    _validateId(id);
    await initialize();
    await _client.cancel(id);
  }

  Future<void> cancelAllNotifications() async {
    await initialize();
    await _client.cancelAll();
  }

  Future<List<PendingNotificationInfo>> getPendingNotifications() async {
    await initialize();
    return _client.pendingNotifications();
  }

  void _validateNotification({
    required int id,
    required String title,
    required String body,
  }) {
    _validateId(id);

    if (title.trim().isEmpty) {
      throw ArgumentError.value(title, 'title', 'Title cannot be empty.');
    }

    if (body.trim().isEmpty) {
      throw ArgumentError.value(body, 'body', 'Body cannot be empty.');
    }
  }

  void _validateId(int id) {
    if (id < 0 || id > maximumNotificationId) {
      throw RangeError.range(id, 0, maximumNotificationId, 'id');
    }
  }
}
