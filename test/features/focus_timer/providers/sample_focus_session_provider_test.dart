import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/focus_timer/models/focus_participant.dart';
import 'package:focus_n_flow/features/focus_timer/models/focus_session.dart';
import 'package:focus_n_flow/features/focus_timer/models/focus_session_draft.dart';
import 'package:focus_n_flow/features/focus_timer/models/focus_session_snapshot.dart';
import 'package:focus_n_flow/features/focus_timer/providers/focus_session_provider.dart';
import 'package:focus_n_flow/features/focus_timer/providers/sample_focus_session_provider.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group.dart';
import 'package:focus_n_flow/features/study_groups/providers/sample_study_group_provider.dart';

import '../focus_timer_test_support.dart';

void main() {
  final start = DateTime.utc(2026, 12, 11, 15);

  test(
    'creates a waiting session and includes creator as online participant',
    () async {
      final provider = _provider(clock: () => start);
      addTearDown(provider.dispose);
      final snapshot = await provider.createSession(
        _draft(),
        userUid: 'creator-1',
      );
      expect(snapshot.session.groupId, 'group-1');
      expect(snapshot.session.creatorUid, 'creator-1');
      expect(snapshot.session.name, 'Deep focus');
      expect(snapshot.session.status, FocusSessionStatus.waiting);
      expect(snapshot.session.createdAt, start);
      expect(snapshot.participants.single.userUid, 'creator-1');
      expect(
        snapshot.participants.single.presence,
        FocusParticipantPresence.online,
      );
      expect(snapshot.participants.single.isMember, isTrue);
    },
  );

  test(
    'requires current group membership and creator identity on creation',
    () async {
      final provider = _provider(clock: () => start);
      addTearDown(provider.dispose);
      await expectLater(
        provider.createSession(_draft(), userUid: 'outsider'),
        throwsA(isA<FocusSessionUnauthorizedException>()),
      );
      await expectLater(
        provider.createSession(
          _draft(creator: 'member-1'),
          userUid: 'creator-1',
        ),
        throwsA(isA<FocusSessionUnauthorizedException>()),
      );
      await expectLater(
        provider.createSession(_draft(group: 'missing'), userUid: 'creator-1'),
        throwsA(isA<FocusSessionGroupNotFoundException>()),
      );
    },
  );

  test('allows group members to join and duplicate joins are safe', () async {
    final provider = _provider(clock: () => start);
    addTearDown(provider.dispose);
    final created = await provider.createSession(
      _draft(),
      userUid: 'creator-1',
    );
    final joined = await provider.joinSession(
      'group-1',
      created.session.id,
      userUid: 'member-1',
    );
    final repeated = await provider.joinSession(
      'group-1',
      created.session.id,
      userUid: 'member-1',
    );
    expect(joined.participants, hasLength(2));
    expect(repeated.participants, hasLength(2));
    expect(repeated.participants.last.userUid, 'member-1');
  });

  test(
    'only active session participants may leave or change their presence',
    () async {
      final provider = _provider(clock: () => start);
      addTearDown(provider.dispose);
      final created = await provider.createSession(
        _draft(),
        userUid: 'creator-1',
      );
      await expectLater(
        provider.leaveSession(
          'group-1',
          created.session.id,
          userUid: 'member-1',
        ),
        throwsA(isA<FocusSessionNotParticipantException>()),
      );
      await expectLater(
        provider.updatePresence(
          'group-1',
          created.session.id,
          userUid: 'member-1',
          online: false,
        ),
        throwsA(isA<FocusSessionNotParticipantException>()),
      );
    },
  );

  test(
    'offline remains membership while explicit leave records departure',
    () async {
      var now = start;
      final provider = _provider(clock: () => now);
      addTearDown(provider.dispose);
      final created = await provider.createSession(
        _draft(),
        userUid: 'creator-1',
      );
      await provider.joinSession(
        'group-1',
        created.session.id,
        userUid: 'member-1',
      );
      now = now.add(const Duration(minutes: 1));
      final offline = await provider.updatePresence(
        'group-1',
        created.session.id,
        userUid: 'member-1',
        online: false,
      );
      final participant = offline.participants.singleWhere(
        (item) => item.userUid == 'member-1',
      );
      expect(participant.presence, FocusParticipantPresence.offline);
      expect(participant.leftAt, isNull);
      expect(participant.isMember, isTrue);

      now = now.add(const Duration(minutes: 1));
      final left = await provider.leaveSession(
        'group-1',
        created.session.id,
        userUid: 'member-1',
      );
      final departed = left.participants.singleWhere(
        (item) => item.userUid == 'member-1',
      );
      expect(departed.leftAt, now);
      expect(departed.isMember, isFalse);
      await expectLater(
        provider.leaveSession(
          'group-1',
          created.session.id,
          userUid: 'member-1',
        ),
        throwsA(isA<FocusSessionNotParticipantException>()),
      );
    },
  );

  test(
    'rejoining after explicit leave creates a fresh active membership',
    () async {
      var now = start;
      final provider = _provider(clock: () => now);
      addTearDown(provider.dispose);
      final created = await provider.createSession(
        _draft(),
        userUid: 'creator-1',
      );
      final joined = await provider.joinSession(
        'group-1',
        created.session.id,
        userUid: 'member-1',
      );
      final joinedAt = joined.participants.last.joinedAt;
      await provider.leaveSession(
        'group-1',
        created.session.id,
        userUid: 'member-1',
      );
      now = now.add(const Duration(minutes: 5));
      final rejoined = await provider.joinSession(
        'group-1',
        created.session.id,
        userUid: 'member-1',
      );
      final participant = rejoined.participants.singleWhere(
        (item) => item.userUid == 'member-1',
      );
      expect(participant.isMember, isTrue);
      expect(participant.joinedAt, now);
      expect(participant.joinedAt, isNot(joinedAt));
    },
  );

  test(
    'only creator controls and stale version cannot overwrite newer state',
    () async {
      final provider = _provider(clock: () => start);
      addTearDown(provider.dispose);
      final created = await provider.createSession(
        _draft(),
        userUid: 'creator-1',
      );
      await provider.joinSession(
        'group-1',
        created.session.id,
        userUid: 'member-1',
      );
      await expectLater(
        provider.startSession(
          'group-1',
          created.session.id,
          userUid: 'member-1',
          expectedVersion: 0,
        ),
        throwsA(isA<FocusSessionCreatorOnlyException>()),
      );
      final running = await provider.startSession(
        'group-1',
        created.session.id,
        userUid: 'creator-1',
        expectedVersion: 0,
      );
      expect(running.session.status, FocusSessionStatus.running);
      expect(running.session.version, 1);
      await expectLater(
        provider.pauseSession(
          'group-1',
          created.session.id,
          userUid: 'creator-1',
          expectedVersion: 0,
        ),
        throwsA(isA<FocusSessionStaleVersionException>()),
      );
    },
  );

  test(
    'concurrent controls with one expected version allow only one commit',
    () async {
      final provider = _provider(clock: () => start);
      addTearDown(provider.dispose);
      final created = await provider.createSession(
        _draft(),
        userUid: 'creator-1',
      );
      final results = await Future.wait<Object>([
        provider
            .startSession(
              'group-1',
              created.session.id,
              userUid: 'creator-1',
              expectedVersion: created.session.version,
            )
            .then<Object>((result) => result, onError: (Object error) => error),
        provider
            .startSession(
              'group-1',
              created.session.id,
              userUid: 'creator-1',
              expectedVersion: created.session.version,
            )
            .then<Object>((result) => result, onError: (Object error) => error),
      ]);

      expect(results.whereType<FocusSessionSnapshot>(), hasLength(1));
      expect(
        results.whereType<FocusSessionStaleVersionException>(),
        hasLength(1),
      );
      final latest = await provider
          .watchSession('group-1', created.session.id, userUid: 'member-1')
          .first;
      expect(latest.session.status, FocusSessionStatus.running);
      expect(latest.session.version, 1);
    },
  );

  test(
    'creator can start, pause, resume, and end; clock is injectable',
    () async {
      var now = start;
      final provider = _provider(clock: () => now);
      addTearDown(provider.dispose);
      final created = await provider.createSession(
        _draft(),
        userUid: 'creator-1',
      );
      final running = await provider.startSession(
        'group-1',
        created.session.id,
        userUid: 'creator-1',
        expectedVersion: created.session.version,
      );
      now = now.add(const Duration(minutes: 7));
      final paused = await provider.pauseSession(
        'group-1',
        created.session.id,
        userUid: 'creator-1',
        expectedVersion: running.session.version,
      );
      expect(
        paused.session.pausedRemainingDuration,
        const Duration(minutes: 18),
      );
      now = now.add(const Duration(hours: 1));
      final resumed = await provider.resumeSession(
        'group-1',
        created.session.id,
        userUid: 'creator-1',
        expectedVersion: paused.session.version,
      );
      expect(resumed.session.phaseStartedAt, now);
      final ended = await provider.endSession(
        'group-1',
        created.session.id,
        userUid: 'creator-1',
        expectedVersion: resumed.session.version,
      );
      expect(ended.session.status, FocusSessionStatus.cancelled);
      await expectLater(
        provider.endSession(
          'group-1',
          created.session.id,
          userUid: 'creator-1',
          expectedVersion: ended.session.version,
        ),
        throwsA(isA<FocusSessionInvalidTransitionException>()),
      );
    },
  );

  test('rejects timer actions from invalid lifecycle states', () async {
    final provider = _provider(clock: () => start);
    addTearDown(provider.dispose);
    final created = await provider.createSession(
      _draft(),
      userUid: 'creator-1',
    );
    await expectLater(
      provider.pauseSession(
        'group-1',
        created.session.id,
        userUid: 'creator-1',
        expectedVersion: 0,
      ),
      throwsA(isA<FocusSessionInvalidTransitionException>()),
    );
    final running = await provider.startSession(
      'group-1',
      created.session.id,
      userUid: 'creator-1',
      expectedVersion: 0,
    );
    await expectLater(
      provider.startSession(
        'group-1',
        created.session.id,
        userUid: 'creator-1',
        expectedVersion: running.session.version,
      ),
      throwsA(isA<FocusSessionInvalidTransitionException>()),
    );
  });

  test(
    'supports multiple sessions per group and immutable sorted listings',
    () async {
      final provider = _provider(clock: () => start);
      addTearDown(provider.dispose);
      final first = await provider.createSession(
        _draft(name: 'First'),
        userUid: 'creator-1',
      );
      final second = await provider.createSession(
        _draft(name: 'Second'),
        userUid: 'creator-1',
      );
      final otherGroup = await provider.createSession(
        _draft(group: 'group-2', creator: 'creator-2', name: 'Other'),
        userUid: 'creator-2',
      );
      final sessions = await provider
          .watchSessions('group-1', userUid: 'member-1')
          .first;
      expect(sessions.map((item) => item.session.id), [
        first.session.id,
        second.session.id,
      ]);
      expect(() => sessions.clear(), throwsUnsupportedError);
      expect(() => sessions.first.participants.clear(), throwsUnsupportedError);
      expect(
        await provider.watchSessions('group-2', userUid: 'member-2').first,
        hasLength(1),
      );
      expect(otherGroup.session.groupId, 'group-2');
    },
  );

  test('has no arbitrary participant cap', () async {
    final members = [
      'creator-1',
      ...List.generate(120, (index) => 'student-$index'),
    ];
    final groups = focusTestGroups(members: members);
    final provider = SampleFocusSessionProvider(
      studyGroupProvider: groups,
      clock: () => start,
    );
    addTearDown(provider.dispose);
    final created = await provider.createSession(
      _draft(),
      userUid: 'creator-1',
    );
    var snapshot = created;
    for (final member in members.skip(1)) {
      snapshot = await provider.joinSession(
        'group-1',
        created.session.id,
        userUid: member,
      );
    }
    expect(snapshot.participants, hasLength(121));
  });

  test(
    'streams publish membership and timer transitions as immutable values',
    () async {
      final provider = _provider(clock: () => start);
      addTearDown(provider.dispose);
      final created = await provider.createSession(
        _draft(),
        userUid: 'creator-1',
      );
      final iterator = StreamIterator(
        provider.watchSession(
          'group-1',
          created.session.id,
          userUid: 'member-1',
        ),
      );
      addTearDown(iterator.cancel);
      expect(await iterator.moveNext(), isTrue);
      expect(
        () => iterator.current.participants.clear(),
        throwsUnsupportedError,
      );
      final next = iterator.moveNext();
      await provider.joinSession(
        'group-1',
        created.session.id,
        userUid: 'member-1',
      );
      expect(await next, isTrue);
      expect(iterator.current.participants, hasLength(2));
      final nextTimer = iterator.moveNext();
      await provider.startSession(
        'group-1',
        created.session.id,
        userUid: 'creator-1',
        expectedVersion: 0,
      );
      expect(await nextTimer, isTrue);
      expect(iterator.current.session.status, FocusSessionStatus.running);
    },
  );

  test(
    'active membership is revoked from streams after leaving the Study Group',
    () async {
      final groups = focusTestGroups();
      final provider = SampleFocusSessionProvider(
        studyGroupProvider: groups,
        clock: () => start,
        membershipCheckInterval: const Duration(milliseconds: 5),
      );
      addTearDown(provider.dispose);
      final created = await provider.createSession(
        _draft(),
        userUid: 'creator-1',
      );
      final iterator = StreamIterator(
        provider.watchSession(
          'group-1',
          created.session.id,
          userUid: 'member-1',
        ),
      );
      addTearDown(iterator.cancel);
      expect(await iterator.moveNext(), isTrue);
      final forbidden = iterator.moveNext();
      await groups.leaveGroup('group-1', userId: 'member-1');
      await expectLater(
        forbidden,
        throwsA(isA<FocusSessionUnauthorizedException>()),
      );
    },
  );

  test(
    'membership revocation blocks subsequent session reads and mutations',
    () async {
      final groups = focusTestGroups();
      final provider = SampleFocusSessionProvider(
        studyGroupProvider: groups,
        clock: () => start,
      );
      addTearDown(provider.dispose);
      final created = await provider.createSession(
        _draft(),
        userUid: 'creator-1',
      );
      await provider.joinSession(
        'group-1',
        created.session.id,
        userUid: 'member-1',
      );
      await groups.leaveGroup('group-1', userId: 'member-1');

      await expectLater(
        provider
            .watchSession('group-1', created.session.id, userUid: 'member-1')
            .first,
        throwsA(isA<FocusSessionUnauthorizedException>()),
      );
      await expectLater(
        provider.joinSession(
          'group-1',
          created.session.id,
          userUid: 'member-1',
        ),
        throwsA(isA<FocusSessionUnauthorizedException>()),
      );
      await expectLater(
        provider.leaveSession(
          'group-1',
          created.session.id,
          userUid: 'member-1',
        ),
        throwsA(isA<FocusSessionUnauthorizedException>()),
      );
      await expectLater(
        provider.updatePresence(
          'group-1',
          created.session.id,
          userUid: 'member-1',
          online: false,
        ),
        throwsA(isA<FocusSessionUnauthorizedException>()),
      );
    },
  );

  test('creator going offline does not stop timer transitions', () async {
    var now = start;
    final provider = _provider(
      clock: () => now,
      membershipCheckInterval: const Duration(milliseconds: 5),
    );
    addTearDown(provider.dispose);
    final created = await provider.createSession(
      _draft(),
      userUid: 'creator-1',
    );
    final iterator = StreamIterator(
      provider.watchSession('group-1', created.session.id, userUid: 'member-1'),
    );
    addTearDown(iterator.cancel);
    expect(await iterator.moveNext(), isTrue);
    final runningNext = iterator.moveNext();
    final running = await provider.startSession(
      'group-1',
      created.session.id,
      userUid: 'creator-1',
      expectedVersion: 0,
    );
    expect(await runningNext, isTrue);
    final offlineNext = iterator.moveNext();
    await provider.updatePresence(
      'group-1',
      created.session.id,
      userUid: 'creator-1',
      online: false,
    );
    expect(await offlineNext, isTrue);
    now = now.add(const Duration(minutes: 25));
    final breakNext = iterator.moveNext();
    expect(await breakNext, isTrue);
    expect(iterator.current.session.phase, FocusSessionPhase.breakTime);
    expect(iterator.current.session.status, FocusSessionStatus.running);
    expect(running.session.creatorUid, 'creator-1');
  });

  test(
    'synchronize catches up after a delayed app resume without drift',
    () async {
      var now = start;
      final provider = _provider(clock: () => now);
      addTearDown(provider.dispose);
      final created = await provider.createSession(
        _draft(repeat: true),
        userUid: 'creator-1',
      );
      await provider.startSession(
        'group-1',
        created.session.id,
        userUid: 'creator-1',
        expectedVersion: 0,
      );
      now = start.add(const Duration(minutes: 31));
      final resumed = await provider.synchronizeSession(
        'group-1',
        created.session.id,
        userUid: 'member-1',
      );
      expect(resumed.session.phase, FocusSessionPhase.focus);
      expect(resumed.session.cycleCount, 2);
      expect(
        resumed.session.phaseStartedAt,
        start.add(const Duration(minutes: 30)),
      );
    },
  );

  test(
    'rejects missing sessions, wrong groups, nonmembers, and terminal joins',
    () async {
      final provider = _provider(clock: () => start);
      addTearDown(provider.dispose);
      await expectLater(
        provider.watchSession('group-1', 'absent', userUid: 'member-1').first,
        throwsA(isA<FocusSessionNotFoundException>()),
      );
      final created = await provider.createSession(
        _draft(),
        userUid: 'creator-1',
      );
      await expectLater(
        provider.joinSession(
          'group-2',
          created.session.id,
          userUid: 'member-2',
        ),
        throwsA(isA<FocusSessionNotFoundException>()),
      );
      await expectLater(
        provider.joinSession(
          'group-1',
          created.session.id,
          userUid: 'outsider',
        ),
        throwsA(isA<FocusSessionUnauthorizedException>()),
      );
      final cancelled = await provider.endSession(
        'group-1',
        created.session.id,
        userUid: 'creator-1',
        expectedVersion: 0,
      );
      await expectLater(
        provider.joinSession(
          'group-1',
          cancelled.session.id,
          userUid: 'member-1',
        ),
        throwsA(isA<FocusSessionInvalidTransitionException>()),
      );
    },
  );

  test('subscription cancellation stops membership polling and provider disposal closes streams', () async {
    final groups = _CountingGroups();
    final provider = SampleFocusSessionProvider(
      studyGroupProvider: groups,
      clock: () => start,
      membershipCheckInterval: const Duration(milliseconds: 5),
    );
    final created = await provider.createSession(
      _draft(),
      userUid: 'creator-1',
    );
    final iterator = StreamIterator(
      provider.watchSession('group-1', created.session.id, userUid: 'member-1'),
    );
    expect(await iterator.moveNext(), isTrue);
    final checksAtCancel = groups.reads;
    await iterator.cancel();
    await Future<void>.delayed(const Duration(milliseconds: 25));
    expect(groups.reads, checksAtCancel);

    final active = StreamIterator(
      provider.watchSession('group-1', created.session.id, userUid: 'member-1'),
    );
    expect(await active.moveNext(), isTrue);
    await provider.dispose();
    await expectLater(active.moveNext(), throwsStateError);
    await active.cancel();
  });
}

