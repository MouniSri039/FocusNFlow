import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group_draft.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group_location.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group_meeting_schedule.dart';

void main() {
  group('StudyGroupDraft', () {
    test('stores user-entered details and trims text', () {
      final draft = StudyGroupDraft(
        name: ' Biology Review ',
        description: ' Weekly study group ',
        subject: ' BIO 110 ',
        maxMembers: 6,
        meetingLocation: StudyGroupLocation(
          label: ' Science Center 104 ',
          campusRoomId: ' room-104 ',
        ),
        meetingSchedule: StudyGroupMeetingSchedule(
          startsAt: DateTime.utc(2026, 5, 1, 14),
          endsAt: DateTime.utc(2026, 5, 1, 15),
        ),
      );

      expect(draft.name, 'Biology Review');
      expect(draft.description, 'Weekly study group');
      expect(draft.subject, 'BIO 110');
      expect(draft.maxMembers, 6);
      expect(draft.meetingLocation?.label, 'Science Center 104');
      expect(draft.meetingLocation?.campusRoomId, 'room-104');
      expect(draft.meetingSchedule?.startsAt, DateTime.utc(2026, 5, 1, 14));
    });

    test('allows an empty description and optional meeting details', () {
      final draft = StudyGroupDraft(
        name: 'Study Group',
        description: '  ',
        subject: 'BIO 110',
        maxMembers: 1,
      );

      expect(draft.description, isEmpty);
      expect(draft.meetingLocation, isNull);
      expect(draft.meetingSchedule, isNull);
    });

    test('rejects a blank name or subject', () {
      expect(
        () => StudyGroupDraft(
          name: '  ',
          description: '',
          subject: 'BIO 110',
          maxMembers: 4,
        ),
        throwsArgumentError,
      );
      expect(
        () => StudyGroupDraft(
          name: 'Study Group',
          description: '',
          subject: '  ',
          maxMembers: 4,
        ),
        throwsArgumentError,
      );
    });

    test('rejects zero or negative maximum capacity', () {
      for (final maxMembers in [0, -1]) {
        expect(
          () => StudyGroupDraft(
            name: 'Study Group',
            description: '',
            subject: 'BIO 110',
            maxMembers: maxMembers,
          ),
          throwsArgumentError,
        );
      }
    });
  });
}
