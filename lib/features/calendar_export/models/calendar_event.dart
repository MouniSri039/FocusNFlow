/// One scheduled study event that can be written to an iCalendar (.ics) file.
///
/// This is deliberately independent of Flutter, Firebase and the planner so
/// that any feature with a real schedule can produce events for export.
class CalendarEvent {
  const CalendarEvent({
    required this.id,
    required this.title,
    required this.start,
    required this.end,
    this.description,
    this.location,
  });

  /// Stable identifier for the event. It becomes the iCalendar `UID`, so the
  /// same event exported twice carries the same UID and calendar apps update
  /// it instead of creating a second copy.
  final String id;
  final String title;
  final DateTime start;
  final DateTime end;
  final String? description;
  final String? location;
}
