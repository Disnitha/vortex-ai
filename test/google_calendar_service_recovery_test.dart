import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'package:vortex_ai/core/services/google_calendar_cache.dart';
import 'package:vortex_ai/core/services/google_calendar_service.dart';
import 'package:vortex_ai/models/google_calendar_event.dart';

void main() {
  late Directory tempDirectory;
  late Box<Map> box;
  late GoogleCalendarCache cache;
  late GoogleCalendarService service;

  GoogleCalendarEvent createEvent(String id) {
    return GoogleCalendarEvent(
      id: id,
      title: 'Event $id',
      start: DateTime(2026, 12, 20, 9),
      end: DateTime(2026, 12, 20, 10),
      isAllDay: false,
    );
  }

  setUpAll(() async {
    tempDirectory = await Directory.systemTemp.createTemp(
      'vortex_calendar_recovery_',
    );

    Hive.init(tempDirectory.path);

    box = await Hive.openBox<Map>('calendar_recovery_test');
  });

  setUp(() async {
    await box.clear();

    cache = GoogleCalendarCache(box);
  });

  tearDown(() {
    service.dispose();
  });

  tearDownAll(() async {
    await box.close();
    await tempDirectory.delete(recursive: true);
  });

  group('GoogleCalendarService recovery', () {
    test('preserves cached events when fetching fails', () async {
      final previousEvent = createEvent('previous');

      await cache.saveSnapshot([previousEvent]);

      final previousSyncTime = cache.load().lastSyncAt;
      service = GoogleCalendarService.forTesting(cache: cache);

      await service.refreshWith(() async {
        throw Exception('Simulated Calendar API failure');
      });

      expect(service.events.map((event) => event.id), ['previous']);

      expect(service.lastSyncAt, previousSyncTime);

      expect(service.errorMessage, contains('Simulated Calendar API failure'));

      expect(service.isSyncing, isFalse);
    });

    test('does not save partial results when fetching fails', () async {
      final previousEvent = createEvent('previous');

      await cache.saveSnapshot([previousEvent]);
      service = GoogleCalendarService.forTesting(cache: cache);

      await service.refreshWith(() async {
        final partiallyFetchedEvents = [
          createEvent('partial-1'),
          createEvent('partial-2'),
        ];

        expect(partiallyFetchedEvents, hasLength(2));

        throw Exception('Simulated failure during pagination');
      });

      expect(service.events.map((event) => event.id), ['previous']);

      expect(
        service.errorMessage,
        contains('Simulated failure during pagination'),
      );

      expect(cache.load().events.map((event) => event.id), ['previous']);
    });

    test('updates cached events after a successful refresh', () async {
      await cache.saveSnapshot([createEvent('previous')]);
      service = GoogleCalendarService.forTesting(cache: cache);

      await service.refreshWith(() async {
        return [createEvent('replacement-1'), createEvent('replacement-2')];
      });

      expect(service.events.map((event) => event.id).toList(), [
        'replacement-1',
        'replacement-2',
      ]);

      expect(cache.load().events.map((event) => event.id).toList(), [
        'replacement-1',
        'replacement-2',
      ]);

      expect(service.errorMessage, isNull);
      expect(service.lastSyncAt, isNotNull);
      expect(service.isSyncing, isFalse);
    });

    test('runs simultaneous refresh requests sequentially', () async {
      service = GoogleCalendarService.forTesting(cache: cache);
      final firstFetchStarted = Completer<void>();
      final releaseFirstFetch = Completer<void>();

      var fetchCount = 0;

      final firstRefresh = service.refreshWith(() async {
        fetchCount++;

        firstFetchStarted.complete();

        await releaseFirstFetch.future;

        return [createEvent('first')];
      });

      await firstFetchStarted.future;

      final secondRefresh = service.refreshWith(() async {
        fetchCount++;

        return [createEvent('second')];
      });

      expect(fetchCount, 1);

      releaseFirstFetch.complete();

      await Future.wait([firstRefresh, secondRefresh]);

      expect(fetchCount, 2);

      expect(service.events.map((event) => event.id).toList(), ['second']);

      expect(service.isSyncing, isFalse);
      expect(service.errorMessage, isNull);
    });
  });
}
