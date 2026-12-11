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
        roomType: CampusRoomType.studyRoom,
        description:
            'A calm, enclosed room for focused individual or small-group work.',
        amenities: ['Quiet zone', 'Whiteboard', 'Power outlets'],
      ),
      CampusRoom(
        id: 'library-collab-02',
        name: 'Collaborative Study Room',
        building: 'University Library',
        floor: 3,
        capacity: 12,
        roomType: CampusRoomType.collaborationSpace,
        description:
            'A flexible space for project work, discussion, and shared study.',
        amenities: ['Large display', 'Whiteboard', 'Video conferencing'],
      ),
      CampusRoom(
        id: 'science-seminar-01',
        name: 'Seminar Room 104',
        building: 'Science Center',
        floor: 1,
        capacity: 20,
        roomType: CampusRoomType.meetingRoom,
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
        roomType: CampusRoomType.collaborationSpace,
        description: 'A compact studio for small teams and creative projects.',
        amenities: ['Movable tables', 'Whiteboard', 'Group seating'],
      ),
      CampusRoom(
        id: 'science-focus-02',
        name: 'Focus Booth 2',
        building: 'Science Center',
        floor: 2,
        capacity: 2,
        roomType: CampusRoomType.studyRoom,
        description: 'A small private space for focused work or tutoring.',
        amenities: ['Power outlets', 'Adjustable lighting', 'Quiet zone'],
      ),
      CampusRoom(
        id: 'science-computer-208',
        name: 'Computer Lab 208',
        building: 'Science Center',
        floor: 2,
        capacity: 24,
        roomType: CampusRoomType.computerLab,
        description: 'A campus lab with workstation space for individual or paired work.',
        amenities: ['Computers', 'Projector', 'Power outlets'],
      ),
      CampusRoom(
        id: 'engineering-computer-315',
        name: 'Engineering Computer Lab 315',
        building: 'Engineering Hall',
        floor: 3,
        capacity: 30,
        roomType: CampusRoomType.computerLab,
        description: 'A large workstation lab suited to coding workshops and team practice.',
        amenities: ['Computers', 'Large display', 'Power outlets'],
      ),
      CampusRoom(
        id: 'union-meeting-a',
        name: 'Meeting Room A',
        building: 'Student Union',
        floor: 1,
        capacity: 10,
        roomType: CampusRoomType.meetingRoom,
        description:
            'A convenient reservable-style meeting space near the campus cafe.',
        amenities: ['Whiteboard', 'Large display', 'Video conferencing'],
      ),
      CampusRoom(
        id: 'innovation-team-room',
        name: 'Innovation Team Room',
        building: 'Innovation Hub',
        floor: 2,
        capacity: 8,
        roomType: CampusRoomType.collaborationSpace,
        description:
            'An open project room arranged for group discussion and planning.',
        amenities: ['Large display', 'Group seating', 'Whiteboard'],
      ),
      CampusRoom(
        id: 'humanities-quiet-02',
        name: 'Humanities Quiet Room 2',
        building: 'Humanities Building',
        floor: 2,
        capacity: 4,
        roomType: CampusRoomType.studyRoom,
        description:
            'A quiet small-group room for reading and focused coursework.',
        amenities: ['Quiet zone', 'Power outlets'],
      ),
      CampusRoom(
        id: 'library-video-room-01',
        name: 'Library Video Conference Room',
        building: 'University Library',
        floor: 1,
        capacity: 6,
        roomType: CampusRoomType.meetingRoom,
        description: 'A small meeting room with equipment for remote group collaboration.',
        amenities: ['Video conferencing', 'Projector', 'Group seating'],
      ),
    ],
    availabilityByRoomId: const {
      'library-quiet-01': RoomAvailabilityStatus.available,
      'library-collab-02': RoomAvailabilityStatus.occupied,
      'science-seminar-01': RoomAvailabilityStatus.available,
      'arts-project-03': RoomAvailabilityStatus.occupied,
      'science-focus-02': RoomAvailabilityStatus.available,
      'science-computer-208': RoomAvailabilityStatus.available,
      'engineering-computer-315': RoomAvailabilityStatus.occupied,
      'union-meeting-a': RoomAvailabilityStatus.available,
      'innovation-team-room': RoomAvailabilityStatus.occupied,
      'humanities-quiet-02': RoomAvailabilityStatus.available,
      'library-video-room-01': RoomAvailabilityStatus.occupied,
    },
  );

  @override
  Future<RoomCatalog> loadCatalog() async => _catalog;
}
