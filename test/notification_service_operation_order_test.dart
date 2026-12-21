import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:vortex_ai/core/services/notification_service.dart';

class FakeOperationNotificationClient implements NotificationClient {
  final Map<int, PendingNotificationInfo> pending = {};
  final List<String> operations = [];

  int cancelCalls = 0;
  int pendingCalls = 0;

  Future<void> Function({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledAt,
    String? payload,
  })?
  scheduleHandler;

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledAt,
    String? payload,
  }) async {
    operations.add('schedule-start');

    if (scheduleHandler != null) {
      await scheduleHandler!(
        id: id,
        title: title,
        body: body,
        scheduledAt: scheduledAt,
        payload: payload,
      );
    }

    pending[id] = PendingNotificationInfo(
      id: id,
      title: title,
      body: body,
      payload: payload,
    );

    operations.add('schedule-end');
  }

  @override
  Future<void> cancel(int id) async {
    cancelCalls++;
    operations.add('cancel');
    pending.remove(id);
  }

  @override
  Future<void> cancelAll() async {
    operations.add('cancel-all');
    pending.clear();
  }

  @override
  Future<List<PendingNotificationInfo>> pendingNotifications() async {
    pendingCalls++;
    operations.add('pending');
    return pending.values.toList();
  }
}

void main() {
  group('NotificationService operation ordering', () {
    late FakeOperationNotificationClient client;
    late NotificationService service;
    late DateTime now;

    DateTime futureTime() => now.add(const Duration(hours: 1));

    setUp(() {
      now = DateTime(2026, 12, 21, 10);
      client = FakeOperationNotificationClient();
      service = NotificationService(client: client, clock: () => now);
    });

    test(
      'cancellation waits for an in-progress schedule of the same ID',
      () async {
        final scheduleEntered = Completer<void>();
        final releaseSchedule = Completer<void>();

        client.scheduleHandler =
            ({
              required int id,
              required String title,
              required String body,
              required DateTime scheduledAt,
              String? payload,
            }) async {
              scheduleEntered.complete();
              await releaseSchedule.future;
            };

        final scheduling = service.scheduleNotification(
          id: 10,
          title: 'Task reminder',
          body: 'Upcoming task',
          scheduledAt: futureTime(),
        );

        await scheduleEntered.future;

        final cancellation = service.cancelNotification(10);

        expect(client.cancelCalls, 0);

        releaseSchedule.complete();

        await scheduling;
        await cancellation;

        expect(client.cancelCalls, 1);
        expect(client.pending.containsKey(10), isFalse);
        expect(client.operations, ['schedule-start', 'schedule-end', 'cancel']);
      },
    );

    test('same-ID schedules execute in invocation order', () async {
      final firstScheduleEntered = Completer<void>();
      final releaseFirstSchedule = Completer<void>();

      var scheduleCount = 0;

      client.scheduleHandler =
          ({
            required int id,
            required String title,
            required String body,
            required DateTime scheduledAt,
            String? payload,
          }) async {
            scheduleCount++;

            if (scheduleCount == 1) {
              firstScheduleEntered.complete();
              await releaseFirstSchedule.future;
            }
          };

      final first = service.scheduleNotification(
        id: 20,
        title: 'First title',
        body: 'First body',
        scheduledAt: futureTime(),
      );

      await firstScheduleEntered.future;

      final second = service.scheduleNotification(
        id: 20,
        title: 'Second title',
        body: 'Second body',
        scheduledAt: futureTime(),
      );

      expect(scheduleCount, 1);

      releaseFirstSchedule.complete();

      await first;
      await second;

      expect(scheduleCount, 2);
      expect(client.pending[20]?.title, 'Second title');
      expect(client.operations, [
        'schedule-start',
        'schedule-end',
        'schedule-start',
        'schedule-end',
      ]);
    });

    test('pending retrieval waits for an in-progress schedule', () async {
      final scheduleEntered = Completer<void>();
      final releaseSchedule = Completer<void>();

      client.scheduleHandler =
          ({
            required int id,
            required String title,
            required String body,
            required DateTime scheduledAt,
            String? payload,
          }) async {
            scheduleEntered.complete();
            await releaseSchedule.future;
          };

      final scheduling = service.scheduleNotification(
        id: 30,
        title: 'Scheduled task',
        body: 'Task reminder',
        scheduledAt: futureTime(),
      );

      await scheduleEntered.future;

      final pendingFuture = service.getPendingNotifications();

      expect(client.pendingCalls, 0);

      releaseSchedule.complete();

      await scheduling;
      final result = await pendingFuture;

      expect(client.pendingCalls, 1);
      expect(result.map((item) => item.id), [30]);
      expect(client.operations, ['schedule-start', 'schedule-end', 'pending']);
    });

    test('queue continues after an operation fails', () async {
      var shouldFail = true;

      client.scheduleHandler =
          ({
            required int id,
            required String title,
            required String body,
            required DateTime scheduledAt,
            String? payload,
          }) async {
            if (shouldFail) {
              shouldFail = false;
              throw StateError('Simulated scheduling failure');
            }
          };

      await expectLater(
        service.scheduleNotification(
          id: 40,
          title: 'Failing task',
          body: 'Task reminder',
          scheduledAt: futureTime(),
        ),
        throwsA(isA<StateError>()),
      );

      await service.cancelNotification(40);

      expect(client.cancelCalls, 1);
      expect(client.operations, ['schedule-start', 'cancel']);
    });

    test('cancel-all waits for earlier queued operations', () async {
      final scheduleEntered = Completer<void>();
      final releaseSchedule = Completer<void>();

      client.scheduleHandler =
          ({
            required int id,
            required String title,
            required String body,
            required DateTime scheduledAt,
            String? payload,
          }) async {
            scheduleEntered.complete();
            await releaseSchedule.future;
          };

      final scheduling = service.scheduleNotification(
        id: 50,
        title: 'Task reminder',
        body: 'Upcoming task',
        scheduledAt: futureTime(),
      );

      await scheduleEntered.future;

      final cancelAll = service.cancelAllNotifications();

      expect(client.pending.isEmpty, isTrue);
      expect(client.operations, ['schedule-start']);

      releaseSchedule.complete();

      await scheduling;
      await cancelAll;

      expect(client.pending, isEmpty);
      expect(client.operations, [
        'schedule-start',
        'schedule-end',
        'cancel-all',
      ]);
    });
  });
}
