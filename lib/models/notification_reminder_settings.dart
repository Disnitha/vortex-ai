class NotificationReminderSettings {
  const NotificationReminderSettings({
    this.taskRemindersEnabled = false,
    this.deadlineRemindersEnabled = false,
    this.scheduleStartRemindersEnabled = false,
    this.dailyPlanningReminderEnabled = false,
    this.deadlineReminderMinutesBefore = 60,
    this.dailyReminderHour = 8,
    this.dailyReminderMinute = 0,
  }) : assert(deadlineReminderMinutesBefore > 0),
       assert(dailyReminderHour >= 0 && dailyReminderHour <= 23),
       assert(dailyReminderMinute >= 0 && dailyReminderMinute <= 59);

  final bool taskRemindersEnabled;
  final bool deadlineRemindersEnabled;
  final bool scheduleStartRemindersEnabled;
  final bool dailyPlanningReminderEnabled;

  final int deadlineReminderMinutesBefore;
  final int dailyReminderHour;
  final int dailyReminderMinute;

  NotificationReminderSettings copyWith({
    bool? taskRemindersEnabled,
    bool? deadlineRemindersEnabled,
    bool? scheduleStartRemindersEnabled,
    bool? dailyPlanningReminderEnabled,
    int? deadlineReminderMinutesBefore,
    int? dailyReminderHour,
    int? dailyReminderMinute,
  }) {
    return NotificationReminderSettings(
      taskRemindersEnabled: taskRemindersEnabled ?? this.taskRemindersEnabled,
      deadlineRemindersEnabled:
          deadlineRemindersEnabled ?? this.deadlineRemindersEnabled,
      scheduleStartRemindersEnabled:
          scheduleStartRemindersEnabled ?? this.scheduleStartRemindersEnabled,
      dailyPlanningReminderEnabled:
          dailyPlanningReminderEnabled ?? this.dailyPlanningReminderEnabled,
      deadlineReminderMinutesBefore:
          deadlineReminderMinutesBefore ?? this.deadlineReminderMinutesBefore,
      dailyReminderHour: dailyReminderHour ?? this.dailyReminderHour,
      dailyReminderMinute: dailyReminderMinute ?? this.dailyReminderMinute,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'taskRemindersEnabled': taskRemindersEnabled,
      'deadlineRemindersEnabled': deadlineRemindersEnabled,
      'scheduleStartRemindersEnabled': scheduleStartRemindersEnabled,
      'dailyPlanningReminderEnabled': dailyPlanningReminderEnabled,
      'deadlineReminderMinutesBefore': deadlineReminderMinutesBefore,
      'dailyReminderHour': dailyReminderHour,
      'dailyReminderMinute': dailyReminderMinute,
    };
  }

  factory NotificationReminderSettings.fromMap(Map<dynamic, dynamic> map) {
    return NotificationReminderSettings(
      taskRemindersEnabled: map['taskRemindersEnabled'] is bool
          ? map['taskRemindersEnabled'] as bool
          : false,
      deadlineRemindersEnabled: map['deadlineRemindersEnabled'] is bool
          ? map['deadlineRemindersEnabled'] as bool
          : false,
      scheduleStartRemindersEnabled:
          map['scheduleStartRemindersEnabled'] is bool
          ? map['scheduleStartRemindersEnabled'] as bool
          : false,
      dailyPlanningReminderEnabled: map['dailyPlanningReminderEnabled'] is bool
          ? map['dailyPlanningReminderEnabled'] as bool
          : false,
      deadlineReminderMinutesBefore: _readPositiveInt(
        map['deadlineReminderMinutesBefore'],
        60,
      ),
      dailyReminderHour: _readIntInRange(map['dailyReminderHour'], 8, 0, 23),
      dailyReminderMinute: _readIntInRange(
        map['dailyReminderMinute'],
        0,
        0,
        59,
      ),
    );
  }

  static int _readPositiveInt(dynamic value, int fallback) {
    if (value is int && value > 0) {
      return value;
    }
    return fallback;
  }

  static int _readIntInRange(
    dynamic value,
    int fallback,
    int minimum,
    int maximum,
  ) {
    if (value is int && value >= minimum && value <= maximum) {
      return value;
    }
    return fallback;
  }
}
