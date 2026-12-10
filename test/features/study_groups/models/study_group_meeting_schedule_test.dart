import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group_meeting_schedule.dart';

void main() {
  group('StudyGroupMeetingSchedule', () {
    test('stores a valid start and end time in UTC', () {
      final schedule = StudyGroupMeetingSchedule(
        startsAt: DateTime.utc(2026, 4, 10, 14),
        endsAt: DateTime.utc(2026, 4, 10, 15),
      );

      expect(schedule.startsAt, DateTime.utc(2026, 4, 10, 14));
      expect(schedule.endsAt, DateTime.utc(2026, 4, 10, 15));
      expect(schedule.startsAt.isUtc, isTrue);
      expect(schedule.endsAt.isUtc, isTrue);
    });

    test('normalizes local values without changing their instants', () {
      final localStart = DateTime.fromMillisecondsSinceEpoch(1775833200000);
      final localEnd = DateTime.fromMillisecondsSinceEpoch(1775836800000);
      final schedule = StudyGroupMeetingSchedule(
        startsAt: localStart,
        endsAt: localEnd,
      );

      expect(schedule.startsAt.isUtc, isTrue);
      expect(schedule.endsAt.isUtc, isTrue);
      expect(
        schedule.startsAt.millisecondsSinceEpoch,
        localStart.millisecondsSinceEpoch,
      );
      expect(
        schedule.endsAt.millisecondsSinceEpoch,
        localEnd.millisecondsSinceEpoch,
      );
    });

    test('rejects an end time equal to the start time', () {
      final time = DateTime.utc(2026, 4, 10, 14);

      expect(
        () => StudyGroupMeetingSchedule(startsAt: time, endsAt: time),
        throwsArgumentError,
      );
    });

    test('rejects an end time before the start time', () {
      expect(
        () => StudyGroupMeetingSchedule(
          startsAt: DateTime.utc(2026, 4, 10, 15),
          endsAt: DateTime.utc(2026, 4, 10, 14),
        ),
        throwsArgumentError,
      );
    });
  });
}
