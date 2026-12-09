import 'campus_room.dart';
import 'room_availability.dart';

/// Room descriptions and their current availability, loaded as one snapshot.
class RoomCatalog {
  RoomCatalog({
    required Iterable<CampusRoom> rooms,
    required Map<String, RoomAvailabilityStatus> availabilityByRoomId,
    this.isMockData = false,
  }) : rooms = List.unmodifiable(rooms),
       availabilityByRoomId = Map.unmodifiable(availabilityByRoomId);

  final List<CampusRoom> rooms;
  final Map<String, RoomAvailabilityStatus> availabilityByRoomId;
  final bool isMockData;
}
