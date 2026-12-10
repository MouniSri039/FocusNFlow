import 'campus_room.dart';

/// Current, changeable availability state for a room.
///
/// Availability is kept separate from [CampusRoom] because it can change
/// independently of a room's descriptive details.
enum RoomAvailabilityStatus { available, occupied }
