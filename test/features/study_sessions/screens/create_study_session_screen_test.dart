import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group_location.dart';
import 'package:focus_n_flow/features/study_sessions/models/study_session.dart';
import 'package:focus_n_flow/features/study_sessions/screens/create_study_session_screen.dart';

import '../study_session_test_support.dart';

void main() {
  testWidgets('validates required text and complete schedule', (tester) async {
    final provider = FakeStudySessionProvider();
    await _openCreate(tester, provider);

    await _tapSubmit(tester);
    expect(find.text('Title is required.'), findsOneWidget);
    expect(find.text('Description is required.'), findsOneWidget);
    expect(provider.createCalls, 0);

    await tester.enterText(
      find.byKey(const ValueKey('study-session-title')),
      'Review',
    );
    await tester.enterText(
      find.byKey(const ValueKey('study-session-description')),
      'Exam practice',
    );
    await _tapSubmit(tester);
    expect(
      find.text('Choose a date, start time, and end time.'),
      findsOneWidget,
    );
    expect(provider.createCalls, 0);
    await provider.dispose();
  });

  testWidgets('submits a trimmed draft with local picker values', (
    tester,
  ) async {
    final provider = FakeStudySessionProvider();
    await _openCreate(tester, provider);
    await _fillText(tester);
    await tester.enterText(
      find.byKey(const ValueKey('study-session-location')),
      '  Library  ',
    );
    await _selectDate(tester, DateTime(2030, 4, 15));
    await _selectTime(
      tester,
      const ValueKey('study-session-start-time'),
      '09',
      '00',
    );
    await _selectTime(
      tester,
      const ValueKey('study-session-end-time'),
      '10',
      '00',
    );

    await _tapSubmit(tester);
    await tester.pumpAndSettle();

    expect(provider.createCalls, 1);
    expect(provider.lastDraft!.title, 'Exam review');
    expect(provider.lastDraft!.description, 'Practice algorithms.');
    expect(provider.lastDraft!.location, 'Library');
    expect(provider.lastDraft!.startsAt.isUtc, isTrue);
    expect(
      provider.lastDraft!.startsAt.isAtSameMomentAs(DateTime(2030, 4, 15, 9)),
      isTrue,
    );
    expect(find.text('Returned: created-session'), findsOneWidget);
    await provider.dispose();
  });

  testWidgets('rejects equal start and end times', (tester) async {
    final provider = FakeStudySessionProvider();
    await _openCreate(tester, provider);
    await _fillText(tester);
    await _selectDate(tester, DateTime(2030, 4, 15));
    await _selectTime(
      tester,
      const ValueKey('study-session-start-time'),
      '09',
      '00',
    );
    await _selectTime(
      tester,
      const ValueKey('study-session-end-time'),
      '09',
      '00',
    );

    await _tapSubmit(tester);
    expect(
      find.text('End time must be later than start time.'),
      findsOneWidget,
    );
    expect(provider.createCalls, 0);
    await provider.dispose();
  });

  testWidgets('prevents duplicate submissions while create is pending', (
    tester,
  ) async {
    final provider = FakeStudySessionProvider();
    final pending = Completer<StudySession>();
    provider.pendingCreate = pending;
    await _openCreate(tester, provider);
    await _fillText(tester);
    await _selectDate(tester, DateTime(2030, 4, 15));
    await _selectTime(
      tester,
      const ValueKey('study-session-start-time'),
      '09',
      '00',
    );
    await _selectTime(
      tester,
      const ValueKey('study-session-end-time'),
      '10',
      '00',
    );
    await tester.ensureVisible(
      find.byKey(const ValueKey('study-session-submit')),
    );
    await tester.tap(find.byKey(const ValueKey('study-session-submit')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('study-session-submit')));
    await tester.pump();
    expect(provider.createCalls, 1);
    pending.complete(testStudySession(id: 'created-session'));
    await tester.pumpAndSettle();
    expect(find.text('Returned: created-session'), findsOneWidget);
    await provider.dispose();
  });

  testWidgets('shows provider errors and keeps the form open', (tester) async {
    final provider = FakeStudySessionProvider()
      ..createError = StateError('offline');
    await _openCreate(tester, provider);
    await _fillText(tester);
    await _selectDate(tester, DateTime(2030, 4, 15));
    await _selectTime(
      tester,
      const ValueKey('study-session-start-time'),
      '09',
      '00',
    );
    await _selectTime(
      tester,
      const ValueKey('study-session-end-time'),
      '10',
      '00',
    );

    await _tapSubmit(tester);
    expect(find.byType(CreateStudySessionScreen), findsOneWidget);
    expect(
      find.text('Could not create the session. Please try again.'),
      findsOneWidget,
    );
    expect(provider.createCalls, 1);
    await provider.dispose();
  });

  testWidgets('edit mode prepopulates fields and submits update', (
    tester,
  ) async {
    final existing = testStudySession(
      startsAt: localTestDate(5, 14),
      location: StudyGroupLocation(label: 'North Hall, Room 12'),
    );
    final provider = FakeStudySessionProvider(sessions: [existing]);
    await _openCreate(
      tester,
      provider,
      session: existing,
      userId: existing.createdById,
    );

    expect(find.text('Edit study session'), findsOneWidget);
    expect(find.text('Graph Algorithms Workshop'), findsOneWidget);
    expect(find.text('Practice graph algorithms together.'), findsOneWidget);
    expect(
      tester
          .widget<TextFormField>(
            find.byKey(const ValueKey('study-session-location')),
          )
          .controller!
          .text,
      'North Hall, Room 12',
    );
    final localStart = existing.schedule.startsAt.toLocal();
    final localizations = MaterialLocalizations.of(
      tester.element(find.byType(CreateStudySessionScreen)),
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('study-session-date')),
        matching: find.text(localizations.formatFullDate(localStart)),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('study-session-start-time')),
        matching: find.text(
          localizations.formatTimeOfDay(TimeOfDay.fromDateTime(localStart)),
        ),
      ),
      findsOneWidget,
    );
    await tester.ensureVisible(
      find.byKey(const ValueKey('study-session-submit')),
    );
    await tester.tap(find.byKey(const ValueKey('study-session-submit')));
    await tester.pumpAndSettle();
    expect(provider.updateCalls, 1);
    expect(provider.lastDraft!.title, existing.title);
    expect(find.text('Returned: session-1'), findsOneWidget);
    await provider.dispose();
  });
}