SampleFocusSessionProvider _provider({
  DateTime Function()? clock,
  Duration membershipCheckInterval = const Duration(milliseconds: 10),
}) => SampleFocusSessionProvider(
  studyGroupProvider: focusTestGroups(),
  clock: clock,
  membershipCheckInterval: membershipCheckInterval,
);

FocusSessionDraft _draft({
  String group = 'group-1',
  String creator = 'creator-1',
  String name = 'Deep focus',
  Duration focus = const Duration(minutes: 25),
  Duration breakTime = const Duration(minutes: 5),
  bool repeat = false,
}) => FocusSessionDraft(
  groupId: group,
  creatorUid: creator,
  name: name,
  focusDuration: focus,
  breakDuration: breakTime,
  repeatCycles: repeat,
);

class _CountingGroups extends SampleStudyGroupProvider {
  _CountingGroups()
    : super(
        initialGroups: [
          StudyGroup(
            id: 'group-1',
            name: 'Focus group',
            description: 'Test group',
            subject: 'Computing',
            creatorId: 'creator-1',
            memberIds: const ['creator-1', 'member-1'],
            maxMembers: 2,
            createdAt: DateTime.utc(2026),
          ),
        ],
      );

  int reads = 0;

  @override
  Future<StudyGroup?> getGroupById(String groupId) {
    reads++;
    return super.getGroupById(groupId);
  }
}
