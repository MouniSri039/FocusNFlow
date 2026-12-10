/// A single scheduled meeting occurrence for a study group.
///
/// Recurring sessions can be modeled by the scheduling feature separately.
class StudyGroupMeetingSchedule {
  StudyGroupMeetingSchedule({
    required DateTime startsAt,
    required DateTime endsAt,
  }) : startsAt = startsAt.toUtc(),
       endsAt = endsAt.toUtc() {
    if (!this.endsAt.isAfter(this.startsAt)) {
      throw ArgumentError.value(endsAt, 'endsAt', 'Must be after startsAt.');
    }
  }

  final DateTime startsAt;
  final DateTime endsAt;
}
