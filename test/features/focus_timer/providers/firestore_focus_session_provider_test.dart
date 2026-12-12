import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/focus_timer/data/focus_session_document_source.dart';
import 'package:focus_n_flow/features/focus_timer/models/focus_session.dart';
import 'package:focus_n_flow/features/focus_timer/providers/firestore_focus_session_provider.dart';
import 'package:focus_n_flow/features/focus_timer/providers/focus_session_provider.dart';
import 'package:focus_n_flow/features/study_groups/providers/sample_study_group_provider.dart';

import '../focus_timer_test_support.dart';

void main() {
  group('FirestoreFocusSessionProvider', () {
    late _FakeFocusSessionDocumentSource source;
    late SampleStudyGroupProvider groups;
    late FirestoreFocusSessionProvider provider;

    setUp(() {
      source = _FakeFocusSessionDocumentSource();
      groups = focusTestGroups();
      provider = FirestoreFocusSessionProvider(
        studyGroupProvider: groups,
        currentUserUid: () => 'member-1',
        documentSource: source,
      );
    });

    tearDown(() async {
      await source.dispose();
    });

    test('streams sessions and participant changes in stable order', () async {
      final values = <List<dynamic>>[];
      final subscription = provider
          .watchSessions('group-1', userUid: 'member-1')
          .listen(values.add);
      await _settle();

      source.sessions.add([
        _sessionDocument(
          'newer',
          _sessionData(createdAt: DateTime.utc(2026, 12, 2)),
        ),
        _sessionDocument(
          'older',
          _sessionData(createdAt: DateTime.utc(2026, 12, 1)),
        ),
      ]);
      await _settle();
      source.participants['newer']!.add([_participantDocument('member-1')]);
      source.participants['older']!.add([]);
      await _settle();

      expect(values, hasLength(1));
      expect(values.single.map((item) => item.session.id), ['newer', 'older']);
      expect(values.single.first.activeParticipants.single.userUid, 'member-1');
      expect(
        () => values.single.add(values.single.first),
        throwsUnsupportedError,
      );

      source.participants['newer']!.add([
        _participantDocument('member-1'),
        _participantDocument('member-2'),
      ]);
      await _settle();
      expect(values, hasLength(2));
      expect(values.last.first.activeParticipants, hasLength(2));

      await subscription.cancel();
      expect(source.sessions.hasListener, isFalse);
      expect(
        source.participants.values.every((stream) => !stream.hasListener),
        isTrue,
      );
    });

    test(
      'removes deleted sessions from group snapshots and cancels their readers',
      () async {
        final values = <List<dynamic>>[];
        final subscription = provider
            .watchSessions('group-1', userUid: 'member-1')
            .listen(values.add);
        await _settle();
        source.sessions.add([_sessionDocument('session-1', _sessionData())]);
        await _settle();
        source.participants['session-1']!.add([]);
        await _settle();
        expect(values.last, hasLength(1));

        source.sessions.add([]);
        await _settle();
        expect(values.last, isEmpty);
        expect(source.participants['session-1']!.hasListener, isFalse);
        await subscription.cancel();
      },
    );

    test(
      'individual session stream joins session and participant snapshots',
      () async {
        final values = <dynamic>[];
        final subscription = provider
            .watchSession('group-1', 'session-1', userUid: 'member-1')
            .listen(values.add);
        await _settle();

        source.sessionStreams['session-1']!.add(
          _sessionDocument('session-1', _sessionData()),
        );
        source.participants['session-1']!.add([
          _participantDocument('member-1'),
        ]);
        await _settle();

        expect(values, hasLength(1));
        expect(values.single.session.id, 'session-1');
        expect(values.single.participants.single.userUid, 'member-1');

        source.sessionStreams['session-1']!.add(
          _sessionDocument(
            'session-1',
            _sessionData(
              status: 'running',
              phase: 'focus',
              phaseStartedAt: DateTime.utc(2026, 12, 10, 14),
              phaseDurationMillis: 25 * 60 * 1000,
              cycleCount: 1,
              version: 1,
              updatedAt: DateTime.utc(2026, 12, 10, 14, 1),
            ),
          ),
        );
        await _settle();
        expect(values.last.session.status, FocusSessionStatus.running);

        await subscription.cancel();
        expect(source.sessionStreams['session-1']!.hasListener, isFalse);
        expect(source.participants['session-1']!.hasListener, isFalse);
      },
    );

    test('rejects nonmembers before opening Firestore streams', () async {
      await expectLater(
        provider.watchSessions('group-1', userUid: 'outsider').first,
        throwsA(isA<FocusSessionUnauthorizedException>()),
      );
      expect(source.sessions.hasListener, isFalse);

      await expectLater(
        provider
            .watchSession('group-1', 'session-1', userUid: 'outsider')
            .first,
        throwsA(isA<FocusSessionUnauthorizedException>()),
      );
      expect(source.sessionStreams, isEmpty);
    });

    test(
      'rejects a spoofed user UID even if the named user is a member',
      () async {
        await expectLater(
          provider.watchSessions('group-1', userUid: 'creator-1').first,
          throwsA(isA<FocusSessionUnauthorizedException>()),
        );
        expect(source.sessions.hasListener, isFalse);
      },
    );

    test(
      'rejects unauthenticated reads before opening Firestore streams',
      () async {
        final unauthenticated = FirestoreFocusSessionProvider(
          studyGroupProvider: groups,
          currentUserUid: () => null,
          documentSource: source,
        );

        await expectLater(
          unauthenticated.watchSessions('group-1', userUid: 'member-1').first,
          throwsA(isA<FocusSessionAuthenticationException>()),
        );
        expect(source.sessions.hasListener, isFalse);
      },
    );

    test('rejects sessions for a missing Study Group', () async {
      final missingGroupProvider = FirestoreFocusSessionProvider(
        studyGroupProvider: SampleStudyGroupProvider(initialGroups: const []),
        currentUserUid: () => 'member-1',
        documentSource: source,
      );

      await expectLater(
        missingGroupProvider
            .watchSessions('missing-group', userUid: 'member-1')
            .first,
        throwsA(isA<FocusSessionGroupNotFoundException>()),
      );
      expect(source.sessions.hasListener, isFalse);
    });

    test(
      'maps membership revocation permission errors and cleans streams',
      () async {
        final errors = <Object>[];
        final subscription = provider
            .watchSessions('group-1', userUid: 'member-1')
            .listen((_) {}, onError: (Object error) => errors.add(error));
        await _settle();
        source.sessions.add([]);
        await _settle();
        source.sessions.addError(
          FirebaseException(
            plugin: 'cloud_firestore',
            code: 'permission-denied',
          ),
        );
        await _settle();

        expect(errors.single, isA<FocusSessionUnauthorizedException>());
        expect(source.sessions.hasListener, isFalse);
        await subscription.cancel();
      },
    );

    test(
      'a deleted individual session produces the existing not-found error',
      () async {
        final errors = <Object>[];
        final subscription = provider
            .watchSession('group-1', 'session-1', userUid: 'member-1')
            .listen((_) {}, onError: (Object error) => errors.add(error));
        await _settle();
        source.sessionStreams['session-1']!.add(null);
        await _settle();

        expect(errors.single, isA<FocusSessionNotFoundException>());
        expect(source.sessionStreams['session-1']!.hasListener, isFalse);
        expect(source.participants['session-1']!.hasListener, isFalse);
        await subscription.cancel();
      },
    );

    test(
      'malformed session documents fail the stream and release listeners',
      () async {
        final errors = <Object>[];
        final subscription = provider
            .watchSessions('group-1', userUid: 'member-1')
            .listen((_) {}, onError: (Object error) => errors.add(error));
        await _settle();
        source.sessions.add([
          _sessionDocument('broken', {'name': 'missing required fields'}),
        ]);
        await _settle();

        expect(errors.single, isA<FormatException>());
        expect(source.sessions.hasListener, isFalse);
        await subscription.cancel();
      },
    );
  });
}

