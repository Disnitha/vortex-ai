import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:vortex_ai/core/services/notification_service.dart';

class FakeNotificationClient implements NotificationClient {
  int initializeCalls = 0;
  int permissionCalls = 0;

  Future<void> Function()? initializeHandler;

  @override
  Future<void> initialize() {
    initializeCalls++;
    return initializeHandler?.call() ?? Future<void>.value();
  }

  @override
  Future<bool> requestPermission() async {
    permissionCalls++;
    return true;
  }

  @override
  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledAt,
    String? payload,
  }) async {}

  @override
  Future<void> cancel(int id) async {}

  @override
  Future<void> cancelAll() async {}

  @override
  Future<List<PendingNotificationInfo>> pendingNotifications() async {
    return [];
  }
}

void main() {
  group('NotificationService initialization', () {
    late FakeNotificationClient client;
    late NotificationService service;

    setUp(() {
      client = FakeNotificationClient();
      service = NotificationService(client: client);
    });

    test(
      'initializes only once when multiple calls happen concurrently',
      () async {
        final initializationGate = Completer<void>();

        client.initializeHandler = () => initializationGate.future;

        final firstInitialization = service.initialize();
        final secondInitialization = service.initialize();
        final thirdInitialization = service.initialize();

        expect(client.initializeCalls, 1);
        expect(service.isInitialized, isFalse);

        initializationGate.complete();

        await Future.wait([
          firstInitialization,
          secondInitialization,
          thirdInitialization,
        ]);

        expect(client.initializeCalls, 1);
        expect(service.isInitialized, isTrue);
      },
    );

    test('allows initialization to retry after a failure', () async {
      final initializationGate = Completer<void>();

      client.initializeHandler = () => initializationGate.future;

      final firstInitialization = service.initialize();
      final secondInitialization = service.initialize();

      expect(client.initializeCalls, 1);

      // Attach error expectations before completing the failed operation.
      final firstExpectation = expectLater(
        firstInitialization,
        throwsA(isA<StateError>()),
      );

      final secondExpectation = expectLater(
        secondInitialization,
        throwsA(isA<StateError>()),
      );

      initializationGate.completeError(StateError('Initialization failed'));

      await Future.wait([firstExpectation, secondExpectation]);

      expect(service.isInitialized, isFalse);

      // The next attempt should start a fresh initialization.
      client.initializeHandler = null;

      await service.initialize();

      expect(client.initializeCalls, 2);
      expect(service.isInitialized, isTrue);
    });

    test('does not initialize again after successful initialization', () async {
      await service.initialize();
      await service.initialize();
      await service.initialize();

      expect(client.initializeCalls, 1);
      expect(service.isInitialized, isTrue);
    });

    test('concurrent permission requests share initialization', () async {
      final initializationGate = Completer<void>();

      client.initializeHandler = () => initializationGate.future;

      final firstPermission = service.requestPermission();
      final secondPermission = service.requestPermission();

      expect(client.initializeCalls, 1);
      expect(client.permissionCalls, 0);

      initializationGate.complete();

      final results = await Future.wait([firstPermission, secondPermission]);

      expect(results, [true, true]);
      expect(client.initializeCalls, 1);
      expect(client.permissionCalls, 2);
    });
  });
}
