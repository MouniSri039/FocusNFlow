import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group_location.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group_meeting_schedule.dart';

void main() {
  group('StudyGroup', () {
    test('stores valid details and trims text fields', () {
      final group = _group(
        id: ' group-1 ',
        name: ' Biology Review ',
        description: ' Weekly review session ',
        subject: ' BIO 201 ',
        creatorId: ' creator-1 ',
        memberIds: const [' creator-1 ', ' member-1 '],
        meetingLocation: StudyGroupLocation(
          label: ' Science Center 104 ',
          campusRoomId: ' room-104 ',
        ),
        meetingSchedule: StudyGroupMeetingSchedule(
          startsAt: DateTime.utc(2026, 4, 10, 14),
          endsAt: DateTime.utc(2026, 4, 10, 15),
        ),
      );

      expect(group.id, 'group-1');
      expect(group.name, 'Biology Review');
      expect(group.description, 'Weekly review session');
      expect(group.subject, 'BIO 201');
      expect(group.creatorId, 'creator-1');
      expect(group.memberIds, ['creator-1', 'member-1']);
      expect(group.memberCount, 2);
      expect(group.maxMembers, 5);
      expect(group.meetingLocation?.label, 'Science Center 104');
      expect(group.meetingLocation?.campusRoomId, 'room-104');
      expect(group.meetingSchedule?.startsAt, DateTime.utc(2026, 4, 10, 14));
      expect(group.createdAt.isUtc, isTrue);
    });

    test('allows an empty description and optional meeting details', () {
      final group = _group(
        description: '  ',
        meetingLocation: null,
        meetingSchedule: null,
      );

      expect(group.description, isEmpty);
      expect(group.meetingLocation, isNull);
      expect(group.meetingSchedule, isNull);
    });

    test('defensively copies member IDs and exposes an unmodifiable list', () {
      final memberIds = ['creator-1', 'member-1'];
      final group = _group(memberIds: memberIds);

      memberIds.add('member-2');

      expect(group.memberIds, ['creator-1', 'member-1']);
      expect(() => group.memberIds.add('member-2'), throwsUnsupportedError);
    });

    test('rejects blank required text fields', () {
      expect(() => _group(id: '  '), throwsArgumentError);
      expect(() => _group(name: '  '), throwsArgumentError);
      expect(() => _group(subject: '  '), throwsArgumentError);
      expect(() => _group(creatorId: '  '), throwsArgumentError);
    });

    test('rejects blank member IDs', () {
      expect(
        () => _group(memberIds: const ['creator-1', '  ']),
        throwsArgumentError,
      );
    });

    test('rejects duplicate member IDs after trimming', () {
      expect(
        () => _group(memberIds: const ['creator-1', ' member-1 ', 'member-1']),
        throwsArgumentError,
      );
    });

    test('requires the creator to be included in the member list', () {
      expect(() => _group(memberIds: const ['member-1']), throwsArgumentError);
      expect(() => _group(memberIds: const []), throwsArgumentError);
    });

    test('rejects zero or negative maximum capacity', () {
      for (final maxMembers in [0, -1]) {
        expect(() => _group(maxMembers: maxMembers), throwsArgumentError);
      }
    });

    test('rejects a capacity below the current member count', () {
      expect(
        () => _group(memberIds: const ['creator-1', 'member-1'], maxMembers: 1),
        throwsArgumentError,
      );
    });

    test('allows membership exactly at maximum capacity', () {
      final groupAtCapacity = _group(
        memberIds: const ['creator-1', 'member-1'],
        maxMembers: 2,
      );
      final creatorOnlyGroup = _group(
        memberIds: const ['creator-1'],
        maxMembers: 1,
      );

      expect(groupAtCapacity.memberCount, groupAtCapacity.maxMembers);
      expect(creatorOnlyGroup.memberCount, 1);
      expect(creatorOnlyGroup.maxMembers, 1);
    });

    test('supports a private roster with a public aggregate member count', () {
      final group = _group(
        memberIds: const ['creator-1', 'viewer-1'],
        memberCount: 4,
      );

      expect(group.memberIds, ['creator-1', 'viewer-1']);
      expect(group.memberCount, 4);
      expect(group.maxMembers, 5);
    });

    test('rejects aggregate counts below visible roster or above capacity', () {
      expect(
        () =>
            _group(memberIds: const ['creator-1', 'member-1'], memberCount: 1),
        throwsArgumentError,
      );
      expect(
        () => _group(memberIds: const ['creator-1'], memberCount: 6),
        throwsArgumentError,
      );
    });

    test('normalizes creation time to UTC without changing its instant', () {
      final localTime = DateTime.fromMillisecondsSinceEpoch(1775833200000);
      final group = _group(createdAt: localTime);

      expect(group.createdAt.isUtc, isTrue);
      expect(
        group.createdAt.millisecondsSinceEpoch,
        localTime.millisecondsSinceEpoch,
      );
    });
  });
}

StudyGroup _group({
  String id = 'group-1',
  String name = 'Biology Review',
  String description = 'Weekly review session',
  String subject = 'BIO 201',
  String creatorId = 'creator-1',
  Iterable<String> memberIds = const ['creator-1', 'member-1'],
  int? memberCount,
  int maxMembers = 5,
  StudyGroupLocation? meetingLocation,
  StudyGroupMeetingSchedule? meetingSchedule,
  DateTime? createdAt,
}) {
  return StudyGroup(
    id: id,
    name: name,
    description: description,
    subject: subject,
    creatorId: creatorId,
    memberIds: memberIds,
    memberCount: memberCount,
    maxMembers: maxMembers,
    meetingLocation: meetingLocation,
    meetingSchedule: meetingSchedule,
    createdAt: createdAt ?? DateTime(2026, 1, 15, 9),
  );
}
