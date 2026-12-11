import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group_meeting_schedule.dart';
import 'package:focus_n_flow/features/study_sessions/models/study_session.dart';

void main() {
  test('trims required text and normalizes timestamps preserving instants', () {
    final created = DateTime(2026, 12, 10, 8).toLocal();
    final session = StudySession(
      id: ' session-1 ',
      groupId: ' group-1 ',
      title: ' Review ',
      description: ' Algorithms ',
      createdById: ' creator-1 ',
      schedule: StudyGroupMeetingSchedule(
        startsAt: DateTime.utc(2027, 1, 1, 14),
        endsAt: DateTime.utc(2027, 1, 1, 15),
      ),
      createdAt: created,
      updatedAt: created.add(const Duration(minutes: 1)),
      cancelledAt: created.add(const Duration(minutes: 2)),
    );
    expect(session.id, 'session-1');
    expect(session.groupId, 'group-1');
    expect(session.title, 'Review');
    expect(session.description, 'Algorithms');
    expect(session.createdById, 'creator-1');
    expect(session.createdAt.isUtc, isTrue);
    expect(session.createdAt.toLocal(), created);
    expect(
      session.updatedAt.toLocal(),
      created.add(const Duration(minutes: 1)),
    );
    expect(
      session.cancelledAt!.toLocal(),
      created.add(const Duration(minutes: 2)),
    );
    expect(session.isCancelled, isTrue);
  });

  test('requires nonblank identifiers and text', () {
    final schedule = StudyGroupMeetingSchedule(
      startsAt: DateTime.utc(2027),
      endsAt: DateTime.utc(2027, 1, 1, 1),
    );
    for (final field in [
      'id',
      'groupId',
      'title',
      'description',
      'createdById',
    ]) {
      expect(
        () => StudySession(
          id: field == 'id' ? ' ' : 'id',
          groupId: field == 'groupId' ? ' ' : 'group',
          title: field == 'title' ? ' ' : 'title',
          description: field == 'description' ? ' ' : 'description',
          createdById: field == 'createdById' ? ' ' : 'creator',
          schedule: schedule,
          createdAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        ),
        throwsArgumentError,
        reason: 'must reject blank $field',
      );
    }
  });

  test('is active when cancellation timestamp is absent', () {
    final session = StudySession(
      id: 's',
      groupId: 'g',
      title: 'Title',
      description: 'Description',
      createdById: 'u',
      schedule: StudyGroupMeetingSchedule(
        startsAt: DateTime.utc(2027),
        endsAt: DateTime.utc(2027, 1, 1, 1),
      ),
      createdAt: DateTime.utc(2026),
      updatedAt: DateTime.utc(2026),
    );
    expect(session.cancelledAt, isNull);
    expect(session.isCancelled, isFalse);
  });
}
