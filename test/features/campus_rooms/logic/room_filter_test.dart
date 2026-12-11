import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/campus_rooms/logic/room_filter.dart';
import 'package:focus_n_flow/features/campus_rooms/models/campus_room.dart';
import 'package:focus_n_flow/features/campus_rooms/models/room_availability.dart';

void main() {
  final rooms = [
    _room(
      'a1',
      'Quiet Room',
      'Arts Hall',
      8,
      roomType: CampusRoomType.studyRoom,
      amenities: const ['Whiteboard', 'Power outlets'],
    ),
    _room(
      's1',
      'Seminar Room',
      'Science Center',
      20,
      roomType: CampusRoomType.meetingRoom,
      amenities: const ['Projector', 'Whiteboard'],
    ),
    _room(
      'a2',
      'Project Lab',
      'Arts Hall',
      12,
      roomType: CampusRoomType.collaborationSpace,
      amenities: const ['Movable tables', 'Whiteboard'],
    ),
    _room(
      's2',
      'Quiet Room',
      'Science Center',
      8,
      roomType: CampusRoomType.computerLab,
      amenities: const ['Computers', 'Power outlets'],
    ),
  ];
  final availability = {
    'a1': RoomAvailabilityStatus.available,
    's1': RoomAvailabilityStatus.occupied,
    'a2': RoomAvailabilityStatus.occupied,
    's2': RoomAvailabilityStatus.available,
  };

  group('filterRooms', () {
    test('filters available and occupied rooms', () {
      final availableRooms = filterRooms(
        rooms,
        filters: RoomFilters(availability: RoomAvailabilityStatus.available),
        availabilityByRoomId: availability,
      );
      final occupiedRooms = filterRooms(
        rooms,
        filters: RoomFilters(availability: RoomAvailabilityStatus.occupied),
        availabilityByRoomId: availability,
      );

      expect(availableRooms.map((room) => room.id), ['a1', 's2']);
      expect(occupiedRooms.map((room) => room.id), ['s1', 'a2']);
    });

    test('filters by an exact building name without case sensitivity', () {
      final result = filterRooms(
        rooms,
        filters: RoomFilters(building: ' arts hall '),
      );

      expect(result.map((room) => room.id), ['a1', 'a2']);
    });

    test('filters by minimum capacity threshold', () {
      final result = filterRooms(
        rooms,
        filters: RoomFilters(minimumCapacity: 12),
      );

      expect(result.map((room) => room.id), ['s1', 'a2']);
    });

    test('filters every supported room type exactly', () {
      for (final roomType in CampusRoomType.values) {
        final result = filterRooms(
          rooms,
          filters: RoomFilters(roomType: roomType),
        );

        expect(result, hasLength(1));
        expect(result.single.roomType, roomType);
      }
    });

    test('a selected room type excludes every different type', () {
      final result = filterRooms(
        rooms,
        filters: RoomFilters(roomType: CampusRoomType.computerLab),
      );

      expect(result.map((room) => room.id), ['s2']);
      expect(
        result.where((room) => room.roomType != CampusRoomType.computerLab),
        isEmpty,
      );
    });

    test('filters by one or all selected amenities', () {
      final oneAmenity = filterRooms(
        rooms,
        filters: RoomFilters(requiredAmenities: const ['Computers']),
      );
      final multipleAmenities = filterRooms(
        rooms,
        filters: RoomFilters(
          requiredAmenities: const ['Computers', 'Power outlets'],
        ),
      );

      expect(oneAmenity.map((room) => room.id), ['s2']);
      expect(multipleAmenities.map((room) => room.id), ['s2']);
    });

    test('matches amenity names case-insensitively', () {
      final result = filterRooms(
        rooms,
        filters: RoomFilters(
          requiredAmenities: const ['  cOmPuTeRs ', 'POWER OUTLETS'],
        ),
      );

      expect(result.map((room) => room.id), ['s2']);
    });

    test('returns no rooms unless every selected amenity is present', () {
      final result = filterRooms(
        rooms,
        filters: RoomFilters(
          requiredAmenities: const ['Computers', 'Projector'],
        ),
      );

      expect(result, isEmpty);
    });

    test('combines type, amenities, building, capacity, and availability', () {
      final result = filterRooms(
        rooms,
        filters: RoomFilters(
          roomType: CampusRoomType.computerLab,
          requiredAmenities: const ['computers', 'Power outlets'],
          building: 'Science Center',
          minimumCapacity: 8,
          availability: RoomAvailabilityStatus.available,
        ),
        availabilityByRoomId: availability,
      );

      expect(result.map((room) => room.id), ['s2']);
    });

    test('combines building, capacity and availability filters', () {
      final result = filterRooms(
        rooms,
        filters: RoomFilters(
          building: 'Arts Hall',
          minimumCapacity: 10,
          availability: RoomAvailabilityStatus.occupied,
        ),
        availabilityByRoomId: availability,
      );

      expect(result.map((room) => room.id), ['a2']);
    });

    test('searches room names and building names case-insensitively', () {
      final nameMatches = filterRooms(
        rooms,
        filters: RoomFilters(searchQuery: 'QUIET'),
      );
      final buildingMatches = filterRooms(
        rooms,
        filters: RoomFilters(searchQuery: 'SCIENCE'),
      );

      expect(nameMatches.map((room) => room.id), ['a1', 's2']);
      expect(buildingMatches.map((room) => room.id), ['s1', 's2']);
    });

    test('returns an empty list when no rooms match', () {
      final result = filterRooms(
        rooms,
        filters: RoomFilters(building: 'Engineering Hall'),
      );

      expect(result, isEmpty);
    });

    test(
      'excludes rooms with unknown availability when filtering by status',
      () {
        final result = filterRooms(
          rooms,
          filters: RoomFilters(availability: RoomAvailabilityStatus.available),
          availabilityByRoomId: const {'a1': RoomAvailabilityStatus.available},
        );

        expect(result.map((room) => room.id), ['a1']);
      },
    );

    test('sorts by capacity in either direction and keeps ties stable', () {
      final ascending = filterRooms(
        rooms,
        filters: RoomFilters(capacitySort: RoomCapacitySort.ascending),
      );
      final descending = filterRooms(
        rooms,
        filters: RoomFilters(capacitySort: RoomCapacitySort.descending),
      );

      expect(ascending.map((room) => room.id), ['a1', 's2', 'a2', 's1']);
      expect(descending.map((room) => room.id), ['s1', 'a2', 'a1', 's2']);
    });

    test('does not mutate the input collection', () {
      final input = List<CampusRoom>.of(rooms);
      final selectedAmenities = ['Computers', 'Power outlets'];
      final filters = RoomFilters(
        requiredAmenities: selectedAmenities,
        capacitySort: RoomCapacitySort.ascending,
      );

      selectedAmenities.add('Whiteboard');
      final result = filterRooms(input, filters: filters);
      result.clear();

      expect(input.map((room) => room.id), ['a1', 's1', 'a2', 's2']);
      expect(filters.requiredAmenities, {'Computers', 'Power outlets'});
      expect(
        () => filters.requiredAmenities.add('Whiteboard'),
        throwsUnsupportedError,
      );
    });
  });

  group('RoomFilters', () {
    test('rejects blank building names', () {
      expect(() => RoomFilters(building: '  '), throwsArgumentError);
    });

    test('rejects zero or negative minimum capacity', () {
      for (final capacity in [0, -1]) {
        expect(
          () => RoomFilters(minimumCapacity: capacity),
          throwsArgumentError,
        );
      }
    });

    test('treats a blank search query as no search', () {
      final result = filterRooms(
        rooms,
        filters: RoomFilters(searchQuery: '  '),
      );

      expect(result.map((room) => room.id), rooms.map((room) => room.id));
    });

    test('default filters match all rooms in original order', () {
      final filters = RoomFilters();
      final result = filterRooms(rooms, filters: filters);

      expect(filters.building, isNull);
      expect(filters.minimumCapacity, isNull);
      expect(filters.availability, isNull);
      expect(filters.searchQuery, isNull);
      expect(filters.capacitySort, isNull);
      expect(filters.roomType, isNull);
      expect(filters.requiredAmenities, isEmpty);
      expect(result.map((room) => room.id), rooms.map((room) => room.id));
    });

    test('rejects blank required amenity filters', () {
      expect(
        () => RoomFilters(requiredAmenities: const ['Whiteboard', ' ']),
        throwsArgumentError,
      );
    });
  });
}

CampusRoom _room(
  String id,
  String name,
  String building,
  int capacity, {
  CampusRoomType roomType = CampusRoomType.studyRoom,
  Iterable<String> amenities = const [],
}) {
  return CampusRoom(
    id: id,
    name: name,
    building: building,
    capacity: capacity,
    roomType: roomType,
    amenities: amenities,
  );
}
