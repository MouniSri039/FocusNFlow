import '../models/focus_session_draft.dart';
import '../models/focus_session_snapshot.dart';

/// Read-only session access. Firestore reads can be implemented separately
/// from callable-backed session mutations without placeholder write methods.
abstract interface class FocusSessionReader {
  Stream<List<FocusSessionSnapshot>> watchSessions(
    String groupId, {
    required String userUid,
  });

  Stream<FocusSessionSnapshot> watchSession(
    String groupId,
    String sessionId, {
    required String userUid,
  });
}

/// Accesses shared focus sessions. Implementations must authorize every call
/// against current Study Group membership and creator/participant identity.
abstract interface class FocusSessionProvider implements FocusSessionReader {
  Future<FocusSessionSnapshot> createSession(
    FocusSessionDraft draft, {
    required String userUid,
  });

  Future<FocusSessionSnapshot> joinSession(
    String groupId,
    String sessionId, {
    required String userUid,
  });

  Future<FocusSessionSnapshot> leaveSession(
    String groupId,
    String sessionId, {
    required String userUid,
  });

  Future<FocusSessionSnapshot> updatePresence(
    String groupId,
    String sessionId, {
    required String userUid,
    required bool online,
  });

  Future<FocusSessionSnapshot> startSession(
    String groupId,
    String sessionId, {
    required String userUid,
    required int expectedVersion,
  });

  Future<FocusSessionSnapshot> pauseSession(
    String groupId,
    String sessionId, {
    required String userUid,
    required int expectedVersion,
  });

  Future<FocusSessionSnapshot> resumeSession(
    String groupId,
    String sessionId, {
    required String userUid,
    required int expectedVersion,
  });

  Future<FocusSessionSnapshot> endSession(
    String groupId,
    String sessionId, {
    required String userUid,
    required int expectedVersion,
  });

  /// Applies timer transitions whose anchored deadlines have passed. It is
  /// callable by any current member; it cannot choose a phase or alter time.
  Future<FocusSessionSnapshot> synchronizeSession(
    String groupId,
    String sessionId, {
    required String userUid,
  });
}

class FocusSessionAuthenticationException implements Exception {
  const FocusSessionAuthenticationException();

  @override
  String toString() => 'Sign in to access group focus sessions.';
}

class FocusSessionGroupNotFoundException implements Exception {
  const FocusSessionGroupNotFoundException(this.groupId);
  final String groupId;
  @override
  String toString() => 'Study group "$groupId" was not found.';
}

class FocusSessionUnauthorizedException implements Exception {
  const FocusSessionUnauthorizedException(this.groupId, this.userUid);
  final String groupId;
  final String userUid;
  @override
  String toString() =>
      'User "$userUid" cannot access focus sessions for "$groupId".';
}

class FocusSessionNotFoundException implements Exception {
  const FocusSessionNotFoundException(this.sessionId);
  final String sessionId;
  @override
  String toString() => 'Focus session "$sessionId" was not found.';
}

class FocusSessionFullException implements Exception {
  const FocusSessionFullException(this.sessionId);
  final String sessionId;
  @override
  String toString() => 'Focus session "$sessionId" has reached capacity.';
}

class FocusSessionOfflineException implements Exception {
  const FocusSessionOfflineException();
  @override
  String toString() => 'Focus session service is temporarily unavailable.';
}

class FocusSessionOperationException implements Exception {
  const FocusSessionOperationException(this.message);
  final String message;
  @override
  String toString() => message;
}

class FocusSessionCreatorOnlyException implements Exception {
  const FocusSessionCreatorOnlyException(this.sessionId);
  final String sessionId;
  @override
  String toString() =>
      'Only the creator may control focus session "$sessionId".';
}

class FocusSessionNotParticipantException implements Exception {
  const FocusSessionNotParticipantException(this.sessionId, this.userUid);
  final String sessionId;
  final String userUid;
  @override
  String toString() =>
      'User "$userUid" is not an active participant in "$sessionId".';
}

class FocusSessionInvalidTransitionException implements Exception {
  const FocusSessionInvalidTransitionException(this.sessionId, this.action);
  final String sessionId;
  final String action;
  @override
  String toString() =>
      'Cannot $action focus session "$sessionId" in its current state.';
}

class FocusSessionStaleVersionException implements Exception {
  const FocusSessionStaleVersionException(this.expected, this.actual);
  final int expected;
  final int actual;
  @override
  String toString() =>
      'Focus session changed (expected v$expected, found v$actual).';
}
