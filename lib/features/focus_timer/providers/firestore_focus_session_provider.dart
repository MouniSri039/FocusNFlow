import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../study_groups/providers/study_group_provider.dart';
import '../data/focus_session_callable_source.dart';
import '../data/firestore_focus_session_mapper.dart';
import '../data/focus_session_document_source.dart';
import '../models/focus_participant.dart';
import '../models/focus_session.dart';
import '../models/focus_session_draft.dart';
import '../models/focus_session_snapshot.dart';
import 'focus_session_provider.dart';

/// Firestore reader and callable-backed Focus Timer provider.
///
/// It verifies the requested identity with Firebase Auth, then verifies group
/// membership through the canonical [StudyGroupProvider]. Firestore rules
/// independently enforce membership for every read and revoke active reads
/// when membership is removed. All writes go through authenticated callable
/// Functions; this class never writes session or participant documents.
class FirestoreFocusSessionProvider implements FocusSessionProvider {
  FirestoreFocusSessionProvider({
    required this.studyGroupProvider,
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
    this.functions,
    FocusSessionDocumentSource? documentSource,
    FocusSessionCallableSource? callableSource,
    String? Function()? currentUserUid,
    String Function()? sessionIdGenerator,
  }) : _currentUserUid =
           currentUserUid ??
           (() => (auth ?? FirebaseAuth.instance).currentUser?.uid),
       _source =
           documentSource ??
           FirestoreFocusSessionDocumentSource(
             firestore ?? FirebaseFirestore.instance,
           ),
       _providedCallables = callableSource,
       _sessionIdGenerator = sessionIdGenerator ?? _newSessionId;

  final StudyGroupProvider studyGroupProvider;
  final String? Function() _currentUserUid;
  final FocusSessionDocumentSource _source;
  final FocusSessionCallableSource? _providedCallables;
  final FirebaseFunctions? functions;
  late final FocusSessionCallableSource _callables =
      _providedCallables ??
      FirebaseFocusSessionCallableSource(
        functions:
            functions ?? FirebaseFunctions.instanceFor(region: 'us-central1'),
      );
  final String Function() _sessionIdGenerator;

  @override
  Future<FocusSessionSnapshot> createSession(
    FocusSessionDraft draft, {
    required String userUid,
  }) async {
    final group = _requiredText(draft.groupId, 'groupId');
    final user = _requiredText(userUid, 'userUid');
    await _verifyMember(group, user);
    if (draft.creatorUid != user) {
      throw FocusSessionUnauthorizedException(group, user);
    }
    final sessionId = _sessionIdGenerator();
    try {
      await _callables.call('createFocusSession', {
        'groupId': group,
        'sessionId': sessionId,
        'name': draft.name,
        'focusDurationMillis': draft.focusDuration.inMilliseconds,
        'breakDurationMillis': draft.breakDuration.inMilliseconds,
        'repeatCycles': draft.repeatCycles,
      });
      return await _loadSnapshot(group, sessionId);
    } catch (error) {
      throw _mapOperationError(
        error,
        group,
        sessionId,
        user,
        operation: 'create',
      );
    }
  }

  @override
  Future<FocusSessionSnapshot> joinSession(
    String groupId,
    String sessionId, {
    required String userUid,
  }) => _mutateAndLoad(groupId, sessionId, userUid, 'joinFocusSession');

  @override
  Future<FocusSessionSnapshot> leaveSession(
    String groupId,
    String sessionId, {
    required String userUid,
  }) => _mutateAndLoad(groupId, sessionId, userUid, 'leaveFocusSession');

  @override
  Future<FocusSessionSnapshot> updatePresence(
    String groupId,
    String sessionId, {
    required String userUid,
    required bool online,
  }) => _mutateAndLoad(
    groupId,
    sessionId,
    userUid,
    online ? 'heartbeatFocusSession' : 'updateFocusSessionPresence',
  );

