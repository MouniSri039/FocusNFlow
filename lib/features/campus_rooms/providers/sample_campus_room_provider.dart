import '../models/campus_room.dart';
import '../models/room_availability.dart';
import '../models/room_catalog.dart';
import 'campus_room_provider.dart';

/// Local demo data for room discovery. It does not read or write Firebase.
class SampleCampusRoomProvider implements CampusRoomProvider {
  const SampleCampusRoomProvider();

  static final _catalog = RoomCatalog(
    isMockData: true,
    rooms: [
      CampusRoom(
        id: 'library-quiet-01',
        name: 'Quiet Study Room',
        building: 'University Library',
        floor: 2,
        capacity: 8,
        description:
            'A calm, enclosed room for focused individual or small-group work.',
        amenities: ['Whiteboard', 'Power outlets', 'Natural light'],
      ),
      CampusRoom(
        id: 'library-collab-02',
        name: 'Collaborative Study Room',
        building: 'University Library',
        floor: 3,
        capacity: 12,
        description:
            'A flexible space for project work, discussion, and shared study.',
        amenities: ['Display screen', 'Whiteboard', 'Video conferencing'],
      ),
      CampusRoom(
        id: 'science-seminar-01',
        name: 'Seminar Room 104',
        building: 'Science Center',
        floor: 1,
        capacity: 20,
        description:
            'A seminar-style room with space for a larger study group.',
        amenities: ['Projector', 'Power outlets', 'Whiteboard'],
      ),
      CampusRoom(
        id: 'arts-project-03',
        name: 'Project Studio',
        building: 'Arts Hall',
        floor: 3,
        capacity: 6,
        description: 'A compact studio for small teams and creative projects.',
        amenities: ['Movable tables', 'Whiteboard'],
      ),
      CampusRoom(
        id: 'science-focus-02',
        name: 'Focus Booth 2',
        building: 'Science Center',
        floor: 2,
        capacity: 2,
        description: 'A small private space for focused work or tutoring.',
        amenities: ['Power outlets', 'Adjustable lighting'],
      ),
    ],
    availabilityByRoomId: const {
      'library-quiet-01': RoomAvailabilityStatus.available,
      'library-collab-02': RoomAvailabilityStatus.occupied,
      'science-seminar-01': RoomAvailabilityStatus.available,
      'arts-project-03': RoomAvailabilityStatus.occupied,
      'science-focus-02': RoomAvailabilityStatus.available,
    },
  );

  @override
  Future<RoomCatalog> loadCatalog() async => _catalog;
}
