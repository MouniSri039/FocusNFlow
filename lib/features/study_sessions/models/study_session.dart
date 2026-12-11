import '../../study_groups/models/study_group_location.dart';
import '../../study_groups/models/study_group_meeting_schedule.dart';

/// One non-recurring study session owned by its creator within a group.
class StudySession {
  StudySession({
    required String id,
    required String groupId,
    required String title,
    required String description,
    required String createdById,
    required this.schedule,
    required DateTime createdAt,
    required DateTime updatedAt,
    this.location,
    DateTime? cancelledAt,
  }) : id = _requiredText(id, 'id'),
       groupId = _requiredText(groupId, 'groupId'),
       title = _requiredText(title, 'title'),
       description = _requiredText(description, 'description'),
       createdById = _requiredText(createdById, 'createdById'),
       createdAt = createdAt.toUtc(),
       updatedAt = updatedAt.toUtc(),
       cancelledAt = cancelledAt?.toUtc();

  final String id;
  final String groupId;
  final String title;
  final String description;
  final String createdById;
  final StudyGroupMeetingSchedule schedule;
  final StudyGroupLocation? location;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? cancelledAt;

  bool get isCancelled => cancelledAt != null;

  static String _requiredText(String value, String name) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, name, 'Must not be empty.');
    }
    return value.trim();
  }
}
