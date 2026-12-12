import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/focus_timer/models/focus_session_snapshot.dart';
import 'package:focus_n_flow/features/focus_timer/models/focus_session.dart';
import 'package:focus_n_flow/features/focus_timer/models/focus_session_draft.dart';
import 'package:focus_n_flow/features/focus_timer/providers/focus_session_provider.dart';
import 'package:focus_n_flow/features/focus_timer/providers/sample_focus_session_provider.dart';
import 'package:focus_n_flow/features/focus_timer/screens/focus_session_room_screen.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group.dart';
import 'package:focus_n_flow/features/study_groups/providers/sample_study_group_provider.dart';

import 'focus_timer_test_support.dart';

void main() {
  testWidgets('shows a loading state before the first authorized snapshot', (
    tester,
  ) async {
    final harness = await _harness();
    _disposeAfterTest(tester, harness);
    await tester.pumpWidget(
      MaterialApp(
        home: FocusSessionRoomScreen(
          group: harness.group,
          currentUserId: harness.currentUserId,
          provider: harness.provider,
          initialSnapshot: harness.snapshot,
          clock: harness.clock.call,
        ),
      ),
    );
    expect(
      find.byKey(const ValueKey('focus-session-room-loading')),
      findsOneWidget,
    );
    await _pumpFrames(tester);
    expect(
      find.byKey(const ValueKey('focus-session-room-content')),
      findsOneWidget,
    );
  });

  testWidgets('stream errors show a retry state and can recover', (
    tester,
  ) async {
    final harness = await _harness();
    _disposeAfterTest(tester, harness);
    harness.provider.failNextWatch = true;
    await _pumpRoom(tester, harness);

    expect(find.text('Session unavailable'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('focus-session-room-retry')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('focus-session-room-retry')));
    await _pumpFrames(tester);
    expect(
      find.byKey(const ValueKey('focus-session-room-content')),
      findsOneWidget,
    );
  });

  testWidgets('presence connection errors are shown and recover on heartbeat', (
    tester,
  ) async {
    final harness = await _harness();
    _disposeAfterTest(tester, harness);
    harness.provider.failNextPresence = true;
    await _pumpRoom(tester, harness, isDemoData: false);

    expect(
      find.text(
        'Connection unavailable. Presence will update automatically when the connection returns.',
      ),
      findsOneWidget,
    );

    await tester.pump(const Duration(seconds: 30));

    expect(
      find.text(
        'Connection unavailable. Presence will update automatically when the connection returns.',
      ),
      findsNothing,
    );
    await tester.drag(
      find.byKey(const ValueKey('focus-session-room-content')),
      const Offset(0, -1000),
    );
    await tester.pump();
    expect(
      find.text('Timer and participant updates sync live with this group.'),
      findsOneWidget,
    );
  });

  testWidgets('waiting creator starts a session and sees timestamp countdown', (
    tester,
  ) async {
    final harness = await _harness();
    _disposeAfterTest(tester, harness);
    await _pumpRoom(tester, harness);

    expect(find.text('Ready to focus'), findsOneWidget);
    expect(find.text('--:--'), findsOneWidget);
    expect(find.text('Waiting for the creator to start'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('focus-session-control-start')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('focus-session-control-start')));
    await _pumpFrames(tester);
    expect(find.text('Focus'), findsOneWidget);
    expect(find.text('01:00'), findsOneWidget);
    expect(find.text('Running'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('focus-session-control-pause')),
      findsOneWidget,
    );
  });

  testWidgets(
    'countdown updates from the injected clock without timer writes',
    (tester) async {
      final harness = await _harness();
      _disposeAfterTest(tester, harness);
      final running = await harness.provider.startSession(
        'group-1',
        harness.snapshot.session.id,
        userUid: 'creator-1',
        expectedVersion: 0,
      );
      await _pumpRoom(tester, harness, initial: running);
      expect(find.text('01:00'), findsOneWidget);

      harness.clock.advance(const Duration(seconds: 11));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('00:49'), findsOneWidget);
      expect(harness.provider.synchronizeCalls, 0);

      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      await tester.pump(const Duration(seconds: 3));
      expect(harness.provider.synchronizeCalls, 0);
    },
  );

  testWidgets('participant sees the timer but no creator controls', (
    tester,
  ) async {
    final harness = await _harness();
    _disposeAfterTest(tester, harness);
    await harness.provider.joinSession(
      'group-1',
      harness.snapshot.session.id,
      userUid: 'member-1',
    );
    final running = await harness.provider.startSession(
      'group-1',
      harness.snapshot.session.id,
      userUid: 'creator-1',
      expectedVersion: 0,
    );
    await _pumpRoom(
      tester,
      harness,
      initial: running,
      currentUserId: 'member-1',
    );

    expect(find.text('00:60'), findsNothing);
    expect(find.text('01:00'), findsOneWidget);
    expect(find.text('creator-1'), findsOneWidget);
    expect(find.byKey(const ValueKey('focus-session-leave')), findsOneWidget);
    await tester.drag(
      find.byKey(const ValueKey('focus-session-room-content')),
      const Offset(0, -500),
    );
    await tester.pump();
    expect(find.text('member-1'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('focus-session-control-start')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('focus-session-control-pause')),
      findsNothing,
    );
  });

  testWidgets('participant can confirm leaving the focus session', (
    tester,
  ) async {
    final harness = await _harness();
    _disposeAfterTest(tester, harness);
    final joined = await harness.provider.joinSession(
      'group-1',
      harness.snapshot.session.id,
      userUid: 'member-1',
    );
    await _pumpRoom(
      tester,
      harness,
      initial: joined,
      currentUserId: 'member-1',
    );

    await tester.tap(find.byKey(const ValueKey('focus-session-leave')));
    await _pumpFrames(tester);
    expect(find.text('Leave focus session?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Leave session'));
    await _pumpFrames(tester);
    expect(harness.provider.leaveCalls, 1);
    expect(
      harness.provider.lastLeaveSnapshot?.participants
          .singleWhere((participant) => participant.userUid == 'member-1')
          .isMember,
      isFalse,
    );
  });

  testWidgets('creator pauses, resumes, and manually ends the session', (
    tester,
  ) async {
    final harness = await _harness();
    _disposeAfterTest(tester, harness);
    final running = await harness.provider.startSession(
      'group-1',
      harness.snapshot.session.id,
      userUid: 'creator-1',
      expectedVersion: 0,
    );
    await _pumpRoom(tester, harness, initial: running);

    await tester.tap(find.byKey(const ValueKey('focus-session-control-pause')));
    await _pumpFrames(tester);
    expect(find.text('Paused'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('focus-session-control-resume')),
      findsOneWidget,
    );

    harness.clock.advance(const Duration(seconds: 20));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('01:00'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('focus-session-control-resume')),
    );
    await _pumpFrames(tester);
    harness.clock.advance(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('00:55'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('focus-session-control-end')));
    await _pumpFrames(tester);
    expect(harness.provider.presenceUpdates.last, isFalse);
    expect(harness.provider.presenceUpdates, hasLength(2));
    expect(find.text('Ended'), findsOneWidget);
    expect(find.text('Ended by the creator'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('focus-session-control-pause')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('focus-session-control-end')),
      findsNothing,
    );
  });

  testWidgets(
    'focus transitions to break and completes after its final break',
    (tester) async {
      final harness = await _harness();
      _disposeAfterTest(tester, harness);
      final started = await harness.provider.startSession(
        'group-1',
        harness.snapshot.session.id,
        userUid: 'creator-1',
        expectedVersion: 0,
      );
      await _pumpRoom(tester, harness, initial: started);

      harness.clock.advance(const Duration(minutes: 1));
      await harness.provider.synchronizeSession(
        'group-1',
        started.session.id,
        userUid: 'creator-1',
      );
      await _pumpFrames(tester);
      expect(find.text('Break'), findsOneWidget);
      expect(find.text('01:00'), findsOneWidget);
      expect(find.text('Break'), findsOneWidget);

      harness.clock.advance(const Duration(minutes: 1));
      await harness.provider.synchronizeSession(
        'group-1',
        started.session.id,
        userUid: 'creator-1',
      );
      await _pumpFrames(tester);
      _expectStatus(tester, 'Session complete');
      expect(find.text('00:00'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('focus-session-control-end')),
        findsNothing,
      );
    },
  );

  testWidgets('repeating sessions return to focus for the next cycle', (
    tester,
  ) async {
    final harness = await _harness(repeatCycles: true);
    _disposeAfterTest(tester, harness);
    final started = await harness.provider.startSession(
      'group-1',
      harness.snapshot.session.id,
      userUid: 'creator-1',
      expectedVersion: 0,
    );
    await _pumpRoom(tester, harness, initial: started);

    harness.clock.advance(const Duration(minutes: 2));
    await harness.provider.synchronizeSession(
      'group-1',
      started.session.id,
      userUid: 'creator-1',
    );
    await _pumpFrames(tester);
    expect(find.text('Focus'), findsOneWidget);
    expect(find.text('01:00'), findsOneWidget);
    expect(find.text('Running'), findsOneWidget);
  });

  testWidgets('foreground resume catches up from the timestamp anchor', (
    tester,
  ) async {
    final harness = await _harness();
    _disposeAfterTest(tester, harness);
    final started = await harness.provider.startSession(
      'group-1',
      harness.snapshot.session.id,
      userUid: 'creator-1',
      expectedVersion: 0,
    );
    await _pumpRoom(tester, harness, initial: started);

    harness.clock.advance(const Duration(days: 2, minutes: 1));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _pumpFrames(tester);
    _expectStatus(tester, 'Session complete');
    expect(find.text('00:00'), findsOneWidget);
    expect(harness.provider.synchronizeCalls, 1);
  });

  testWidgets('stale version refreshes the timer from provider state', (
    tester,
  ) async {
    final harness = await _harness(staleOnStart: true);
    _disposeAfterTest(tester, harness);
    await _pumpRoom(tester, harness);

    await tester.tap(find.byKey(const ValueKey('focus-session-control-start')));
    await _pumpFrames(tester, count: 12);
    expect(find.text('Running'), findsOneWidget);
    expect(
      find.text(
        'The session changed elsewhere. The latest timer state was loaded.',
      ),
      findsOneWidget,
    );
    expect(harness.provider.synchronizeCalls, greaterThan(0));
  });

  testWidgets('group membership revocation shows unavailable and retry state', (
    tester,
  ) async {
    final harness = await _harness(
      currentUserId: 'member-1',
      membershipCheckInterval: const Duration(milliseconds: 10),
    );
    _disposeAfterTest(tester, harness);
    final joined = await harness.provider.joinSession(
      'group-1',
      harness.snapshot.session.id,
      userUid: 'member-1',
    );
    await _pumpRoom(
      tester,
      harness,
      initial: joined,
      currentUserId: 'member-1',
    );
    await harness.groups.leaveGroup('group-1', userId: 'member-1');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _pumpFrames(tester, count: 30);

    expect(find.text('Group member access required'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('focus-session-room-retry')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('focus-session-room-retry')));
    await _pumpFrames(tester);
    expect(find.text('Group member access required'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('focus-session-control-pause')),
      findsNothing,
    );
  });

  testWidgets('creator controls cannot submit concurrent start operations', (
    tester,
  ) async {
    final harness = await _harness();
    _disposeAfterTest(tester, harness);
    await _pumpRoom(tester, harness);
    final start = tester.widget<FilledButton>(
      find.byKey(const ValueKey('focus-session-control-start')),
    );
    start.onPressed!();
    start.onPressed!();
    await _pumpFrames(tester, count: 12);
    expect(harness.provider.startCalls, 1);
    expect(harness.provider.lastControlSnapshot?.session.version, 1);
    expect(
      harness.provider.lastControlSnapshot?.session.status,
      FocusSessionStatus.running,
    );
  });
}

