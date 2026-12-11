import '../models/campus_room.dart';
import '../models/room_availability.dart';

/// Capacity sort direction for room discovery results.
enum RoomCapacitySort { ascending, descending }

/// Criteria used to filter and sort campus rooms.
///
/// A blank search query is treated as no search. A blank building or a
/// non-positive minimum capacity is rejected as an invalid filter.
class RoomFilters {
  RoomFilters({
    String? building,
    int? minimumCapacity,
    this.availability,
    String? searchQuery,
    this.capacitySort,
    this.roomType,
    Iterable<String> requiredAmenities = const [],
  }) : building = _normalizeBuilding(building),
       minimumCapacity = _validateMinimumCapacity(minimumCapacity),
       searchQuery = _normalizeSearchQuery(searchQuery),
       requiredAmenities = _normalizeAmenities(requiredAmenities);

  final String? building;
  final int? minimumCapacity;
  final RoomAvailabilityStatus? availability;
  final String? searchQuery;
  final RoomCapacitySort? capacitySort;
  final CampusRoomType? roomType;
  final Set<String> requiredAmenities;

  static String? _normalizeBuilding(String? value) {
    if (value == null) return null;
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, 'building', 'Must not be empty.');
    }
    return value.trim();
  }

  static int? _validateMinimumCapacity(int? value) {
    if (value != null && value <= 0) {
      throw ArgumentError.value(
        value,
        'minimumCapacity',
        'Must be greater than 0.',
      );
    }
    return value;
  }

  static String? _normalizeSearchQuery(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed.toLowerCase();
  }

  static Set<String> _normalizeAmenities(Iterable<String> values) {
    final normalized = <String>{};
    final seen = <String>{};
    for (final value in values) {
      final trimmed = value.trim();
      if (trimmed.isEmpty) {
        throw ArgumentError.value(
          value,
          'requiredAmenities',
          'Amenities must not be empty.',
        );
      }
      if (seen.add(trimmed.toLowerCase())) normalized.add(trimmed);
    }
    return Set.unmodifiable(normalized);
  }
}

/// Filters and optionally sorts [rooms] without changing the input collection.
///
/// Building selection matches a complete building name, case-insensitively.
/// A requested availability excludes rooms with no matching entry in
/// [availabilityByRoomId]. Search matches a substring of room name or
/// building. Equal capacities retain their original relative order.
List<CampusRoom> filterRooms(
  Iterable<CampusRoom> rooms, {
  required RoomFilters filters,
  Map<String, RoomAvailabilityStatus> availabilityByRoomId = const {},
}) {
  final query = filters.searchQuery;
  final building = filters.building?.toLowerCase();
  final minimumCapacity = filters.minimumCapacity;
  final availability = filters.availability;
  final roomType = filters.roomType;
  final requiredAmenities = filters.requiredAmenities
      .map((amenity) => amenity.toLowerCase())
      .toSet();

  final matches = rooms.where((room) {
    if (building != null && room.building.toLowerCase() != building) {
      return false;
    }
    if (minimumCapacity != null && room.capacity < minimumCapacity) {
      return false;
    }
    if (roomType != null && room.roomType != roomType) return false;
    if (requiredAmenities.isNotEmpty) {
      final roomAmenities = room.amenities
          .map((amenity) => amenity.trim().toLowerCase())
          .toSet();
      if (!requiredAmenities.every(roomAmenities.contains)) return false;
    }
    if (availability != null && availabilityByRoomId[room.id] != availability) {
      return false;
    }
    if (query != null &&
        !room.name.toLowerCase().contains(query) &&
        !room.building.toLowerCase().contains(query)) {
      return false;
    }
    return true;
  }).toList();

  final sort = filters.capacitySort;
  if (sort == null) return matches;

  // Include the original index in the comparison to make capacity sorting
  // stable even though List.sort itself does not promise stable ordering.
  final indexed = matches.indexed.toList();
  indexed.sort((left, right) {
    final capacityOrder = left.$2.capacity.compareTo(right.$2.capacity);
    final directedOrder = sort == RoomCapacitySort.ascending
        ? capacityOrder
        : -capacityOrder;
    return directedOrder != 0 ? directedOrder : left.$1.compareTo(right.$1);
  });
  return indexed.map((entry) => entry.$2).toList();
}
