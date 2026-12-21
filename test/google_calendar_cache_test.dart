import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'package:vortex_ai/core/services/google_calendar_cache.dart';
import 'package:vortex_ai/models/google_calendar_event.dart';

void main() {
  late Directory tempDirectory;
  late Box<Map> box;
  late GoogleCalendarCache cache;

  setUpAll(() async {
    tempDirectory = await Directory.systemTemp.createTemp(
      'vortex_google_calendar_cache_',
    );

    Hive.init(tempDirectory.path);

    box = await Hive.openBox<Map>('google_calendar_cache_tests');
  });

  setUp(() async {
    await box.clear();
    cache = GoogleCalendarCache(box);
  });

  tearDownAll(() async {
    await box.close();
    await tempDirectory.delete(recursive: true);
  });

  GoogleCalendarEvent createEvent({
    required String id,
    required String title,
    required DateTime start,
    DateTime? end,
  }) {
    return GoogleCalendarEvent(
      id: id,
      title: title,
      start: start,
      end: end ?? start.add(const Duration(hours: 1)),
      isAllDay: false,
    );
  }

  group('GoogleCalendarCache', () {
    test('saves and restores a snapshot', () async {
      final event = createEvent(
        id: 'event-1',
        title: 'Study',
        start: DateTime(2026, 12, 21, 9),
      );

      final saved = await cache.saveSnapshot([event]);

      final restored = cache.load();

      expect(restored.events, hasLength(1));
      expect(restored.events.single.id, 'event-1');
      expect(restored.events.single.title, 'Study');
      expect(restored.lastSyncAt, saved.lastSyncAt);
      expect(restored.lastSyncAt, isNotNull);
    });

    test('restores the snapshot through a new cache instance', () async {
      final event = createEvent(
        id: 'event-2',
        title: 'University',
        start: DateTime(2026, 12, 21, 10),
      );

      await cache.saveSnapshot([event]);

      final restartedCache = GoogleCalendarCache(box);
      final restored = restartedCache.load();

      expect(restored.events, hasLength(1));
      expect(restored.events.single.title, 'University');
    });

    test('replaces the active snapshot without retaining old events', () async {
      final oldEvent = createEvent(
        id: 'old-event',
        title: 'Old event',
        start: DateTime(2026, 12, 21, 9),
      );

      final newEvent = createEvent(
        id: 'new-event',
        title: 'New event',
        start: DateTime(2026, 12, 21, 11),
      );

      await cache.saveSnapshot([oldEvent]);
      await cache.saveSnapshot([newEvent]);

      final restored = cache.load();

      expect(restored.events, hasLength(1));
      expect(restored.events.single.id, 'new-event');

      expect(
        box.keys.where((key) => key != GoogleCalendarCache.metadataKey),
        hasLength(1),
      );
    });

    test('deduplicates events by ID using the last occurrence', () async {
      final first = createEvent(
        id: 'duplicate-id',
        title: 'First version',
        start: DateTime(2026, 12, 21, 9),
      );

      final second = createEvent(
        id: 'duplicate-id',
        title: 'Updated version',
        start: DateTime(2026, 12, 21, 10),
      );

      final saved = await cache.saveSnapshot([first, second]);

      expect(saved.events, hasLength(1));
      expect(saved.events.single.title, 'Updated version');

      final restored = cache.load();

      expect(restored.events, hasLength(1));
      expect(restored.events.single.title, 'Updated version');
    });

    test('supports an empty calendar snapshot', () async {
      final event = createEvent(
        id: 'event-before-empty',
        title: 'Previous event',
        start: DateTime(2026, 12, 21, 9),
      );

      await cache.saveSnapshot([event]);
      final saved = await cache.saveSnapshot([]);

      final restored = cache.load();

      expect(saved.events, isEmpty);
      expect(restored.events, isEmpty);
      expect(restored.lastSyncAt, isNotNull);
      expect(
        box.keys.where((key) => key != GoogleCalendarCache.metadataKey),
        isEmpty,
      );
    });

    test('loads events from the legacy cache format', () async {
      final event = createEvent(
        id: 'legacy-event',
        title: 'Legacy event',
        start: DateTime(2026, 12, 21, 9),
      );

      final lastSyncAt = DateTime(2026, 12, 20, 12);

      await box.put('legacy-event', event.toMap());

      await box.put(GoogleCalendarCache.metadataKey, {
        'eventIds': ['legacy-event'],
        'lastSyncAt': lastSyncAt.toIso8601String(),
      });

      final restored = cache.load();

      expect(restored.events, hasLength(1));
      expect(restored.events.single.title, 'Legacy event');
      expect(restored.lastSyncAt, lastSyncAt);
    });

    test('ignores malformed cached event records', () async {
      await box.put('malformed-event', {
        'id': 'malformed-event',
        'title': 123,
        'start': 'not-a-date',
      });

      await box.put(GoogleCalendarCache.metadataKey, {
        'eventIds': ['malformed-event'],
      });

      final restored = cache.load();

      expect(restored.events, isEmpty);
    });

    test('ignores orphaned snapshots not referenced by metadata', () async {
      final activeEvent = createEvent(
        id: 'active-event',
        title: 'Active event',
        start: DateTime(2026, 12, 21, 9),
      );

      await cache.saveSnapshot([activeEvent]);

      final orphanEvent = createEvent(
        id: 'orphan-event',
        title: 'Orphan event',
        start: DateTime(2026, 12, 21, 10),
      );

      await box.put(
        '__calendar_snapshot__:orphan:orphan-event',
        orphanEvent.toMap(),
      );

      final restored = cache.load();

      expect(restored.events, hasLength(1));
      expect(restored.events.single.id, 'active-event');
    });
    test('preserves previous snapshot when event-record write fails', () async {
      final previousEvent = GoogleCalendarEvent(
        id: 'previous-event',
        title: 'Previous event',
        start: DateTime(2026, 12, 20, 9),
        end: DateTime(2026, 12, 20, 10),
        isAllDay: false,
      );

      final replacementEvent = GoogleCalendarEvent(
        id: 'replacement-event',
        title: 'Replacement event',
        start: DateTime(2026, 12, 20, 11),
        end: DateTime(2026, 12, 20, 12),
        isAllDay: false,
      );

      await GoogleCalendarCache(box).saveSnapshot([previousEvent]);

      final failingCache = GoogleCalendarCache(
        box,
        writeRecords: (records) async {
          await box.putAll(records);
          throw StateError('Simulated event-record write failure');
        },
      );

      await expectLater(
        failingCache.saveSnapshot([replacementEvent]),
        throwsA(isA<StateError>()),
      );

      final restored = GoogleCalendarCache(box).load();

      expect(restored.events.map((event) => event.id), [previousEvent.id]);
    });

    test('preserves previous snapshot when metadata update fails', () async {
      final previousEvent = GoogleCalendarEvent(
        id: 'previous-event',
        title: 'Previous event',
        start: DateTime(2026, 12, 20, 9),
        end: DateTime(2026, 12, 20, 10),
        isAllDay: false,
      );

      final replacementEvent = GoogleCalendarEvent(
        id: 'replacement-event',
        title: 'Replacement event',
        start: DateTime(2026, 12, 20, 11),
        end: DateTime(2026, 12, 20, 12),
        isAllDay: false,
      );

      await GoogleCalendarCache(box).saveSnapshot([previousEvent]);

      final failingCache = GoogleCalendarCache(
        box,
        writeMetadata: (key, metadata) async {
          throw StateError('Simulated metadata write failure');
        },
      );

      await expectLater(
        failingCache.saveSnapshot([replacementEvent]),
        throwsA(isA<StateError>()),
      );

      final restored = GoogleCalendarCache(box).load();

      expect(restored.events.map((event) => event.id), [previousEvent.id]);
    });
  });
}
