import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:flutter/foundation.dart';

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

abstract interface class DailyNotificationClient {
  Future<void> scheduleDaily({
    required int id,
    required String title,
    required String body,
    required int hour,
    required int minute,
    String? payload,
  });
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
class PluginNotificationClient
    implements NotificationClient, DailyNotificationClient {
  PluginNotificationClient({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;

  @override
  Future<void> initialize() async {
    final timezoneInfo = await FlutterTimezone.getLocalTimezone();

    tz.setLocalLocation(tz.getLocation(timezoneInfo.identifier));
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );

    await _plugin.initialize(settings: settings);
  }

  @override
  Future<void> scheduleDaily({
    required int id,
    required String title,
    required String body,
    required int hour,
    required int minute,
    String? payload,
  }) async {
    final now = tz.TZDateTime.now(tz.local);

    var scheduledDate = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );

    if (!scheduledDate.isAfter(now)) {
      scheduledDate = tz.TZDateTime(
        tz.local,
        now.year,
        now.month,
        now.day + 1,
        hour,
        minute,
      );
    }

    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: scheduledDate,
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
      matchDateTimeComponents: DateTimeComponents.time,
      payload: payload,
    );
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

  Future<void>? _initializationFuture;
  Future<void> _operationQueue = Future<void>.value();

  final NotificationClient _client;
  final DateTime Function() _clock;

  bool _initialized = false;

  bool get isInitialized => _initialized;

  Future<void> initialize() async {
    if (_initialized) return;

    final existingInitialization = _initializationFuture;
    if (existingInitialization != null) {
      await existingInitialization;
      return;
    }

    tz_data.initializeTimeZones();

    final initialization = _client.initialize();
    _initializationFuture = initialization;

    try {
      await initialization;
      _initialized = true;
    } finally {
      if (identical(_initializationFuture, initialization)) {
        _initializationFuture = null;
      }
    }
  }

  Future<bool> requestPermission() async {
    await initialize();
    return _client.requestPermission();
  }

  Future<T> _enqueueOperation<T>(Future<T> Function() operation) {
    final result = _operationQueue.then((_) => operation());

    // Recover the queue after failures so later operations can still run.
    _operationQueue = result.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('Notification operation failed: $error');
        debugPrintStack(stackTrace: stackTrace);
      },
    );

    return result;
  }

  Future<void> scheduleNotification({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledAt,
    String? payload,
  }) {
    _validateNotification(id: id, title: title, body: body);

    if (!scheduledAt.isAfter(_clock())) {
      throw ArgumentError.value(
        scheduledAt,
        'scheduledAt',
        'Notification time must be in the future.',
      );
    }

    return _enqueueOperation(() async {
      await initialize();

      await _client.schedule(
        id: id,
        title: title.trim(),
        body: body.trim(),
        scheduledAt: scheduledAt,
        payload: payload,
      );
    });
  }

  Future<void> cancelNotification(int id) {
    _validateId(id);

    return _enqueueOperation(() async {
      await initialize();
      await _client.cancel(id);
    });
  }

  Future<void> cancelAllNotifications() {
    return _enqueueOperation(() async {
      await initialize();
      await _client.cancelAll();
    });
  }

  Future<List<PendingNotificationInfo>> getPendingNotifications() {
    return _enqueueOperation(() async {
      await initialize();
      return _client.pendingNotifications();
    });
  }

  Future<void> scheduleDailyNotification({
    required int id,
    required String title,
    required String body,
    required int hour,
    required int minute,
    String? payload,
  }) async {
    if (id < 0 || id > maximumNotificationId) {
      throw ArgumentError.value(id, 'id', 'Invalid notification ID.');
    }

    if (title.trim().isEmpty) {
      throw ArgumentError.value(title, 'title', 'Title cannot be empty.');
    }

    if (body.trim().isEmpty) {
      throw ArgumentError.value(body, 'body', 'Body cannot be empty.');
    }

    if (hour < 0 || hour > 23) {
      throw ArgumentError.value(hour, 'hour', 'Hour must be between 0 and 23.');
    }

    if (minute < 0 || minute > 59) {
      throw ArgumentError.value(
        minute,
        'minute',
        'Minute must be between 0 and 59.',
      );
    }

    await _enqueueOperation(() async {
      await initialize();

      if (_client is! DailyNotificationClient) {
        throw UnsupportedError(
          'The notification client does not support daily notifications.',
        );
      }

      final dailyClient = _client as DailyNotificationClient;

      await dailyClient.scheduleDaily(
        id: id,
        title: title.trim(),
        body: body.trim(),
        hour: hour,
        minute: minute,
        payload: payload,
      );
    });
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
