import 'dart:async';

import '../../study_groups/providers/study_group_provider.dart';
import '../logic/focus_session_transitions.dart';
import '../models/focus_participant.dart';
import '../models/focus_session.dart';
import '../models/focus_session_draft.dart';
import '../models/focus_session_snapshot.dart';
import 'focus_session_provider.dart';

/// In-memory focus session provider for demonstrations and tests. It does not
/// persist data and does not use Firebase or Firestore.
class SampleFocusSessionProvider implements FocusSessionProvider {
  SampleFocusSessionProvider({
    required this.studyGroupProvider,
    DateTime Function()? clock,
    this.membershipCheckInterval = const Duration(seconds: 1),
  }) : _clock = clock ?? DateTime.now {
    if (membershipCheckInterval <= Duration.zero) {
      throw ArgumentError.value(
        membershipCheckInterval,
        'membershipCheckInterval',
        'Must be positive.',
      );
    }
  }

  final StudyGroupProvider studyGroupProvider;
  final DateTime Function() _clock;
  final Duration membershipCheckInterval;
  final Map<String, FocusSession> _sessionsById = {};
  final Map<String, Map<String, FocusParticipant>> _participantsBySession = {};
  final Map<String, StreamController<List<FocusSessionSnapshot>>>
  _groupUpdates = {};
  final Map<String, StreamController<FocusSessionSnapshot>> _sessionUpdates =
      {};
  int _nextSessionNumber = 1;
  bool _disposed = false;

  @override
  Stream<List<FocusSessionSnapshot>> watchSessions(
    String groupId, {
    required String userUid,
  }) => _watch<List<FocusSessionSnapshot>>(
    groupId: groupId,
    userUid: userUid,
    load: () async {
      await _synchronizeGroup(groupId);
      return _groupSnapshot(groupId);
    },
    updates: () => _groupUpdates
        .putIfAbsent(
          groupId,
          () => StreamController<List<FocusSessionSnapshot>>.broadcast(),
        )
        .stream,
    closeIfUnused: () => _closeGroupControllerIfUnused(groupId),
    synchronize: () => _synchronizeGroup(groupId),
  );

  @override
  Stream<FocusSessionSnapshot> watchSession(
    String groupId,
    String sessionId, {
    required String userUid,
  }) => _watch<FocusSessionSnapshot>(
    groupId: groupId,
    userUid: userUid,
    load: () async {
      final session = _requireSession(groupId, sessionId);
      _synchronize(session);
      return _snapshot(session.id);
    },
    updates: () => _sessionUpdates
        .putIfAbsent(
          sessionId,
          () => StreamController<FocusSessionSnapshot>.broadcast(),
        )
        .stream,
    closeIfUnused: () => _closeSessionControllerIfUnused(sessionId),
    synchronize: () async {
      final session = _requireSession(groupId, sessionId);
      _synchronize(session);
    },
  );

  Stream<T> _watch<T>({
    required String groupId,
    required String userUid,
    required Future<T> Function() load,
    required Stream<dynamic> Function() updates,
    required Future<void> Function() closeIfUnused,
    required Future<void> Function() synchronize,
  }) {
    final group = _requiredText(groupId, 'groupId');
    final user = _requiredText(userUid, 'userUid');
    return Stream<T>.multi((controller) {
      var cancelled = false;
      var checks = Future<void>.value();
      StreamSubscription<dynamic>? updateSubscription;
      Timer? membershipTimer;

      Future<void> cleanup() async {
        membershipTimer?.cancel();
        await updateSubscription?.cancel();
        await closeIfUnused();
      }

      Future<void> fail(Object error, StackTrace stack) async {
        if (cancelled) return;
        cancelled = true;
        await cleanup();
        controller.addError(error, stack);
        await controller.close();
      }

      Future<void> check({bool emit = false}) {
        checks = checks.then((_) async {
          if (cancelled) return;
          try {
            await _requireMembership(group, user);
            await synchronize();
            if (emit && !cancelled) {
              final snapshot = await load();
              if (!cancelled) controller.add(snapshot);
            }
          } catch (error, stack) {
            await fail(error, stack);
          }
        });
        return checks;
      }

      controller.onCancel = () {
        cancelled = true;
        return cleanup();
      };

      unawaited(() async {
        try {
          _ensureOpen();
          await _requireMembership(group, user);
          await synchronize();
          if (cancelled) return;
          updateSubscription = updates().listen(
            (_) => unawaited(check(emit: true)),
            onError: (Object error, StackTrace stack) =>
                unawaited(fail(error, stack)),
            onDone: () => unawaited(
              fail(
                StateError('Focus session provider is closed.'),
                StackTrace.current,
              ),
            ),
          );
          membershipTimer = Timer.periodic(
            membershipCheckInterval,
            (_) => unawaited(check()),
          );
          controller.add(await load());
        } catch (error, stack) {
          await fail(error, stack);
        }
      }());
    });
  }