Future<_Harness> _harness({
  bool repeatCycles = false,
  String currentUserId = 'creator-1',
  Duration membershipCheckInterval = const Duration(seconds: 1),
  bool staleOnStart = false,
}) async {
  final groups = focusTestGroups();
  final group = (await groups.getGroupById('group-1'))!;
  final clock = _MutableClock(DateTime.utc(2026, 12, 11, 15));
  final provider = _RoomTestProvider(
    studyGroupProvider: groups,
    clock: clock.call,
    membershipCheckInterval: membershipCheckInterval,
    staleOnStart: staleOnStart,
  );
  final snapshot = await provider.createSession(
    FocusSessionDraft(
      groupId: 'group-1',
      creatorUid: 'creator-1',
      name: 'Deep Work',
      focusDuration: const Duration(minutes: 1),
      breakDuration: const Duration(minutes: 1),
      repeatCycles: repeatCycles,
    ),
    userUid: 'creator-1',
  );
  return _Harness(
    groups: groups,
    group: group,
    clock: clock,
    provider: provider,
    snapshot: snapshot,
    currentUserId: currentUserId,
  );
}

Future<void> _pumpRoom(
  WidgetTester tester,
  _Harness harness, {
  FocusSessionSnapshot? initial,
  String? currentUserId,
  bool isDemoData = true,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: FocusSessionRoomScreen(
        group: harness.group,
        currentUserId: currentUserId ?? harness.currentUserId,
        provider: harness.provider,
        initialSnapshot: initial ?? harness.snapshot,
        isDemoData: isDemoData,
        clock: harness.clock.call,
      ),
    ),
  );
  await _pumpFrames(tester);
}

