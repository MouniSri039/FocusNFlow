/// A displayable meeting location, optionally linked to a campus room ID.
class StudyGroupLocation {
  StudyGroupLocation({required String label, String? campusRoomId})
    : label = _requiredText(label, 'label'),
      campusRoomId = _optionalText(campusRoomId, 'campusRoomId');

  final String label;
  final String? campusRoomId;

  static String _requiredText(String value, String name) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, name, 'Must not be empty.');
    }
    return value.trim();
  }

  static String? _optionalText(String? value, String name) {
    if (value == null) return null;
    if (value.trim().isEmpty) {
      throw ArgumentError.value(
        value,
        name,
        'Must not be empty when provided.',
      );
    }
    return value.trim();
  }
}