  @override
  Future<FocusSessionSnapshot> createSession(
    FocusSessionDraft draft, {
    required String userUid,
  }) async {
    _ensureOpen();
    final user = _requiredText(userUid, 'userUid');
    final groupId = draft.groupId;
    if (draft.creatorUid != user) {
      throw FocusSessionUnauthorizedException(groupId, user);
    }
    await _requireMembership(groupId, user);
    _ensureOpen();
    final now = _clock().toUtc();
    final session = createWaitingFocusSession(
      id: _newSessionId(),
      draft: draft,
      now: now,
    );
    _sessionsById[session.id] = session;
    _participantsBySession[session.id] = {
      user: FocusParticipant(
        userUid: user,
        joinedAt: now,
        presence: FocusParticipantPresence.online,
        lastSeenAt: now,
      ),
    };
    _publish(session.id);
    return _snapshot(session.id);
  }

  @override
  Future<FocusSessionSnapshot> joinSession(
    String groupId,
    String sessionId, {
    required String userUid,
  }) async {
    final user = _requiredText(userUid, 'userUid');
    final session = await _authorizedSession(groupId, sessionId, user);
    if (session.isTerminal) throw _invalid(session, 'join');
    final now = _clock().toUtc();
    final participants = _participantsBySession[session.id]!;
    final existing = participants[user];
    if (existing != null && existing.isMember) {
      if (existing.presence == FocusParticipantPresence.offline) {
        participants[user] = _copyParticipant(
          existing,
          presence: FocusParticipantPresence.online,
          lastSeenAt: now,
        );
        _publish(session.id);
      }
      return _snapshot(session.id);
    }
    participants[user] = FocusParticipant(
      userUid: user,
      joinedAt: now,
      presence: FocusParticipantPresence.online,
      lastSeenAt: now,
    );
    _publish(session.id);
    return _snapshot(session.id);
  }

  @override
  Future<FocusSessionSnapshot> leaveSession(
    String groupId,
    String sessionId, {
    required String userUid,
  }) async {
    final user = _requiredText(userUid, 'userUid');
    final session = await _authorizedSession(groupId, sessionId, user);
    final participant = _activeParticipant(session.id, user);
    final now = _clock().toUtc();
    _participantsBySession[session.id]![user] = FocusParticipant(
      userUid: user,
      joinedAt: participant.joinedAt,
      leftAt: now,
      presence: FocusParticipantPresence.offline,
      lastSeenAt: now,
    );
    _publish(session.id);
    return _snapshot(session.id);
  }

  @override
  Future<FocusSessionSnapshot> updatePresence(
    String groupId,
    String sessionId, {
    required String userUid,
    required bool online,
  }) async {
    final user = _requiredText(userUid, 'userUid');
    final session = await _authorizedSession(groupId, sessionId, user);
    final participant = _activeParticipant(session.id, user);
    final now = _clock().toUtc();
    _participantsBySession[session.id]![user] = _copyParticipant(
      participant,
      presence: online
          ? FocusParticipantPresence.online
          : FocusParticipantPresence.offline,
      lastSeenAt: now,
    );
    _publish(session.id);
    return _snapshot(session.id);
  }

  @override
  Future<FocusSessionSnapshot> startSession(
    String groupId,
    String sessionId, {
    required String userUid,
    required int expectedVersion,
  }) => _control(
    groupId,
    sessionId,
    userUid,
    expectedVersion,
    (session) => startFocusSession(session, now: _clock()),
    'start',
  );

  @override
  Future<FocusSessionSnapshot> pauseSession(
    String groupId,
    String sessionId, {
    required String userUid,
    required int expectedVersion,
  }) => _control(
    groupId,
    sessionId,
    userUid,
    expectedVersion,
    (session) => pauseFocusSession(session, now: _clock()),
    'pause',
  );

  @override
  Future<FocusSessionSnapshot> resumeSession(
    String groupId,
    String sessionId, {
    required String userUid,
    required int expectedVersion,
  }) => _control(
    groupId,
    sessionId,
    userUid,
    expectedVersion,
    (session) => resumeFocusSession(session, now: _clock()),
    'resume',
  );

  @override
  Future<FocusSessionSnapshot> endSession(
    String groupId,
    String sessionId, {
    required String userUid,
    required int expectedVersion,
  }) => _control(
    groupId,
    sessionId,
    userUid,
    expectedVersion,
    (session) => endFocusSession(session, now: _clock()),
    'end',
  );

  Future<FocusSessionSnapshot> _control(
    String groupId,
    String sessionId,
    String userUid,
    int expectedVersion,
    FocusSession Function(FocusSession session) transition,
    String action,
  ) async {
    final user = _requiredText(userUid, 'userUid');
    final session = await _authorizedSession(groupId, sessionId, user);
    if (session.creatorUid != user) {
      throw FocusSessionCreatorOnlyException(session.id);
    }
    final advanced = _synchronize(session);
    if (advanced.version != expectedVersion) {
      throw FocusSessionStaleVersionException(
        expectedVersion,
        advanced.version,
      );
    }
    try {
      final updated = transition(advanced);
      _sessionsById[session.id] = updated;
      _publish(session.id);
      return _snapshot(session.id);
    } on StateError {
      throw _invalid(advanced, action);
    }
  }

