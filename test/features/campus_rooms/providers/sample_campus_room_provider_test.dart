import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/campus_rooms/models/campus_room.dart';
import 'package:focus_n_flow/features/campus_rooms/models/room_availability.dart';
import 'package:focus_n_flow/features/campus_rooms/providers/sample_campus_room_provider.dart';

void main() {
  group('SampleCampusRoomProvider', () {
    test('loads a realistic catalog flagged as mock data', () async {
      final catalog = await const SampleCampusRoomProvider().loadCatalog();

      expect(catalog.isMockData, isTrue);
      expect(catalog.rooms.length, inInclusiveRange(10, 12));
    });

    test('covers every room type with at least two rooms each', () async {
      final catalog = await const SampleCampusRoomProvider().loadCatalog();

      for (final type in CampusRoomType.values) {
        final count = catalog.rooms.where((r) => r.roomType == type).length;
        expect(count, greaterThanOrEqualTo(2), reason: type.label);
      }
    });

    test('varies buildings, floors, and capacities', () async {
      final catalog = await const SampleCampusRoomProvider().loadCatalog();

      expect(catalog.rooms.map((r) => r.building).toSet().length, ge(5));
      expect(catalog.rooms.map((r) => r.floor).toSet().length, ge(3));
      expect(catalog.rooms.map((r) => r.capacity).toSet().length, ge(6));
      expect(catalog.rooms.every((r) => r.floor != null), isTrue);
    });

    test('uses unique room ids and ordinary facility names', () async {
      final catalog = await const SampleCampusRoomProvider().loadCatalog();

      final ids = catalog.rooms.map((r) => r.id).toList();
      expect(ids.toSet().length, ids.length);
      for (final room in catalog.rooms) {
        expect(room.amenities, isNotEmpty, reason: room.id);
        expect(
          room.amenities.map((a) => a.toLowerCase()).toSet().length,
          room.amenities.length,
          reason: '${room.id} repeats a facility',
        );
      }
    });

    test('has demo availability for every room, with both states', () async {
      final catalog = await const SampleCampusRoomProvider().loadCatalog();

      expect(
        catalog.availabilityByRoomId.keys.toSet(),
        catalog.rooms.map((r) => r.id).toSet(),
      );
      final states = catalog.availabilityByRoomId.values.toSet();
      expect(states, contains(RoomAvailabilityStatus.available));
      expect(states, contains(RoomAvailabilityStatus.occupied));
    });
  });
}

Matcher ge(int value) => greaterThanOrEqualTo(value);
