import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/focus_participant.dart';
import '../models/focus_session.dart';
import '../models/focus_session_snapshot.dart';

/// Maps the group-scoped Firestore representation into Focus Timer models.
///
/// Session documents live at
/// `studyGroups/{groupId}/focusSessions/{sessionId}`. Participant records live
/// at `studyGroups/{groupId}/focusSessions/{sessionId}/participants/{userUid}`.
/// Durations are stored as integer milliseconds and all instants as Firestore
/// Timestamps. These reads do not grant the client write access.
class FirestoreFocusSessionMapper {
  const FirestoreFocusSessionMapper._();

  static FocusSession fromSessionDocument({
    required String id,
    required String groupId,
    required Map<String, dynamic> data,
  }) {
    try {
      return FocusSession(
        id: id,
        groupId: groupId,
        creatorUid: _requiredText(data, 'creatorUid'),
        name: _requiredText(data, 'name'),
        status: _enumValue(FocusSessionStatus.values, data, 'status'),
        phase: _enumValue(FocusSessionPhase.values, data, 'phase'),
        focusDuration: Duration(
          milliseconds: _integer(data, 'focusDurationMillis'),
        ),
        breakDuration: Duration(
          milliseconds: _integer(data, 'breakDurationMillis'),
        ),
        repeatCycles: _boolean(data, 'repeatCycles'),
        phaseStartedAt: _optionalDate(data, 'phaseStartedAt'),
        phaseDuration: _optionalDuration(data, 'phaseDurationMillis'),
        pausedRemainingDuration: _optionalDuration(
          data,
          'pausedRemainingDurationMillis',
        ),
        cycleCount: _integer(data, 'cycleCount'),
        version: _integer(data, 'version'),
        createdAt: _date(data, 'createdAt'),
        updatedAt: _date(data, 'updatedAt'),
      );
    } on FormatException {
      rethrow;
    } on ArgumentError catch (error) {
      throw FormatException('Invalid focus session document: $error');
    }
  }

  static FocusParticipant fromParticipantDocument({
    required String documentId,
    required Map<String, dynamic> data,
  }) {
    try {
      final userUid = _requiredText(data, 'userUid');
      if (documentId != userUid) {
        throw FormatException(
          'Participant document ID must match its userUid field.',
        );
      }
      return FocusParticipant(
        userUid: userUid,
        joinedAt: _date(data, 'joinedAt'),
        leftAt: _optionalDate(data, 'leftAt'),
        presence: _enumValue(FocusParticipantPresence.values, data, 'presence'),
        lastSeenAt: _date(data, 'lastSeenAt'),
      );
    } on FormatException {
      rethrow;
    } on ArgumentError catch (error) {
      throw FormatException('Invalid focus participant document: $error');
    }
  }

  static FocusSessionSnapshot snapshot({
    required FocusSession session,
    required Iterable<FocusParticipant> participants,
  }) => FocusSessionSnapshot(session: session, participants: participants);

  static String _requiredText(Map<String, dynamic> data, String key) {
    final value = data[key];
    if (value is! String || value.trim().isEmpty) {
      throw FormatException(
        'Focus session field "$key" must be nonblank text.',
      );
    }
    return value.trim();
  }

  static int _integer(Map<String, dynamic> data, String key) {
    final value = data[key];
    if (value is! int) {
      throw FormatException('Focus session field "$key" must be an integer.');
    }
    return value;
  }

  static bool _boolean(Map<String, dynamic> data, String key) {
    final value = data[key];
    if (value is! bool) {
      throw FormatException('Focus session field "$key" must be a boolean.');
    }
    return value;
  }

  static T _enumValue<T extends Enum>(
    List<T> values,
    Map<String, dynamic> data,
    String key,
  ) {
    final value = data[key];
    if (value is! String) {
      throw FormatException('Focus session field "$key" must be text.');
    }
    for (final item in values) {
      if (item.name == value) return item;
    }
    throw FormatException(
      'Focus session field "$key" has unknown value "$value".',
    );
  }

  static DateTime _date(Map<String, dynamic> data, String key) {
    final value = data[key];
    if (value is! Timestamp) {
      throw FormatException('Focus session field "$key" must be a Timestamp.');
    }
    return value.toDate().toUtc();
  }

  static DateTime? _optionalDate(Map<String, dynamic> data, String key) {
    final value = data[key];
    if (value == null) return null;
    if (value is! Timestamp) {
      throw FormatException(
        'Focus session field "$key" must be a Timestamp or null.',
      );
    }
    return value.toDate().toUtc();
  }

  static Duration? _optionalDuration(Map<String, dynamic> data, String key) {
    final value = data[key];
    if (value == null) return null;
    if (value is! int) {
      throw FormatException(
        'Focus session field "$key" must be an integer or null.',
      );
    }
    return Duration(milliseconds: value);
  }
}
