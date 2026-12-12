import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/focus_timer/models/focus_participant.dart';
import 'package:focus_n_flow/features/focus_timer/models/focus_session.dart';
import 'package:focus_n_flow/features/focus_timer/models/focus_session_draft.dart';
import 'package:focus_n_flow/features/focus_timer/models/focus_session_snapshot.dart';
import 'package:focus_n_flow/features/focus_timer/providers/focus_session_provider.dart';
import 'package:focus_n_flow/features/focus_timer/screens/create_focus_session_screen.dart';
import 'package:focus_n_flow/features/focus_timer/screens/focus_session_lobby_screen.dart';
import 'package:focus_n_flow/features/focus_timer/screens/focus_session_room_screen.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group.dart';

void main() {
  testWidgets('shows loading, empty, error and retry states', (tester) async {
    final provider = _FakeFocusProvider();
    await _pump(tester, provider);
    expect(find.byKey(const ValueKey('focus-session-loading')), findsOneWidget);
    provider.emit(const []);
    await tester.pumpAndSettle();
    expect(find.text('No focus sessions yet'), findsOneWidget);

    provider.fail(StateError('temporary'));
    await tester.pumpAndSettle();
    expect(find.text('Sessions unavailable'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('focus-session-retry')));
    await tester.pump();
    expect(provider.watchCalls, 2);
    provider.emit(const []);
    await tester.pumpAndSettle();
    provider.close();
  });

  testWidgets('lists session details and joins with group and user identity', (
    tester,
  ) async {
    final provider = _FakeFocusProvider();
    await _pump(tester, provider);
    final snapshot = _snapshot('session-1');
    provider.emit([snapshot]);
    await tester.pumpAndSettle();
    expect(find.text('Deep Work'), findsOneWidget);
    expect(find.text('Created by creator-1'), findsOneWidget);
    expect(find.textContaining('25 min focus'), findsOneWidget);
    expect(find.text('1 participants'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('focus-session-sample-notice')),
      findsOneWidget,
    );

    await tester.tap(
      find.byKey(const ValueKey('focus-session-action-session-1')),
    );
    await _pumpRoute(tester);
    expect(provider.joinedGroupId, 'group-1');
    expect(provider.joinedSessionId, 'session-1');
    expect(provider.joinedUserId, 'member-1');
    expect(find.byType(FocusSessionRoomScreen), findsOneWidget);
    final room = tester.widget<FocusSessionRoomScreen>(
      find.byType(FocusSessionRoomScreen),
    );
    expect(room.group.id, 'group-1');
    expect(room.currentUserId, 'member-1');
    expect(room.provider, same(provider));
    await tester.tap(find.byKey(const ValueKey('focus-session-room-back')));
    await _pumpRoute(tester);
    await provider.close();
  });

  testWidgets('prevents rapid duplicate join taps', (tester) async {
    final provider = _FakeFocusProvider()..joinCompleter = Completer<void>();
    await _pump(tester, provider);
    provider.emit([_snapshot('session-1')]);
    await tester.pumpAndSettle();
    final action = find.byKey(const ValueKey('focus-session-action-session-1'));
    await tester.tap(action);
    await tester.pump();
    await tester.tap(action);
    await tester.pump();
    expect(provider.joinCalls, 1);
    expect(find.byType(CircularProgressIndicator), findsWidgets);
    provider.joinCompleter!.complete();
    await _pumpRoute(tester);
    expect(find.byType(FocusSessionRoomScreen), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('focus-session-room-back')));
    await _pumpRoute(tester);
    await provider.close();
  });

  testWidgets('prevents concurrent joins to different sessions', (
    tester,
  ) async {
    final provider = _FakeFocusProvider()..joinCompleter = Completer<void>();
    await _pump(tester, provider);
    provider.emit([_snapshot('session-1'), _snapshot('session-2')]);
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('focus-session-action-session-1')),
    );
    await tester.pump();
    final secondAction = tester.widget<OutlinedButton>(
      find.byKey(const ValueKey('focus-session-action-session-2')),
    );
    expect(secondAction.onPressed, isNull);
    final createAction = tester.widget<FloatingActionButton>(
      find.byKey(const ValueKey('focus-session-create-action')),
    );
    expect(createAction.onPressed, isNull);
    expect(provider.joinCalls, 1);
    provider.joinCompleter!.complete();
    await _pumpRoute(tester);
    await tester.tap(find.byKey(const ValueKey('focus-session-room-back')));
    await _pumpRoute(tester);
    await provider.close();
  });

  testWidgets('rapid create taps open one form route', (tester) async {
    final provider = _FakeFocusProvider();
    await _pump(tester, provider);
    final create = tester.widget<FloatingActionButton>(
      find.byKey(const ValueKey('focus-session-create-action')),
    );
    create.onPressed!();
    create.onPressed!();
    await tester.pumpAndSettle();
    expect(find.byType(CreateFocusSessionScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await provider.close();
  });

  testWidgets('shows membership errors when joining is denied', (tester) async {
    final provider = _FakeFocusProvider()
      ..joinError = const FocusSessionUnauthorizedException(
        'group-1',
        'member-1',
      );
    await _pump(tester, provider);
    provider.emit([_snapshot('session-1')]);
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('focus-session-action-session-1')),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('You no longer have access to this study group.'),
      findsOneWidget,
    );
    expect(find.byType(FocusSessionLobbyScreen), findsOneWidget);
    await provider.close();
  });

  testWidgets('create form validates durations and submits the current user', (
    tester,
  ) async {
    final provider = _FakeFocusProvider();
    await _pump(tester, provider);
    await tester.tap(find.byKey(const ValueKey('focus-session-create-action')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('focus-session-create-submit')),
    );
    await tester.tap(find.byKey(const ValueKey('focus-session-create-submit')));
    await tester.pumpAndSettle();
    expect(find.text('Enter a session name.'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('focus-session-name')),
      '  Deep work  ',
    );
    await tester.enterText(
      find.byKey(const ValueKey('focus-session-focus-minutes')),
      '0',
    );
    await tester.enterText(
      find.byKey(const ValueKey('focus-session-break-minutes')),
      '5',
    );
    await tester.tap(find.byKey(const ValueKey('focus-session-create-submit')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Choose between'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('focus-session-focus-minutes')),
      '25',
    );
    await tester.tap(find.byKey(const ValueKey('focus-session-create-submit')));
    await tester.pumpAndSettle();
    expect(provider.createdDraft?.name, 'Deep work');
    expect(provider.createdDraft?.groupId, 'group-1');
    expect(provider.createdDraft?.creatorUid, 'member-1');
    expect(provider.createdUserId, 'member-1');
    expect(find.byType(FocusSessionRoomScreen), findsOneWidget);
  });

  testWidgets('create provider access errors keep the form open', (
    tester,
  ) async {
    final provider = _FakeFocusProvider()
      ..createError = const FocusSessionUnauthorizedException(
        'group-1',
        'member-1',
      );
    await tester.pumpWidget(
      MaterialApp(
        home: CreateFocusSessionScreen(
          group: _group(),
          currentUserId: 'member-1',
          provider: provider,
        ),
      ),
    );
    await tester.enterText(
      find.byKey(const ValueKey('focus-session-name')),
      'Deep work',
    );
    await tester.ensureVisible(
      find.byKey(const ValueKey('focus-session-create-submit')),
    );
    await tester.tap(find.byKey(const ValueKey('focus-session-create-submit')));
    await tester.pumpAndSettle();
    expect(
      find.text('You no longer have access to create sessions for this group.'),
      findsOneWidget,
    );
    expect(find.byType(CreateFocusSessionScreen), findsOneWidget);
  });
}