Future<void> _openCreate(
  WidgetTester tester,
  FakeStudySessionProvider provider, {
  StudySession? session,
  String userId = 'member-1',
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: _FormHost(provider: provider, session: session, userId: userId),
    ),
  );
  await tester.tap(find.byKey(const ValueKey('open-session-form')));
  await tester.pumpAndSettle();
}

Future<void> _fillText(WidgetTester tester) async {
  await tester.enterText(
    find.byKey(const ValueKey('study-session-title')),
    '  Exam review  ',
  );
  await tester.enterText(
    find.byKey(const ValueKey('study-session-description')),
    '  Practice algorithms.  ',
  );
}

Future<void> _tapSubmit(WidgetTester tester) async {
  await tester.ensureVisible(
    find.byKey(const ValueKey('study-session-submit')),
  );
  await tester.tap(find.byKey(const ValueKey('study-session-submit')));
  await tester.pumpAndSettle();
}

Future<void> _selectDate(WidgetTester tester, DateTime date) async {
  await tester.ensureVisible(find.byKey(const ValueKey('study-session-date')));
  await tester.tap(find.byKey(const ValueKey('study-session-date')));
  await tester.pumpAndSettle();
  await tester.tap(find.byIcon(Icons.edit_outlined));
  await tester.pumpAndSettle();
  final field = find.descendant(
    of: find.byType(DatePickerDialog),
    matching: find.byType(TextField),
  );
  final localizations = MaterialLocalizations.of(
    tester.element(find.byType(DatePickerDialog)),
  );
  await tester.enterText(field, localizations.formatCompactDate(date));
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
}

Future<void> _selectTime(
  WidgetTester tester,
  Key key,
  String hour,
  String minute,
) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
  final fields = find.descendant(
    of: find.byType(TimePickerDialog),
    matching: find.byType(TextField),
  );
  await tester.enterText(fields.first, hour);
  await tester.enterText(fields.at(1), minute);
  final period = find.text('PM');
  if (period.evaluate().isNotEmpty) await tester.tap(find.text('AM'));
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
}

class _FormHost extends StatefulWidget {
  const _FormHost({required this.provider, this.session, required this.userId});
  final FakeStudySessionProvider provider;
  final StudySession? session;
  final String userId;

  @override
  State<_FormHost> createState() => _FormHostState();
}

class _FormHostState extends State<_FormHost> {
  String? _returnedId;

  Future<void> _open() async {
    final result = await Navigator.of(context).push<StudySession>(
      MaterialPageRoute(
        builder: (_) => CreateStudySessionScreen(
          group: testStudyGroup(),
          currentUserId: widget.userId,
          provider: widget.provider,
          session: widget.session,
        ),
      ),
    );
    if (mounted && result != null) setState(() => _returnedId = result.id);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: _returnedId == null
          ? FilledButton(
              key: const ValueKey('open-session-form'),
              onPressed: _open,
              child: const Text('Open form'),
            )
          : Text('Returned: $_returnedId'),
    ),
  );
}
