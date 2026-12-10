import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/dashboard/dashboard_screen.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group_draft.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group_location.dart';
import 'package:focus_n_flow/features/study_groups/providers/sample_study_group_provider.dart';
import 'package:focus_n_flow/features/study_groups/providers/study_group_provider.dart';
import 'package:focus_n_flow/features/study_groups/screens/study_group_discovery_screen.dart';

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

  testWidgets('sample catalog populates subject options and disclaimer', (
    tester,
  ) async {
    _setTestViewport(tester);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(useMaterial3: true),
        home: StudyGroupDiscoveryScreen(
          provider: SampleStudyGroupProvider(),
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

  testWidgets('dashboard entry opens the discovery screen', (tester) async {
    _setTestViewport(tester);
    await tester.pumpWidget(
      MaterialApp(home: DashboardScreen(user: _TestUser())),
    );

    await tester.ensureVisible(find.text('Study groups'));
    await tester.tap(find.text('Study groups'));
    await tester.pumpAndSettle();

    expect(find.text('Find your study group'), findsOneWidget);
    expect(find.text('Data Structures Study Circle'), findsOneWidget);
    expect(find.textContaining('SAMPLE DATA'), findsOneWidget);
  });
}

Future<void> _pumpScreen(
  WidgetTester tester,
  StudyGroupProvider provider, {
  bool settle = true,
}) async {
  _setTestViewport(tester);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: StudyGroupDiscoveryScreen(provider: provider),
    ),
  );
  if (settle) await tester.pumpAndSettle();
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
  const _FakeProvider(this.loader);

  final Future<List<StudyGroup>> Function() loader;

  @override
  Future<List<StudyGroup>> loadGroups() => loader();

  @override
  Future<StudyGroup?> getGroupById(String groupId) =>
      throw UnimplementedError();

  @override
  Future<StudyGroup> createGroup(
    StudyGroupDraft draft, {
    required String creatorId,
  }) => throw UnimplementedError();

  @override
  Future<StudyGroup> joinGroup(String groupId, {required String userId}) =>
      throw UnimplementedError();

  @override
  Future<StudyGroup> leaveGroup(String groupId, {required String userId}) =>
      throw UnimplementedError();
}

class _TestUser implements User {
  @override
  String? get displayName => 'Test Student';

  @override
  String? get email => 'student@example.edu';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