  @override
  Future<FocusSessionSnapshot> startSession(
    String groupId,
    String sessionId, {
    required String userUid,
    required int expectedVersion,
  }) => _controlAndLoad(
    groupId,
    sessionId,
    userUid,
    expectedVersion,
    'startFocusSession',
  );

  @override
  Future<FocusSessionSnapshot> pauseSession(
    String groupId,
    String sessionId, {
    required String userUid,
    required int expectedVersion,
  }) => _controlAndLoad(
    groupId,
    sessionId,
    userUid,
    expectedVersion,
    'pauseFocusSession',
  );

  @override
  Future<FocusSessionSnapshot> resumeSession(
    String groupId,
    String sessionId, {
    required String userUid,
    required int expectedVersion,
  }) => _controlAndLoad(
    groupId,
    sessionId,
    userUid,
    expectedVersion,
    'resumeFocusSession',
  );

  @override
  Future<FocusSessionSnapshot> endSession(
    String groupId,
    String sessionId, {
    required String userUid,
    required int expectedVersion,
  }) => _controlAndLoad(
    groupId,
    sessionId,
    userUid,
    expectedVersion,
    'endFocusSession',
  );

  @override
  Future<FocusSessionSnapshot> synchronizeSession(
    String groupId,
    String sessionId, {
    required String userUid,
  }) => _mutateAndLoad(groupId, sessionId, userUid, 'synchronizeFocusSession');

  Future<FocusSessionSnapshot> _mutateAndLoad(
    String groupId,
    String sessionId,
    String userUid,
    String callableName,
  ) async {
    final group = _requiredText(groupId, 'groupId');
    final session = _requiredText(sessionId, 'sessionId');
    final user = _requiredText(userUid, 'userUid');
    await _verifyMember(group, user);
    try {
      await _callables.call(callableName, {
        'groupId': group,
        'sessionId': session,
      });
      return await _loadSnapshot(group, session);
    } catch (error) {
      throw _mapOperationError(
        error,
        group,
        session,
        user,
        operation: callableName,
      );
    }
  }

  Future<FocusSessionSnapshot> _controlAndLoad(
    String groupId,
    String sessionId,
    String userUid,
    int expectedVersion,
    String callableName,
  ) async {
    final group = _requiredText(groupId, 'groupId');
    final session = _requiredText(sessionId, 'sessionId');
    final user = _requiredText(userUid, 'userUid');
    await _verifyMember(group, user);
    try {
      await _callables.call(callableName, {
        'groupId': group,
        'sessionId': session,
        'expectedVersion': expectedVersion,
      });
      return await _loadSnapshot(group, session);
    } catch (error) {
      throw _mapOperationError(
        error,
        group,
        session,
        user,
        operation: callableName,
      );
    }
  }

  Future<FocusSessionSnapshot> _loadSnapshot(
    String groupId,
    String sessionId,
  ) async {
    try {
      final document = await _source.getSession(groupId, sessionId);
      if (document == null) throw FocusSessionNotFoundException(sessionId);
      final session = FirestoreFocusSessionMapper.fromSessionDocument(
        id: document.id,
        groupId: groupId,
        data: document.data,
      );
      final participants =
          (await _source.getParticipants(groupId, sessionId))
              .map(
                (participant) =>
                    FirestoreFocusSessionMapper.fromParticipantDocument(
                      documentId: participant.id,
                      data: participant.data,
                    ),
              )
              .toList()
            ..sort((left, right) {
              final byJoined = left.joinedAt.compareTo(right.joinedAt);
              return byJoined != 0
                  ? byJoined
                  : left.userUid.compareTo(right.userUid);
            });
      return FirestoreFocusSessionMapper.snapshot(
        session: session,
        participants: participants,
      );
    } on FirebaseException catch (error) {
      throw _mapReadError(error, groupId, _currentUserUid() ?? '');
    }
  }

