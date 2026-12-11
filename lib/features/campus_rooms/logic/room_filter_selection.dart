import '../models/campus_room.dart';
import '../models/room_availability.dart';
import 'room_filter.dart';

/// Minimum-capacity choices offered by the discovery filters.
const roomCapacityOptions = [2, 4, 8, 12, 20];

const Object _keep = Object();

/// The filter and sort choices a person makes in the discovery filter sheet.
///
/// Free-text search is kept separately because it lives on the main screen.
/// This value is immutable so the screen can keep it across navigation and the
/// sheet can edit a draft without affecting the live results until applied.
class RoomFilterSelection {
  RoomFilterSelection({
    this.building,
    this.roomType,
    this.minimumCapacity,
    this.availability,
    Set<String> requiredAmenities = const {},
    this.capacitySort,
  }) : requiredAmenities = Set.unmodifiable(requiredAmenities);

  /// No filters and the recommended (original) order.
  static final none = RoomFilterSelection();

  final String? building;
  final CampusRoomType? roomType;
  final int? minimumCapacity;
  final RoomAvailabilityStatus? availability;
  final Set<String> requiredAmenities;
  final RoomCapacitySort? capacitySort;

  /// Number of narrowing filters in use. Each required facility counts once.
  /// Sorting changes order, not membership, so it is not counted.
  int get activeFilterCount =>
      (building != null ? 1 : 0) +
      (roomType != null ? 1 : 0) +
      (minimumCapacity != null ? 1 : 0) +
      (availability != null ? 1 : 0) +
      requiredAmenities.length;

  bool get hasActiveFilters => activeFilterCount > 0;

  /// Whether anything differs from [none], including the sort order.
  bool get isCustomized => hasActiveFilters || capacitySort != null;

  /// Returns a copy with the given fields replaced.
  ///
  /// Nullable fields accept an explicit `null` to clear them, which is why
  /// they are typed [Object]? and checked against a private sentinel.
  RoomFilterSelection copyWith({
    Object? building = _keep,
    Object? roomType = _keep,
    Object? minimumCapacity = _keep,
    Object? availability = _keep,
    Set<String>? requiredAmenities,
    Object? capacitySort = _keep,
  }) {
    return RoomFilterSelection(
      building: identical(building, _keep)
          ? this.building
          : building as String?,
      roomType: identical(roomType, _keep)
          ? this.roomType
          : roomType as CampusRoomType?,
      minimumCapacity: identical(minimumCapacity, _keep)
          ? this.minimumCapacity
          : minimumCapacity as int?,
      availability: identical(availability, _keep)
          ? this.availability
          : availability as RoomAvailabilityStatus?,
      requiredAmenities: requiredAmenities ?? this.requiredAmenities,
      capacitySort: identical(capacitySort, _keep)
          ? this.capacitySort
          : capacitySort as RoomCapacitySort?,
    );
  }

  RoomFilters toFilters({String? searchQuery}) {
    return RoomFilters(
      building: building,
      minimumCapacity: minimumCapacity,
      availability: availability,
      searchQuery: searchQuery,
      capacitySort: capacitySort,
      roomType: roomType,
      requiredAmenities: requiredAmenities,
    );
  }
}

/// Distinct facility names across [rooms], sorted case-insensitively.
///
/// Names that differ only by case are merged, keeping the first spelling seen.
List<String> collectRoomFacilities(Iterable<CampusRoom> rooms) {
  final byKey = <String, String>{};
  for (final room in rooms) {
    for (final amenity in room.amenities) {
      final trimmed = amenity.trim();
      if (trimmed.isEmpty) continue;
      byKey.putIfAbsent(trimmed.toLowerCase(), () => trimmed);
    }
  }
  return byKey.values.toList()
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
}
