import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group_location.dart';

void main() {
  group('StudyGroupLocation', () {
    test('trims the display label and optional campus room ID', () {
      final location = StudyGroupLocation(
        label: ' Science Center 104 ',
        campusRoomId: ' room-104 ',
      );

      expect(location.label, 'Science Center 104');
      expect(location.campusRoomId, 'room-104');
    });

    test('supports a free-form location without a campus room ID', () {
      final location = StudyGroupLocation(label: 'Student Union lounge');

      expect(location.label, 'Student Union lounge');
      expect(location.campusRoomId, isNull);
    });

    test('rejects blank location labels', () {
      expect(() => StudyGroupLocation(label: '  '), throwsArgumentError);
    });

    test('rejects a blank room ID when one is provided', () {
      expect(
        () => StudyGroupLocation(label: 'Science Center', campusRoomId: ' '),
        throwsArgumentError,
      );
    });
  });
}