  @override
  Stream<List<FocusSessionSnapshot>> watchSessions(
    String groupId, {
    required String userUid,
  }) {
    final group = _requiredText(groupId, 'groupId');
    final user = _requiredText(userUid, 'userUid');
    return Stream<List<FocusSessionSnapshot>>.multi((controller) {
      var cancelled = false;
      var ended = false;
      var sessionsReady = false;
      final sessions = <String, FocusSession>{};
      final participants = <String, List<FocusParticipant>>{};
      final loadedParticipants = <String>{};
      final participantSubscriptions =
          <String, StreamSubscription<List<FocusSessionDocument>>>{};
      StreamSubscription<List<FocusSessionDocument>>? sessionsSubscription;

      Future<void> cleanup() async {
        await sessionsSubscription?.cancel();
        await Future.wait(
          participantSubscriptions.values.map(
            (subscription) => subscription.cancel(),
          ),
        );
        participantSubscriptions.clear();
      }

      Future<void> fail(Object error, StackTrace stack) async {
        if (cancelled || ended) return;
        ended = true;
        await cleanup();
        if (cancelled) return;
        controller.addError(_mapReadError(error, group, user), stack);
        await controller.close();
      }

      void emitIfReady() {
        if (cancelled || ended || !sessionsReady) return;
        if (!sessions.keys.every(loadedParticipants.contains)) return;
        final ordered = sessions.values.toList()
          ..sort((left, right) {
            final byCreated = right.createdAt.compareTo(left.createdAt);
            return byCreated != 0 ? byCreated : left.id.compareTo(right.id);
          });
        controller.add(
          List.unmodifiable(
            ordered.map(
              (session) => FirestoreFocusSessionMapper.snapshot(
                session: session,
                participants: participants[session.id] ?? const [],
              ),
            ),
          ),
        );
      }

      Future<void> onSessions(List<FocusSessionDocument> documents) async {
        if (cancelled || ended) return;
        try {
          final mapped = <String, FocusSession>{};
          for (final document in documents) {
            mapped[document.id] =
                FirestoreFocusSessionMapper.fromSessionDocument(
                  id: document.id,
                  groupId: group,
                  data: document.data,
                );
          }

          final removedIds = participantSubscriptions.keys
              .where((id) => !mapped.containsKey(id))
              .toList(growable: false);
          for (final id in removedIds) {
            final subscription = participantSubscriptions.remove(id);
            if (subscription != null) unawaited(subscription.cancel());
            participants.remove(id);
            loadedParticipants.remove(id);
          }

          sessions
            ..clear()
            ..addAll(mapped);
          sessionsReady = true;

          for (final id in mapped.keys) {
            if (participantSubscriptions.containsKey(id)) continue;
            participantSubscriptions[id] = _source
                .watchParticipants(group, id)
                .listen(
                  (documents) {
                    if (cancelled || ended) return;
                    try {
                      final mappedParticipants =
                          documents
                              .map(
                                (document) =>
                                    FirestoreFocusSessionMapper.fromParticipantDocument(
                                      documentId: document.id,
                                      data: document.data,
                                    ),
                              )
                              .toList()
                            ..sort((left, right) {
                              final byJoined = left.joinedAt.compareTo(
                                right.joinedAt,
                              );
                              return byJoined != 0
                                  ? byJoined
                                  : left.userUid.compareTo(right.userUid);
                            });
                      participants[id] = List.unmodifiable(mappedParticipants);
                      loadedParticipants.add(id);
                      emitIfReady();
                    } catch (error, stack) {
                      unawaited(fail(error, stack));
                    }
                  },
                  onError: (Object error, StackTrace stack) =>
                      unawaited(fail(error, stack)),
                  onDone: () => unawaited(
                    fail(
                      StateError('Focus session participant stream closed.'),
                      StackTrace.current,
                    ),
                  ),
                );
          }
          emitIfReady();
        } catch (error, stack) {
          await fail(error, stack);
        }
      }

      controller.onCancel = () {
        cancelled = true;
        return cleanup();
      };

      unawaited(() async {
        try {
          await _verifyMember(group, user);
          if (cancelled) return;
          sessionsSubscription = _source
              .watchSessions(group)
              .listen(
                (documents) => unawaited(onSessions(documents)),
                onError: (Object error, StackTrace stack) =>
                    unawaited(fail(error, stack)),
                onDone: () => unawaited(
                  fail(
                    StateError('Focus session stream closed.'),
                    StackTrace.current,
                  ),
                ),
              );
        } catch (error, stack) {
          await fail(error, stack);
        }
      }());
    });
  }

