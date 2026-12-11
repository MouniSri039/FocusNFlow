import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/campus_rooms/models/campus_room.dart';
import 'package:focus_n_flow/features/campus_rooms/models/room_availability.dart';
import 'package:focus_n_flow/features/campus_rooms/models/room_catalog.dart';
import 'package:focus_n_flow/features/campus_rooms/providers/campus_room_provider.dart';
import 'package:focus_n_flow/features/campus_rooms/screens/campus_room_discovery_screen.dart';

void main() {
  final catalog = RoomCatalog(
    isMockData: true,
    rooms: [
      _room('library-1', 'Quiet Study Room', 'University Library', 8),
      _room('science-1', 'Project Lab', 'Science Center', 12),
      _room('arts-1', 'Study Nook', 'Arts Hall', 4),
    ],
    availabilityByRoomId: const {
      'library-1': RoomAvailabilityStatus.available,
      'science-1': RoomAvailabilityStatus.occupied,
      'arts-1': RoomAvailabilityStatus.available,
    },
  );

  testWidgets('searches room names and building names', (tester) async {
    await _openScreen(tester, _FakeProvider(() async => catalog));

    await tester.enterText(
      find.byKey(const ValueKey('room-search')),
      'SCIENCE',
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('room-card-science-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('room-card-library-1')), findsNothing);
    expect(find.text('1 room'), findsOneWidget);
  });

  testWidgets('building filter limits results to the selected building', (
    tester,
  ) async {
    await _openScreen(tester, _FakeProvider(() async => catalog));

    await _chooseDropdown(
      tester,
      const ValueKey('building-filter'),
      'Arts Hall',
    );

    expect(find.byKey(const ValueKey('room-card-arts-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('room-card-library-1')), findsNothing);
    expect(find.text('1 room'), findsOneWidget);
  });

  testWidgets('combines capacity and availability filters', (tester) async {
    await _openScreen(tester, _FakeProvider(() async => catalog));

    await _chooseDropdown(
      tester,
      const ValueKey('capacity-filter'),
      '8+ people',
    );
    await _chooseDropdown(
      tester,
      const ValueKey('availability-filter'),
      'Available',
    );

    expect(find.byKey(const ValueKey('room-card-library-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('room-card-science-1')), findsNothing);
    expect(find.byKey(const ValueKey('room-card-arts-1')), findsNothing);
    expect(find.text('1 room'), findsOneWidget);
  });

  testWidgets('shows empty state when no room matches', (tester) async {
    await _openScreen(tester, _FakeProvider(() async => catalog));

    await tester.enterText(
      find.byKey(const ValueKey('room-search')),
      'no such room',
    );
    await tester.pumpAndSettle();

    expect(find.text('No rooms match your filters'), findsOneWidget);
    expect(find.text('0 rooms'), findsOneWidget);
  });

  testWidgets('opens details when a room card is tapped', (tester) async {
    await _openScreen(tester, _FakeProvider(() async => catalog));

    await tester.tap(find.byKey(const ValueKey('room-card-library-1')));
    await tester.pumpAndSettle();

    expect(find.text('Room details'), findsOneWidget);
    expect(find.text('Quiet Study Room'), findsOneWidget);
    expect(
      find.text(
        'Sample room data · availability is a demo state and does not create a reservation.',
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining('No reservation has been created.'),
      findsOneWidget,
    );
  });

  testWidgets('shows loading state while provider is pending', (tester) async {
    final pending = Completer<RoomCatalog>();
    await _openScreen(
      tester,
      _FakeProvider(() => pending.future),
      settle: false,
    );

    expect(find.text('Loading campus rooms…'), findsOneWidget);
    pending.complete(catalog);
    await tester.pumpAndSettle();
    expect(find.text('Find your study space'), findsOneWidget);
  });

  testWidgets('shows retry state when provider fails', (tester) async {
    await _openScreen(
      tester,
      _FakeProvider(() async => throw StateError('offline')),
    );

    expect(find.text('Rooms could not be loaded'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });
}

Future<void> _openScreen(
  WidgetTester tester,
  CampusRoomProvider provider, {
  bool settle = true,
}) async {
  tester.view.physicalSize = const Size(430, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: CampusRoomDiscoveryScreen(provider: provider),
    ),
  );
  if (settle) await tester.pumpAndSettle();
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

CampusRoom _room(
  String id,
  String name,
  String building,
  int capacity, {
  CampusRoomType roomType = CampusRoomType.studyRoom,
}) {
  return CampusRoom(
    id: id,
    name: name,
    building: building,
    capacity: capacity,
    roomType: roomType,
    floor: 1,
    description: 'A sample room for testing.',
    amenities: const ['Whiteboard', 'Power outlets'],
  );
}

class _FakeProvider implements CampusRoomProvider {
  const _FakeProvider(this.loader);

  final Future<RoomCatalog> Function() loader;

  @override
  Future<RoomCatalog> loadCatalog() => loader();
}
