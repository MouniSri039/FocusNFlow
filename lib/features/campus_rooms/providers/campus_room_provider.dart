import '../models/room_catalog.dart';

/// Supplies room discovery data to the presentation layer.
///
/// Implementations can later load from a repository without changing the UI.
abstract interface class CampusRoomProvider {
  Future<RoomCatalog> loadCatalog();
}
