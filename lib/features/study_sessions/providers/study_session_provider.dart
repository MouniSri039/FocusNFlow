import '../models/study_session.dart';
import '../models/study_session_draft.dart';

/// Reads and changes group-owned study sessions independently of storage.
abstract interface class StudySessionProvider {
  Stream<List<StudySession>> watchSessions(
    String groupId, {
    required String userId,
  });

  Future<StudySession?> getSessionById(
    String groupId,
    String sessionId, {
    required String userId,
  });

  Future<StudySession> createSession(
    String groupId,
    StudySessionDraft draft, {
    required String userId,
  });

  Future<StudySession> updateSession(
    String groupId,
    String sessionId,
    StudySessionDraft draft, {
    required String userId,
  });

  Future<StudySession> cancelSession(
    String groupId,
    String sessionId, {
    required String userId,
  });
}

class StudySessionGroupNotFoundException implements Exception {
  const StudySessionGroupNotFoundException(this.groupId);
  final String groupId;
  @override
  String toString() => 'Study group "$groupId" was not found.';
}

class StudySessionUnauthorizedException implements Exception {
  const StudySessionUnauthorizedException(this.groupId, this.userId);
  final String groupId;
  final String userId;
  @override
  String toString() => 'User "$userId" cannot access sessions for "$groupId".';
}

class StudySessionNotFoundException implements Exception {
  const StudySessionNotFoundException(this.sessionId);
  final String sessionId;
  @override
  String toString() => 'Study session "$sessionId" was not found.';
}

class StudySessionCreatorOnlyException implements Exception {
  const StudySessionCreatorOnlyException(this.sessionId);
  final String sessionId;
  @override
  String toString() => 'Only the session creator may change "$sessionId".';
}

class StudySessionPastException implements Exception {
  const StudySessionPastException(this.sessionId);
  final String sessionId;
  @override
  String toString() => 'Past study session "$sessionId" cannot be edited.';
}

class StudySessionCancelledException implements Exception {
  const StudySessionCancelledException(this.sessionId);
  final String sessionId;
  @override
  String toString() => 'Study session "$sessionId" has been cancelled.';
}

class StudySessionAlreadyCancelledException implements Exception {
  const StudySessionAlreadyCancelledException(this.sessionId);
  final String sessionId;
  @override
  String toString() => 'Study session "$sessionId" is already cancelled.';
}
