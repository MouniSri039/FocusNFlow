import 'dart:async';

import 'package:focus_n_flow/features/study_groups/models/study_group.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group_meeting_schedule.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group_location.dart';
import 'package:focus_n_flow/features/study_sessions/models/study_session.dart';
import 'package:focus_n_flow/features/study_sessions/models/study_session_draft.dart';
import 'package:focus_n_flow/features/study_sessions/providers/study_session_provider.dart';

StudyGroup testStudyGroup({
  Iterable<String> memberIds = const ['creator-1', 'member-1'],
}) => StudyGroup(
  id: 'group-1',
  name: 'Algorithms Study Circle',
  description: 'Review algorithms together.',
  subject: 'Data Structures and Algorithms',
  creatorId: 'creator-1',
  memberIds: memberIds,
  maxMembers: 6,
  createdAt: DateTime.utc(2026, 1, 1),
);

StudySession testStudySession({
  String id = 'session-1',
  String groupId = 'group-1',
  String title = 'Graph Algorithms Workshop',
  String description = 'Practice graph algorithms together.',
  String createdById = 'creator-1',
  DateTime? startsAt,
  DateTime? cancelledAt,
  StudyGroupLocation? location,
}) {
  final start = startsAt ?? _localDateAt(2, 14);
  return StudySession(
    id: id,
    groupId: groupId,
    title: title,
    description: description,
    createdById: createdById,
    schedule: StudyGroupMeetingSchedule(
      startsAt: start,
      endsAt: start.add(const Duration(hours: 1)),
    ),
    location: location,
    createdAt: DateTime.utc(2026, 1, 1),
    updatedAt: DateTime.utc(2026, 1, 1),
    cancelledAt: cancelledAt,
  );
}

DateTime localTestDate(int dayOffset, int hour) {
  return _localDateAt(dayOffset, hour);
}

DateTime _localDateAt(int dayOffset, int hour) {
  final now = DateTime.now();
  final date = DateTime(now.year, now.month, now.day + dayOffset);
  return DateTime(date.year, date.month, date.day, hour);
}

class FakeStudySessionProvider implements StudySessionProvider {
  FakeStudySessionProvider({Iterable<StudySession> sessions = const []})
    : sessions = List.of(sessions) {
    _newController();
  }

  final List<StudySession> sessions;
  final List<StreamController<List<StudySession>>> _controllers = [];
  late StreamController<List<StudySession>> _controller;
  int watchCalls = 0;
  int createCalls = 0;
  int updateCalls = 0;
  int cancelCalls = 0;
  StudySessionDraft? lastDraft;
  String? lastGroupId;
  String? lastUserId;
  StudySession? resultOverride;
  Object? createError;
  Object? updateError;
  Object? cancelError;
  Object? readError;
  Completer<StudySession>? pendingCreate;

  void _newController() {
    _controller = StreamController<List<StudySession>>.broadcast();
    _controllers.add(_controller);
  }

  @override
  Stream<List<StudySession>> watchSessions(
    String groupId, {
    required String userId,
  }) {
    if (watchCalls > 0) _newController();
    watchCalls++;
    lastGroupId = groupId;
    lastUserId = userId;
    return _controller.stream;
  }

  void emit() => _controller.add(List.unmodifiable(sessions));
  void fail(Object error) => _controller.addError(error);
  Future<void> dispose() async {
    await Future.wait(_controllers.map((controller) => controller.close()));
  }

  @override
  Future<StudySession?> getSessionById(
    String groupId,
    String sessionId, {
    required String userId,
  }) async {
    if (readError != null) throw readError!;
    return sessions.where((item) => item.id == sessionId).firstOrNull;
  }

  @override
  Future<StudySession> createSession(
    String groupId,
    StudySessionDraft draft, {
    required String userId,
  }) async {
    createCalls++;
    lastDraft = draft;
    lastGroupId = groupId;
    lastUserId = userId;
    if (createError != null) throw createError!;
    final created =
        resultOverride ?? _fromDraft('created-session', groupId, userId, draft);
    if (pendingCreate != null) {
      final pending = await pendingCreate!.future;
      sessions.add(pending);
      emit();
      return pending;
    }
    sessions.add(created);
    emit();
    return created;
  }

  @override
  Future<StudySession> updateSession(
    String groupId,
    String sessionId,
    StudySessionDraft draft, {
    required String userId,
  }) async {
    updateCalls++;
    lastDraft = draft;
    lastGroupId = groupId;
    lastUserId = userId;
    if (updateError != null) throw updateError!;
    final original = sessions.firstWhere((item) => item.id == sessionId);
    final updated = _fromDraft(sessionId, groupId, original.createdById, draft);
    final index = sessions.indexOf(original);
    sessions[index] = updated;
    emit();
    return updated;
  }

  @override
  Future<StudySession> cancelSession(
    String groupId,
    String sessionId, {
    required String userId,
  }) async {
    cancelCalls++;
    lastGroupId = groupId;
    lastUserId = userId;
    if (cancelError != null) throw cancelError!;
    final original = sessions.firstWhere((item) => item.id == sessionId);
    final cancelled = StudySession(
      id: original.id,
      groupId: original.groupId,
      title: original.title,
      description: original.description,
      createdById: original.createdById,
      schedule: original.schedule,
      location: original.location,
      createdAt: original.createdAt,
      updatedAt: DateTime.now().toUtc(),
      cancelledAt: DateTime.now().toUtc(),
    );
    sessions[sessions.indexOf(original)] = cancelled;
    emit();
    return cancelled;
  }

  StudySession _fromDraft(
    String id,
    String groupId,
    String creatorId,
    StudySessionDraft draft,
  ) => StudySession(
    id: id,
    groupId: groupId,
    title: draft.title,
    description: draft.description,
    createdById: creatorId,
    schedule: draft.schedule,
    location: draft.location == null
        ? null
        : StudyGroupLocation(label: draft.location!),
    createdAt: DateTime.now().toUtc(),
    updatedAt: DateTime.now().toUtc(),
  );
}