Future<void> _pump(WidgetTester tester, _FakeFocusProvider provider) async {
  await tester.pumpWidget(
    MaterialApp(
      home: FocusSessionLobbyScreen(
        group: _group(),
        currentUserId: 'member-1',
        provider: provider,
      ),
    ),
  );
  await tester.pump();
}

Future<void> _pumpRoute(WidgetTester tester) async {
  for (var frame = 0; frame < 12; frame++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

StudyGroup _group() => StudyGroup(
  id: 'group-1',
  name: 'Algorithms Circle',
  description: 'Test group',
  subject: 'Algorithms',
  creatorId: 'creator-1',
  memberIds: const ['creator-1', 'member-1'],
  maxMembers: 6,
  createdAt: DateTime.utc(2026),
);

FocusSessionSnapshot _snapshot(
  String id, {
  List<FocusParticipant>? participants,
}) {
  final session = FocusSession(
    id: id,
    groupId: 'group-1',
    creatorUid: 'creator-1',
    name: 'Deep Work',
    status: FocusSessionStatus.waiting,
    phase: FocusSessionPhase.waiting,
    focusDuration: const Duration(minutes: 25),
    breakDuration: const Duration(minutes: 5),
    repeatCycles: false,
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
  );
  return FocusSessionSnapshot(
    session: session,
    participants:
        participants ??
        [
          FocusParticipant(
            userUid: 'creator-1',
            joinedAt: DateTime.utc(2026),
            lastSeenAt: DateTime.utc(2026),
            presence: FocusParticipantPresence.online,
          ),
        ],
  );
}

class _FakeFocusProvider implements FocusSessionProvider {
  final StreamController<List<FocusSessionSnapshot>> updates =
      StreamController.broadcast();
  int watchCalls = 0;
  String? joinedGroupId;
  String? joinedSessionId;
  String? joinedUserId;
  String? createdUserId;
  FocusSessionDraft? createdDraft;
  Object? createError;
  Object? joinError;
  Completer<void>? joinCompleter;
  int joinCalls = 0;

  void emit(List<FocusSessionSnapshot> snapshots) => updates.add(snapshots);
  void fail(Object error) => updates.addError(error);
  Future<void> close() => updates.close();

  @override
  Stream<List<FocusSessionSnapshot>> watchSessions(
    String groupId, {
    required String userUid,
  }) {
    watchCalls++;
    return updates.stream;
  }

  @override
  Stream<FocusSessionSnapshot> watchSession(
    String groupId,
    String sessionId, {
    required String userUid,
  }) => Stream<FocusSessionSnapshot>.multi(
    (controller) => controller.add(_snapshot(sessionId)),
  );
  @override
  Future<FocusSessionSnapshot> createSession(
    FocusSessionDraft draft, {
    required String userUid,
  }) async {
    createdDraft = draft;
    createdUserId = userUid;
    if (createError != null) throw createError!;
    return _snapshot(
      'created-1',
      participants: [
        FocusParticipant(
          userUid: userUid,
          joinedAt: DateTime.utc(2026),
          lastSeenAt: DateTime.utc(2026),
          presence: FocusParticipantPresence.online,
        ),
      ],
    );
  }

  @override
  Future<FocusSessionSnapshot> joinSession(
    String groupId,
    String sessionId, {
    required String userUid,
  }) async {
    joinCalls++;
    if (joinCompleter != null) await joinCompleter!.future;
    if (joinError != null) throw joinError!;
    joinedGroupId = groupId;
    joinedSessionId = sessionId;
    joinedUserId = userUid;
    return _snapshot(
      sessionId,
      participants: [
        FocusParticipant(
          userUid: 'creator-1',
          joinedAt: DateTime.utc(2026),
          lastSeenAt: DateTime.utc(2026),
          presence: FocusParticipantPresence.online,
        ),
        FocusParticipant(
          userUid: userUid,
          joinedAt: DateTime.utc(2026),
          lastSeenAt: DateTime.utc(2026),
          presence: FocusParticipantPresence.online,
        ),
      ],
    );
  }

  @override
  Future<FocusSessionSnapshot> leaveSession(
    String groupId,
    String sessionId, {
    required String userUid,
  }) => throw UnimplementedError();
  @override
  Future<FocusSessionSnapshot> updatePresence(
    String groupId,
    String sessionId, {
    required String userUid,
    required bool online,
  }) => throw UnimplementedError();
  @override
  Future<FocusSessionSnapshot> startSession(
    String groupId,
    String sessionId, {
    required String userUid,
    required int expectedVersion,
  }) => throw UnimplementedError();
  @override
  Future<FocusSessionSnapshot> pauseSession(
    String groupId,
    String sessionId, {
    required String userUid,
    required int expectedVersion,
  }) => throw UnimplementedError();
  @override
  Future<FocusSessionSnapshot> resumeSession(
    String groupId,
    String sessionId, {
    required String userUid,
    required int expectedVersion,
  }) => throw UnimplementedError();
  @override
  Future<FocusSessionSnapshot> endSession(
    String groupId,
    String sessionId, {
    required String userUid,
    required int expectedVersion,
  }) => throw UnimplementedError();
  @override
  Future<FocusSessionSnapshot> synchronizeSession(
    String groupId,
    String sessionId, {
    required String userUid,
  }) => throw UnimplementedError();
}
