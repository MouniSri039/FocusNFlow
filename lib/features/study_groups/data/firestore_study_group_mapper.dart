import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/study_group.dart';
import '../models/study_group_location.dart';
import '../models/study_group_meeting_schedule.dart';

/// Converts the public group document and the caller's private membership
/// document into the existing domain model.
///
/// Member UIDs are not stored on the public group document. The mapper only
/// places the creator and authenticated viewer (when a member) in
/// [StudyGroup.memberIds], while [StudyGroup.memberCount] carries the public
/// aggregate.
class FirestoreStudyGroupMapper {
  const FirestoreStudyGroupMapper._();

  static StudyGroup fromDocument({
    required String id,
    required Map<String, dynamic> data,
    required String viewerUid,
    required bool viewerIsMember,
  }) {
    final creatorId = _string(data, 'creatorId');
    final memberIds = <String>{creatorId};
    if (viewerIsMember) memberIds.add(viewerUid);

    final locationData = data['meetingLocation'];
    final scheduleData = data['meetingSchedule'];
    return StudyGroup(
      id: id,
      name: _string(data, 'name'),
      description: _text(data, 'description'),
      subject: _string(data, 'subject'),
      creatorId: creatorId,
      memberIds: memberIds,
      memberCount: _integer(data, 'memberCount'),
      maxMembers: _integer(data, 'maxMembers'),
      meetingLocation: locationData == null
          ? null
          : _location(Map<String, dynamic>.from(locationData as Map)),
      meetingSchedule: scheduleData == null
          ? null
          : _schedule(Map<String, dynamic>.from(scheduleData as Map)),
      createdAt: _date(data, 'createdAt'),
    );
  }

  static StudyGroupLocation _location(Map<String, dynamic> data) =>
      StudyGroupLocation(
        label: _string(data, 'label'),
        campusRoomId: data['campusRoomId'] as String?,
      );

  static StudyGroupMeetingSchedule _schedule(Map<String, dynamic> data) =>
      StudyGroupMeetingSchedule(
        startsAt: _date(data, 'startsAt'),
        endsAt: _date(data, 'endsAt'),
      );

  static String _string(Map<String, dynamic> data, String key) {
    final value = data[key];
    if (value is! String || value.trim().isEmpty) {
      throw FormatException('Study group field "$key" must be nonblank text.');
    }
    return value.trim();
  }

  static String _text(Map<String, dynamic> data, String key) {
    final value = data[key];
    if (value is! String) {
      throw FormatException('Study group field "$key" must be text.');
    }
    return value.trim();
  }

  static int _integer(Map<String, dynamic> data, String key) {
    final value = data[key];
    if (value is! int) {
      throw FormatException('Study group field "$key" must be an integer.');
    }
    return value;
  }

  static DateTime _date(Map<String, dynamic> data, String key) {
    final value = data[key];
    if (value is! Timestamp) {
      throw FormatException('Study group field "$key" must be a timestamp.');
    }
    return value.toDate().toUtc();
  }
}
