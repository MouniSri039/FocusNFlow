import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/study_groups/data/firestore_study_group_mapper.dart';

void main() {
  test('maps public group data and only the viewer-visible member IDs', () {
    final group = FirestoreStudyGroupMapper.fromDocument(
      id: 'group-1',
      data: _groupData(),
      viewerUid: 'member-2',
      viewerIsMember: true,
    );

    expect(group.id, 'group-1');
    expect(group.creatorId, 'creator-1');
    expect(group.memberIds, ['creator-1', 'member-2']);
    expect(group.memberCount, 4);
    expect(group.maxMembers, 6);
    expect(group.meetingLocation?.label, 'Science Center');
    expect(group.meetingLocation?.campusRoomId, 'room-4');
    expect(group.meetingSchedule?.startsAt, DateTime.utc(2027, 1, 2, 14));
    expect(group.meetingSchedule?.endsAt, DateTime.utc(2027, 1, 2, 15));
    expect(group.createdAt, DateTime.utc(2026, 12, 1));
  });

  test('does not reveal other members for a nonmember viewer', () {
    final group = FirestoreStudyGroupMapper.fromDocument(
      id: 'group-1',
      data: _groupData(),
      viewerUid: 'outsider',
      viewerIsMember: false,
    );

    expect(group.memberIds, ['creator-1']);
    expect(group.memberCount, 4);
  });

  test('preserves the existing allowance for an empty group description', () {
    final data = _groupData()..['description'] = '  ';
    final group = FirestoreStudyGroupMapper.fromDocument(
      id: 'group-1',
      data: data,
      viewerUid: 'creator-1',
      viewerIsMember: true,
    );

    expect(group.description, isEmpty);
  });

  test('rejects malformed persisted fields', () {
    final data = _groupData()..remove('memberCount');

    expect(
      () => FirestoreStudyGroupMapper.fromDocument(
        id: 'group-1',
        data: data,
        viewerUid: 'creator-1',
        viewerIsMember: true,
      ),
      throwsFormatException,
    );
  });
}

Map<String, dynamic> _groupData() => {
  'name': 'Algorithms Circle',
  'description': 'Weekly problem solving',
  'subject': 'Data Structures',
  'creatorId': 'creator-1',
  'memberCount': 4,
  'maxMembers': 6,
  'meetingLocation': {'label': 'Science Center', 'campusRoomId': 'room-4'},
  'meetingSchedule': {
    'startsAt': Timestamp.fromDate(DateTime.utc(2027, 1, 2, 14)),
    'endsAt': Timestamp.fromDate(DateTime.utc(2027, 1, 2, 15)),
  },
  'createdAt': Timestamp.fromDate(DateTime.utc(2026, 12, 1)),
};
