import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/study_sessions/logic/study_session_filter.dart';
import 'package:focus_n_flow/features/study_sessions/screens/create_study_session_screen.dart';
import 'package:focus_n_flow/features/study_sessions/screens/study_session_details_screen.dart';
import 'package:focus_n_flow/features/study_sessions/screens/study_session_list_screen.dart';
import 'package:focus_n_flow/features/study_sessions/providers/study_session_provider.dart';

import '../study_session_test_support.dart';

void main() {
  testWidgets('shows loading and empty states with sample disclaimer', (
    tester,
  ) async {
    final provider = FakeStudySessionProvider();
    await _pumpList(tester, provider);
    expect(find.byKey(const ValueKey('study-session-loading')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('study-session-sample-disclaimer')),
      findsOneWidget,
    );

    provider.emit();
    await tester.pumpAndSettle();
    expect(find.text('No sessions yet'), findsOneWidget);
    expect(find.byKey(const ValueKey('study-session-create')), findsOneWidget);
    await provider.dispose();
  });

  testWidgets('shows error and retries the session stream', (tester) async {
    final provider = FakeStudySessionProvider();
    await _pumpList(tester, provider);
    provider.fail(StateError('offline'));
    await tester.pumpAndSettle();
    expect(find.text('Could not load sessions'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('study-session-retry')));
    await tester.pump();
    expect(provider.watchCalls, 2);
    expect(find.byKey(const ValueKey('study-session-loading')), findsOneWidget);
    provider.emit();
    await tester.pumpAndSettle();
    expect(find.text('No sessions yet'), findsOneWidget);
    await provider.dispose();
  });

  testWidgets('shows a distinct access-denied state for nonmembers', (
    tester,
  ) async {
    final provider = FakeStudySessionProvider();
    await _pumpList(tester, provider, userId: 'outsider');
    provider.fail(StudySessionUnauthorizedException('group-1', 'outsider'));
    await tester.pumpAndSettle();

    expect(find.text('Group member access required'), findsOneWidget);
    expect(
      find.text('Only current group members can view study sessions.'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('study-session-retry')), findsOneWidget);
    await provider.dispose();
  });

  testWidgets('filters upcoming, past, and cancelled sessions', (tester) async {
    final provider = FakeStudySessionProvider(
      sessions: [
        testStudySession(id: 'upcoming', startsAt: localTestDate(2, 14)),
        testStudySession(id: 'past', startsAt: localTestDate(-2, 14)),
        testStudySession(
          id: 'cancelled',
          startsAt: localTestDate(3, 14),
          cancelledAt: DateTime.now().toUtc(),
        ),
      ],
    );
    await _pumpList(tester, provider);
    provider.emit();
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('study-session-card-upcoming')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('study-session-card-past')), findsNothing);
    expect(find.text('Upcoming'), findsWidgets);

    await _selectPeriod(tester, StudySessionPeriod.past);
    expect(
      find.byKey(const ValueKey('study-session-card-past')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('study-session-card-upcoming')),
      findsNothing,
    );

    await _selectPeriod(tester, StudySessionPeriod.cancelled);
    expect(
      find.byKey(const ValueKey('study-session-card-cancelled')),
      findsOneWidget,
    );
    expect(find.text('Cancelled'), findsWidgets);
    await provider.dispose();
  });

  testWidgets(
    'preserves selected filter when returning from details and create',
    (tester) async {
      final provider = FakeStudySessionProvider(
        sessions: [
          testStudySession(id: 'past', startsAt: localTestDate(-2, 14)),
          testStudySession(id: 'upcoming', startsAt: localTestDate(2, 14)),
        ],
      );
      await _pumpList(tester, provider);
      provider.emit();
      await tester.pumpAndSettle();
      await _selectPeriod(tester, StudySessionPeriod.past);
      await tester.tap(find.byKey(const ValueKey('study-session-card-past')));
      await tester.pumpAndSettle();
      expect(find.byType(StudySessionDetailsScreen), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('study-session-details-back')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(StudySessionListScreen), findsOneWidget);
      expect(_selectedPeriod(tester), StudySessionPeriod.past);
      expect(
        find.byKey(const ValueKey('study-session-card-past')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('study-session-card-upcoming')),
        findsNothing,
      );

      await tester.tap(find.byKey(const ValueKey('study-session-create')));
      await tester.pumpAndSettle();
      expect(find.byType(CreateStudySessionScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(_selectedPeriod(tester), StudySessionPeriod.past);
      expect(
        find.byKey(const ValueKey('study-session-card-upcoming')),
        findsNothing,
      );
      await provider.dispose();
    },
  );

  testWidgets('does not offer create action to a nonmember', (tester) async {
    final provider = FakeStudySessionProvider();
    await _pumpList(tester, provider, userId: 'outsider');
    provider.emit();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('study-session-create')), findsNothing);
    await provider.dispose();
  });
}

Future<void> _pumpList(
  WidgetTester tester,
  FakeStudySessionProvider provider, {
  String userId = 'member-1',
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: StudySessionListScreen(
        group: testStudyGroup(),
        currentUserId: userId,
        provider: provider,
      ),
    ),
  );
}

Future<void> _selectPeriod(
  WidgetTester tester,
  StudySessionPeriod period,
) async {
  final text = switch (period) {
    StudySessionPeriod.upcoming => 'Upcoming',
    StudySessionPeriod.past => 'Past',
    StudySessionPeriod.cancelled => 'Cancelled',
    StudySessionPeriod.all => 'All',
  };
  await tester.tap(
    find.descendant(
      of: find.byKey(const ValueKey('study-session-period-filter')),
      matching: find.text(text).first,
    ),
  );
  await tester.pumpAndSettle();
}

StudySessionPeriod _selectedPeriod(WidgetTester tester) => tester
    .widget<SegmentedButton<StudySessionPeriod>>(
      find.byKey(const ValueKey('study-session-period-filter')),
    )
    .selected
    .single;
