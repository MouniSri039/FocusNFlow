import 'dart:async';

import '../../study_groups/models/study_group_location.dart';
import '../../study_groups/models/study_group_meeting_schedule.dart';
import '../../study_groups/providers/study_group_provider.dart';
import '../models/study_session.dart';
import '../models/study_session_draft.dart';
import 'study_session_provider.dart';

/// In-memory demonstration sessions. Data is nonpersistent and is not stored
/// in Firebase or Firestore.
class SampleStudySessionProvider implements StudySessionProvider {
  SampleStudySessionProvider({
    required this.studyGroupProvider,
    Iterable<StudySession>? initialSessions,
    DateTime Function()? clock,
    this.membershipCheckInterval = const Duration(seconds: 1),
  }) : _clock = clock ?? DateTime.now {
    if (membershipCheckInterval <= Duration.zero) {
      throw ArgumentError.value(
        membershipCheckInterval,
        'membershipCheckInterval',
        'Must be greater than zero.',
      );
    }
    for (final session in initialSessions ?? _sampleSessions) {
      if (_sessionsById.containsKey(session.id)) {
        throw ArgumentError.value(
          session.id,
          'initialSessions',
          'Session IDs must be unique.',
        );
      }
      _sessionsById[session.id] = session;
      _sessionsByGroupId.putIfAbsent(session.groupId, () => []).add(session);
    }
  }

  final StudyGroupProvider studyGroupProvider;
  final DateTime Function() _clock;
  final Duration membershipCheckInterval;
  final Map<String, StudySession> _sessionsById = {};
  final Map<String, List<StudySession>> _sessionsByGroupId = {};
  final Map<String, StreamController<List<StudySession>>> _updatesByGroup = {};
  int _nextSessionNumber = 1;

  static final List<StudySession> _sampleSessions = List.unmodifiable([
    StudySession(
      id: 'sample-session-dsa-upcoming',
      groupId: 'sample-data-structures',
      title: 'Graph Algorithms Workshop',
      description: 'Work through BFS, DFS, and shortest path exercises.',
      createdById: 'sample-dsa-creator',
      schedule: StudyGroupMeetingSchedule(
        startsAt: DateTime.utc(2027, 1, 12, 19),
        endsAt: DateTime.utc(2027, 1, 12, 20, 30),
      ),
      location: StudyGroupLocation(label: 'Engineering Library, Room 204'),
      createdAt: DateTime.utc(2026, 12, 1),
      updatedAt: DateTime.utc(2026, 12, 1),
    ),
    StudySession(
      id: 'sample-session-dsa-past',
      groupId: 'sample-data-structures',
      title: 'Trees and Traversals Review',
      description: 'Review binary trees and compare traversal strategies.',
      createdById: 'sample-dsa-creator',
      schedule: StudyGroupMeetingSchedule(
        startsAt: DateTime.utc(2026, 12, 4, 18),
        endsAt: DateTime.utc(2026, 12, 4, 19),
      ),
      createdAt: DateTime.utc(2026, 11, 25),
      updatedAt: DateTime.utc(2026, 11, 25),
    ),
    StudySession(
      id: 'sample-session-web-cancelled',
      groupId: 'sample-web-development',
      title: 'Responsive Layout Lab',
      description: 'Practice responsive page layout techniques.',
      createdById: 'sample-web-creator',
      schedule: StudyGroupMeetingSchedule(
        startsAt: DateTime.utc(2027, 1, 14, 17),
        endsAt: DateTime.utc(2027, 1, 14, 18),
      ),
      createdAt: DateTime.utc(2026, 12, 2),
      updatedAt: DateTime.utc(2026, 12, 3),
      cancelledAt: DateTime.utc(2026, 12, 3),
    ),
  ]);

