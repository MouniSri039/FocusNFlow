import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/campus_rooms/models/campus_room.dart';
import 'package:focus_n_flow/features/campus_rooms/models/room_availability.dart';
import 'package:focus_n_flow/features/campus_rooms/models/room_catalog.dart';
import 'package:focus_n_flow/features/campus_rooms/providers/campus_room_provider.dart';
import 'package:focus_n_flow/features/campus_rooms/providers/sample_campus_room_provider.dart';
import 'package:focus_n_flow/features/campus_rooms/providers/sample_room_request_provider.dart';
import 'package:focus_n_flow/features/campus_rooms/screens/campus_room_discovery_screen.dart';
import 'package:focus_n_flow/features/campus_rooms/widgets/campus_room_card.dart';

void main() {
  final catalog = RoomCatalog(
    isMockData: true,
    rooms: [
      _room('library-1', 'Quiet Study Room', 'University Library', 8),
      _room(
        'science-1',
        'Project Lab',
        'Science Center',
        12,
        roomType: CampusRoomType.computerLab,
        amenities: const ['Computers', 'Projector', 'Power outlets'],
      ),
      _room('arts-1', 'Study Nook', 'Arts Hall', 4, amenities: ['Whiteboard']),
      _room(
        'union-1',
        'Meeting Room A',
        'Student Union',
        10,
        roomType: CampusRoomType.meetingRoom,
        amenities: const ['Whiteboard', 'Projector', 'Video conferencing'],
      ),
    ],
    availabilityByRoomId: const {
      'library-1': RoomAvailabilityStatus.available,
      'science-1': RoomAvailabilityStatus.occupied,
      'arts-1': RoomAvailabilityStatus.available,
      'union-1': RoomAvailabilityStatus.available,
    },
  );

  const libraryCard = ValueKey('room-card-library-1');
  const scienceCard = ValueKey('room-card-science-1');
  const artsCard = ValueKey('room-card-arts-1');
  const unionCard = ValueKey('room-card-union-1');

  Future<void> open(WidgetTester tester, {double height = 1000}) =>
      _openScreen(tester, _FakeProvider(() async => catalog), height: height);

  group('search and basic filters', () {
    testWidgets('searches room names and building names', (tester) async {
      await open(tester);

      await tester.enterText(
        find.byKey(const ValueKey('room-search')),
        'SCIENCE',
      );
      await tester.pumpAndSettle();

      expect(find.byKey(scienceCard), findsOneWidget);
      expect(find.byKey(libraryCard), findsNothing);
      expect(find.text('1 room'), findsOneWidget);
    });

    testWidgets('building filter limits results to the selected building', (
      tester,
    ) async {
      await open(tester);

      await _openFilters(tester);
      await _chooseDropdown(
        tester,
        const ValueKey('building-filter'),
        'Arts Hall',
      );
      await _applyFilters(tester);

      expect(find.byKey(artsCard), findsOneWidget);
      expect(find.byKey(libraryCard), findsNothing);
      expect(find.text('1 room'), findsOneWidget);
    });

    testWidgets('combines capacity and availability filters', (tester) async {
      await open(tester);

      await _openFilters(tester);
      await _tap(tester, const ValueKey('capacity-8'));
      await _tap(tester, const ValueKey('availability-available'));
      await _applyFilters(tester);

      // 8+ people and available: Quiet Study Room (8) and Meeting Room A (10).
      expect(find.byKey(libraryCard), findsOneWidget);
      expect(find.byKey(unionCard), findsOneWidget);
      expect(find.byKey(scienceCard), findsNothing);
      expect(find.byKey(artsCard), findsNothing);
      expect(find.text('2 rooms'), findsOneWidget);
    });

    testWidgets('room type filter limits results to that type', (tester) async {
      await open(tester);

      await _openFilters(tester);
      await _tap(tester, const ValueKey('room-type-meetingRoom'));
      await _applyFilters(tester);

      expect(find.byKey(unionCard), findsOneWidget);
      expect(find.byKey(libraryCard), findsNothing);
      expect(find.text('1 room'), findsOneWidget);
      expect(find.byKey(const ValueKey('active-room-type')), findsOneWidget);
    });

    testWidgets('multiple required facilities must all be present', (
      tester,
    ) async {
      await open(tester);

      await _openFilters(tester);
      await _tap(tester, const ValueKey('facility-Whiteboard'));
      await _tap(tester, const ValueKey('facility-Projector'));
      await _applyFilters(tester);

      // Whiteboard alone matches 3 rooms and Projector alone 2; only Meeting
      // Room A has both.
      expect(find.byKey(unionCard), findsOneWidget);
      expect(find.byKey(libraryCard), findsNothing);
      expect(find.byKey(scienceCard), findsNothing);
      expect(find.byKey(artsCard), findsNothing);
      expect(find.text('1 room'), findsOneWidget);
    });

    testWidgets('lists every facility in the catalog as a filter option', (
      tester,
    ) async {
      await open(tester);

      await _openFilters(tester);

      for (final facility in [
        'Computers',
        'Power outlets',
        'Projector',
        'Video conferencing',
        'Whiteboard',
      ]) {
        expect(
          find.byKey(ValueKey('facility-$facility')),
          findsOneWidget,
          reason: facility,
        );
      }
    });

    testWidgets('sorts by capacity in either direction', (tester) async {
      await open(tester, height: 2600);

      List<String> visibleOrder() => tester
          .widgetList<CampusRoomCard>(find.byType(CampusRoomCard))
          .map((card) => card.room.id)
          .toList();

      expect(visibleOrder(), ['library-1', 'science-1', 'arts-1', 'union-1']);

      await _openFilters(tester);
      await _tap(tester, const ValueKey('sort-descending'));
      await _applyFilters(tester);
      expect(visibleOrder(), ['science-1', 'union-1', 'library-1', 'arts-1']);

      await _openFilters(tester);
      await _tap(tester, const ValueKey('sort-ascending'));
      await _applyFilters(tester);
      expect(visibleOrder(), ['arts-1', 'library-1', 'union-1', 'science-1']);
    });
  });

  group('active filter count, summary and reset', () {
    testWidgets('shows no count or summary when nothing is filtered', (
      tester,
    ) async {
      await open(tester);

      expect(find.byKey(const ValueKey('active-filter-summary')), findsNothing);
      expect(
        tester
            .widget<Badge>(find.byKey(const ValueKey('filter-badge')))
            .isLabelVisible,
        isFalse,
      );
      expect(find.byKey(const ValueKey('active-building')), findsNothing);
    });

    testWidgets('counts each filter and shows removable summary chips', (
      tester,
    ) async {
      await open(tester);

      await _openFilters(tester);
      await _tap(tester, const ValueKey('room-type-studyRoom'));
      await _tap(tester, const ValueKey('capacity-4'));
      await _tap(tester, const ValueKey('facility-Whiteboard'));
      await _applyFilters(tester);

      expect(find.text('3 filters active'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('filter-badge')),
          matching: find.text('3'),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('active-room-type')), findsOneWidget);
      expect(find.byKey(const ValueKey('active-capacity')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('active-facility-Whiteboard')),
        findsOneWidget,
      );
      expect(find.text('4+ people'), findsOneWidget);

      // Removing one chip drops that filter and updates the count.
      await tester.tap(find.byTooltip('Remove 4+ people'));
      await tester.pumpAndSettle();

      expect(find.text('2 filters active'), findsOneWidget);
      expect(find.byKey(const ValueKey('active-capacity')), findsNothing);
    });

    testWidgets('uses the singular form for one filter', (tester) async {
      await open(tester);

      await _openFilters(tester);
      await _tap(tester, const ValueKey('availability-occupied'));
      await _applyFilters(tester);

      expect(find.text('1 filter active'), findsOneWidget);
      expect(find.byKey(scienceCard), findsOneWidget);
    });

    testWidgets('sorting shows a chip but does not count as a filter', (
      tester,
    ) async {
      await open(tester);

      await _openFilters(tester);
      await _tap(tester, const ValueKey('sort-descending'));
      await _applyFilters(tester);

      expect(find.byKey(const ValueKey('active-sort')), findsOneWidget);
      expect(find.byKey(const ValueKey('active-filter-summary')), findsNothing);
      expect(_resetButton(tester).onPressed, isNotNull);
    });

    testWidgets('reset is disabled until something is applied', (tester) async {
      await open(tester);

      expect(_resetButton(tester).onPressed, isNull);

      await tester.enterText(find.byKey(const ValueKey('room-search')), 'lab');
      await tester.pumpAndSettle();

      expect(_resetButton(tester).onPressed, isNotNull);
    });

    testWidgets('Reset filters clears search, filters, chips and sort', (
      tester,
    ) async {
      await open(tester);

      await tester.enterText(
        find.byKey(const ValueKey('room-search')),
        'study',
      );
      await tester.pumpAndSettle();
      await _openFilters(tester);
      await _tap(tester, const ValueKey('room-type-studyRoom'));
      await _tap(tester, const ValueKey('sort-descending'));
      await _applyFilters(tester);
      expect(find.text('2 rooms'), findsOneWidget);

      await tester.ensureVisible(find.byKey(const ValueKey('reset-filters')));
      await tester.tap(find.byKey(const ValueKey('reset-filters')));
      await tester.pumpAndSettle();

      expect(find.text('4 rooms'), findsOneWidget);
      expect(find.byKey(const ValueKey('active-room-type')), findsNothing);
      expect(find.byKey(const ValueKey('active-sort')), findsNothing);
      expect(find.byKey(const ValueKey('active-filter-summary')), findsNothing);
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('room-search')))
            .controller!
            .text,
        isEmpty,
      );
      expect(_resetButton(tester).onPressed, isNull);
    });
  });

  group('filter sheet', () {
    testWidgets('apply button previews how many rooms will match', (
      tester,
    ) async {
      await open(tester);

      await _openFilters(tester);
      expect(find.text('Show 4 rooms'), findsOneWidget);

      await _tap(tester, const ValueKey('room-type-computerLab'));
      expect(find.text('Show 1 room'), findsOneWidget);

      await _tap(tester, const ValueKey('availability-available'));
      expect(find.text('No matching rooms'), findsOneWidget);
    });

    testWidgets('dismissing the sheet leaves the current filters unchanged', (
      tester,
    ) async {
      await open(tester);

      await _openFilters(tester);
      await _tap(tester, const ValueKey('room-type-meetingRoom'));
      await tester.tapAt(const Offset(215, 5)); // Modal barrier.
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('filter-sheet-apply')), findsNothing);
      expect(find.text('4 rooms'), findsOneWidget);
      expect(find.byKey(const ValueKey('active-room-type')), findsNothing);
    });

    testWidgets('reopening the sheet shows the applied selections', (
      tester,
    ) async {
      await open(tester);

      await _openFilters(tester);
      await _tap(tester, const ValueKey('room-type-studyRoom'));
      await _tap(tester, const ValueKey('facility-Whiteboard'));
      await _applyFilters(tester);
      await _openFilters(tester);

      expect(
        tester
            .widget<ChoiceChip>(
              find.byKey(const ValueKey('room-type-studyRoom')),
            )
            .selected,
        isTrue,
      );
      expect(
        tester
            .widget<FilterChip>(
              find.byKey(const ValueKey('facility-Whiteboard')),
            )
            .selected,
        isTrue,
      );
      expect(
        tester
            .widget<ChoiceChip>(find.byKey(const ValueKey('room-type-any')))
            .selected,
        isFalse,
      );
    });

    testWidgets('sheet reset clears the draft and applies on confirm', (
      tester,
    ) async {
      await open(tester);

      await _openFilters(tester);
      await _tap(tester, const ValueKey('room-type-meetingRoom'));
      await _applyFilters(tester);
      expect(find.text('1 room'), findsOneWidget);

      await _openFilters(tester);
      await tester.tap(find.byKey(const ValueKey('filter-sheet-reset')));
      await tester.pumpAndSettle();
      // Nothing changes behind the sheet until the draft is applied.
      expect(find.text('Show 4 rooms'), findsOneWidget);
      expect(
        tester
            .widget<TextButton>(
              find.byKey(const ValueKey('filter-sheet-reset')),
            )
            .onPressed,
        isNull,
      );
      await _applyFilters(tester);

      expect(find.text('4 rooms'), findsOneWidget);
      expect(find.byKey(const ValueKey('active-room-type')), findsNothing);
    });
  });

  group('room cards', () {
    testWidgets('show type, building, floor, capacity and availability', (
      tester,
    ) async {
      // Tall viewport so the lazily built list includes the fourth card.
      await open(tester, height: 2600);

      final card = find.byKey(unionCard);
      expect(
        find.descendant(of: card, matching: find.text('Meeting Room')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text('Student Union')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text('Floor 1')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text('Up to 10 people')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text('Available')),
        findsOneWidget,
      );
    });

    testWidgets('highlight the facilities that were selected as filters', (
      tester,
    ) async {
      await open(tester);

      await _openFilters(tester);
      await _tap(tester, const ValueKey('facility-Projector'));
      await _applyFilters(tester);

      Finder check(String roomId, String amenity) => find.descendant(
        of: find.byKey(ValueKey('amenity-$roomId-$amenity')),
        matching: find.byIcon(Icons.check_rounded),
      );

      expect(check('union-1', 'Projector'), findsOneWidget);
      expect(check('science-1', 'Projector'), findsOneWidget);
      expect(check('union-1', 'Whiteboard'), findsNothing);
    });
  });

  group('navigation', () {
    testWidgets('opens details when a room card is tapped', (tester) async {
      await open(tester);

      await tester.tap(find.byKey(libraryCard));
      await tester.pumpAndSettle();

      expect(find.text('Room details'), findsOneWidget);
      expect(find.text('Quiet Study Room'), findsOneWidget);
      expect(find.text('Study Room'), findsOneWidget);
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

    testWidgets('keeps search, filters and sort after returning from details', (
      tester,
    ) async {
      await open(tester);

      await tester.enterText(find.byKey(const ValueKey('room-search')), 'room');
      await tester.pumpAndSettle();
      await _openFilters(tester);
      await _tap(tester, const ValueKey('availability-available'));
      await _tap(tester, const ValueKey('facility-Whiteboard'));
      await _tap(tester, const ValueKey('sort-descending'));
      await _applyFilters(tester);
      // "room" + available + whiteboard: Quiet Study Room, Meeting Room A.
      expect(find.text('2 rooms'), findsOneWidget);

      await tester.tap(find.byKey(unionCard));
      await tester.pumpAndSettle();
      expect(find.text('Room details'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(find.text('Room details'), findsNothing);
      expect(find.text('2 rooms'), findsOneWidget);
      expect(find.text('2 filters active'), findsOneWidget);
      expect(find.byKey(const ValueKey('active-availability')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('active-facility-Whiteboard')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('active-sort')), findsOneWidget);
      expect(find.byKey(libraryCard), findsOneWidget);
      expect(find.byKey(unionCard), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('room-search')))
            .controller!
            .text,
        'room',
      );
    });
  });

  group('states', () {
    testWidgets('shows empty state when no room matches', (tester) async {
      await open(tester);

      await tester.enterText(
        find.byKey(const ValueKey('room-search')),
        'no such room',
      );
      await tester.pumpAndSettle();

      expect(find.text('No rooms match your filters'), findsOneWidget);
      expect(find.text('0 rooms'), findsOneWidget);
    });

    testWidgets('empty state clears filters and search', (tester) async {
      await open(tester);

      await _openFilters(tester);
      await _tap(tester, const ValueKey('room-type-computerLab'));
      await _tap(tester, const ValueKey('availability-available'));
      await _applyFilters(tester);
      expect(find.text('No rooms match your filters'), findsOneWidget);

      await tester.tap(find.text('Clear filters'));
      await tester.pumpAndSettle();

      expect(find.text('No rooms match your filters'), findsNothing);
      expect(find.text('4 rooms'), findsOneWidget);
      expect(find.byKey(const ValueKey('active-room-type')), findsNothing);
    });

    testWidgets('shows loading state while provider is pending', (
      tester,
    ) async {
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

    testWidgets('retry loads the rooms once the provider recovers', (
      tester,
    ) async {
      var attempts = 0;
      await _openScreen(
        tester,
        _FakeProvider(() async {
          attempts++;
          if (attempts == 1) throw StateError('offline');
          return catalog;
        }),
      );
      expect(find.text('Rooms could not be loaded'), findsOneWidget);

      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();

      expect(find.text('Rooms could not be loaded'), findsNothing);
      expect(find.text('4 rooms'), findsOneWidget);
    });
  });

  testWidgets('stays usable on a small phone with large text', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final roomProvider = const SampleCampusRoomProvider();
    final requestProvider = SampleRoomRequestProvider(
      roomProvider: roomProvider,
      requesterId: 'large-text-test-user',
    );
    addTearDown(requestProvider.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(useMaterial3: true),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.5)),
          child: child!,
        ),
        home: CampusRoomDiscoveryScreen(
          provider: roomProvider,
          requestProvider: requestProvider,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // With large text the intro fills the first screen, so scroll to the
    // search row as a person would.
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('open-filters')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await _openFilters(tester);
    await _tap(tester, const ValueKey('room-type-computerLab'));
    await _tap(tester, const ValueKey('capacity-8'));
    await _tap(tester, const ValueKey('facility-Projector'));
    await _tap(tester, const ValueKey('facility-Power outlets'));
    await _tap(tester, const ValueKey('sort-ascending'));
    await _applyFilters(tester);

    expect(find.text('4 filters active'), findsOneWidget);
    expect(find.byType(CampusRoomCard), findsWidgets);
    // Layout overflows are reported as exceptions.
    expect(tester.takeException(), isNull);
  });

  testWidgets('works with the bundled sample catalog', (tester) async {
    await _openScreen(tester, const SampleCampusRoomProvider(), height: 5000);

    expect(
      find.text(
        'SAMPLE DATA  ·  Demo availability only; no reservations are created.',
      ),
      findsOneWidget,
    );
    expect(find.byType(CampusRoomCard), findsNWidgets(11));

    await _openFilters(tester);
    await _tap(tester, const ValueKey('room-type-computerLab'));
    await _applyFilters(tester);
    expect(find.byType(CampusRoomCard), findsNWidgets(2));
  });
}

Future<void> _openScreen(
  WidgetTester tester,
  CampusRoomProvider provider, {
  bool settle = true,
  double height = 1000,
}) async {
  tester.view.physicalSize = Size(430, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: _screenWithRequestProvider(tester, provider),
    ),
  );
  if (settle) await tester.pumpAndSettle();
}