void _disposeAfterTest(WidgetTester tester, _Harness harness) {
  addTearDown(() async {
    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    await harness.dispose();
  });
}

void _expectStatus(WidgetTester tester, String status) {
  final text = tester.widget<Text>(
    find.byKey(const ValueKey('focus-session-status')),
  );
  expect(text.data, status);
}

Future<void> _pumpFrames(
  WidgetTester tester, {
  int count = 6,
  Duration duration = const Duration(milliseconds: 20),
}) async {
  for (var index = 0; index < count; index++) {
    await tester.pump(duration);
  }
}

class _Harness {
  const _Harness({
    required this.groups,
    required this.group,
    required this.clock,
    required this.provider,
    required this.snapshot,
    required this.currentUserId,
  });

  final SampleStudyGroupProvider groups;
  final StudyGroup group;
  final _MutableClock clock;
  final _RoomTestProvider provider;
  final FocusSessionSnapshot snapshot;
  final String currentUserId;

  Future<void> dispose() => provider.dispose();
}

class _MutableClock {
  _MutableClock(this.current);
  DateTime current;
  DateTime call() => current;
  void advance(Duration duration) => current = current.add(duration);
}

class _RoomTestProvider extends SampleFocusSessionProvider {
  _RoomTestProvider({
    required super.studyGroupProvider,
    required super.clock,
    required super.membershipCheckInterval,
    required this.staleOnStart,
  });