  @override
  Stream<List<StudySession>> watchSessions(
    String groupId, {
    required String userId,
  }) {
    final normalizedGroupId = _requiredText(groupId, 'groupId');
    final normalizedUserId = _requiredText(userId, 'userId');
    return Stream<List<StudySession>>.multi((controller) {
      var cancelled = false;
      var checks = Future<void>.value();
      StreamSubscription<List<StudySession>>? updatesSubscription;
      StreamController<List<StudySession>>? updatesController;
      Timer? membershipTimer;

      Future<void> cleanup() async {
        membershipTimer?.cancel();
        await updatesSubscription?.cancel();
        final updates = updatesController;
        if (updates != null &&
            !updates.hasListener &&
            identical(_updatesByGroup[normalizedGroupId], updates)) {
          _updatesByGroup.remove(normalizedGroupId);
          await updates.close();
        }
      }

      Future<void> closeWithError(Object error, StackTrace stackTrace) async {
        if (cancelled) return;
        cancelled = true;
        await cleanup();
        controller.addError(error, stackTrace);
        await controller.close();
      }

      void queueMembershipCheck({required bool emitSnapshot}) {
        checks = checks.then((_) async {
          if (cancelled) return;
          try {
            await _requireMembership(normalizedGroupId, normalizedUserId);
            if (emitSnapshot && !cancelled) {
              controller.add(_snapshot(normalizedGroupId));
            }
          } catch (error, stackTrace) {
            await closeWithError(error, stackTrace);
          }
        });
      }

      controller.onCancel = () {
        cancelled = true;
        return cleanup();
      };

      unawaited(() async {
        try {
          await _requireMembership(normalizedGroupId, normalizedUserId);
          if (cancelled) return;
          final updates = _updatesByGroup.putIfAbsent(
            normalizedGroupId,
            () => StreamController<List<StudySession>>.broadcast(),
          );
          updatesController = updates;
          updatesSubscription = updates.stream.listen(
            (_) => queueMembershipCheck(emitSnapshot: true),
            onError: (Object error, StackTrace stackTrace) {
              unawaited(closeWithError(error, stackTrace));
            },
          );
          membershipTimer = Timer.periodic(
            membershipCheckInterval,
            (_) => queueMembershipCheck(emitSnapshot: false),
          );
          controller.add(_snapshot(normalizedGroupId));
        } catch (error, stackTrace) {
          await closeWithError(error, stackTrace);
        }
      }());
    });
  }

  @override
  Future<StudySession?> getSessionById(
    String groupId,
    String sessionId, {
    required String userId,
  }) async {
    final normalizedGroupId = _requiredText(groupId, 'groupId');
    final normalizedSessionId = _requiredText(sessionId, 'sessionId');
    await _requireMembership(normalizedGroupId, userId);
    final session = _sessionsById[normalizedSessionId];
    return session?.groupId == normalizedGroupId ? session : null;
  }

  @override
  Future<StudySession> createSession(
    String groupId,
    StudySessionDraft draft, {
    required String userId,
  }) async {
    final normalizedGroupId = _requiredText(groupId, 'groupId');
    final normalizedUserId = _requiredText(userId, 'userId');
    await _requireMembership(normalizedGroupId, normalizedUserId);
    final now = _clock().toUtc();
    draft.validateForCreation(now: now);
    final session = StudySession(
      id: _newSessionId(),
      groupId: normalizedGroupId,
      title: draft.title,
      description: draft.description,
      createdById: normalizedUserId,
      schedule: draft.schedule,
      location: draft.location == null
          ? null
          : StudyGroupLocation(label: draft.location!),
      createdAt: now,
      updatedAt: now,
    );
    _sessionsById[session.id] = session;
    _sessionsByGroupId.putIfAbsent(normalizedGroupId, () => []).add(session);
    _publish(normalizedGroupId);
    return session;
  }

