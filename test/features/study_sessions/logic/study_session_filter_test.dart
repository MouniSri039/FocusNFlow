import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group_meeting_schedule.dart';
import 'package:focus_n_flow/features/study_sessions/logic/study_session_filter.dart';
import 'package:focus_n_flow/features/study_sessions/models/study_session.dart';

void main() {
  final now = DateTime.utc(2026, 12, 10, 12);
  final sessions = [
    _session('future-late', DateTime.utc(2026, 12, 11)),
    _session('past', DateTime.utc(2026, 12, 9)),
    _session('at-now', now),
    _session('cancelled', DateTime.utc(2026, 12, 12), cancelled: true),
  ];

  test(
    'filters upcoming with exact now included and orders chronologically',
    () {
      final results = filterStudySessions(
        sessions,
        filters: const StudySessionFilters(period: StudySessionPeriod.upcoming),
        now: now,
      );
      expect(results.map((session) => session.id), ['at-now', 'future-late']);
    },
  );

  test('filters past sessions strictly before now', () {
    final results = filterStudySessions(
      sessions,
      filters: const StudySessionFilters(period: StudySessionPeriod.past),
      now: now,
    );
    expect(results.map((session) => session.id), ['past']);
  });

  test('filters cancelled separately from upcoming and past', () {
    final results = filterStudySessions(
      sessions,
      filters: const StudySessionFilters(period: StudySessionPeriod.cancelled),
      now: now,
    );
    expect(results.map((session) => session.id), ['cancelled']);
  });

  test('all returns sorted copy and does not mutate input', () {
    final originalOrder = sessions.map((session) => session.id).toList();
    final results = filterStudySessions(sessions, now: now);
    expect(results.map((session) => session.id), [
      'past',
      'at-now',
      'future-late',
      'cancelled',
    ]);
    expect(sessions.map((session) => session.id), originalOrder);
    expect(() => results.add(sessions.first), throwsUnsupportedError);
  });
}

StudySession _session(String id, DateTime startsAt, {bool cancelled = false}) {
  return StudySession(
    id: id,
    groupId: 'g',
    title: id,
    description: 'Description',
    createdById: 'creator',
    schedule: StudyGroupMeetingSchedule(
      startsAt: startsAt,
      endsAt: startsAt.add(const Duration(hours: 1)),
    ),
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
    cancelledAt: cancelled ? DateTime.utc(2026, 12, 1) : null,
  );
}
