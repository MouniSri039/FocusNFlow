import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/dashboard/dashboard_screen.dart';
import 'package:focus_n_flow/features/group_chat/providers/group_chat_provider.dart';
import 'package:focus_n_flow/features/group_chat/providers/sample_group_chat_provider.dart';
import 'package:focus_n_flow/features/group_chat/screens/group_chat_screen.dart';
import 'package:focus_n_flow/features/focus_timer/providers/sample_focus_session_provider.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group_draft.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group_location.dart';
import 'package:focus_n_flow/features/study_groups/providers/sample_study_group_provider.dart';
import 'package:focus_n_flow/features/study_groups/providers/study_group_provider.dart';
import 'package:focus_n_flow/features/study_groups/screens/create_study_group_screen.dart';
import 'package:focus_n_flow/features/study_groups/screens/study_group_discovery_screen.dart';
import 'package:focus_n_flow/features/study_sessions/providers/sample_study_session_provider.dart';
import 'package:focus_n_flow/features/study_sessions/screens/study_session_list_screen.dart';

void main() {
  final groups = [
    _group(
      id: 'g1',
      name: 'Calculus Workshop',
      subject: 'MATH 201',
      description: 'Practice derivatives and integrals.',
      creatorId: 'alice',
      memberIds: const ['alice', 'bob'],
      maxMembers: 4,
    ),
    _group(
      id: 'g2',
      name: 'Biology Circle',
      subject: 'BIO 110',
      description: 'Review lab concepts together.',
      creatorId: 'carol',
      memberIds: const ['carol', 'alice'],
      maxMembers: 2,
    ),
    _group(
      id: 'g3',
      name: 'History Reading Group',
      subject: 'HIST 300',
      description: 'Discuss medieval texts.',
      creatorId: 'dave',
      memberIds: const ['dave'],
      maxMembers: 4,
      meetingLocation: StudyGroupLocation(label: 'Humanities Building 12'),
    ),
  ];

  testWidgets('searches group name, subject, and description', (tester) async {
    await _pumpScreen(tester, _FakeProvider(() async => groups));

    await _search(tester, '  CALCULUS ');
    expect(find.byKey(const ValueKey('study-group-card-g1')), findsOneWidget);

    await _search(tester, 'bio 110');
    expect(find.byKey(const ValueKey('study-group-card-g2')), findsOneWidget);

    await _search(tester, 'MEDIEVAL TEXTS');
    expect(find.byKey(const ValueKey('study-group-card-g3')), findsOneWidget);
    expect(find.byKey(const ValueKey('study-group-card-g1')), findsNothing);
  });

  testWidgets('subject filter shows only groups for selected subject', (
    tester,
  ) async {
    await _pumpScreen(tester, _FakeProvider(() async => groups));

    await _chooseDropdown(
      tester,
      const ValueKey('study-group-subject-filter'),
      'BIO 110',
    );

    expect(find.byKey(const ValueKey('study-group-card-g2')), findsOneWidget);
    expect(find.byKey(const ValueKey('study-group-card-g1')), findsNothing);
  });

  testWidgets('chat round trip preserves search and subject filter', (
    tester,
  ) async {
    final studyGroupProvider = _FakeProvider(() async => groups);
    final chatProvider = SampleGroupChatProvider(
      studyGroupProvider: studyGroupProvider,
      initialMessages: const [],
    );
    final sessionProvider = SampleStudySessionProvider(
      studyGroupProvider: studyGroupProvider,
      initialSessions: const [],
    );
    await _pumpScreen(
      tester,
      studyGroupProvider,
      currentUserId: 'alice',
      chatProvider: chatProvider,
      sessionProvider: sessionProvider,
    );

    await _search(tester, 'Calculus');
    await _chooseDropdown(
      tester,
      const ValueKey('study-group-subject-filter'),
      'MATH 201',
    );
    await tester.tap(find.byKey(const ValueKey('study-group-card-g1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('study-group-open-chat')));
    await tester.pumpAndSettle();

    final chat = tester.widget<GroupChatScreen>(find.byType(GroupChatScreen));
    expect(chat.group.id, 'g1');
    expect(chat.currentUserId, 'alice');
    expect(chat.provider, same(chatProvider));
    expect(find.text('Operating Systems Study Circle'), findsNothing);
    expect(find.text('Calculus Workshop'), findsOneWidget);

    await tester.tap(find.byTooltip('Back').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('study-group-details-back')));
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('study-group-search')))
          .controller!
          .text,
      'Calculus',
    );
    expect(
      tester
          .widget<DropdownButton<String>>(
            find.byKey(const ValueKey('study-group-subject-filter')),
          )
          .value,
      'MATH 201',
    );
    expect(find.byKey(const ValueKey('study-group-card-g1')), findsOneWidget);
    expect(find.byKey(const ValueKey('study-group-card-g2')), findsNothing);
  });

  testWidgets('study sessions round trip preserves discovery filters', (
    tester,
  ) async {
    final provider = _FakeProvider(() async => groups);
    final sessions = SampleStudySessionProvider(
      studyGroupProvider: provider,
      initialSessions: const [],
    );
    await _pumpScreen(
      tester,
      provider,
      currentUserId: 'alice',
      sessionProvider: sessions,
    );

    await _search(tester, 'Calculus');
    await _chooseDropdown(
      tester,
      const ValueKey('study-group-subject-filter'),
      'MATH 201',
    );
    await tester.tap(find.byKey(const ValueKey('study-group-card-g1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('study-group-open-sessions')));
    await tester.pumpAndSettle();

    final route = tester.widget<StudySessionListScreen>(
      find.byType(StudySessionListScreen),
    );
    expect(route.group.id, 'g1');
    expect(route.currentUserId, 'alice');
    expect(route.provider, same(sessions));
    expect(find.text('Group member access required'), findsNothing);

    await tester.tap(find.byTooltip('Back').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('study-group-details-back')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('study-group-search')))
          .controller!
          .text,
      'Calculus',
    );
    expect(
      tester
          .widget<DropdownButton<String>>(
            find.byKey(const ValueKey('study-group-subject-filter')),
          )
          .value,
      'MATH 201',
    );
    expect(find.byKey(const ValueKey('study-group-card-g1')), findsOneWidget);
    expect(find.byKey(const ValueKey('study-group-card-g2')), findsNothing);
  });

  testWidgets(
    'joining from details reloads results and preserves discovery filters',
    (tester) async {
      final currentGroups = [...groups];
      var loadCalls = 0;
      final provider = _FakeProvider(
        () async {
          loadCalls++;
          return List.of(currentGroups);
        },
        onJoin: (groupId, userId) async {
          final index = currentGroups.indexWhere(
            (group) => group.id == groupId,
          );
          final group = currentGroups[index];
          final updated = _group(
            id: group.id,
            name: group.name,
            subject: group.subject,
            description: group.description,
            creatorId: group.creatorId,
            memberIds: [...group.memberIds, userId],
            maxMembers: group.maxMembers,
            meetingLocation: group.meetingLocation,
          );
          currentGroups[index] = updated;
          return updated;
        },
      );
      await _pumpScreen(
        tester,
        provider,
        currentUserId: 'authenticated-student',
      );

      await _search(tester, 'Calculus');
      await _chooseDropdown(
        tester,
        const ValueKey('study-group-subject-filter'),
        'MATH 201',
      );
      expect(find.byKey(const ValueKey('study-group-card-g1')), findsOneWidget);
      expect(find.byKey(const ValueKey('study-group-card-g2')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('study-group-card-g1')));
      await tester.pumpAndSettle();
      expect(find.text('Group details'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('study-group-membership-action')),
      );
      await tester.pumpAndSettle();
      expect(find.text('You joined "Calculus Workshop".'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('study-group-details-back')));
      await tester.pumpAndSettle();

      expect(loadCalls, 2);
      expect(provider.lastMembershipUserId, 'authenticated-student');
      expect(find.text('3/4 members'), findsOneWidget);
      expect(find.text('1 seat available'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('study-group-search')))
            .controller!
            .text,
        'Calculus',
      );
      expect(
        tester
            .widget<DropdownButton<String>>(
              find.byKey(const ValueKey('study-group-subject-filter')),
            )
            .value,
        'MATH 201',
      );
      expect(find.byKey(const ValueKey('study-group-card-g1')), findsOneWidget);
      expect(find.byKey(const ValueKey('study-group-card-g2')), findsNothing);
    },
  );

  testWidgets('sample catalog populates subject options and disclaimer', (
    tester,
  ) async {
    _setTestViewport(tester);
    final studyGroupProvider = SampleStudyGroupProvider();
    final chatProvider = SampleGroupChatProvider(
      studyGroupProvider: studyGroupProvider,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(useMaterial3: true),
        home: StudyGroupDiscoveryScreen(
          provider: studyGroupProvider,
          chatProvider: chatProvider,
          sessionProvider: SampleStudySessionProvider(
            studyGroupProvider: studyGroupProvider,
            initialSessions: const [],
          ),
          focusSessionProvider: SampleFocusSessionProvider(
            studyGroupProvider: studyGroupProvider,
          ),
          currentUserId: 'test-user-uid',
          isMockData: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final dropdown = tester.widget<DropdownButton<String>>(
      find.byKey(const ValueKey('study-group-subject-filter')),
    );
    final subjectOptions = dropdown.items!
        .map((item) => item.value)
        .whereType<String>()
        .where((subject) => subject.isNotEmpty)
        .toSet();

    expect(subjectOptions, {
      'Mobile Application Development (MAD)',
      'Web Development',
      'Data Structures and Algorithms',
      'AI/ML',
      'Database Management Systems',
      'Computer Networks',
      'Operating Systems',
      'Software Engineering',
      'Cloud Computing',
      'Cybersecurity',
    });
    expect(find.textContaining('SAMPLE DATA'), findsOneWidget);
  });

  testWidgets('availability filter hides full groups', (tester) async {
    await _pumpScreen(tester, _FakeProvider(() async => groups));

    await _chooseDropdown(
      tester,
      const ValueKey('study-group-availability-filter'),
      'Seats available',
    );

    expect(find.byKey(const ValueKey('study-group-card-g1')), findsOneWidget);
    expect(find.byKey(const ValueKey('study-group-card-g3')), findsOneWidget);
    expect(find.byKey(const ValueKey('study-group-card-g2')), findsNothing);
  });

  testWidgets('minimum-seat filter applies the threshold', (tester) async {
    await _pumpScreen(tester, _FakeProvider(() async => groups));

    await _chooseDropdown(
      tester,
      const ValueKey('study-group-minimum-seats-filter'),
      'At least 3 seats',
    );

    expect(find.byKey(const ValueKey('study-group-card-g3')), findsOneWidget);
    expect(find.byKey(const ValueKey('study-group-card-g1')), findsNothing);
    expect(find.byKey(const ValueKey('study-group-card-g2')), findsNothing);
  });

  testWidgets('combines search, subject, availability, and seat filters', (
    tester,
  ) async {
    await _pumpScreen(tester, _FakeProvider(() async => groups));

    await _search(tester, 'reading');
    await _chooseDropdown(
      tester,
      const ValueKey('study-group-subject-filter'),
      'HIST 300',
    );
    await _chooseDropdown(
      tester,
      const ValueKey('study-group-availability-filter'),
      'Seats available',
    );
    await _chooseDropdown(
      tester,
      const ValueKey('study-group-minimum-seats-filter'),
      'At least 3 seats',
    );

    expect(find.byKey(const ValueKey('study-group-card-g3')), findsOneWidget);
    expect(find.text('1 group'), findsOneWidget);
  });

  testWidgets('distinguishes empty provider from no matching filters', (
    tester,
  ) async {
    await _pumpScreen(tester, _FakeProvider(() async => <StudyGroup>[]));
    expect(find.text('No study groups yet'), findsOneWidget);

    await _pumpScreen(tester, _FakeProvider(() async => groups));
    await _search(tester, 'no such group');
    expect(find.text('No groups match your filters'), findsOneWidget);
  });

  testWidgets('shows loading state until the provider completes', (
    tester,
  ) async {
    final pending = Completer<List<StudyGroup>>();
    await _pumpScreen(
      tester,
      _FakeProvider(() => pending.future),
      settle: false,
    );

    expect(find.text('Loading study groups…'), findsOneWidget);
    pending.complete(groups);
    await tester.pumpAndSettle();
    expect(find.text('Find your study group'), findsOneWidget);
  });

  testWidgets('shows an error state and retries group loading', (tester) async {
    var loadCalls = 0;
    final provider = _FakeProvider(() async {
      loadCalls++;
      if (loadCalls == 1) throw StateError('temporary failure');
      return groups;
    });
    await _pumpScreen(tester, provider);

    expect(find.text('Study groups could not be loaded'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(loadCalls, 2);
    expect(find.text('Find your study group'), findsOneWidget);
  });

  testWidgets(
    'successful creation refreshes groups and resets active filters',
    (tester) async {
      final currentGroups = [...groups];
      var loadCalls = 0;
      final provider = _FakeProvider(
        () async {
          loadCalls++;
          return List.of(currentGroups);
        },
        onCreate: (draft, creatorId) async {
          final created = StudyGroup(
            id: 'new-group',
            name: draft.name,
            subject: draft.subject,
            description: draft.description,
            creatorId: creatorId,
            memberIds: [creatorId],
            maxMembers: draft.maxMembers,
            meetingLocation: draft.meetingLocation,
            meetingSchedule: draft.meetingSchedule,
            createdAt: DateTime.utc(2026, 1, 2),
          );
          currentGroups.add(created);
          return created;
        },
      );
      await _pumpScreen(
        tester,
        provider,
        currentUserId: 'authenticated-student',
      );

      await _search(tester, 'Biology');
      await _chooseDropdown(
        tester,
        const ValueKey('study-group-subject-filter'),
        'BIO 110',
      );
      await _chooseDropdown(
        tester,
        const ValueKey('study-group-availability-filter'),
        'Seats available',
      );
      await _chooseDropdown(
        tester,
        const ValueKey('study-group-minimum-seats-filter'),
        'At least 2 seats',
      );

      await _openAndSubmitCreateForm(tester, 'Systems Lab', 'Cybersecurity');

      expect(loadCalls, 2);
      expect(provider.createCalls, 1);
      expect(provider.lastCreatorId, 'authenticated-student');
      expect(find.textContaining('was created.'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('study-group-search')))
            .controller!
            .text,
        isEmpty,
      );
      expect(
        tester
            .widget<DropdownButton<String>>(
              find.byKey(const ValueKey('study-group-subject-filter')),
            )
            .value,
        isEmpty,
      );
      expect(find.text('Any capacity'), findsOneWidget);
      expect(find.text('Any number'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('study-group-card-new-group')),
        260,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Systems Lab'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('study-group-card-new-group')),
        findsOneWidget,
      );
    },
  );

  testWidgets('cancelling creation preserves discovery filters', (
    tester,
  ) async {
    await _pumpScreen(tester, _FakeProvider(() async => groups));
    await _search(tester, 'CALC');
    await _chooseDropdown(
      tester,
      const ValueKey('study-group-subject-filter'),
      'MATH 201',
    );
    await _chooseDropdown(
      tester,
      const ValueKey('study-group-availability-filter'),
      'Seats available',
    );

    await tester.tap(find.byKey(const ValueKey('study-group-create-action')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back').last);
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('study-group-search')))
          .controller!
          .text,
      'CALC',
    );
    expect(
      tester
          .widget<DropdownButton<String>>(
            find.byKey(const ValueKey('study-group-subject-filter')),
          )
          .value,
      'MATH 201',
    );
    expect(find.text('Seats available'), findsOneWidget);
    expect(find.byKey(const ValueKey('study-group-card-g1')), findsOneWidget);
  });

  testWidgets('provider creation errors keep the form open', (tester) async {
    final provider = _FakeProvider(
      () async => groups,
      onCreate: (_, _) async => throw StateError('creation failed'),
    );
    await _pumpScreen(tester, provider, currentUserId: 'test-user-uid');

    await _openAndSubmitCreateForm(tester, 'Failure Case', 'Cybersecurity');

    expect(provider.createCalls, 1);
    expect(find.byType(CreateStudyGroupScreen), findsOneWidget);
    expect(
      find.text('Could not create the study group. Please try again.'),
      findsOneWidget,
    );
  });

  testWidgets('dashboard entry opens the discovery screen', (tester) async {
    _setTestViewport(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(user: _TestUser(), useSampleStudyGroups: true),
      ),
    );

    await tester.ensureVisible(find.text('Study groups'));
    await tester.tap(find.text('Study groups'));
    await tester.pumpAndSettle();

    expect(find.text('Find your study group'), findsOneWidget);
    expect(find.text('Data Structures Study Circle'), findsOneWidget);
    expect(find.textContaining('SAMPLE DATA'), findsOneWidget);
    final discovery = tester.widget<StudyGroupDiscoveryScreen>(
      find.byType(StudyGroupDiscoveryScreen),
    );
    expect(discovery.currentUserId, 'authenticated-test-uid');
    final chatProvider = discovery.chatProvider as SampleGroupChatProvider;
    expect(chatProvider.studyGroupProvider, same(discovery.provider));
    final sessionProvider =
        discovery.sessionProvider as SampleStudySessionProvider;
    expect(sessionProvider.studyGroupProvider, same(discovery.provider));
    final focusProvider =
        discovery.focusSessionProvider as SampleFocusSessionProvider;
    expect(focusProvider.studyGroupProvider, same(discovery.provider));

    await tester.tap(find.byKey(const ValueKey('study-group-create-action')));
    await tester.pumpAndSettle();
    final createScreen = tester.widget<CreateStudyGroupScreen>(
      find.byType(CreateStudyGroupScreen),
    );
    expect(createScreen.creatorId, 'authenticated-test-uid');
    expect(createScreen.provider, same(discovery.provider));
  });
}

