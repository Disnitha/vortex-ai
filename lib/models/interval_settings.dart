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
      workDurationMinutes: workDurationMinutes ?? this.workDurationMinutes,
      shortBreakMinutes: shortBreakMinutes ?? this.shortBreakMinutes,
      longBreakMinutes: longBreakMinutes ?? this.longBreakMinutes,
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
    final workDuration = (map['workDurationMinutes'] as num?)?.toInt();
    final shortBreak = (map['shortBreakMinutes'] as num?)?.toInt();
    final longBreak = (map['longBreakMinutes'] as num?)?.toInt();
    final sessions = (map['sessionsBeforeLongBreak'] as num?)?.toInt();

    return IntervalSettings(
      workDurationMinutes: workDuration != null && workDuration > 0
          ? workDuration
          : 50,
      shortBreakMinutes: shortBreak != null && shortBreak >= 0
          ? shortBreak
          : 10,
      longBreakMinutes: longBreak != null && longBreak >= 0 ? longBreak : 30,
      sessionsBeforeLongBreak: sessions != null && sessions > 0 ? sessions : 3,
      breaksEnabled: map['breaksEnabled'] as bool? ?? true,
    );
  }
}
