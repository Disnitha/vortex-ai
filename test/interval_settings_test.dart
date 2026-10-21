import 'package:flutter_test/flutter_test.dart';
import 'package:vortex_ai/models/interval_settings.dart';

void main() {
  group('IntervalSettings', () {
    test('uses default settings', () {
      const settings = IntervalSettings();

      expect(settings.workDurationMinutes, 50);
      expect(settings.shortBreakMinutes, 10);
      expect(settings.longBreakMinutes, 30);
      expect(settings.sessionsBeforeLongBreak, 3);
      expect(settings.breaksEnabled, isTrue);
    });

    test('copyWith updates selected settings only', () {
      const settings = IntervalSettings();

      final updated = settings.copyWith(
        workDurationMinutes: 45,
        breaksEnabled: false,
      );

      expect(updated.workDurationMinutes, 45);
      expect(updated.breaksEnabled, isFalse);
      expect(updated.shortBreakMinutes, 10);
      expect(updated.longBreakMinutes, 30);
      expect(updated.sessionsBeforeLongBreak, 3);
    });

    test('converts settings to and from a map', () {
      const settings = IntervalSettings(
        workDurationMinutes: 45,
        shortBreakMinutes: 5,
        longBreakMinutes: 20,
        sessionsBeforeLongBreak: 4,
        breaksEnabled: false,
      );

      final restored = IntervalSettings.fromMap(settings.toMap());

      expect(restored.workDurationMinutes, 45);
      expect(restored.shortBreakMinutes, 5);
      expect(restored.longBreakMinutes, 20);
      expect(restored.sessionsBeforeLongBreak, 4);
      expect(restored.breaksEnabled, isFalse);
    });

    test('uses defaults when map values are missing', () {
      final settings = IntervalSettings.fromMap({});

      expect(settings.workDurationMinutes, 50);
      expect(settings.shortBreakMinutes, 10);
      expect(settings.longBreakMinutes, 30);
      expect(settings.sessionsBeforeLongBreak, 3);
      expect(settings.breaksEnabled, isTrue);
    });

    test('uses defaults for invalid values while preserving valid values', () {
      final settings = IntervalSettings.fromMap({
        'workDurationMinutes': 0,
        'shortBreakMinutes': -5,
        'longBreakMinutes': 15,
        'sessionsBeforeLongBreak': 0,
        'breaksEnabled': false,
      });

      expect(settings.workDurationMinutes, 50);
      expect(settings.shortBreakMinutes, 10);
      expect(settings.longBreakMinutes, 15);
      expect(settings.sessionsBeforeLongBreak, 3);
      expect(settings.breaksEnabled, isFalse);
    });
  });
}
