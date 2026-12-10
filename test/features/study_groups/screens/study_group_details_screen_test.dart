import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group_draft.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group_location.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group_meeting_schedule.dart';
import 'package:focus_n_flow/features/study_groups/providers/study_group_provider.dart';
import 'package:focus_n_flow/features/study_groups/screens/study_group_details_screen.dart';
import 'package:focus_n_flow/features/study_groups/screens/study_group_discovery_screen.dart';

void main() {
  testWidgets('renders group, creator, membership and meeting information', (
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

    await _pumpDetails(tester, group);

    expect(find.text('Algorithms Study Circle'), findsOneWidget);
    expect(find.text('Data Structures and Algorithms'), findsOneWidget);
    expect(find.text('Work through graph problems together.'), findsOneWidget);
    expect(find.text('professor-sample-1'), findsOneWidget);
    expect(find.text('3 of 6'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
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

    final joinButton = tester.widget<FilledButton>(
      find.byKey(const ValueKey('study-group-join-coming-soon')),
    );
    expect(joinButton.onPressed, isNull);
    expect(
      find.text('Membership changes are not available yet.'),
      findsOneWidget,
    );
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

  testWidgets('handles empty optional description and a full group', (
    tester,
  ) async {
    await _pumpDetails(
      tester,
      _group(
        description: '',
        memberIds: const ['professor-sample-1', 'student-1', 'student-2'],
        maxMembers: 3,
      ),
    );

    expect(find.text('No description has been provided.'), findsOneWidget);
    expect(find.text('3 of 3'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);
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
    tester.view.physicalSize = const Size(430, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(useMaterial3: true),
        home: StudyGroupDiscoveryScreen(
          provider: provider,
          creatorId: 'student-1',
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

Future<void> _pumpDetails(WidgetTester tester, StudyGroup group) async {
  tester.view.physicalSize = const Size(430, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: StudyGroupDetailsScreen(
        group: group,
        provider: _FakeProvider([group]),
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

class _FakeProvider implements StudyGroupProvider {
  const _FakeProvider(this.groups);

  final List<StudyGroup> groups;

  @override
  Future<List<StudyGroup>> loadGroups() async => groups;

  @override
  Future<StudyGroup?> getGroupById(String groupId) async => null;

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