class _FakeFocusSessionDocumentSource implements FocusSessionDocumentSource {
  final sessions = StreamController<List<FocusSessionDocument>>.broadcast();
  final sessionStreams = <String, StreamController<FocusSessionDocument?>>{};
  final participants = <String, StreamController<List<FocusSessionDocument>>>{};

  @override
  Stream<List<FocusSessionDocument>> watchSessions(String groupId) =>
      sessions.stream;

  @override
  Stream<FocusSessionDocument?> watchSession(
    String groupId,
    String sessionId,
  ) => sessionStreams
      .putIfAbsent(sessionId, () => StreamController.broadcast())
      .stream;

  @override
  Stream<List<FocusSessionDocument>> watchParticipants(
    String groupId,
    String sessionId,
  ) => participants
      .putIfAbsent(sessionId, () => StreamController.broadcast())
      .stream;

  Future<void> dispose() async {
    await sessions.close();
    await Future.wait(sessionStreams.values.map((stream) => stream.close()));
    await Future.wait(participants.values.map((stream) => stream.close()));
  }
}

FocusSessionDocument _sessionDocument(String id, Map<String, dynamic> data) =>
    FocusSessionDocument(id: id, data: data);

Map<String, dynamic> _sessionData({
  String status = 'waiting',
  String phase = 'waiting',
  DateTime? createdAt,
  DateTime? updatedAt,
  DateTime? phaseStartedAt,
  int? phaseDurationMillis,
  int? pausedRemainingDurationMillis,
  int cycleCount = 0,
  int version = 0,
}) {
  final created = createdAt ?? DateTime.utc(2026, 12, 10, 14);
  return {
    'creatorUid': 'creator-1',
    'name': 'Deep work',
    'status': status,
    'phase': phase,
    'focusDurationMillis': 25 * 60 * 1000,
    'breakDurationMillis': 5 * 60 * 1000,
    'repeatCycles': true,
    'phaseStartedAt': phaseStartedAt == null
        ? null
        : Timestamp.fromDate(phaseStartedAt),
    'phaseDurationMillis': phaseDurationMillis,
    'pausedRemainingDurationMillis': pausedRemainingDurationMillis,
    'cycleCount': cycleCount,
    'version': version,
    'createdAt': Timestamp.fromDate(created),
    'updatedAt': Timestamp.fromDate(updatedAt ?? created),
  };
}

FocusSessionDocument _participantDocument(String uid) => FocusSessionDocument(
  id: uid,
  data: {
    'userUid': uid,
    'joinedAt': Timestamp.fromDate(DateTime.utc(2026, 12, 10, 13)),
    'leftAt': null,
    'presence': 'online',
    'lastSeenAt': Timestamp.fromDate(DateTime.utc(2026, 12, 10, 13, 1)),
  },
);

Future<void> _settle() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(const Duration(milliseconds: 1));
}
