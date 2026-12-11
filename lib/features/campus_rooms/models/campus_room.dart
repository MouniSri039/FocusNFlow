/// Describes a campus room that can be shown in room discovery.
///
/// This is a domain model, not a Firestore document definition. A future
/// repository can map its storage format into [CampusRoom].
enum CampusRoomType { studyRoom, computerLab, meetingRoom, collaborationSpace }

extension CampusRoomTypeLabel on CampusRoomType {
  String get label => switch (this) {
    CampusRoomType.studyRoom => 'Study Room',
    CampusRoomType.computerLab => 'Computer Lab',
    CampusRoomType.meetingRoom => 'Meeting Room',
    CampusRoomType.collaborationSpace => 'Collaboration Space',
  };
}

class CampusRoom {
  CampusRoom({
    required String id,
    required String name,
    required String building,
    required int capacity,
    required this.roomType,
    this.floor,
    this.description,
    Iterable<String> amenities = const [],
  }) : id = _requiredText(id, 'id'),
       name = _requiredText(name, 'name'),
       building = _requiredText(building, 'building'),
       capacity = _positiveCapacity(capacity),
       amenities = List.unmodifiable(amenities);

  final String id;
  final String name;
  final String building;
  final int capacity;
  final CampusRoomType roomType;
  final int? floor;
  final String? description;
  final List<String> amenities;

  static String _requiredText(String value, String name) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, name, 'Must not be empty.');
    }
    return value.trim();
  }

  static int _positiveCapacity(int value) {
    if (value <= 0) {
      throw ArgumentError.value(value, 'capacity', 'Must be greater than 0.');
    }
    return value;
  }
}
