import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group_draft.dart';
import 'package:focus_n_flow/features/study_groups/providers/study_group_provider.dart';
import 'package:focus_n_flow/features/study_groups/screens/create_study_group_screen.dart';

void main() {
  testWidgets('validates required fields and integer capacity', (tester) async {
    final provider = _FakeProvider();
    await _openCreateForm(tester, provider);

    await _submit(tester);
    expect(find.text('Group name is required.'), findsOneWidget);
    expect(find.text('Choose a subject.'), findsOneWidget);
    expect(find.text('Description is required.'), findsOneWidget);
    expect(provider.createCalls, 0);

    await _fillRequiredFields(tester);
    await tester.enterText(
      find.byKey(const ValueKey('create-group-capacity')),
      '0',
    );
    await _submit(tester);
    expect(find.text('Capacity must be at least 1.'), findsOneWidget);
    expect(provider.createCalls, 0);

    await tester.enterText(
      find.byKey(const ValueKey('create-group-capacity')),
      '2.5',
    );
    await _submit(tester);
    expect(find.text('Enter a whole number.'), findsOneWidget);
    expect(provider.createCalls, 0);
  });

  testWidgets('offers the supported subject options', (tester) async {
    await _openCreateForm(tester, _FakeProvider());
    final subjects = _renderedSubjectOptions(tester);
    expect(subjects, isNotEmpty);
    await tester.tap(find.byKey(const ValueKey('create-group-subject')));
    await tester.pumpAndSettle();

    for (final subject in subjects) {
      expect(find.text(subject), findsWidgets);
    }
  });

  testWidgets('creates a group with blank optional fields omitted', (
    tester,
  ) async {
    final provider = _FakeProvider();
    await _openCreateForm(tester, provider, creatorId: 'student-42');
    await _fillRequiredFields(tester);
    final expectedSubject = _renderedSubjectOptions(tester).first;

    await _submit(tester);
    await tester.pumpAndSettle();

    expect(find.text('Created: created-group-1'), findsOneWidget);
    expect(provider.createCalls, 1);
    expect(provider.lastCreatorId, 'student-42');
    expect(provider.lastDraft!.name, 'MAD Study Crew');
    expect(provider.lastDraft!.subject, expectedSubject);
    expect(provider.lastDraft!.description, 'Build mobile apps together.');
    expect(provider.lastDraft!.maxMembers, 4);
    expect(provider.lastDraft!.meetingLocation, isNull);
    expect(provider.lastDraft!.meetingSchedule, isNull);
  });

  testWidgets('accepts maximum member capacity of one', (tester) async {
    final provider = _FakeProvider();
    await _openCreateForm(tester, provider);
    await _fillRequiredFields(tester);
    await tester.enterText(
      find.byKey(const ValueKey('create-group-capacity')),
      '1',
    );

    await _submit(tester);

    expect(find.text('Created: created-group-1'), findsOneWidget);
    expect(provider.lastDraft!.maxMembers, 1);
  });

  testWidgets('trims an optional location and requires a complete schedule', (
    tester,
  ) async {
    final provider = _FakeProvider();
    await _openCreateForm(tester, provider);
    await _fillRequiredFields(tester);
    await tester.enterText(
      find.byKey(const ValueKey('create-group-location')),
      '  Main Library, Room 204  ',
    );
    await _chooseDate(tester);
    await _submit(tester);

    expect(
      find.text('Choose a meeting date, start time, and end time.'),
      findsOneWidget,
    );
    expect(provider.createCalls, 0);
    expect(find.byType(CreateStudyGroupScreen), findsOneWidget);
  });

  testWidgets('rejects an end time equal to the start time', (tester) async {
    final provider = _FakeProvider();
    await _openCreateForm(tester, provider);
    await _fillRequiredFields(tester);
    await _chooseDate(tester);
    await _chooseTime(tester, const ValueKey('create-group-start-time'));
    await _chooseTime(
      tester,
      const ValueKey('create-group-end-time'),
      matchStartTime: true,
    );

    await _submit(tester);

    expect(
      find.text('End time must be later than start time.'),
      findsOneWidget,
    );
    expect(provider.createCalls, 0);
  });

  testWidgets('submits a local meeting schedule and returns created group', (
    tester,
  ) async {
    final provider = _FakeProvider();
    await _openCreateForm(tester, provider, creatorId: 'student-7');
    await _fillRequiredFields(tester);
    await tester.enterText(
      find.byKey(const ValueKey('create-group-location')),
      '  North Hall  ',
    );
    final meetingDate = await _chooseDate(tester);
    await _chooseTime(tester, const ValueKey('create-group-start-time'));
    await _chooseTime(tester, const ValueKey('create-group-end-time'));

    await _submit(tester);
    await tester.pumpAndSettle();

    expect(find.text('Created: created-group-1'), findsOneWidget);
    expect(provider.lastDraft!.meetingLocation!.label, 'North Hall');
    final schedule = provider.lastDraft!.meetingSchedule!;
    expect(schedule.startsAt.isUtc, isTrue);
    expect(schedule.endsAt.isUtc, isTrue);
    final expectedLocalStart = DateTime(
      meetingDate.year,
      meetingDate.month,
      meetingDate.day,
      9,
    );
    final actualLocalStart = schedule.startsAt.toLocal();
    expect(
      schedule.startsAt.isAtSameMomentAs(expectedLocalStart.toUtc()),
      isTrue,
    );
    expect(actualLocalStart.year, meetingDate.year);
    expect(actualLocalStart.month, meetingDate.month);
    expect(actualLocalStart.day, meetingDate.day);
    expect(schedule.startsAt.toLocal().hour, 9);
    expect(schedule.startsAt.toLocal().minute, 0);
    expect(schedule.endsAt.toLocal().hour, 10);
    expect(schedule.endsAt.toLocal().minute, 0);
    expect(schedule.endsAt.isAfter(schedule.startsAt), isTrue);
  });

  testWidgets('prevents duplicate submissions while provider is pending', (
    tester,
  ) async {
    final pending = Completer<StudyGroup>();
    final provider = _FakeProvider(resultFuture: pending.future);
    await _openCreateForm(tester, provider);
    await _fillRequiredFields(tester);

    await tester.ensureVisible(
      find.byKey(const ValueKey('create-group-submit')),
    );
    await tester.tap(find.byKey(const ValueKey('create-group-submit')));
    await tester.pump();
    expect(provider.createCalls, 1);
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('create-group-submit')),
          )
          .onPressed,
      isNull,
    );

    await tester.tap(find.byKey(const ValueKey('create-group-submit')));
    await tester.pump();
    expect(provider.createCalls, 1);

    pending.complete(
      _createdGroup(provider.lastDraft!, provider.lastCreatorId!),
    );
    await tester.pumpAndSettle();
    expect(find.text('Created: created-group-1'), findsOneWidget);
  });

  testWidgets('shows provider errors and keeps the form open', (tester) async {
    final provider = _FakeProvider(error: StateError('sample failure'));
    await _openCreateForm(tester, provider);
    await _fillRequiredFields(tester);

    await _submit(tester);
    await tester.pumpAndSettle();

    expect(find.byType(CreateStudyGroupScreen), findsOneWidget);
    expect(
      find.text('Could not create the study group. Please try again.'),
      findsOneWidget,
    );
    expect(provider.createCalls, 1);
  });
}