Widget _screenWithRequestProvider(
  WidgetTester tester,
  CampusRoomProvider provider,
) {
  final requestProvider = SampleRoomRequestProvider(
    roomProvider: provider,
    requesterId: 'campus-room-test-user',
  );
  addTearDown(requestProvider.dispose);
  return CampusRoomDiscoveryScreen(
    provider: provider,
    requestProvider: requestProvider,
  );
}

Future<void> _openFilters(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const ValueKey('open-filters')));
  await tester.tap(find.byKey(const ValueKey('open-filters')));
  await tester.pumpAndSettle();
}

Future<void> _applyFilters(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('filter-sheet-apply')));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

TextButton _resetButton(WidgetTester tester) =>
    tester.widget<TextButton>(find.byKey(const ValueKey('reset-filters')));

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
  List<String> amenities = const ['Whiteboard', 'Power outlets'],
}) {
  return CampusRoom(
    id: id,
    name: name,
    building: building,
    capacity: capacity,
    roomType: roomType,
    floor: 1,
    description: 'A sample room for testing.',
    amenities: amenities,
  );
}

class _FakeProvider implements CampusRoomProvider {
  const _FakeProvider(this.loader);

  final Future<RoomCatalog> Function() loader;

  @override
  Future<RoomCatalog> loadCatalog() => loader();
}
