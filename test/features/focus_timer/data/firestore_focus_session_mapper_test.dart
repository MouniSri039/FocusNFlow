import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/focus_timer/data/firestore_focus_session_mapper.dart';
import 'package:focus_n_flow/features/focus_timer/models/focus_participant.dart';
import 'package:focus_n_flow/features/focus_timer/models/focus_session.dart';

void main() {
  group('FirestoreFocusSessionMapper', () {
    test('maps a valid session and preserves UTC timestamp instants', () {
      final localCreated = DateTime.fromMillisecondsSinceEpoch(
        1798844400000,
        isUtc: false,
      );
      final session = FirestoreFocusSessionMapper.fromSessionDocument(
        id: 'session-1',
        groupId: 'group-1',
        data: _sessionData(
          status: 'running',
          phase: 'focus',
          createdAt: Timestamp.fromDate(localCreated),
          updatedAt: Timestamp.fromDate(
            localCreated.add(const Duration(seconds: 4)),
          ),
          phaseStartedAt: Timestamp.fromDate(localCreated),
          phaseDurationMillis: 25 * 60 * 1000,
          cycleCount: 1,
          version: 3,
        ),
      );

      expect(session.id, 'session-1');
      expect(session.groupId, 'group-1');
      expect(session.status, FocusSessionStatus.running);
      expect(session.phase, FocusSessionPhase.focus);
      expect(session.focusDuration, const Duration(minutes: 25));
      expect(session.phaseStartedAt!.isUtc, isTrue);
      expect(session.updatedAt.isUtc, isTrue);
      expect(session.phaseStartedAt, localCreated.toUtc());
      expect(
        session.createdAt.millisecondsSinceEpoch,
        localCreated.millisecondsSinceEpoch,
      );
      expect(session.version, 3);
    });

    test('maps paused remaining duration without changing its value', () {
      final createdAt = DateTime.utc(2026, 12, 10, 14);
      final session = FirestoreFocusSessionMapper.fromSessionDocument(
        id: 'paused-session',
        groupId: 'group-1',
        data: _sessionData(
          status: 'paused',
          phase: 'breakTime',
          createdAt: Timestamp.fromDate(createdAt),
          updatedAt: Timestamp.fromDate(
            createdAt.add(const Duration(minutes: 2)),
          ),
          phaseStartedAt: Timestamp.fromDate(
            createdAt.add(const Duration(minutes: 1)),
          ),
          phaseDurationMillis: 5 * 60 * 1000,
          pausedRemainingDurationMillis: 123456,
          cycleCount: 1,
          version: 4,
        ),
      );

      expect(session.status, FocusSessionStatus.paused);
      expect(session.phase, FocusSessionPhase.breakTime);
      expect(
        session.pausedRemainingDuration,
        const Duration(milliseconds: 123456),
      );
    });

    test('maps participant identity, presence, and UTC dates', () {
      final joinedAt = DateTime.utc(2026, 12, 10, 14);
      final participant = FirestoreFocusSessionMapper.fromParticipantDocument(
        documentId: 'member-1',
        data: {
          'userUid': 'member-1',
          'joinedAt': Timestamp.fromDate(joinedAt),
          'leftAt': null,
          'presence': 'offline',
          'lastSeenAt': Timestamp.fromDate(
            joinedAt.add(const Duration(minutes: 5)),
          ),
        },
      );

      expect(participant.userUid, 'member-1');
      expect(participant.isMember, isTrue);
      expect(participant.presence, FocusParticipantPresence.offline);
      expect(participant.joinedAt.isUtc, isTrue);
      expect(participant.lastSeenAt, joinedAt.add(const Duration(minutes: 5)));
    });

    test('maps an explicitly departed participant', () {
      final joinedAt = DateTime.utc(2026, 12, 10, 14);
      final leftAt = joinedAt.add(const Duration(hours: 1));
      final participant = FirestoreFocusSessionMapper.fromParticipantDocument(
        documentId: 'member-1',
        data: {
          'userUid': 'member-1',
          'joinedAt': Timestamp.fromDate(joinedAt),
          'leftAt': Timestamp.fromDate(leftAt),
          'presence': 'offline',
          'lastSeenAt': Timestamp.fromDate(leftAt),
        },
      );

      expect(participant.isMember, isFalse);
      expect(participant.leftAt, leftAt);
    });

    test('rejects missing, malformed, and unknown persisted fields', () {
      final missing = _sessionData()..remove('version');
      expect(
        () => FirestoreFocusSessionMapper.fromSessionDocument(
          id: 'session-1',
          groupId: 'group-1',
          data: missing,
        ),
        throwsFormatException,
      );

      final unknownStatus = _sessionData()..['status'] = 'sleeping';
      expect(
        () => FirestoreFocusSessionMapper.fromSessionDocument(
          id: 'session-1',
          groupId: 'group-1',
          data: unknownStatus,
        ),
        throwsFormatException,
      );

      final invalidTimestamp = _sessionData()..['createdAt'] = '2026-12-10';
      expect(
        () => FirestoreFocusSessionMapper.fromSessionDocument(
          id: 'session-1',
          groupId: 'group-1',
          data: invalidTimestamp,
        ),
        throwsFormatException,
      );

      final invalidState = _sessionData()
        ..['status'] = 'running'
        ..['phase'] = 'focus'
        ..['phaseStartedAt'] = Timestamp.fromDate(
          DateTime.utc(2026, 12, 10, 15),
        )
        ..['phaseDurationMillis'] = 60 * 60 * 1000
        ..['cycleCount'] = 1;
      expect(
        () => FirestoreFocusSessionMapper.fromSessionDocument(
          id: 'session-1',
          groupId: 'group-1',
          data: invalidState,
        ),
        throwsFormatException,
      );
    });

    test('rejects participant document ID mismatch and invalid intervals', () {
      final participantData = {
        'userUid': 'different-user',
        'joinedAt': Timestamp.fromDate(DateTime.utc(2026, 12, 10)),
        'leftAt': null,
        'presence': 'online',
        'lastSeenAt': Timestamp.fromDate(DateTime.utc(2026, 12, 10)),
      };
      expect(
        () => FirestoreFocusSessionMapper.fromParticipantDocument(
          documentId: 'member-1',
          data: participantData,
        ),
        throwsFormatException,
      );

      final invalidInterval = _sessionData()
        ..['status'] = 'running'
        ..['phase'] = 'focus'
        ..['phaseStartedAt'] = Timestamp.fromDate(
          DateTime.utc(2026, 12, 10, 15),
        )
        ..['phaseDurationMillis'] = 60 * 60 * 1000
        ..['cycleCount'] = 1;
      expect(
        () => FirestoreFocusSessionMapper.fromSessionDocument(
          id: 'session-1',
          groupId: 'group-1',
          data: invalidInterval,
        ),
        throwsFormatException,
      );
    });
  });
}

Map<String, dynamic> _sessionData({
  String status = 'waiting',
  String phase = 'waiting',
  Timestamp? createdAt,
  Timestamp? updatedAt,
  Timestamp? phaseStartedAt,
  int? phaseDurationMillis,
  int? pausedRemainingDurationMillis,
  int cycleCount = 0,
  int version = 0,
}) {
  final created =
      createdAt ?? Timestamp.fromDate(DateTime.utc(2026, 12, 10, 14));
  return {
    'creatorUid': 'creator-1',
    'name': 'Deep work',
    'status': status,
    'phase': phase,
    'focusDurationMillis': 25 * 60 * 1000,
    'breakDurationMillis': 5 * 60 * 1000,
    'repeatCycles': true,
    'phaseStartedAt': phaseStartedAt,
    'phaseDurationMillis': phaseDurationMillis,
    'pausedRemainingDurationMillis': pausedRemainingDurationMillis,
    'cycleCount': cycleCount,
    'version': version,
    'createdAt': created,
    'updatedAt': updatedAt ?? created,
  };
}
