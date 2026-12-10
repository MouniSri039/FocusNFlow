import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group_location.dart';
import 'package:focus_n_flow/features/study_groups/widgets/study_group_card.dart';

void main() {
  testWidgets('renders group details, membership, seats, and location', (
    tester,
  ) async {
    final group = _group(
      id: 'group-1',
      name: 'Calculus Workshop',
      subject: 'MATH 201',
      description: 'Practice derivatives and integrals together.',
      memberIds: const ['creator-1', 'student-1'],
      maxMembers: 6,
      meetingLocation: StudyGroupLocation(
        label: 'University Library, Room 2',
        campusRoomId: 'library-room-2',
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: StudyGroupCard(group: group)),
      ),
    );

    expect(find.text('Calculus Workshop'), findsOneWidget);
    expect(find.text('MATH 201'), findsOneWidget);
    expect(
      find.text('Practice derivatives and integrals together.'),
      findsOneWidget,
    );
    expect(find.text('2/6 members'), findsOneWidget);
    expect(find.text('4 seats available'), findsOneWidget);
    expect(find.text('University Library, Room 2'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('study-group-card-group-1')),
      findsOneWidget,
    );
  });

  testWidgets('omits location when the group has no meeting location', (
    tester,
  ) async {
    final group = _group(id: 'group-2');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: StudyGroupCard(group: group)),
      ),
    );

    expect(find.text('Test Group'), findsOneWidget);
    expect(find.byIcon(Icons.location_on_outlined), findsNothing);
  });
}

StudyGroup _group({
  required String id,
  String name = 'Test Group',
  String subject = 'TEST 100',
  String description = 'A test study group.',
  Iterable<String> memberIds = const ['creator-1'],
  int maxMembers = 4,
  StudyGroupLocation? meetingLocation,
}) {
  return StudyGroup(
    id: id,
    name: name,
    subject: subject,
    description: description,
    creatorId: 'creator-1',
    memberIds: memberIds,
    maxMembers: maxMembers,
    meetingLocation: meetingLocation,
    createdAt: DateTime.utc(2026, 1, 1),
  );
}
