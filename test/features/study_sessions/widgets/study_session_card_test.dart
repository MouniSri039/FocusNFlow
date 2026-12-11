import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group_location.dart';
import 'package:focus_n_flow/features/study_sessions/widgets/study_session_card.dart';

import '../study_session_test_support.dart';

void main() {
  testWidgets('renders date, local time, location, and status', (tester) async {
    final start = localTestDate(2, 14);
    final session = testStudySession(
      startsAt: start,
      location: StudyGroupLocation(label: 'Science Library, Room 4'),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StudySessionCard(session: session, now: DateTime.now()),
        ),
      ),
    );

    final localizations = MaterialLocalizations.of(
      tester.element(find.byType(StudySessionCard)),
    );
    expect(find.text(session.title), findsOneWidget);
    expect(find.text(localizations.formatFullDate(start)), findsOneWidget);
    expect(
      find.textContaining(
        localizations.formatTimeOfDay(TimeOfDay.fromDateTime(start)),
      ),
      findsOneWidget,
    );
    expect(find.text('Science Library, Room 4'), findsOneWidget);
    expect(find.text('Upcoming'), findsOneWidget);
  });

  testWidgets('shows past and cancelled status', (tester) async {
    final past = testStudySession(startsAt: localTestDate(-2, 14));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: StudySessionCard(session: past)),
      ),
    );
    expect(find.text('Past'), findsOneWidget);

    final cancelled = testStudySession(
      id: 'cancelled',
      startsAt: localTestDate(2, 14),
      cancelledAt: DateTime.now().toUtc(),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: StudySessionCard(session: cancelled)),
      ),
    );
    expect(find.text('Cancelled'), findsOneWidget);
  });

  testWidgets(
    'handles a narrow screen and long session text without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final longSession = testStudySession(
        title: 'A very long session title about advanced graph traversal techniques',
        location: StudyGroupLocation(
          label: 'A long campus building name and room number 123456',
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(children: [StudySessionCard(session: longSession)]),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(
        find.byKey(const ValueKey('study-session-card-session-1')),
        findsOneWidget,
      );
    },
  );
}