Future<void> _pumpScreen(
  WidgetTester tester,
  StudyGroupProvider provider, {
  String currentUserId = 'test-user-1',
  bool settle = true,
  GroupChatProvider? chatProvider,
  SampleStudySessionProvider? sessionProvider,
  SampleFocusSessionProvider? focusSessionProvider,
}) async {
  _setTestViewport(tester);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: StudyGroupDiscoveryScreen(
        provider: provider,
        chatProvider:
            chatProvider ??
            SampleGroupChatProvider(
              studyGroupProvider: provider,
              initialMessages: const [],
            ),
        currentUserId: currentUserId,
        sessionProvider:
            sessionProvider ??
            SampleStudySessionProvider(
              studyGroupProvider: provider,
              initialSessions: const [],
            ),
        focusSessionProvider:
            focusSessionProvider ??
            SampleFocusSessionProvider(studyGroupProvider: provider),
      ),
    ),
  );
  if (settle) await tester.pumpAndSettle();
}

Future<void> _openAndSubmitCreateForm(
  WidgetTester tester,
  String name,
  String subject,
) async {
  await tester.tap(find.byKey(const ValueKey('study-group-create-action')));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const ValueKey('create-group-name')), name);
  await tester.tap(find.byKey(const ValueKey('create-group-subject')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(subject).last);
  await tester.pumpAndSettle();
  await tester.enterText(
    find.byKey(const ValueKey('create-group-description')),
    'A focused group for $subject.',
  );
  await tester.ensureVisible(find.byKey(const ValueKey('create-group-submit')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('create-group-submit')));
  await tester.pumpAndSettle();
}

