import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/focus_timer/models/focus_session_draft.dart';
import 'package:focus_n_flow/features/focus_timer/models/focus_session_snapshot.dart';
import 'package:focus_n_flow/features/focus_timer/providers/sample_focus_session_provider.dart';
import 'package:focus_n_flow/features/focus_timer/screens/focus_session_room_screen.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group.dart';
import 'package:focus_n_flow/features/study_groups/providers/sample_study_group_provider.dart';

import 'focus_timer_test_support.dart';

void main() {
  testWidgets('shows loading until the first authorized snapshot', (
    tester,
  ) async {
    final harness = await _harness();
    _disposeAfterTest(tester, harness);
    await tester.pumpWidget(_roomApp(harness));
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

  testWidgets('shows an error and recovers when the stream is retried', (
    tester,
  ) async {
    final harness = await _harness();
    _disposeAfterTest(tester, harness);
    harness.provider.failNextWatch = true;
    await tester.pumpWidget(_roomApp(harness));
    await _pumpFrames(tester);
    expect(find.text('Session unavailable'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('focus-session-room-retry')));
    await _pumpFrames(tester);
    expect(
      find.byKey(const ValueKey('focus-session-room-content')),
      findsOneWidget,
    );
  });

  testWidgets('renders group, session and participant information', (
    tester,
  ) async {
    final harness = await _harness();
    _disposeAfterTest(tester, harness);
    await tester.pumpWidget(_roomApp(harness));
    await _pumpFrames(tester);

    expect(find.text('Focus group'), findsOneWidget);
    expect(find.text('Deep Work'), findsOneWidget);
    expect(find.text('creator-1'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('Participants'), findsNWidgets(2));
    await tester.drag(
      find.byKey(const ValueKey('focus-session-room-content')),
      const Offset(0, -600),
    );
    await tester.pump();
    expect(
      find.byKey(const ValueKey('focus-session-room-sample-notice')),
      findsOneWidget,
    );
  });

  testWidgets('stream updates participant information', (tester) async {
    final harness = await _harness();
    _disposeAfterTest(tester, harness);
    await tester.pumpWidget(_roomApp(harness));
    await _pumpFrames(tester);

    await harness.provider.joinSession(
      'group-1',
      harness.snapshot.session.id,
      userUid: 'member-1',
    );
    await _pumpFrames(tester);
    expect(find.text('2'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('member-1'),
      160,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('member-1'), findsOneWidget);
  });

  testWidgets('countdown follows timestamp anchors without provider writes', (
    tester,
  ) async {
    final clock = _MutableClock(DateTime.utc(2026, 12, 11, 15));
    final harness = await _harness(clock: clock.call);
    _disposeAfterTest(tester, harness);
    final running = await harness.provider.startSession(
      'group-1',
      harness.snapshot.session.id,
      userUid: 'creator-1',
      expectedVersion: 0,
    );
    await tester.pumpWidget(_roomApp(harness, initial: running));
    await _pumpFrames(tester);

    expect(find.text('Focus'), findsOneWidget);
    expect(find.text('01:00'), findsOneWidget);
    clock.advance(const Duration(seconds: 11));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('00:49'), findsOneWidget);
    expect(harness.provider.synchronizeCalls, 0);

    clock.advance(const Duration(seconds: 50));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Break'), findsOneWidget);
    expect(find.text('00:59'), findsOneWidget);
    expect(harness.provider.synchronizeCalls, 0);
  });
}

Widget _roomApp(_Harness harness, {FocusSessionSnapshot? initial}) =>
    MaterialApp(
      home: FocusSessionRoomScreen(
        group: harness.group,
        currentUserId: 'creator-1',
        provider: harness.provider,
        initialSnapshot: initial ?? harness.snapshot,
        clock: harness.clock.call,
      ),
    );

Future<_Harness> _harness({DateTime Function()? clock}) async {
  final timerClock = _MutableClock(DateTime.utc(2026, 12, 11, 15));
  final groups = focusTestGroups();
  final group = (await groups.getGroupById('group-1'))!;
  final provider = _RoomProvider(
    studyGroupProvider: groups,
    clock: clock ?? timerClock.call,
  );
  final snapshot = await provider.createSession(
    FocusSessionDraft(
      groupId: 'group-1',
      creatorUid: 'creator-1',
      name: 'Deep Work',
      focusDuration: const Duration(minutes: 1),
      breakDuration: const Duration(minutes: 1),
      repeatCycles: false,
    ),
    userUid: 'creator-1',
  );
  return _Harness(
    groups: groups,
    group: group,
    provider: provider,
    snapshot: snapshot,
    clock: clock ?? timerClock.call,
  );
}

void _disposeAfterTest(WidgetTester tester, _Harness harness) {
  addTearDown(() async {
    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    await harness.provider.dispose();
  });
}

Future<void> _pumpFrames(WidgetTester tester) async {
  for (var frame = 0; frame < 8; frame++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

class _Harness {
  const _Harness({
    required this.groups,
    required this.group,
    required this.provider,
    required this.snapshot,
    required this.clock,
  });

  final SampleStudyGroupProvider groups;
  final StudyGroup group;
  final _RoomProvider provider;
  final FocusSessionSnapshot snapshot;
  final DateTime Function() clock;
}

class _MutableClock {
  _MutableClock(this.current);

  DateTime current;

  DateTime call() => current;

  void advance(Duration duration) => current = current.add(duration);
}

class _RoomProvider extends SampleFocusSessionProvider {
  _RoomProvider({required super.studyGroupProvider, super.clock})
    : super(membershipCheckInterval: const Duration(days: 1));

  bool failNextWatch = false;
  int synchronizeCalls = 0;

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
  Future<FocusSessionSnapshot> synchronizeSession(
    String groupId,
    String sessionId, {
    required String userUid,
  }) {
    synchronizeCalls++;
    return super.synchronizeSession(groupId, sessionId, userUid: userUid);
  }
}
