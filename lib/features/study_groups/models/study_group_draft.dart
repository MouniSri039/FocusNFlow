import 'study_group_location.dart';
import 'study_group_meeting_schedule.dart';

/// User-entered study group details before system fields are assigned.
///
/// The provider supplies the group ID, creator membership, and creation time.
class StudyGroupDraft {
  StudyGroupDraft({
    required String name,
    required String description,
    required String subject,
    required int maxMembers,
    this.meetingLocation,
    this.meetingSchedule,
  }) : name = _requiredText(name, 'name'),
       description = description.trim(),
       subject = _requiredText(subject, 'subject'),
       maxMembers = _positiveCapacity(maxMembers);

  final String name;
  final String description;
  final String subject;
  final int maxMembers;
  final StudyGroupLocation? meetingLocation;
  final StudyGroupMeetingSchedule? meetingSchedule;

  static String _requiredText(String value, String name) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, name, 'Must not be empty.');
    }
    return value.trim();
  }

  static int _positiveCapacity(int value) {
    if (value <= 0) {
      throw ArgumentError.value(value, 'maxMembers', 'Must be greater than 0.');
    }
    return value;
  }
}