  final bool staleOnStart;
  bool failNextWatch = false;
  bool failNextPresence = false;
  int synchronizeCalls = 0;
  int startCalls = 0;
  FocusSessionSnapshot? lastControlSnapshot;
  int leaveCalls = 0;
  final presenceUpdates = <bool>[];
  FocusSessionSnapshot? lastLeaveSnapshot;

  @override
  Future<FocusSessionSnapshot> updatePresence(
    String groupId,
    String sessionId, {
    required String userUid,
    required bool online,
  }) {
    presenceUpdates.add(online);
    if (failNextPresence) {
      failNextPresence = false;
      return Future.error(const FocusSessionOfflineException());
    }
    return super.updatePresence(
      groupId,
      sessionId,
      userUid: userUid,
      online: online,
    );
  }

  @override
  Stream<FocusSessionSnapshot> watchSession(
    String groupId,
    String sessionId, {
    required String userUid,
  }) {
    if (failNextWatch) {
      failNextWatch = false;
      return Stream.error(StateError('temporary stream error'));
    }
    return super.watchSession(groupId, sessionId, userUid: userUid);
  }

  @override
  Future<FocusSessionSnapshot> leaveSession(
    String groupId,
    String sessionId, {
    required String userUid,
  }) async {
    leaveCalls++;
    final result = await super.leaveSession(
      groupId,
      sessionId,
      userUid: userUid,
    );
    lastLeaveSnapshot = result;
    return result;
  }

  @override
  Future<FocusSessionSnapshot> synchronizeSession(
    String groupId,
    String sessionId, {
    required String userUid,
  }) {
    synchronizeCalls++;
    return super.synchronizeSession(groupId, sessionId, userUid: userUid);
  }

  @override
  Future<FocusSessionSnapshot> startSession(
    String groupId,
    String sessionId, {
    required String userUid,
    required int expectedVersion,
  }) async {
    startCalls++;
    final latest = await super.startSession(
      groupId,
      sessionId,
      userUid: userUid,
      expectedVersion: expectedVersion,
    );
    lastControlSnapshot = latest;
    if (!staleOnStart) return latest;
    throw FocusSessionStaleVersionException(
      expectedVersion,
      latest.session.version,
    );
  }
}