Future<void> _openCreateForm(
  WidgetTester tester,
  StudyGroupProvider provider, {
  String creatorId = 'student-1',
}) async {
  tester.view.physicalSize = const Size(430, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: _CreateFormHost(provider: provider, creatorId: creatorId),
    ),
  );
  await tester.tap(find.byKey(const ValueKey('open-create-group')));
  await tester.pumpAndSettle();
}

Future<void> _fillRequiredFields(WidgetTester tester) async {
  await tester.enterText(
    find.byKey(const ValueKey('create-group-name')),
    '  MAD Study Crew  ',
  );
  await tester.tap(find.byKey(const ValueKey('create-group-subject')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(_renderedSubjectOptions(tester).first).last);
  await tester.pumpAndSettle();
  await tester.enterText(
    find.byKey(const ValueKey('create-group-description')),
    '  Build mobile apps together.  ',
  );
  await tester.pumpAndSettle();
}

Future<void> _submit(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const ValueKey('create-group-submit')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('create-group-submit')));
  await tester.pumpAndSettle();
}

List<String> _renderedSubjectOptions(WidgetTester tester) {
  final dropdown = tester.widget<DropdownButton<String>>(
    find.descendant(
      of: find.byKey(const ValueKey('create-group-subject')),
      matching: find.byType(DropdownButton<String>),
    ),
  );
  return dropdown.items!.map((item) => item.value).whereType<String>().toList();
}

