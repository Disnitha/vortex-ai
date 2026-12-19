class GoogleCalendarEvent {
  const GoogleCalendarEvent({
    required this.id,
    required this.title,
    required this.start,
    required this.end,
    required this.isAllDay,
    this.description = '',
    this.location = '',
    this.htmlLink = '',
  });

  final String id;
  final String title;
  final DateTime start;
  final DateTime end;
  final bool isAllDay;
  final String description;
  final String location;
  final String htmlLink;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'start': start.toIso8601String(),
      'end': end.toIso8601String(),
      'isAllDay': isAllDay,
      'description': description,
      'location': location,
      'htmlLink': htmlLink,
    };
  }

  factory GoogleCalendarEvent.fromMap(Map<dynamic, dynamic> map) {
    return GoogleCalendarEvent(
      id: map['id'] as String,
      title: map['title'] as String,
      start: DateTime.parse(map['start'] as String),
      end: DateTime.parse(map['end'] as String),
      isAllDay: map['isAllDay'] as bool,
      description: map['description'] as String? ?? '',
      location: map['location'] as String? ?? '',
      htmlLink: map['htmlLink'] as String? ?? '',
    );
  }

  bool overlapsDate(DateTime date) {
    final dayStart = DateTime(date.year, date.month, date.day);
    final dayEnd = dayStart.add(const Duration(days: 1));

    return start.isBefore(dayEnd) && end.isAfter(dayStart);
  }
}