void _setTestViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(430, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _search(WidgetTester tester, String query) async {
  await tester.enterText(
    find.byKey(const ValueKey('study-group-search')),
    query,
  );
  await tester.pumpAndSettle();
}

Future<void> _chooseDropdown(
  WidgetTester tester,
  Key dropdownKey,
  String option,
) async {
  await tester.ensureVisible(find.byKey(dropdownKey));
  await tester.tap(find.byKey(dropdownKey));
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

StudyGroup _group({
  required String id,
  required String name,
  required String subject,
  required String description,
  required String creatorId,
  required Iterable<String> memberIds,
  required int maxMembers,
  StudyGroupLocation? meetingLocation,
}) {
  return StudyGroup(
    id: id,
    name: name,
    subject: subject,
    description: description,
    creatorId: creatorId,
    memberIds: memberIds,
    maxMembers: maxMembers,
    meetingLocation: meetingLocation,
    createdAt: DateTime.utc(2026, 1, 1),
  );
}

class _FakeProvider implements StudyGroupProvider {
  _FakeProvider(this.loader, {this.onCreate, this.onJoin});

  final Future<List<StudyGroup>> Function() loader;
  final Future<StudyGroup> Function(StudyGroupDraft draft, String creatorId)?
  onCreate;
  final Future<StudyGroup> Function(String groupId, String userId)? onJoin;
  int createCalls = 0;
  int joinCalls = 0;
  StudyGroupDraft? lastDraft;
  String? lastCreatorId;
  String? lastMembershipUserId;

  @override
  Future<List<StudyGroup>> loadGroups() => loader();

  @override
  Future<StudyGroup?> getGroupById(String groupId) async {
    for (final group in await loader()) {
      if (group.id == groupId) return group;
    }
    return null;
  }

  @override
  Future<StudyGroup> createGroup(
    StudyGroupDraft draft, {
    required String creatorId,
  }) async {
    createCalls++;
    lastDraft = draft;
    lastCreatorId = creatorId;
    final create = onCreate;
    if (create == null) throw UnimplementedError();
    return create(draft, creatorId);
  }

  @override
  Future<StudyGroup> joinGroup(String groupId, {required String userId}) {
    joinCalls++;
    lastMembershipUserId = userId;
    final join = onJoin;
    if (join == null) throw UnimplementedError();
    return join(groupId, userId);
  }

  @override
  Future<StudyGroup> leaveGroup(String groupId, {required String userId}) =>
      throw UnimplementedError();
}

class _TestUser implements User {
  @override
  String get uid => 'authenticated-test-uid';

  @override
  String? get displayName => 'Test Student';

  @override
  String? get email => 'student@example.edu';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
