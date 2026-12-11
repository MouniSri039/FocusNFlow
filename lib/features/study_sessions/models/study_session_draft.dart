import '../../study_groups/models/study_group_meeting_schedule.dart';

/// User-entered details for creating or editing one study session.
class StudySessionDraft {
  StudySessionDraft({
    required String title,
    required String description,
    required DateTime startsAt,
    required DateTime endsAt,
    String? location,
  }) : title = _requiredText(title, 'title'),
       description = _requiredText(description, 'description'),
       schedule = _validatedSchedule(startsAt, endsAt),
       location = _optionalText(location, 'location');

  final String title;
  final String description;
  final StudyGroupMeetingSchedule schedule;

  /// Trimmed user-entered label, or null when omitted/blank.
  final String? location;

  DateTime get startsAt => schedule.startsAt;
  DateTime get endsAt => schedule.endsAt;

  /// Enforces the create-time future rule using an injectable clock value.
  void validateForCreation({required DateTime now}) {
    if (!startsAt.isAfter(now.toUtc())) {
      throw ArgumentError.value(startsAt, 'startsAt', 'Must be in the future.');
    }
  }

  static String _requiredText(String value, String name) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, name, 'Must not be empty.');
    }
    return value.trim();
  }

  static String? _optionalText(String? value, String name) {
    if (value == null || value.trim().isEmpty) return null;
    return value.trim();
  }

  static StudyGroupMeetingSchedule _validatedSchedule(
    DateTime startsAt,
    DateTime endsAt,
  ) {
    final localStart = startsAt.toLocal();
    final localEnd = endsAt.toLocal();
    final sameLocalDate =
        localStart.year == localEnd.year &&
        localStart.month == localEnd.month &&
        localStart.day == localEnd.day;
    if (!sameLocalDate) {
      throw ArgumentError.value(
        endsAt,
        'endsAt',
        'Must be on the same local date as startsAt; overnight sessions are not allowed.',
      );
    }
    return StudyGroupMeetingSchedule(startsAt: startsAt, endsAt: endsAt);
  }
}
