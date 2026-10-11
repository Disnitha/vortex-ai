
import '../../../models/interval_settings.dart';

enum IntervalType {
  work,
  shortBreak,
  longBreak,
}

class ScheduledInterval {
  final IntervalType type;
  final DateTime startTime;
  final DateTime endTime;

  const ScheduledInterval({
    required this.type,
    required this.startTime,
    required this.endTime,
  });

  int get durationMinutes =>
      endTime.difference(startTime).inMinutes;
}

class IntervalEngine {
  const IntervalEngine();

  
  int nextWorkSessionMinutes({
    required int remainingWorkMinutes,
    required IntervalSettings settings,
  }) {
    if (remainingWorkMinutes <= 0) {
      return 0;
    }

    if (settings.workDurationMinutes <= 0) {
      throw ArgumentError(
        'Work duration must be greater than zero.',
      );
    }

    return remainingWorkMinutes < settings.workDurationMinutes
        ? remainingWorkMinutes
        : settings.workDurationMinutes;
  }

  List<ScheduledInterval> generateIntervals({
    required DateTime startTime,
    required int totalWorkMinutes,
    required IntervalSettings settings,
  }) {
    if (totalWorkMinutes <= 0) {
      return const [];
    }

    if (settings.workDurationMinutes <= 0 ||
        settings.shortBreakMinutes < 0 ||
        settings.longBreakMinutes < 0 ||
        settings.sessionsBeforeLongBreak <= 0) {
      throw ArgumentError('Interval settings are invalid.');
    }

    final intervals = <ScheduledInterval>[];
    var currentTime = startTime;
    var remainingWorkMinutes = totalWorkMinutes;
    var completedSessions = 0;

    while (remainingWorkMinutes > 0) {
      final sessionMinutes = remainingWorkMinutes <
              settings.workDurationMinutes
          ? remainingWorkMinutes
          : settings.workDurationMinutes;

      final workEnd = currentTime.add(
        Duration(minutes: sessionMinutes),
      );

      intervals.add(
        ScheduledInterval(
          type: IntervalType.work,
          startTime: currentTime,
          endTime: workEnd,
        ),
      );

      currentTime = workEnd;
      remainingWorkMinutes -= sessionMinutes;
      completedSessions++;

      // Do not add a break after the final work session.
      if (remainingWorkMinutes <= 0 || !settings.breaksEnabled) {
        continue;
      }

      final isLongBreak =
          completedSessions % settings.sessionsBeforeLongBreak == 0;

      final breakMinutes = isLongBreak
          ? settings.longBreakMinutes
          : settings.shortBreakMinutes;

      if (breakMinutes == 0) {
        continue;
      }

      final breakEnd = currentTime.add(
        Duration(minutes: breakMinutes),
      );

      intervals.add(
        ScheduledInterval(
          type: isLongBreak
              ? IntervalType.longBreak
              : IntervalType.shortBreak,
          startTime: currentTime,
          endTime: breakEnd,
        ),
      );

      currentTime = breakEnd;
    }

    return intervals;
  }
}