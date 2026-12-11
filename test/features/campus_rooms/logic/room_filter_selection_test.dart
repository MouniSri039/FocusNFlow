import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/campus_rooms/logic/room_filter.dart';
import 'package:focus_n_flow/features/campus_rooms/logic/room_filter_selection.dart';
import 'package:focus_n_flow/features/campus_rooms/models/campus_room.dart';
import 'package:focus_n_flow/features/campus_rooms/models/room_availability.dart';

void main() {
  group('RoomFilterSelection', () {
    test('none has no active filters and is not customized', () {
      expect(RoomFilterSelection.none.activeFilterCount, 0);
      expect(RoomFilterSelection.none.hasActiveFilters, isFalse);
      expect(RoomFilterSelection.none.isCustomized, isFalse);
    });

    test('counts each narrowing filter and each required facility', () {
      final selection = RoomFilterSelection(
        building: 'Science Center',
        roomType: CampusRoomType.computerLab,
        minimumCapacity: 8,
        availability: RoomAvailabilityStatus.available,
        requiredAmenities: {'Projector', 'Computers'},
      );

      expect(selection.activeFilterCount, 6);
      expect(selection.hasActiveFilters, isTrue);
    });

    test('sorting alone is customized but not a filter', () {
      final selection = RoomFilterSelection(
        capacitySort: RoomCapacitySort.descending,
      );

      expect(selection.activeFilterCount, 0);
      expect(selection.hasActiveFilters, isFalse);
      expect(selection.isCustomized, isTrue);
    });

    test('toFilters carries every field plus the search query', () {
      final selection = RoomFilterSelection(
        building: 'Arts Hall',
        roomType: CampusRoomType.meetingRoom,
        minimumCapacity: 4,
        availability: RoomAvailabilityStatus.occupied,
        requiredAmenities: {'Whiteboard'},
        capacitySort: RoomCapacitySort.ascending,
      );

      final filters = selection.toFilters(searchQuery: '  Lab ');

      expect(filters.building, 'Arts Hall');
      expect(filters.roomType, CampusRoomType.meetingRoom);
      expect(filters.minimumCapacity, 4);
      expect(filters.availability, RoomAvailabilityStatus.occupied);
      expect(filters.requiredAmenities, {'Whiteboard'});
      expect(filters.capacitySort, RoomCapacitySort.ascending);
      expect(filters.searchQuery, 'lab');
    });
  });

  group('RoomFilterSelection.copyWith', () {
    final full = RoomFilterSelection(
      building: 'Arts Hall',
      roomType: CampusRoomType.studyRoom,
      minimumCapacity: 4,
      availability: RoomAvailabilityStatus.available,
      requiredAmenities: {'Whiteboard'},
      capacitySort: RoomCapacitySort.ascending,
    );

    test('keeps every field when nothing is passed', () {
      final copy = full.copyWith();

      expect(copy.building, 'Arts Hall');
      expect(copy.roomType, CampusRoomType.studyRoom);
      expect(copy.minimumCapacity, 4);
      expect(copy.availability, RoomAvailabilityStatus.available);
      expect(copy.requiredAmenities, {'Whiteboard'});
      expect(copy.capacitySort, RoomCapacitySort.ascending);
    });

    test('replaces a field and leaves the others', () {
      final copy = full.copyWith(minimumCapacity: 12);

      expect(copy.minimumCapacity, 12);
      expect(copy.building, 'Arts Hall');
    });

    test('clears nullable fields when null is passed explicitly', () {
      final copy = full.copyWith(
        building: null,
        roomType: null,
        minimumCapacity: null,
        availability: null,
        capacitySort: null,
        requiredAmenities: const {},
      );

      expect(copy.activeFilterCount, 0);
      expect(copy.isCustomized, isFalse);
    });
  });

  test('copies and protects caller-owned facility selections', () {
    final amenities = {'Whiteboard'};
    final selection = RoomFilterSelection(requiredAmenities: amenities);

    amenities.add('Projector');

    expect(selection.requiredAmenities, {'Whiteboard'});
    expect(
      () => selection.requiredAmenities.add('Computers'),
      throwsUnsupportedError,
    );

    final replacement = {'Large display'};
    final copy = selection.copyWith(requiredAmenities: replacement);
    replacement.clear();
    expect(copy.requiredAmenities, {'Large display'});
  });

  group('collectRoomFacilities', () {
    CampusRoom room(String id, List<String> amenities) => CampusRoom(
      id: id,
      name: id,
      building: 'Hall',
      capacity: 4,
      roomType: CampusRoomType.studyRoom,
      amenities: amenities,
    );

    test('returns distinct names sorted case-insensitively', () {
      final facilities = collectRoomFacilities([
        room('a', ['whiteboard', 'Projector']),
        room('b', ['Whiteboard', 'Computers', ' Projector ']),
      ]);

      expect(facilities, ['Computers', 'Projector', 'whiteboard']);
    });

    test('returns an empty list when rooms have no amenities', () {
      expect(collectRoomFacilities([room('a', const [])]), isEmpty);
      expect(collectRoomFacilities(const []), isEmpty);
    });
  });
}
