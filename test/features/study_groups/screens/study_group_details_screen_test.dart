import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/group_chat/models/chat_message.dart';
import 'package:focus_n_flow/features/group_chat/providers/group_chat_provider.dart';
import 'package:focus_n_flow/features/group_chat/providers/sample_group_chat_provider.dart';
import 'package:focus_n_flow/features/group_chat/screens/group_chat_screen.dart';
import 'package:focus_n_flow/features/focus_timer/providers/sample_focus_session_provider.dart';
import 'package:focus_n_flow/features/focus_timer/screens/focus_session_lobby_screen.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group_draft.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group_location.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group_meeting_schedule.dart';
import 'package:focus_n_flow/features/study_groups/providers/study_group_provider.dart';
import 'package:focus_n_flow/features/study_groups/screens/study_group_details_screen.dart';
import 'package:focus_n_flow/features/study_groups/screens/study_group_discovery_screen.dart';
import 'package:focus_n_flow/features/study_sessions/providers/sample_study_session_provider.dart';
import 'package:focus_n_flow/features/study_sessions/screens/study_session_list_screen.dart';

void main() {
  testWidgets('renders group, creator, membership and local meeting info', (
    tester,
  ) async {
    final startUtc = DateTime.utc(2027, 1, 12, 15);
    final endUtc = DateTime.utc(2027, 1, 12, 16);
    final group = _group(
      meetingLocation: StudyGroupLocation(
        label: 'Engineering Library, Room 204',
      ),
      meetingSchedule: StudyGroupMeetingSchedule(
        startsAt: startUtc,
        endsAt: endUtc,
      ),
    );

    await _pumpDetails(tester, group, currentUserId: 'student-1');

    expect(find.text('Algorithms Study Circle'), findsOneWidget);
    expect(find.text('Data Structures and Algorithms'), findsOneWidget);
    expect(find.text('Work through graph problems together.'), findsOneWidget);
    expect(find.text('professor-sample-1'), findsOneWidget);
    expect(find.text('3 of 6'), findsOneWidget);
    expect(find.text('Engineering Library, Room 204'), findsOneWidget);
    final localStart = startUtc.toLocal();
    final localEnd = endUtc.toLocal();
    final localizations = MaterialLocalizations.of(
      tester.element(find.byType(StudyGroupDetailsScreen)),
    );
    final expectedDate = localizations.formatFullDate(localStart);
    final expectedStart = localizations.formatTimeOfDay(
      TimeOfDay.fromDateTime(localStart),
    );
    final expectedEnd = localizations.formatTimeOfDay(
      TimeOfDay.fromDateTime(localEnd),
    );
    expect(find.textContaining(expectedDate), findsOneWidget);
    expect(find.textContaining(expectedStart), findsOneWidget);
    expect(find.textContaining(expectedEnd), findsOneWidget);
    expect(find.text('Leave Group'), findsOneWidget);
  });

  testWidgets('shows helpful values when location and schedule are absent', (
    tester,
  ) async {
    await _pumpDetails(tester, _group());

    expect(find.text('Not provided'), findsOneWidget);
    expect(find.text('Not scheduled'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('study-group-detail-schedule')),
      findsNothing,
    );
  });

  testWidgets(
    'member and creator can open study sessions with correct identity',
    (tester) async {
      final group = _group();
      final provider = _FakeProvider([group]);
      final sessionProvider = SampleStudySessionProvider(
        studyGroupProvider: provider,
        initialSessions: const [],
      );
      await _pumpDetails(
        tester,
        group,
        provider: provider,
        sessionProvider: sessionProvider,
        currentUserId: 'student-1',
      );

      expect(
        find.byKey(const ValueKey('study-group-open-sessions')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('study-group-open-sessions')));
      await tester.pumpAndSettle();

      final route = tester.widget<StudySessionListScreen>(
        find.byType(StudySessionListScreen),
      );
      expect(route.group.id, group.id);
      expect(route.currentUserId, 'student-1');
      expect(route.provider, same(sessionProvider));
      expect(find.text('No sessions yet'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      await _pumpDetails(
        tester,
        group,
        provider: provider,
        sessionProvider: sessionProvider,
        currentUserId: group.creatorId,
      );
      expect(
        find.byKey(const ValueKey('study-group-open-sessions')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('study-group-open-sessions')));
      await tester.pumpAndSettle();
      final creatorRoute = tester.widget<StudySessionListScreen>(
        find.byType(StudySessionListScreen),
      );
      expect(creatorRoute.group.id, group.id);
      expect(creatorRoute.currentUserId, group.creatorId);
      expect(creatorRoute.provider, same(sessionProvider));
    },
  );

  testWidgets('nonmember does not get a study sessions action', (tester) async {
    await _pumpDetails(tester, _group(), currentUserId: 'outsider');
    expect(
      find.byKey(const ValueKey('study-group-open-sessions')),
      findsNothing,
    );
  });

  testWidgets('member opens shared focus lobby with group and user identity', (
    tester,
  ) async {
    final group = _group();
    final groupProvider = _FakeProvider([group]);
    final focusProvider = SampleFocusSessionProvider(
      studyGroupProvider: groupProvider,
    );
    addTearDown(focusProvider.dispose);
    await _pumpDetails(
      tester,
      group,
      provider: groupProvider,
      focusSessionProvider: focusProvider,
      currentUserId: 'student-1',
    );

    expect(
      find.byKey(const ValueKey('study-group-open-focus-sessions')),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(const ValueKey('study-group-open-focus-sessions')),
    );
    await tester.pumpAndSettle();
    final lobby = tester.widget<FocusSessionLobbyScreen>(
      find.byType(FocusSessionLobbyScreen),
    );
    expect(lobby.group.id, group.id);
    expect(lobby.currentUserId, 'student-1');
    expect(lobby.provider, same(focusProvider));
    expect(focusProvider.studyGroupProvider, same(groupProvider));
  });

  testWidgets('nonmember cannot open shared focus lobby', (tester) async {
    final group = _group();
    await _pumpDetails(tester, group, currentUserId: 'outsider');
    expect(
      find.byKey(const ValueKey('study-group-open-focus-sessions')),
      findsNothing,
    );
  });

  testWidgets('group creator can open the shared focus lobby', (tester) async {
    final group = _group();
    final groupProvider = _FakeProvider([group]);
    final focusProvider = SampleFocusSessionProvider(
      studyGroupProvider: groupProvider,
    );
    addTearDown(focusProvider.dispose);
    await _pumpDetails(
      tester,
      group,
      provider: groupProvider,
      focusSessionProvider: focusProvider,
      currentUserId: group.creatorId,
    );

    await tester.tap(
      find.byKey(const ValueKey('study-group-open-focus-sessions')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(FocusSessionLobbyScreen), findsOneWidget);
    final lobby = tester.widget<FocusSessionLobbyScreen>(
      find.byType(FocusSessionLobbyScreen),
    );
    expect(lobby.currentUserId, group.creatorId);
    expect(lobby.provider, same(focusProvider));
  });

  testWidgets('membership is rechecked before opening sessions', (
    tester,
  ) async {
    final group = _group();
    final provider = _FakeProvider([group]);
    final sessions = SampleStudySessionProvider(
      studyGroupProvider: provider,
      initialSessions: const [],
    );
    await _pumpDetails(
      tester,
      group,
      provider: provider,
      sessionProvider: sessions,
    );
    provider.groups[0] = _copyWithMembers(
      group,
      group.memberIds.where((member) => member != 'student-1'),
    );

    await tester.tap(find.byKey(const ValueKey('study-group-open-sessions')));
    await tester.pumpAndSettle();

    expect(find.byType(StudySessionListScreen), findsNothing);
    expect(
      find.text('You are no longer a member of this study group.'),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('study-group-open-sessions')),
      findsNothing,
    );
  });

  testWidgets('direct nonmember session navigation is denied by provider', (
    tester,
  ) async {
    final group = _group();
    final groupProvider = _FakeProvider([group]);
    final sessions = SampleStudySessionProvider(
      studyGroupProvider: groupProvider,
      initialSessions: const [],
    );
    tester.view.physicalSize = const Size(430, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: StudySessionListScreen(
          group: group,
          currentUserId: 'outsider',
          provider: sessions,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Group member access required'), findsOneWidget);
    expect(find.byKey(const ValueKey('study-session-create')), findsNothing);
  });

  testWidgets('nonmember can join a group with available seats', (
    tester,
  ) async {
    final provider = _FakeProvider([_group()]);
    await _pumpDetails(
      tester,
      _group(),
      provider: provider,
      currentUserId: 'student-new',
    );

    final button = tester.widget<FilledButton>(
      find.byKey(const ValueKey('study-group-membership-action')),
    );
    expect(find.text('Join Group'), findsOneWidget);
    expect(button.onPressed, isNotNull);
  });

  testWidgets('full group has disabled Join action', (tester) async {
    final full = _group(
      memberIds: const ['professor-sample-1', 'student-1', 'student-2'],
      maxMembers: 3,
    );
    await _pumpDetails(tester, full, currentUserId: 'student-new');

    final button = tester.widget<FilledButton>(
      find.byKey(const ValueKey('study-group-membership-action')),
    );
    expect(find.text('Join Group'), findsOneWidget);
    expect(button.onPressed, isNull);
    expect(find.text('This group is full.'), findsOneWidget);
  });

  testWidgets('existing member can leave', (tester) async {
    await _pumpDetails(tester, _group(), currentUserId: 'student-1');

    final button = tester.widget<FilledButton>(
      find.byKey(const ValueKey('study-group-membership-action')),
    );
    expect(find.text('Leave Group'), findsOneWidget);
    expect(button.onPressed, isNotNull);
  });

  testWidgets('creator sees Creator status and cannot leave', (tester) async {
    await _pumpDetails(tester, _group(), currentUserId: 'professor-sample-1');

    final button = tester.widget<FilledButton>(
      find.byKey(const ValueKey('study-group-membership-action')),
    );
    expect(find.text('Creator'), findsOneWidget);
    expect(button.onPressed, isNull);
  });

  testWidgets('a current member opens the chat with group and user identity', (
    tester,
  ) async {
    final group = _group();
    final studyGroupProvider = _FakeProvider([group]);
    final chatProvider = _CapturingChatProvider();
    await _pumpDetails(
      tester,
      group,
      provider: studyGroupProvider,
      chatProvider: chatProvider,
      currentUserId: 'student-1',
    );

    expect(find.text('Open Group Chat'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('study-group-open-chat')));
    await tester.pumpAndSettle();

    final chatScreen = tester.widget<GroupChatScreen>(
      find.byType(GroupChatScreen),
    );
    expect(chatScreen.group.id, group.id);
    expect(chatScreen.currentUserId, 'student-1');
    expect(chatScreen.provider, same(chatProvider));
    expect(chatProvider.watchedGroupId, group.id);
    expect(chatProvider.watchedUserId, 'student-1');
    expect(studyGroupProvider.lookupCalls, 1);
  });

  testWidgets('the group creator can open chat', (tester) async {
    final group = _group();
    final chatProvider = _CapturingChatProvider();
    await _pumpDetails(
      tester,
      group,
      chatProvider: chatProvider,
      currentUserId: group.creatorId,
    );

    expect(find.text('Creator'), findsOneWidget);
    expect(find.text('Open Group Chat'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('study-group-open-chat')));
    await tester.pumpAndSettle();

    expect(find.byType(GroupChatScreen), findsOneWidget);
    expect(chatProvider.watchedUserId, group.creatorId);
  });

  testWidgets('nonmember has no chat action in details', (tester) async {
    await _pumpDetails(tester, _group(), currentUserId: 'outsider');

    expect(find.byKey(const ValueKey('study-group-open-chat')), findsNothing);
  });

  testWidgets('a stale member snapshot cannot open chat after leaving', (
    tester,
  ) async {
    final original = _group();
    final current = _group(
      memberIds: const ['professor-sample-1', 'student-2'],
    );
    final studyGroupProvider = _FakeProvider([current]);
    final chatProvider = _CapturingChatProvider();
    await _pumpDetails(
      tester,
      original,
      provider: studyGroupProvider,
      chatProvider: chatProvider,
      currentUserId: 'student-1',
    );

    await tester.tap(find.byKey(const ValueKey('study-group-open-chat')));
    await tester.pumpAndSettle();

    expect(find.byType(GroupChatScreen), findsNothing);
    expect(
      find.text('You are no longer a member of this study group.'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('study-group-open-chat')), findsNothing);
    expect(chatProvider.watchCalls, 0);
  });

  testWidgets('successful join updates counts and action immediately', (
    tester,
  ) async {
    final group = _group();
    final provider = _FakeProvider([group]);
    await _pumpDetails(
      tester,
      group,
      provider: provider,
      currentUserId: 'student-new',
    );

    await tester.tap(
      find.byKey(const ValueKey('study-group-membership-action')),
    );
    await tester.pumpAndSettle();

    expect(provider.joinCalls, 1);
    expect(provider.lastUserId, 'student-new');
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('study-group-detail-member-count')),
        matching: find.text('4 of 6'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('study-group-detail-available-seats')),
        matching: find.text('2'),
      ),
      findsOneWidget,
    );
    expect(find.text('Leave Group'), findsOneWidget);
    expect(find.text('You joined "Algorithms Study Circle".'), findsOneWidget);
  });

  testWidgets('successful leave updates counts and action immediately', (
    tester,
  ) async {
    final group = _group();
    final provider = _FakeProvider([group]);
    await _pumpDetails(
      tester,
      group,
      provider: provider,
      currentUserId: 'student-1',
    );

    await tester.tap(
      find.byKey(const ValueKey('study-group-membership-action')),
    );
    await tester.pumpAndSettle();

    expect(provider.leaveCalls, 1);
    expect(provider.lastUserId, 'student-1');
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('study-group-detail-member-count')),
        matching: find.text('2 of 6'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('study-group-detail-available-seats')),
        matching: find.text('4'),
      ),
      findsOneWidget,
    );
    expect(find.text('Join Group'), findsOneWidget);
    expect(find.text('You left "Algorithms Study Circle".'), findsOneWidget);
  });

  testWidgets(
    'provider error displays feedback and leaves snapshot unchanged',
    (tester) async {
      final provider = _FakeProvider([
        _group(),
      ], onJoin: (_, _) async => throw StateError('network unavailable'));
      await _pumpDetails(
        tester,
        _group(),
        provider: provider,
        currentUserId: 'student-new',
      );

      await tester.tap(
        find.byKey(const ValueKey('study-group-membership-action')),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Could not join the study group. Please try again.'),
        findsOneWidget,
      );
      expect(find.text('3 of 6'), findsOneWidget);
      expect(find.text('Join Group'), findsOneWidget);
    },
  );

  testWidgets('repeated taps while joining produce only one provider call', (
    tester,
  ) async {
    final completer = Completer<StudyGroup>();
    final provider = _FakeProvider([
      _group(),
    ], onJoin: (_, _) => completer.future);
    await _pumpDetails(
      tester,
      _group(),
      provider: provider,
      currentUserId: 'student-new',
    );

    final action = find.byKey(const ValueKey('study-group-membership-action'));
    await tester.tap(action);
    await tester.pump();
    expect(provider.joinCalls, 1);
    expect(tester.widget<FilledButton>(action).onPressed, isNull);

    // Attempt another tap while the first provider request is pending.
    await tester.tap(action, warnIfMissed: false);
    await tester.pump();
    expect(provider.joinCalls, 1);

    completer.complete(
      _copyWithMembers(_group(), [
        'professor-sample-1',
        'student-1',
        'student-2',
        'student-new',
      ]),
    );
    await tester.pumpAndSettle();
    expect(find.text('Leave Group'), findsOneWidget);
  });

  testWidgets('leave provider error preserves membership and shows feedback', (
    tester,
  ) async {
    final provider = _FakeProvider([
      _group(),
    ], onLeave: (_, _) async => throw StateError('network unavailable'));
    await _pumpDetails(
      tester,
      _group(),
      provider: provider,
      currentUserId: 'student-1',
    );

    await tester.tap(
      find.byKey(const ValueKey('study-group-membership-action')),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Could not leave the study group. Please try again.'),
      findsOneWidget,
    );
    expect(find.text('3 of 6'), findsOneWidget);
    expect(find.text('Leave Group'), findsOneWidget);
  });

  testWidgets('successful membership change notifies its host', (tester) async {
    var changed = false;
    final group = _group();
    await _pumpDetails(
      tester,
      group,
      provider: _FakeProvider([group]),
      currentUserId: 'student-new',
      onMembershipChanged: () => changed = true,
    );

    await tester.tap(
      find.byKey(const ValueKey('study-group-membership-action')),
    );
    await tester.pumpAndSettle();

    expect(changed, isTrue);
  });

  testWidgets('back control preserves search and subject filter', (
    tester,
  ) async {
    final group = _group();
    final otherGroup = _group(
      id: 'group-2',
      name: 'Web Studio',
      subject: 'Web Development',
    );
    final provider = _FakeProvider([group, otherGroup]);
    final chatProvider = SampleGroupChatProvider(
      studyGroupProvider: provider,
      initialMessages: const [],
    );
    tester.view.physicalSize = const Size(430, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(useMaterial3: true),
        home: StudyGroupDiscoveryScreen(
          provider: provider,
          chatProvider: chatProvider,
          sessionProvider: SampleStudySessionProvider(
            studyGroupProvider: provider,
            initialSessions: const [],
          ),
          focusSessionProvider: SampleFocusSessionProvider(
            studyGroupProvider: provider,
          ),
          currentUserId: 'student-1',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('study-group-subject-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Data Structures and Algorithms').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('study-group-search')),
      'Work',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('study-group-card-group-1')));
    await tester.pumpAndSettle();

    expect(find.text('Group details'), findsOneWidget);
    final details = tester.widget<StudyGroupDetailsScreen>(
      find.byType(StudyGroupDetailsScreen),
    );
    expect(details.group, same(group));
    expect(details.provider, same(provider));
    expect(details.currentUserId, 'student-1');

    await tester.tap(find.byKey(const ValueKey('study-group-details-back')));
    await tester.pumpAndSettle();

    expect(find.text('Find your study group'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('study-group-search')))
          .controller!
          .text,
      'Work',
    );
    expect(
      tester
          .widget<DropdownButton<String>>(
            find.byKey(const ValueKey('study-group-subject-filter')),
          )
          .value,
      'Data Structures and Algorithms',
    );
    expect(find.text('1 group'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('study-group-card-group-2')),
      findsNothing,
    );
  });
}

