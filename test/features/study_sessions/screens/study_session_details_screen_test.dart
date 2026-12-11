import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/study_sessions/models/study_session.dart';
import 'package:focus_n_flow/features/study_sessions/providers/study_session_provider.dart';
import 'package:focus_n_flow/features/study_sessions/screens/create_study_session_screen.dart';
import 'package:focus_n_flow/features/study_sessions/screens/study_session_details_screen.dart';

import '../study_session_test_support.dart';

void main() {
  testWidgets('renders details with local date and time', (tester) async {
    final start = localTestDate(3, 15);
    final session = testStudySession(startsAt: start, location: null);
    final provider = FakeStudySessionProvider(sessions: [session]);
    await _pumpDetails(tester, provider, session);

    final localizations = MaterialLocalizations.of(
      tester.element(find.byType(StudySessionDetailsScreen)),
    );
    expect(find.text(session.title), findsOneWidget);
    expect(find.text(session.description), findsOneWidget);
    expect(find.text('Algorithms Study Circle'), findsOneWidget);
    expect(find.text(session.createdById), findsOneWidget);
    expect(find.text(localizations.formatFullDate(start)), findsOneWidget);
    expect(
      find.text(localizations.formatTimeOfDay(TimeOfDay.fromDateTime(start))),
      findsOneWidget,
    );
    expect(find.text('Not provided'), findsOneWidget);
    expect(find.text('Upcoming'), findsOneWidget);
    await provider.dispose();
  });

  testWidgets('rejects direct details access when provider denies membership', (
    tester,
  ) async {
    final session = testStudySession();
    final provider = FakeStudySessionProvider()
      ..readError = StudySessionUnauthorizedException('group-1', 'outsider');
    await _pumpDetails(tester, provider, session, userId: 'outsider');
    await tester.pumpAndSettle();

    expect(
      find.text('You are not authorized to view this session.'),
      findsOneWidget,
    );
    expect(find.text(session.description), findsNothing);
    expect(
      find.byKey(const ValueKey('study-session-details-retry')),
      findsOneWidget,
    );
    await provider.dispose();
  });

  testWidgets('retries a failed authorized session read', (tester) async {
    final session = testStudySession();
    final provider = FakeStudySessionProvider(sessions: [session])
      ..readError = StateError('temporary read failure');
    await _pumpDetails(tester, provider, session);

    expect(
      find.text('Could not load session details. Please retry.'),
      findsOneWidget,
    );
    provider.readError = null;
    await tester.tap(find.byKey(const ValueKey('study-session-details-retry')));
    await tester.pumpAndSettle();
    expect(find.text(session.title), findsOneWidget);
    await provider.dispose();
  });

  testWidgets('rechecks authorization when the current user changes', (
    tester,
  ) async {
    final session = testStudySession();
    final provider = FakeStudySessionProvider(sessions: [session]);
    await _pumpDetails(tester, provider, session);
    expect(find.text(session.description), findsOneWidget);

    provider.readError = StudySessionUnauthorizedException(
      'group-1',
      'outsider',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(useMaterial3: true),
        home: StudySessionDetailsScreen(
          group: testStudyGroup(),
          session: session,
          currentUserId: 'outsider',
          provider: provider,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('You are not authorized to view this session.'),
      findsOneWidget,
    );
    expect(find.text(session.description), findsNothing);
    await provider.dispose();
  });

  testWidgets('only creator sees enabled actions for upcoming sessions', (
    tester,
  ) async {
    final session = testStudySession(startsAt: localTestDate(4, 14));
    final provider = FakeStudySessionProvider(sessions: [session]);
    await _pumpDetails(tester, provider, session);
    await tester.ensureVisible(
      find.byKey(const ValueKey('study-session-edit')),
    );
    await tester.ensureVisible(
      find.byKey(const ValueKey('study-session-cancel')),
    );
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const ValueKey('study-session-edit')),
          )
          .onPressed,
      isNotNull,
    );
    expect(
      tester
          .widget<OutlinedButton>(
            find.byKey(const ValueKey('study-session-cancel')),
          )
          .onPressed,
      isNotNull,
    );
    await provider.dispose();

    final otherProvider = FakeStudySessionProvider(sessions: [session]);
    await _pumpDetails(tester, otherProvider, session, userId: 'member-1');
    expect(find.byKey(const ValueKey('study-session-edit')), findsNothing);
    expect(find.byKey(const ValueKey('study-session-cancel')), findsNothing);
    await otherProvider.dispose();
  });

  testWidgets('past and cancelled sessions have no edit or cancel actions', (
    tester,
  ) async {
    final past = testStudySession(startsAt: localTestDate(-1, 14));
    final provider = FakeStudySessionProvider(sessions: [past]);
    await _pumpDetails(tester, provider, past);
    expect(find.text('Past'), findsOneWidget);
    expect(find.byKey(const ValueKey('study-session-edit')), findsNothing);
    expect(find.byKey(const ValueKey('study-session-cancel')), findsNothing);

    final cancelled = testStudySession(
      id: 'cancelled',
      startsAt: localTestDate(3, 14),
      cancelledAt: DateTime.now().toUtc(),
    );
    final cancelledProvider = FakeStudySessionProvider(sessions: [cancelled]);
    await _pumpDetails(tester, cancelledProvider, cancelled);
    expect(find.text('Cancelled'), findsOneWidget);
    expect(find.byKey(const ValueKey('study-session-edit')), findsNothing);
    expect(find.byKey(const ValueKey('study-session-cancel')), findsNothing);
    await provider.dispose();
    await cancelledProvider.dispose();
  });

  testWidgets('cancellation requires confirmation and updates status', (
    tester,
  ) async {
    final session = testStudySession(startsAt: localTestDate(3, 14));
    final provider = FakeStudySessionProvider(sessions: [session]);
    await _pumpDetails(tester, provider, session);

    await tester.ensureVisible(
      find.byKey(const ValueKey('study-session-cancel')),
    );
    await tester.tap(find.byKey(const ValueKey('study-session-cancel')));
    await tester.pumpAndSettle();
    expect(find.text('Cancel this session?'), findsOneWidget);
    await tester.tap(
      find.byKey(const ValueKey('study-session-cancel-dismiss')),
    );
    await tester.pumpAndSettle();
    expect(provider.cancelCalls, 0);
    expect(find.text('Upcoming'), findsOneWidget);

    await tester.ensureVisible(
      find.byKey(const ValueKey('study-session-cancel')),
    );
    await tester.tap(find.byKey(const ValueKey('study-session-cancel')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('study-session-cancel-confirm')),
    );
    await tester.pumpAndSettle();
    expect(provider.cancelCalls, 1);
    expect(find.text('Cancelled'), findsOneWidget);
    expect(find.byKey(const ValueKey('study-session-edit')), findsNothing);
    await provider.dispose();
  });

  testWidgets('shows cancel errors without changing the session', (
    tester,
  ) async {
    final session = testStudySession(startsAt: localTestDate(3, 14));
    final provider = FakeStudySessionProvider()
      ..cancelError = StateError('offline');
    provider.sessions.add(session);
    await _pumpDetails(tester, provider, session);
    await tester.ensureVisible(
      find.byKey(const ValueKey('study-session-cancel')),
    );
    await tester.tap(find.byKey(const ValueKey('study-session-cancel')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('study-session-cancel-confirm')),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Could not cancel the session. Please try again.'),
      findsOneWidget,
    );
    expect(find.text('Upcoming'), findsOneWidget);
    await provider.dispose();
  });

  testWidgets('editing returns updated session and refreshes details', (
    tester,
  ) async {
    final session = testStudySession(startsAt: localTestDate(5, 14));
    final provider = FakeStudySessionProvider(sessions: [session]);
    await _pumpDetails(tester, provider, session);
    await tester.ensureVisible(
      find.byKey(const ValueKey('study-session-edit')),
    );
    await tester.tap(find.byKey(const ValueKey('study-session-edit')));
    await tester.pumpAndSettle();
    expect(find.byType(CreateStudySessionScreen), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('study-session-title')),
      'Updated title',
    );
    await tester.ensureVisible(
      find.byKey(const ValueKey('study-session-submit')),
    );
    await tester.tap(find.byKey(const ValueKey('study-session-submit')));
    await tester.pumpAndSettle();
    expect(provider.updateCalls, 1);
    expect(find.text('Updated title'), findsOneWidget);
    expect(find.text('Session updated.'), findsOneWidget);
    await provider.dispose();
  });
}

Future<void> _pumpDetails(
  WidgetTester tester,
  FakeStudySessionProvider provider,
  StudySession session, {
  String userId = 'creator-1',
}) async {
  tester.view.physicalSize = const Size(430, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: StudySessionDetailsScreen(
        group: testStudyGroup(),
        session: session,
        currentUserId: userId,
        provider: provider,
      ),
    ),
  );
  await tester.pumpAndSettle();
}
