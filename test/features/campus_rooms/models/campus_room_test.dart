import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/campus_rooms/models/campus_room.dart';

void main() {
  group('CampusRoom', () {
    test('defines the four supported room categories', () {
      expect(CampusRoomType.values, [
        CampusRoomType.studyRoom,
        CampusRoomType.computerLab,
        CampusRoomType.meetingRoom,
        CampusRoomType.collaborationSpace,
      ]);
    });

    test('stores room details and trims required text', () {
      final room = CampusRoom(
        id: ' room-1 ',
        name: ' Quiet Study Room ',
        building: ' Library ',
        capacity: 8,
        roomType: CampusRoomType.studyRoom,
        floor: 2,
        description: 'A quiet space.',
        amenities: const ['Whiteboard', 'Power outlets'],
      );

      expect(room.id, 'room-1');
      expect(room.name, 'Quiet Study Room');
      expect(room.building, 'Library');
      expect(room.capacity, 8);
      expect(room.roomType, CampusRoomType.studyRoom);
      expect(room.floor, 2);
      expect(room.description, 'A quiet space.');
      expect(room.amenities, ['Whiteboard', 'Power outlets']);
    });

    test('copies amenities and exposes them as an unmodifiable list', () {
      final amenities = ['Whiteboard'];
      final room = CampusRoom(
        id: 'room-1',
        name: 'Quiet Study Room',
        building: 'Library',
        capacity: 8,
        roomType: CampusRoomType.studyRoom,
        amenities: amenities,
      );

      amenities.add('Power outlets');

      expect(room.amenities, ['Whiteboard']);
      expect(() => room.amenities.add('Power outlets'), throwsUnsupportedError);
    });

    test('rejects empty required text', () {
      expect(
        () => CampusRoom(
          id: ' ',
          name: 'Quiet Study Room',
          building: 'Library',
          capacity: 8,
          roomType: CampusRoomType.studyRoom,
        ),
        throwsArgumentError,
      );
    });

    test('rejects zero or negative capacity', () {
      for (final capacity in [0, -1]) {
        expect(
          () => CampusRoom(
            id: 'room-1',
            name: 'Quiet Study Room',
            building: 'Library',
            capacity: capacity,
            roomType: CampusRoomType.studyRoom,
          ),
          throwsArgumentError,
        );
      }
    });

    test('stores every supported room type', () {
      for (final roomType in CampusRoomType.values) {
        final room = CampusRoom(
          id: 'room-${roomType.name}',
          name: 'Sample Room',
          building: 'Library',
          capacity: 4,
          roomType: roomType,
        );

        expect(room.roomType, roomType);
      }
    });
  });
}
