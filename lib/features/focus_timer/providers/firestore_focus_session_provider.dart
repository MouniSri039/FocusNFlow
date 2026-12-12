import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../study_groups/providers/study_group_provider.dart';
import '../data/firestore_focus_session_mapper.dart';
import '../data/focus_session_document_source.dart';
import '../models/focus_participant.dart';
import '../models/focus_session.dart';
import '../models/focus_session_snapshot.dart';
import 'focus_session_provider.dart';

/// Read-only Firestore implementation for group-scoped Focus Timer sessions.
///
/// It verifies the requested identity with Firebase Auth, then verifies group
/// membership through the canonical [StudyGroupProvider]. Firestore rules
/// independently enforce membership for every read and revoke active reads
/// when membership is removed. Session and participant mutations are not
/// implemented here; they will use trusted callable operations.
class FirestoreFocusSessionProvider implements FocusSessionReader {
  FirestoreFocusSessionProvider({
    required this.studyGroupProvider,
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
    FocusSessionDocumentSource? documentSource,
    String? Function()? currentUserUid,
  }) : _currentUserUid =
           currentUserUid ??
           (() => (auth ?? FirebaseAuth.instance).currentUser?.uid),
       _source =
           documentSource ??
           FirestoreFocusSessionDocumentSource(
             firestore ?? FirebaseFirestore.instance,
           );

  final StudyGroupProvider studyGroupProvider;
  final String? Function() _currentUserUid;
  final FocusSessionDocumentSource _source;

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
    return error;
  }

  static String _requiredText(String value, String field) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, field, 'Must not be blank.');
    }
    return value.trim();
  }
}
