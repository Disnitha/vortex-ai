import 'package:hive_flutter/hive_flutter.dart';

import '../../models/google_calendar_event.dart';

class GoogleCalendarCacheSnapshot {
  const GoogleCalendarCacheSnapshot({
    required this.events,
    required this.lastSyncAt,
  });

  final List<GoogleCalendarEvent> events;
  final DateTime? lastSyncAt;
}

class GoogleCalendarCache {
  GoogleCalendarCache(this._box, {this._writeRecords, this._writeMetadata});

  static const String metadataKey = '__calendar_cache_metadata__';
  static const String _snapshotPrefix = '__calendar_snapshot__:';

  final Future<void> Function(Map<dynamic, Map> records)? _writeRecords;

  final Future<void> Function(String key, Map<String, dynamic> metadata)?
  _writeMetadata;

  static int _snapshotSequence = 0;

  final Box<Map> _box;

  GoogleCalendarCacheSnapshot load() {
    if (!_box.isOpen) {
      throw StateError('Google Calendar cache is unavailable.');
    }

    final metadata = _box.get(metadataKey);

    if (metadata != null && metadata['snapshotId'] is String) {
      return _loadVersionedSnapshot(metadata);
    }

    return _loadLegacySnapshot(metadata);
  }

  GoogleCalendarCacheSnapshot _loadVersionedSnapshot(
    Map<dynamic, dynamic> metadata,
  ) {
    final snapshotId = metadata['snapshotId'] as String;
    final rawIds = metadata['eventIds'];

    final eventIds = rawIds is List
        ? rawIds.whereType<String>().toSet()
        : <String>{};

    final events = <GoogleCalendarEvent>[];

    for (final id in eventIds) {
      final value = _box.get('$_snapshotPrefix$snapshotId:$id');

      if (value == null) continue;

      try {
        events.add(GoogleCalendarEvent.fromMap(value));
      } catch (_) {
        // Ignore malformed records without breaking offline access.
      }
    }

    events.sort((a, b) => a.start.compareTo(b.start));

    return GoogleCalendarCacheSnapshot(
      events: events,
      lastSyncAt: _parseLastSync(metadata),
    );
  }

  GoogleCalendarCacheSnapshot _loadLegacySnapshot(
    Map<dynamic, dynamic>? metadata,
  ) {
    final rawIds = metadata?['eventIds'];

    final Set<dynamic>? eventIds = rawIds is List ? rawIds.toSet() : null;

    final events = <GoogleCalendarEvent>[];

    for (final key in _box.keys) {
      if (key == metadataKey) continue;

      if (key is String && key.startsWith(_snapshotPrefix)) {
        continue;
      }

      if (eventIds != null && !eventIds.contains(key)) {
        continue;
      }

      final value = _box.get(key);

      if (value == null) continue;

      try {
        events.add(GoogleCalendarEvent.fromMap(value));
      } catch (_) {
        // Ignore malformed legacy records.
      }
    }

    events.sort((a, b) => a.start.compareTo(b.start));

    return GoogleCalendarCacheSnapshot(
      events: events,
      lastSyncAt: _parseLastSync(metadata),
    );
  }

  DateTime? _parseLastSync(Map<dynamic, dynamic>? metadata) {
    final value = metadata?['lastSyncAt'];

    if (value is! String) return null;

    return DateTime.tryParse(value);
  }

  Future<GoogleCalendarCacheSnapshot> saveSnapshot(
    List<GoogleCalendarEvent> fetchedEvents,
  ) async {
    if (!_box.isOpen) {
      throw StateError('Google Calendar cache is unavailable.');
    }

    // Deduplicate by event ID. The last occurrence wins.
    final eventsById = <String, GoogleCalendarEvent>{};

    for (final event in fetchedEvents) {
      eventsById[event.id] = event;
    }

    final sortedEvents = eventsById.values.toList()
      ..sort((a, b) => a.start.compareTo(b.start));

    final snapshotId = _createSnapshotId();

    final records = <dynamic, Map>{};

    for (final event in sortedEvents) {
      records['$_snapshotPrefix$snapshotId:${event.id}'] = event.toMap();
    }

    // Save the entire new snapshot under new keys.
    // The previous active snapshot remains untouched.
    if (records.isNotEmpty) {
      final writer = _writeRecords;

      if (writer != null) {
        await writer(records);
      } else {
        await _box.putAll(records);
      }
    }

    final syncTime = DateTime.now();

    // Switch the active snapshot only after all event records are written.
    final metadata = <String, dynamic>{
      'version': 2,
      'snapshotId': snapshotId,
      'eventIds': sortedEvents.map((event) => event.id).toList(),
      'lastSyncAt': syncTime.toIso8601String(),
    };

    final metadataWriter = _writeMetadata;

    if (metadataWriter != null) {
      await metadataWriter(metadataKey, metadata);
    } else {
      await _box.put(metadataKey, metadata);
    }

    // The new snapshot is now active. Cleanup is best-effort.
    try {
      final activeKeys = records.keys.toSet();

      final obsoleteKeys = _box.keys
          .where((key) => key != metadataKey && !activeKeys.contains(key))
          .toList();

      if (obsoleteKeys.isNotEmpty) {
        await _box.deleteAll(obsoleteKeys);
      }
    } catch (_) {
      // The metadata pointer already identifies the active snapshot.
    }

    return GoogleCalendarCacheSnapshot(
      events: sortedEvents,
      lastSyncAt: syncTime,
    );
  }

  String _createSnapshotId() {
    while (true) {
      final timestamp = DateTime.now().microsecondsSinceEpoch;
      final sequence = _snapshotSequence++;

      final id = '${timestamp}_$sequence';

      final alreadyExists = _box.keys.any(
        (key) => key is String && key.startsWith('$_snapshotPrefix$id:'),
      );

      if (!alreadyExists) return id;
    }
  }
}
