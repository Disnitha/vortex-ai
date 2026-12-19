import 'package:flutter_test/flutter_test.dart';
import 'package:vortex_ai/models/google_calendar_event.dart';

void main() {
  group('GoogleCalendarEvent', () {
    final event = GoogleCalendarEvent(
      id: 'google-event-1',
      title: 'Study session',
      start: DateTime(2026, 12, 19, 9),
      end: DateTime(2026, 12, 19, 10),
      isAllDay: false,
      description: 'Physics revision',
      location: 'Home',
      htmlLink: 'https://calendar.google.com/',
    );

    test('converts to and from a Hive-compatible map', () {
      final restored = GoogleCalendarEvent.fromMap(event.toMap());

      expect(restored.id, event.id);
      expect(restored.title, event.title);
      expect(restored.start, event.start);
      expect(restored.end, event.end);
      expect(restored.isAllDay, event.isAllDay);
      expect(restored.description, event.description);
      expect(restored.location, event.location);
      expect(restored.htmlLink, event.htmlLink);
    });

    test('detects an event on its scheduled date', () {
      expect(event.overlapsDate(DateTime(2026, 12, 19)), isTrue);
    });

    test('does not match an unrelated date', () {
      expect(event.overlapsDate(DateTime(2026, 12, 20)), isFalse);
    });

    test('detects an event crossing midnight', () {
      final overnightEvent = GoogleCalendarEvent(
        id: 'overnight',
        title: 'Overnight event',
        start: DateTime(2026, 12, 19, 23),
        end: DateTime(2026, 12, 20, 1),
        isAllDay: false,
      );

      expect(overnightEvent.overlapsDate(DateTime(2026, 12, 19)), isTrue);
      expect(overnightEvent.overlapsDate(DateTime(2026, 12, 20)), isTrue);
      expect(overnightEvent.overlapsDate(DateTime(2026, 12, 21)), isFalse);
    });
  });
}
