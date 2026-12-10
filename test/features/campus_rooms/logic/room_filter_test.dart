import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/campus_rooms/logic/room_filter.dart';
import 'package:focus_n_flow/features/campus_rooms/models/campus_room.dart';
import 'package:focus_n_flow/features/campus_rooms/models/room_availability.dart';

void main() {
  final rooms = [
    _room('a1', 'Quiet Room', 'Arts Hall', 8),
    _room('s1', 'Seminar Room', 'Science Center', 20),
    _room('a2', 'Project Lab', 'Arts Hall', 12),
    _room('s2', 'Quiet Room', 'Science Center', 8),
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

      filterRooms(
        input,
        filters: RoomFilters(capacitySort: RoomCapacitySort.ascending),
      );

      expect(input.map((room) => room.id), ['a1', 's1', 'a2', 's2']);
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
  });
}

CampusRoom _room(String id, String name, String building, int capacity) {
  return CampusRoom(id: id, name: name, building: building, capacity: capacity);
}
