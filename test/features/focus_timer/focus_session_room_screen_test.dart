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
    expect(find.text('creator-1'), findsNWidgets(2));
    expect(find.text('1'), findsOneWidget);
    expect(find.text('Participants'), findsNWidgets(2));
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
    expect(find.text('member-1'), findsOneWidget);
  });
}

Widget _roomApp(_Harness harness) => MaterialApp(
  home: FocusSessionRoomScreen(
    group: harness.group,
    currentUserId: 'creator-1',
    provider: harness.provider,
    initialSnapshot: harness.snapshot,
  ),
);

Future<_Harness> _harness() async {
  final groups = focusTestGroups();
  final group = (await groups.getGroupById('group-1'))!;
  final provider = _RoomProvider(studyGroupProvider: groups);
  final snapshot = await provider.createSession(
    FocusSessionDraft(
      groupId: 'group-1',
      creatorUid: 'creator-1',
      name: 'Deep Work',
      focusDuration: const Duration(minutes: 25),
      breakDuration: const Duration(minutes: 5),
      repeatCycles: false,
    ),
    userUid: 'creator-1',
  );
  return _Harness(
    groups: groups,
    group: group,
    provider: provider,
    snapshot: snapshot,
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
  });

  final SampleStudyGroupProvider groups;
  final StudyGroup group;
  final _RoomProvider provider;
  final FocusSessionSnapshot snapshot;
}

class _RoomProvider extends SampleFocusSessionProvider {
  _RoomProvider({required super.studyGroupProvider});

  bool failNextWatch = false;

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
}