  @override
  Future<StudySession> updateSession(
    String groupId,
    String sessionId,
    StudySessionDraft draft, {
    required String userId,
  }) async {
    final group = _requiredText(groupId, 'groupId');
    final sessionKey = _requiredText(sessionId, 'sessionId');
    final user = _requiredText(userId, 'userId');
    await _requireMembership(group, user);
    final existing = _requireSession(group, sessionKey);
    _requireCreator(existing, user);
    _requireEditable(existing);
    final now = _clock().toUtc();
    draft.validateForCreation(now: now);
    final updated = StudySession(
      id: existing.id,
      groupId: existing.groupId,
      title: draft.title,
      description: draft.description,
      createdById: existing.createdById,
      schedule: draft.schedule,
      location: draft.location == null
          ? null
          : StudyGroupLocation(label: draft.location!),
      createdAt: existing.createdAt,
      updatedAt: now,
    );
    _replace(updated);
    _publish(group);
    return updated;
  }

  @override
  Future<StudySession> cancelSession(
    String groupId,
    String sessionId, {
    required String userId,
  }) async {
    final group = _requiredText(groupId, 'groupId');
    final sessionKey = _requiredText(sessionId, 'sessionId');
    final user = _requiredText(userId, 'userId');
    await _requireMembership(group, user);
    final existing = _requireSession(group, sessionKey);
    _requireCreator(existing, user);
    if (existing.isCancelled) {
      throw StudySessionAlreadyCancelledException(existing.id);
    }
    final now = _clock().toUtc();
    if (existing.schedule.startsAt.isBefore(now)) {
      throw StudySessionPastException(existing.id);
    }
    final cancelled = StudySession(
      id: existing.id,
      groupId: existing.groupId,
      title: existing.title,
      description: existing.description,
      createdById: existing.createdById,
      schedule: existing.schedule,
      location: existing.location,
      createdAt: existing.createdAt,
      updatedAt: now,
      cancelledAt: now,
    );
    _replace(cancelled);
    _publish(group);
    return cancelled;
  }

  Future<void> _requireMembership(String groupId, String userId) async {
    final group = await studyGroupProvider.getGroupById(groupId);
    if (group == null) throw StudySessionGroupNotFoundException(groupId);
    if (!group.memberIds.contains(_requiredText(userId, 'userId'))) {
      throw StudySessionUnauthorizedException(groupId, userId);
    }
  }

  StudySession _requireSession(String groupId, String sessionId) {
    final session = _sessionsById[sessionId];
    if (session == null || session.groupId != groupId) {
      throw StudySessionNotFoundException(sessionId);
    }
    return session;
  }

  void _requireCreator(StudySession session, String userId) {
    if (session.createdById != userId) {
      throw StudySessionCreatorOnlyException(session.id);
    }
  }

  void _requireEditable(StudySession session) {
    if (session.isCancelled) {
      throw StudySessionCancelledException(session.id);
    }
    if (session.schedule.startsAt.isBefore(_clock().toUtc())) {
      throw StudySessionPastException(session.id);
    }
  }

  void _replace(StudySession session) {
    _sessionsById[session.id] = session;
    final sessions = _sessionsByGroupId[session.groupId]!;
    sessions[sessions.indexWhere((item) => item.id == session.id)] = session;
  }

  void _publish(String groupId) {
    _updatesByGroup[groupId]?.add(_snapshot(groupId));
  }

  List<StudySession> _snapshot(String groupId) {
    final result = List<StudySession>.of(_sessionsByGroupId[groupId] ?? [])
      ..sort(_compareSessions);
    return List.unmodifiable(result);
  }

  static int _compareSessions(StudySession first, StudySession second) {
    final byTime = first.schedule.startsAt.compareTo(second.schedule.startsAt);
    return byTime != 0 ? byTime : first.id.compareTo(second.id);
  }

  String _newSessionId() {
    while (_sessionsById.containsKey('sample-session-$_nextSessionNumber')) {
      _nextSessionNumber++;
    }
    return 'sample-session-${_nextSessionNumber++}';
  }

  static String _requiredText(String value, String name) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, name, 'Must not be empty.');
    }
    return value.trim();
  }
}