  @override
  Future<FocusSessionSnapshot> synchronizeSession(
    String groupId,
    String sessionId, {
    required String userUid,
  }) async {
    final session = await _authorizedSession(groupId, sessionId, userUid);
    _synchronize(session);
    return _snapshot(session.id);
  }

  Future<FocusSession> _authorizedSession(
    String groupId,
    String sessionId,
    String userUid,
  ) async {
    _ensureOpen();
    final group = _requiredText(groupId, 'groupId');
    final user = _requiredText(userUid, 'userUid');
    await _requireMembership(group, user);
    _ensureOpen();
    final session = _requireSession(group, sessionId);
    return _synchronize(session);
  }

  Future<void> _requireMembership(String groupId, String userUid) async {
    final group = await studyGroupProvider.getGroupById(groupId);
    if (group == null) throw FocusSessionGroupNotFoundException(groupId);
    if (!group.memberIds.contains(userUid)) {
      throw FocusSessionUnauthorizedException(groupId, userUid);
    }
  }

  Future<void> _synchronizeGroup(String groupId) async {
    final sessions = _sessionsById.values
        .where((session) => session.groupId == groupId)
        .toList(growable: false);
    for (final session in sessions) {
      _synchronize(session);
    }
  }

  FocusSession _synchronize(FocusSession session) {
    final updated = advanceFocusSession(session, now: _clock());
    if (!identical(updated, session)) {
      _sessionsById[session.id] = updated;
      _publish(session.id);
    }
    return updated;
  }

  FocusSession _requireSession(String groupId, String sessionId) {
    final normalizedId = _requiredText(sessionId, 'sessionId');
    final session = _sessionsById[normalizedId];
    if (session == null || session.groupId != groupId) {
      throw FocusSessionNotFoundException(normalizedId);
    }
    return session;
  }

  FocusParticipant _activeParticipant(String sessionId, String userUid) {
    final participant = _participantsBySession[sessionId]?[userUid];
    if (participant == null || !participant.isMember) {
      throw FocusSessionNotParticipantException(sessionId, userUid);
    }
    return participant;
  }

  FocusSessionSnapshot _snapshot(String sessionId) => FocusSessionSnapshot(
    session: _sessionsById[sessionId]!,
    participants: _participantsBySession[sessionId]!.values,
  );

  List<FocusSessionSnapshot> _groupSnapshot(String groupId) {
    final sessions =
        _sessionsById.values
            .where((session) => session.groupId == groupId)
            .toList()
          ..sort((a, b) {
            final byCreated = b.createdAt.compareTo(a.createdAt);
            return byCreated != 0 ? byCreated : a.id.compareTo(b.id);
          });
    return List.unmodifiable(sessions.map((session) => _snapshot(session.id)));
  }

  void _publish(String sessionId) {
    final session = _sessionsById[sessionId];
    if (session == null) return;
    final snapshot = _snapshot(sessionId);
    _sessionUpdates[sessionId]?.add(snapshot);
    _groupUpdates[session.groupId]?.add(_groupSnapshot(session.groupId));
  }

  Future<void> _closeGroupControllerIfUnused(String groupId) async {
    final updates = _groupUpdates[groupId];
    if (updates == null || updates.hasListener) return;
    _groupUpdates.remove(groupId);
    await updates.close();
  }

  Future<void> _closeSessionControllerIfUnused(String sessionId) async {
    final updates = _sessionUpdates[sessionId];
    if (updates == null || updates.hasListener) return;
    _sessionUpdates.remove(sessionId);
    await updates.close();
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    final controllers = <StreamController<dynamic>>[
      ..._groupUpdates.values,
      ..._sessionUpdates.values,
    ];
    _groupUpdates.clear();
    _sessionUpdates.clear();
    await Future.wait(controllers.map((controller) => controller.close()));
  }

  void _ensureOpen() {
    if (_disposed) throw StateError('Focus session provider is disposed.');
  }

  FocusSessionInvalidTransitionException _invalid(
    FocusSession session,
    String action,
  ) => FocusSessionInvalidTransitionException(session.id, action);

  String _newSessionId() {
    String id;
    do {
      id = 'sample-focus-session-${_nextSessionNumber++}';
    } while (_sessionsById.containsKey(id));
    return id;
  }

  static FocusParticipant _copyParticipant(
    FocusParticipant participant, {
    required FocusParticipantPresence presence,
    required DateTime lastSeenAt,
  }) => FocusParticipant(
    userUid: participant.userUid,
    joinedAt: participant.joinedAt,
    leftAt: participant.leftAt,
    presence: presence,
    lastSeenAt: lastSeenAt,
  );

  static String _requiredText(String value, String name) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, name, 'Must not be empty.');
    }
    return value.trim();
  }
}
