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
    expect(find.text('Study Room'), findsOneWidget);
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

  testWidgets('shows the type label for every room type', (tester) async {
    for (final type in CampusRoomType.values) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CampusRoomCard(
              room: CampusRoom(
                id: 'room-${type.name}',
                name: 'Room',
                building: 'Hall',
                capacity: 4,
                roomType: type,
              ),
              availability: null,
            ),
          ),
        ),
      );

      expect(find.text(type.label), findsOneWidget, reason: type.name);
      expect(find.byIcon(roomTypeIcon(type)), findsOneWidget);
    }
  });

  testWidgets('lists requested facilities first and highlights them', (
    tester,
  ) async {
    final room = CampusRoom(
      id: 'lab-01',
      name: 'Lab',
      building: 'Engineering Hall',
      capacity: 30,
      roomType: CampusRoomType.computerLab,
      amenities: const [
        'Power outlets',
        'Whiteboard',
        'Large display',
        'Computers',
        'Projector',
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CampusRoomCard(
            room: room,
            availability: RoomAvailabilityStatus.available,
            // Matching is case-insensitive.
            highlightedAmenities: const {'projector', 'Computers'},
          ),
        ),
      ),
    );

    // Four chips are shown, so the fifth amenity collapses into "+1 more".
    expect(find.text('+1 more'), findsOneWidget);
    expect(find.text('Large display'), findsNothing);

    double chipLeft(String amenity) =>
        tester.getTopLeft(find.byKey(ValueKey('amenity-lab-01-$amenity'))).dx;

    // Requested facilities lead the row, in the room's own order.
    expect(chipLeft('Computers'), lessThan(chipLeft('Projector')));
    expect(chipLeft('Projector'), lessThan(chipLeft('Power outlets')));

    // Only requested facilities carry the check mark.
    expect(find.byIcon(Icons.check_rounded), findsNWidgets(2));
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('amenity-lab-01-Computers')),
        matching: find.byIcon(Icons.check_rounded),
      ),
      findsOneWidget,
    );
  });

  testWidgets('never hides a requested facility behind "more"', (tester) async {
    final room = CampusRoom(
      id: 'lab-02',
      name: 'Lab',
      building: 'Hall',
      capacity: 10,
      roomType: CampusRoomType.computerLab,
      amenities: const ['A', 'B', 'C', 'D', 'E', 'F'],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: CampusRoomCard(
              room: room,
              availability: null,
              highlightedAmenities: const {'F', 'E', 'D', 'C', 'B'},
            ),
          ),
        ),
      ),
    );

    for (final amenity in ['B', 'C', 'D', 'E', 'F']) {
      expect(find.text(amenity), findsOneWidget, reason: amenity);
    }
    expect(find.text('A'), findsNothing);
    expect(find.text('+1 more'), findsOneWidget);
  });

  testWidgets('every room type fits a narrow screen with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.5)),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                for (final type in CampusRoomType.values)
                  CampusRoomCard(
                    room: CampusRoom(
                      id: 'room-${type.name}',
                      name: 'A rather long campus room name for ${type.label}',
                      building: 'The Interdisciplinary Engineering Hall',
                      floor: 12,
                      capacity: 120,
                      roomType: type,
                      amenities: const [
                        'Video conferencing',
                        'Adjustable lighting',
                        'Power outlets',
                        'Large display',
                        'Whiteboard',
                      ],
                    ),
                    availability: RoomAvailabilityStatus.available,
                    highlightedAmenities: const {
                      'Video conferencing',
                      'Adjustable lighting',
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );

    // Layout overflows are reported as exceptions.
    expect(tester.takeException(), isNull);
    for (final type in CampusRoomType.values) {
      expect(find.text(type.label), findsOneWidget);
    }
  });
}
