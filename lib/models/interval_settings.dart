
class IntervalSettings {
  final int workDurationMinutes;
  final int shortBreakMinutes;
  final int longBreakMinutes;
  final int sessionsBeforeLongBreak;
  final bool breaksEnabled;

  const IntervalSettings({
    this.workDurationMinutes = 50,
    this.shortBreakMinutes = 10,
    this.longBreakMinutes = 30,
    this.sessionsBeforeLongBreak = 3,
    this.breaksEnabled = true,
  });

  IntervalSettings copyWith({
    int? workDurationMinutes,
    int? shortBreakMinutes,
    int? longBreakMinutes,
    int? sessionsBeforeLongBreak,
    bool? breaksEnabled,
  }) {
    return IntervalSettings(
      workDurationMinutes:
          workDurationMinutes ?? this.workDurationMinutes,
      shortBreakMinutes:
          shortBreakMinutes ?? this.shortBreakMinutes,
      longBreakMinutes:
          longBreakMinutes ?? this.longBreakMinutes,
      sessionsBeforeLongBreak:
          sessionsBeforeLongBreak ?? this.sessionsBeforeLongBreak,
      breaksEnabled: breaksEnabled ?? this.breaksEnabled,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'workDurationMinutes': workDurationMinutes,
      'shortBreakMinutes': shortBreakMinutes,
      'longBreakMinutes': longBreakMinutes,
      'sessionsBeforeLongBreak': sessionsBeforeLongBreak,
      'breaksEnabled': breaksEnabled,
    };
  }

  factory IntervalSettings.fromMap(Map<dynamic, dynamic> map) {
    return IntervalSettings(
      workDurationMinutes:
          (map['workDurationMinutes'] as num?)?.toInt() ?? 50,
      shortBreakMinutes:
          (map['shortBreakMinutes'] as num?)?.toInt() ?? 10,
      longBreakMinutes:
          (map['longBreakMinutes'] as num?)?.toInt() ?? 30,
      sessionsBeforeLongBreak:
          (map['sessionsBeforeLongBreak'] as num?)?.toInt() ?? 3,
      breaksEnabled: map['breaksEnabled'] as bool? ?? true,
    );
  }
}