  @override
  Stream<FocusSessionSnapshot> watchSession(
    String groupId,
    String sessionId, {
    required String userUid,
  }) {
    final group = _requiredText(groupId, 'groupId');
    final session = _requiredText(sessionId, 'sessionId');
    final user = _requiredText(userUid, 'userUid');
    return Stream<FocusSessionSnapshot>.multi((controller) {
      var cancelled = false;
      var ended = false;
      FocusSession? mappedSession;
      List<FocusParticipant>? mappedParticipants;
      StreamSubscription<FocusSessionDocument?>? sessionSubscription;
      StreamSubscription<List<FocusSessionDocument>>? participantSubscription;

      Future<void> cleanup() async {
        await sessionSubscription?.cancel();
        await participantSubscription?.cancel();
      }

      Future<void> fail(Object error, StackTrace stack) async {
        if (cancelled || ended) return;
        ended = true;
        await cleanup();
        if (cancelled) return;
        controller.addError(_mapReadError(error, group, user), stack);
        await controller.close();
      }

      void emitIfReady() {
        if (cancelled ||
            ended ||
            mappedSession == null ||
            mappedParticipants == null) {
          return;
        }
        controller.add(
          FirestoreFocusSessionMapper.snapshot(
            session: mappedSession!,
            participants: mappedParticipants!,
          ),
        );
      }

      controller.onCancel = () {
        cancelled = true;
        return cleanup();
      };

      unawaited(() async {
        try {
          await _verifyMember(group, user);
          if (cancelled) return;
          sessionSubscription = _source
              .watchSession(group, session)
              .listen(
                (document) {
                  if (cancelled || ended) return;
                  if (document == null) {
                    unawaited(
                      fail(
                        FocusSessionNotFoundException(session),
                        StackTrace.current,
                      ),
                    );
                    return;
                  }
                  try {
                    mappedSession =
                        FirestoreFocusSessionMapper.fromSessionDocument(
                          id: document.id,
                          groupId: group,
                          data: document.data,
                        );
                    emitIfReady();
                  } catch (error, stack) {
                    unawaited(fail(error, stack));
                  }
                },
                onError: (Object error, StackTrace stack) =>
                    unawaited(fail(error, stack)),
                onDone: () => unawaited(
                  fail(
                    FocusSessionNotFoundException(session),
                    StackTrace.current,
                  ),
                ),
              );
          participantSubscription = _source
              .watchParticipants(group, session)
              .listen(
                (documents) {
                  if (cancelled || ended) return;
                  try {
                    final mapped =
                        documents
                            .map(
                              (document) =>
                                  FirestoreFocusSessionMapper.fromParticipantDocument(
                                    documentId: document.id,
                                    data: document.data,
                                  ),
                            )
                            .toList()
                          ..sort((left, right) {
                            final byJoined = left.joinedAt.compareTo(
                              right.joinedAt,
                            );
                            return byJoined != 0
                                ? byJoined
                                : left.userUid.compareTo(right.userUid);
                          });
                    mappedParticipants = List.unmodifiable(mapped);
                    emitIfReady();
                  } catch (error, stack) {
                    unawaited(fail(error, stack));
                  }
                },
                onError: (Object error, StackTrace stack) =>
                    unawaited(fail(error, stack)),
                onDone: () => unawaited(
                  fail(
                    StateError('Focus session participant stream closed.'),
                    StackTrace.current,
                  ),
                ),
              );
        } catch (error, stack) {
          await fail(error, stack);
        }
      }());
    });
  }