Future<void> _pumpDetails(
  WidgetTester tester,
  StudyGroup group, {
  _FakeProvider? provider,
  GroupChatProvider? chatProvider,
  SampleStudySessionProvider? sessionProvider,
  SampleFocusSessionProvider? focusSessionProvider,
  String currentUserId = 'student-1',
  VoidCallback? onMembershipChanged,
}) async {
  tester.view.physicalSize = const Size(430, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final studyGroupProvider = provider ?? _FakeProvider([group]);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: StudyGroupDetailsScreen(
        group: group,
        provider: studyGroupProvider,
        chatProvider:
            chatProvider ??
            SampleGroupChatProvider(
              studyGroupProvider: studyGroupProvider,
              initialMessages: const [],
            ),
        sessionProvider:
            sessionProvider ??
            SampleStudySessionProvider(
              studyGroupProvider: studyGroupProvider,
              initialSessions: const [],
            ),
        focusSessionProvider:
            focusSessionProvider ??
            SampleFocusSessionProvider(studyGroupProvider: studyGroupProvider),
        currentUserId: currentUserId,
        onMembershipChanged: onMembershipChanged,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

StudyGroup _group({
  String id = 'group-1',
  String name = 'Algorithms Study Circle',
  String subject = 'Data Structures and Algorithms',
  String description = 'Work through graph problems together.',
  Iterable<String> memberIds = const [
    'professor-sample-1',
    'student-1',
    'student-2',
  ],
  int maxMembers = 6,
  StudyGroupLocation? meetingLocation,
  StudyGroupMeetingSchedule? meetingSchedule,
}) {
  return StudyGroup(
    id: id,
    name: name,
    description: description,
    subject: subject,
    creatorId: 'professor-sample-1',
    memberIds: memberIds,
    maxMembers: maxMembers,
    meetingLocation: meetingLocation,
    meetingSchedule: meetingSchedule,
    createdAt: DateTime.utc(2026, 12, 1),
  );
}

StudyGroup _copyWithMembers(StudyGroup group, Iterable<String> members) {
  return StudyGroup(
    id: group.id,
    name: group.name,
    description: group.description,
    subject: group.subject,
    creatorId: group.creatorId,
    memberIds: members,
    maxMembers: group.maxMembers,
    meetingLocation: group.meetingLocation,
    meetingSchedule: group.meetingSchedule,
    createdAt: group.createdAt,
  );
}

class _FakeProvider implements StudyGroupProvider {
  _FakeProvider(this.groups, {this.onJoin, this.onLeave});

  final List<StudyGroup> groups;
  final Future<StudyGroup> Function(String groupId, String userId)? onJoin;
  final Future<StudyGroup> Function(String groupId, String userId)? onLeave;
  int joinCalls = 0;
  int leaveCalls = 0;
  String? lastUserId;
  int lookupCalls = 0;

  @override
  Future<List<StudyGroup>> loadGroups() async => groups;

  @override
  Future<StudyGroup?> getGroupById(String groupId) async {
    lookupCalls++;
    for (final group in groups) {
      if (group.id == groupId) return group;
    }
    return null;
  }

  @override
  Future<StudyGroup> createGroup(
    StudyGroupDraft draft, {
    required String creatorId,
  }) => throw UnimplementedError();

  @override
  Future<StudyGroup> joinGroup(String groupId, {required String userId}) {
    joinCalls++;
    lastUserId = userId;
    return onJoin?.call(groupId, userId) ??
        Future.value(
          _copyWithMembers(groups.first, [...groups.first.memberIds, userId]),
        );
  }

  @override
  Future<StudyGroup> leaveGroup(String groupId, {required String userId}) {
    leaveCalls++;
    lastUserId = userId;
    return onLeave?.call(groupId, userId) ??
        Future.value(
          _copyWithMembers(
            groups.first,
            groups.first.memberIds.where((member) => member != userId),
          ),
        );
  }
}

class _CapturingChatProvider implements GroupChatProvider {
  String? watchedGroupId;
  String? watchedUserId;
  int watchCalls = 0;

  @override
  Stream<List<ChatMessage>> watchMessages(
    String groupId, {
    required String userId,
  }) {
    watchCalls++;
    watchedGroupId = groupId;
    watchedUserId = userId;
    return Stream.value(const []);
  }

  @override
  Future<ChatMessage> sendMessage(
    String groupId, {
    required String userId,
    required String text,
  }) => throw UnimplementedError();
}
