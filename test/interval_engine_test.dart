import 'package:flutter_test/flutter_test.dart';
import 'package:vortex_ai/features/scheduler/time_blocking/interval_engine.dart';
import 'package:vortex_ai/models/interval_settings.dart';

void main() {
  const engine = IntervalEngine();

  group('IntervalEngine', () {
    final start = DateTime(2026, 10, 9, 9);

    test('splits work into sessions and inserts short breaks', () {
      const settings = IntervalSettings(
        workDurationMinutes: 50,
        shortBreakMinutes: 10,
        longBreakMinutes: 30,
        sessionsBeforeLongBreak: 3,
      );

      final intervals = engine.generateIntervals(
        startTime: start,
        totalWorkMinutes: 120,
        settings: settings,
      );

      expect(intervals.map((interval) => interval.type).toList(), [
        IntervalType.work,
        IntervalType.shortBreak,
        IntervalType.work,
        IntervalType.shortBreak,
        IntervalType.work,
      ]);

      expect(intervals[0].durationMinutes, 50);
      expect(intervals[1].durationMinutes, 10);
      expect(intervals[2].durationMinutes, 50);
      expect(intervals[3].durationMinutes, 10);
      expect(intervals[4].durationMinutes, 20);
    });

    test('inserts a long break after the configured number of sessions', () {
      const settings = IntervalSettings(
        workDurationMinutes: 30,
        shortBreakMinutes: 5,
        longBreakMinutes: 20,
        sessionsBeforeLongBreak: 2,
      );

      final intervals = engine.generateIntervals(
        startTime: start,
        totalWorkMinutes: 90,
        settings: settings,
      );

      expect(intervals.map((interval) => interval.type).toList(), [
        IntervalType.work,
        IntervalType.shortBreak,
        IntervalType.work,
        IntervalType.longBreak,
        IntervalType.work,
      ]);

      expect(intervals[3].durationMinutes, 20);
    });

    test('does not add a break after the final work session', () {
      final intervals = engine.generateIntervals(
        startTime: start,
        totalWorkMinutes: 50,
        settings: const IntervalSettings(),
      );

      expect(intervals, hasLength(1));
      expect(intervals.single.type, IntervalType.work);
    });

    test('does not insert breaks when breaks are disabled', () {
      final intervals = engine.generateIntervals(
        startTime: start,
        totalWorkMinutes: 120,
        settings: const IntervalSettings(breaksEnabled: false),
      );

      expect(intervals, hasLength(3));
      expect(
        intervals.every((interval) => interval.type == IntervalType.work),
        isTrue,
      );

      expect(
        intervals.fold<int>(
          0,
          (total, interval) => total + interval.durationMinutes,
        ),
        120,
      );
    });

    test('returns no intervals for zero work', () {
      final intervals = engine.generateIntervals(
        startTime: start,
        totalWorkMinutes: 0,
        settings: const IntervalSettings(),
      );

      expect(intervals, isEmpty);
    });

    test('rejects invalid interval settings', () {
      expect(
        () => engine.generateIntervals(
          startTime: start,
          totalWorkMinutes: 60,
          settings: const IntervalSettings(workDurationMinutes: 0),
        ),
        throwsArgumentError,
      );
    });
    test('limits each work session to the configured duration', () {
      const engine = IntervalEngine();
      const settings = IntervalSettings(workDurationMinutes: 50);

      expect(
        engine.nextWorkSessionMinutes(
          remainingWorkMinutes: 120,
          settings: settings,
        ),
        50,
      );

      expect(
        engine.nextWorkSessionMinutes(
          remainingWorkMinutes: 30,
          settings: settings,
        ),
        30,
      );

      expect(
        engine.nextWorkSessionMinutes(
          remainingWorkMinutes: 0,
          settings: settings,
        ),
        0,
      );
    });
    test('rejects invalid break settings when calculating a work session', () {
      expect(
        () => engine.nextWorkSessionMinutes(
          remainingWorkMinutes: 60,
          settings: const IntervalSettings(shortBreakMinutes: -1),
        ),
        throwsArgumentError,
      );

      expect(
        () => engine.nextWorkSessionMinutes(
          remainingWorkMinutes: 60,
          settings: const IntervalSettings(longBreakMinutes: -1),
        ),
        throwsArgumentError,
      );

      expect(
        () => engine.nextWorkSessionMinutes(
          remainingWorkMinutes: 60,
          settings: const IntervalSettings(sessionsBeforeLongBreak: 0),
        ),
        throwsArgumentError,
      );
    });
  });
}
