import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/focus_timer/data/focus_session_callable_source.dart';
import 'package:focus_n_flow/features/focus_timer/data/focus_session_document_source.dart';
import 'package:focus_n_flow/features/focus_timer/models/focus_session.dart';
import 'package:focus_n_flow/features/focus_timer/models/focus_session_draft.dart';
import 'package:focus_n_flow/features/focus_timer/providers/firestore_focus_session_provider.dart';
import 'package:focus_n_flow/features/focus_timer/providers/focus_session_provider.dart';
import 'package:focus_n_flow/features/study_groups/providers/sample_study_group_provider.dart';

import '../focus_timer_test_support.dart';

void main() {
  group('FirestoreFocusSessionProvider', () {
    late _FakeFocusSessionDocumentSource source;
    late _FakeFocusSessionCallableSource callables;
    late SampleStudyGroupProvider groups;
    late FirestoreFocusSessionProvider provider;

    setUp(() {
      source = _FakeFocusSessionDocumentSource();
      callables = _FakeFocusSessionCallableSource();
      groups = focusTestGroups();
      provider = FirestoreFocusSessionProvider(
        studyGroupProvider: groups,
        currentUserUid: () => 'member-1',
        documentSource: source,
        callableSource: callables,
        sessionIdGenerator: () => 'generatedsessionid01',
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

    test(
      'creates through callable without trusting creator identity input',
      () async {
        source.singleDocuments['generatedsessionid01'] = _sessionDocument(
          'generatedsessionid01',
          _sessionData(creatorUid: 'member-1'),
        );
        source.participantDocuments['generatedsessionid01'] = [
          _participantDocument('member-1'),
        ];
        final created = await provider.createSession(
          FocusSessionDraft(
            groupId: 'group-1',
            creatorUid: 'member-1',
            name: '  Study sprint  ',
            focusDuration: const Duration(minutes: 25),
            breakDuration: const Duration(minutes: 5),
            repeatCycles: true,
          ),
          userUid: 'member-1',
        );

        expect(created.session.id, 'generatedsessionid01');
        expect(created.activeParticipants.single.userUid, 'member-1');
        expect(callables.calls.single.$1, 'createFocusSession');
        expect(callables.calls.single.$2, {
          'groupId': 'group-1',
          'sessionId': 'generatedsessionid01',
          'name': 'Study sprint',
          'focusDurationMillis': 25 * 60 * 1000,
          'breakDurationMillis': 5 * 60 * 1000,
          'repeatCycles': true,
        });
        expect(callables.calls.single.$2.containsKey('creatorUid'), isFalse);
      },
    );

    test(
      'routes join presence timer controls and sync through callables',
      () async {
        source.singleDocuments['session-1'] = _sessionDocument(
          'session-1',
          _sessionData(),
        );
        source.participantDocuments['session-1'] = [
          _participantDocument('creator-1'),
          _participantDocument('member-1'),
        ];
        await provider.joinSession('group-1', 'session-1', userUid: 'member-1');
        await provider.updatePresence(
          'group-1',
          'session-1',
          userUid: 'member-1',
          online: true,
        );
        await provider.updatePresence(
          'group-1',
          'session-1',
          userUid: 'member-1',
          online: false,
        );
        await provider.startSession(
          'group-1',
          'session-1',
          userUid: 'member-1',
          expectedVersion: 4,
        );
        await provider.pauseSession(
          'group-1',
          'session-1',
          userUid: 'member-1',
          expectedVersion: 5,
        );
        await provider.resumeSession(
          'group-1',
          'session-1',
          userUid: 'member-1',
          expectedVersion: 6,
        );
        await provider.endSession(
          'group-1',
          'session-1',
          userUid: 'member-1',
          expectedVersion: 7,
        );
        await provider.synchronizeSession(
          'group-1',
          'session-1',
          userUid: 'member-1',
        );

        expect(callables.calls.map((call) => call.$1), [
          'joinFocusSession',
          'heartbeatFocusSession',
          'updateFocusSessionPresence',
          'startFocusSession',
          'pauseFocusSession',
          'resumeFocusSession',
          'endFocusSession',
          'synchronizeFocusSession',
        ]);
        expect(callables.calls[3].$2['expectedVersion'], 4);
        expect(
          callables.calls.every((call) => !call.$2.containsKey('userUid')),
          isTrue,
        );
      },
    );

    test('membership revocation prevents callable mutations', () async {
      final nonmember = FirestoreFocusSessionProvider(
        studyGroupProvider: focusTestGroups(members: const ['creator-1']),
        currentUserUid: () => 'member-1',
        documentSource: source,
        callableSource: callables,
      );
      await expectLater(
        nonmember.joinSession('group-1', 'session-1', userUid: 'member-1'),
        throwsA(isA<FocusSessionUnauthorizedException>()),
      );
      expect(callables.calls, isEmpty);
    });

    test('maps full and stale-version callable errors', () async {
      callables.error = FirebaseFunctionsException(
        code: 'resource-exhausted',
        message: 'full',
      );
      await expectLater(
        provider.joinSession('group-1', 'session-1', userUid: 'member-1'),
        throwsA(isA<FocusSessionFullException>()),
      );
      callables.error = FirebaseFunctionsException(
        code: 'aborted',
        message: 'stale',
        details: {'expectedVersion': 3, 'actualVersion': 4},
      );
      await expectLater(
        provider.startSession(
          'group-1',
          'session-1',
          userUid: 'member-1',
          expectedVersion: 3,
        ),
        throwsA(
          isA<FocusSessionStaleVersionException>().having(
            (error) => error.actual,
            'actual version',
            4,
          ),
        ),
      );
    });
  });
}

class _FakeFocusSessionDocumentSource implements FocusSessionDocumentSource {
  final sessions = StreamController<List<FocusSessionDocument>>.broadcast();
  final sessionStreams = <String, StreamController<FocusSessionDocument?>>{};
  final participants = <String, StreamController<List<FocusSessionDocument>>>{};
  final singleDocuments = <String, FocusSessionDocument?>{};
  final participantDocuments = <String, List<FocusSessionDocument>>{};

  @override
  Future<FocusSessionDocument?> getSession(
    String groupId,
    String sessionId,
  ) async => singleDocuments[sessionId];

  @override
  Future<List<FocusSessionDocument>> getParticipants(
    String groupId,
    String sessionId,
  ) async => participantDocuments[sessionId] ?? const [];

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

class _FakeFocusSessionCallableSource implements FocusSessionCallableSource {
  final calls = <(String, Map<String, Object?>)>[];
  Object? error;

  @override
  Future<Object?> call(String name, Map<String, Object?> data) async {
    calls.add((name, Map.unmodifiable(data)));
    if (error != null) throw error!;
    return const {};
  }
}

FocusSessionDocument _sessionDocument(String id, Map<String, dynamic> data) =>
    FocusSessionDocument(id: id, data: data);

Map<String, dynamic> _sessionData({
  String creatorUid = 'creator-1',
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
    'creatorUid': creatorUid,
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