Future<DateTime> _chooseDate(WidgetTester tester) async {
  final selectedLocalDate = DateTime(2030, 4, 15);
  await tester.ensureVisible(find.byKey(const ValueKey('create-group-date')));
  await tester.tap(find.byKey(const ValueKey('create-group-date')));
  await tester.pumpAndSettle();
  await tester.tap(find.byIcon(Icons.edit_outlined));
  await tester.pumpAndSettle();
  final dateField = find.descendant(
    of: find.byType(DatePickerDialog),
    matching: find.byType(TextField),
  );
  final localizations = MaterialLocalizations.of(
    tester.element(find.byType(DatePickerDialog)),
  );
  await tester.enterText(
    dateField,
    localizations.formatCompactDate(selectedLocalDate),
  );
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
  return selectedLocalDate;
}

Future<void> _chooseTime(
  WidgetTester tester,
  Key key, {
  bool matchStartTime = false,
}) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
  if (matchStartTime) {
    final fields = find.descendant(
      of: find.byType(TimePickerDialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.first, '09');
    await tester.enterText(fields.at(1), '00');
    final pmButton = find.text('PM');
    if (pmButton.evaluate().isNotEmpty) {
      await tester.tap(find.text('AM'));
    }
  }
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
}

class _CreateFormHost extends StatefulWidget {
  const _CreateFormHost({required this.provider, required this.creatorId});

  final StudyGroupProvider provider;
  final String creatorId;

  @override
  State<_CreateFormHost> createState() => _CreateFormHostState();
}

class _CreateFormHostState extends State<_CreateFormHost> {
  StudyGroup? _created;

  Future<void> _open(BuildContext context) async {
    final created = await Navigator.of(context).push<StudyGroup>(
      MaterialPageRoute(
        builder: (_) => CreateStudyGroupScreen(
          provider: widget.provider,
          creatorId: widget.creatorId,
        ),
      ),
    );
    if (mounted && created != null) setState(() => _created = created);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: _created == null
            ? FilledButton(
                key: const ValueKey('open-create-group'),
                onPressed: () => _open(context),
                child: const Text('Open form'),
              )
            : Text('Created: ${_created!.id}'),
      ),
    );
  }
}

class _FakeProvider implements StudyGroupProvider {
  _FakeProvider({this.error, this.resultFuture});

  final Object? error;
  final Future<StudyGroup>? resultFuture;
  int createCalls = 0;
  StudyGroupDraft? lastDraft;
  String? lastCreatorId;

  @override
  Future<List<StudyGroup>> loadGroups() async => const [];

  @override
  Future<StudyGroup?> getGroupById(String groupId) async => null;

  @override
  Future<StudyGroup> createGroup(
    StudyGroupDraft draft, {
    required String creatorId,
  }) async {
    createCalls++;
    lastDraft = draft;
    lastCreatorId = creatorId;
    if (error != null) throw error!;
    return resultFuture ?? _createdGroup(draft, creatorId);
  }

  @override
  Future<StudyGroup> joinGroup(String groupId, {required String userId}) =>
      throw UnimplementedError();

  @override
  Future<StudyGroup> leaveGroup(String groupId, {required String userId}) =>
      throw UnimplementedError();
}

StudyGroup _createdGroup(StudyGroupDraft draft, String creatorId) {
  return StudyGroup(
    id: 'created-group-1',
    name: draft.name,
    description: draft.description,
    subject: draft.subject,
    creatorId: creatorId,
    memberIds: [creatorId],
    maxMembers: draft.maxMembers,
    meetingLocation: draft.meetingLocation,
    meetingSchedule: draft.meetingSchedule,
    createdAt: DateTime.utc(2026, 12, 1),
  );
}
