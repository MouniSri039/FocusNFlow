import '../models/study_session.dart';

enum StudySessionPeriod { upcoming, past, cancelled, all }

class StudySessionFilters {
  const StudySessionFilters({this.period = StudySessionPeriod.all});
  final StudySessionPeriod period;
}

/// Filters and sorts a copy; all periods use ascending start-time order.
List<StudySession> filterStudySessions(
  Iterable<StudySession> sessions, {
  StudySessionFilters filters = const StudySessionFilters(),
  DateTime? now,
}) {
  final currentTime = (now ?? DateTime.now()).toUtc();
  final result = sessions.where((session) {
    switch (filters.period) {
      case StudySessionPeriod.upcoming:
        return !session.isCancelled &&
            !session.schedule.startsAt.isBefore(currentTime);
      case StudySessionPeriod.past:
        return !session.isCancelled &&
            session.schedule.startsAt.isBefore(currentTime);
      case StudySessionPeriod.cancelled:
        return session.isCancelled;
      case StudySessionPeriod.all:
        return true;
    }
  }).toList();
  result.sort((a, b) {
    final byStart = a.schedule.startsAt.compareTo(b.schedule.startsAt);
    return byStart != 0 ? byStart : a.id.compareTo(b.id);
  });
  return List.unmodifiable(result);
}