  Future<void> _verifyMember(String groupId, String userUid) async {
    final authenticatedUid = _currentUserUid()?.trim();
    if (authenticatedUid == null || authenticatedUid.isEmpty) {
      throw const FocusSessionAuthenticationException();
    }
    if (authenticatedUid != userUid) {
      throw FocusSessionUnauthorizedException(groupId, userUid);
    }

    try {
      final group = await studyGroupProvider.getGroupById(groupId);
      if (group == null) throw FocusSessionGroupNotFoundException(groupId);
      if (!group.memberIds.contains(authenticatedUid)) {
        throw FocusSessionUnauthorizedException(groupId, authenticatedUid);
      }
    } on StudyGroupAuthenticationException {
      throw const FocusSessionAuthenticationException();
    } on StudyGroupNotFoundException {
      throw FocusSessionGroupNotFoundException(groupId);
    } on StudyGroupNotMemberException {
      throw FocusSessionUnauthorizedException(groupId, authenticatedUid);
    }
  }

  static Object _mapReadError(Object error, String groupId, String userUid) {
    if (error is FirebaseException &&
        (error.code == 'permission-denied' ||
            error.code == 'unauthenticated')) {
      return FocusSessionUnauthorizedException(groupId, userUid);
    }
    if (error is FirebaseException &&
        ['unavailable', 'deadline-exceeded'].contains(error.code)) {
      return const FocusSessionOfflineException();
    }
    return error;
  }

  static Object _mapOperationError(
    Object error,
    String groupId,
    String sessionId,
    String userUid, {
    required String operation,
  }) {
    if (error is FirebaseFunctionsException) {
      final details = error.details is Map ? error.details as Map : const {};
      final reason = details['reason'];
      switch (error.code) {
        case 'unauthenticated':
          return const FocusSessionAuthenticationException();
        case 'permission-denied':
          if (reason == 'creator-only') {
            return FocusSessionCreatorOnlyException(sessionId);
          }
          return FocusSessionUnauthorizedException(groupId, userUid);
        case 'not-found':
          return operation == 'create'
              ? FocusSessionGroupNotFoundException(groupId)
              : FocusSessionNotFoundException(sessionId);
        case 'resource-exhausted':
          return FocusSessionFullException(sessionId);
        case 'aborted':
          final expected = details['expectedVersion'];
          final actual = details['actualVersion'];
          if (expected is int && actual is int) {
            return FocusSessionStaleVersionException(expected, actual);
          }
          return FocusSessionOperationException(
            error.message ?? 'The session changed.',
          );
        case 'failed-precondition':
          if (reason == 'not-a-session-participant') {
            return FocusSessionNotParticipantException(sessionId, userUid);
          }
          if (reason == 'session-not-joinable') {
            return FocusSessionInvalidTransitionException(sessionId, 'join');
          }
          if (reason == 'invalid-transition') {
            return FocusSessionInvalidTransitionException(sessionId, operation);
          }
          return FocusSessionOperationException(
            error.message ?? 'The operation is unavailable.',
          );
      }
      if ([
        'unavailable',
        'deadline-exceeded',
        'internal',
      ].contains(error.code)) {
        return const FocusSessionOfflineException();
      }
      return FocusSessionOperationException(
        error.message ?? 'Focus session operation failed.',
      );
    }
    if (error is FirebaseException) {
      return _mapReadError(error, groupId, userUid);
    }
    return error;
  }

  static String _newSessionId() {
    const characters =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
    final random = Random.secure();
    return List.generate(
      20,
      (_) => characters[random.nextInt(characters.length)],
    ).join();
  }

  static String _requiredText(String value, String field) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, field, 'Must not be blank.');
    }
    return value.trim();
  }
}
