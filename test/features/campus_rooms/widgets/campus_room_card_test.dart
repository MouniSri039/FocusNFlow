import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/campus_rooms/models/campus_room.dart';
import 'package:focus_n_flow/features/campus_rooms/models/room_availability.dart';
import 'package:focus_n_flow/features/campus_rooms/widgets/campus_room_card.dart';

void main() {
  testWidgets('shows room facts, amenities, availability, and handles tap', (
    tester,
  ) async {
    var tapped = false;
    final room = CampusRoom(
      id: 'library-01',
      name: 'Quiet Study Room',
      building: 'University Library',
      floor: 2,
      capacity: 8,
      roomType: CampusRoomType.studyRoom,
      amenities: const ['Whiteboard', 'Power outlets'],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CampusRoomCard(
            room: room,
            availability: RoomAvailabilityStatus.available,
            onTap: () => tapped = true,
          ),
        ),
      ),
    );

    expect(find.text('Quiet Study Room'), findsOneWidget);
    expect(find.text('University Library'), findsOneWidget);
    expect(find.text('Up to 8 people'), findsOneWidget);
    expect(find.text('Floor 2'), findsOneWidget);
    expect(find.text('Whiteboard'), findsOneWidget);
    expect(find.text('Power outlets'), findsOneWidget);
    expect(find.text('Available'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('room-card-library-01')));
    expect(tapped, isTrue);
  });

  testWidgets('shows occupied and unknown availability badges', (tester) async {
    final room = CampusRoom(
      id: 'room-02',
      name: 'Seminar Room',
      building: 'Science Center',
      capacity: 16,
      roomType: CampusRoomType.meetingRoom,
    );
    final unknownRoom = CampusRoom(
      id: 'room-03',
      name: 'Focus Booth',
      building: 'Science Center',
      capacity: 2,
      roomType: CampusRoomType.studyRoom,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              CampusRoomCard(
                room: room,
                availability: RoomAvailabilityStatus.occupied,
              ),
              CampusRoomCard(room: unknownRoom, availability: null),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Occupied'), findsOneWidget);
    expect(find.text('Unknown'), findsOneWidget);
    expect(find.text('Floor not specified'), findsNWidgets(2));
  });
}
