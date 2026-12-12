import 'study_group_location.dart';
import 'study_group_meeting_schedule.dart';

/// Describes a study group independently of its eventual storage format.
///
/// A future provider or repository can map persisted data into this domain
/// model without making the model depend on Firestore.
class StudyGroup {
  StudyGroup({
    required String id,
    required String name,
    required String description,
    required String subject,
    required String creatorId,
    required Iterable<String> memberIds,
    int? memberCount,
    required int maxMembers,
    required DateTime createdAt,
    this.meetingLocation,
    this.meetingSchedule,
  }) : id = _requiredText(id, 'id'),
       name = _requiredText(name, 'name'),
       description = description.trim(),
       subject = _requiredText(subject, 'subject'),
       creatorId = _requiredText(creatorId, 'creatorId'),
       memberIds = _validatedMemberIds(memberIds),
       maxMembers = _positiveCapacity(maxMembers),
       memberCount = memberCount ?? memberIds.length,
       createdAt = createdAt.toUtc() {
    if (!this.memberIds.contains(this.creatorId)) {
      throw ArgumentError.value(
        memberIds,
        'memberIds',
        'Must include the creator ID.',
      );
    }
    if (this.memberCount < this.memberIds.length ||
        this.memberCount > this.maxMembers) {
      throw ArgumentError.value(
        memberCount,
        'memberCount',
        'Must include known members and not exceed maximum capacity.',
      );
    }
  }

  final String id;
  final String name;
  final String description;
  final String subject;
  final String creatorId;

  /// Member IDs visible in this snapshot.
  ///
  /// Sample providers include the complete roster. A persistent provider may
  /// include only the creator and the authenticated viewer to avoid exposing
  /// other members' identifiers. Use [memberCount] for aggregate counts.
  final List<String> memberIds;
  final int maxMembers;
  final int memberCount;
  final StudyGroupLocation? meetingLocation;
  final StudyGroupMeetingSchedule? meetingSchedule;
  final DateTime createdAt;

  static String _requiredText(String value, String name) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, name, 'Must not be empty.');
    }
    return value.trim();
  }

  static List<String> _validatedMemberIds(Iterable<String> values) {
    final members = values.map((id) => _requiredText(id, 'memberIds')).toList();
    if (members.toSet().length != members.length) {
      throw ArgumentError.value(
        values,
        'memberIds',
        'Must not contain duplicate IDs.',
      );
    }
    return List.unmodifiable(members);
  }

  static int _positiveCapacity(int value) {
    if (value <= 0) {
      throw ArgumentError.value(value, 'maxMembers', 'Must be greater than 0.');
    }
    return value;
  }
}
