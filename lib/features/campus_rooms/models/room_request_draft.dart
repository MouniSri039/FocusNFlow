/// User-entered data for a room request, before its system fields are assigned.
class RoomRequestDraft {
  RoomRequestDraft({
    required String roomId,
    required String purpose,
    required DateTime startsAt,
    required DateTime endsAt,
  }) : roomId = _requiredText(roomId, 'roomId'),
       purpose = _requiredText(purpose, 'purpose'),
       startsAt = startsAt.toUtc(),
       endsAt = endsAt.toUtc() {
    if (!_sameLocalDate(startsAt, endsAt)) {
      throw ArgumentError.value(
        endsAt,
        'endsAt',
        'Must be on the same local date as startsAt; overnight requests are not allowed.',
      );
    }
    if (!this.endsAt.isAfter(this.startsAt)) {
      throw ArgumentError.value(endsAt, 'endsAt', 'Must be after startsAt.');
    }
  }

  final String roomId;
  final String purpose;
  final DateTime startsAt;
  final DateTime endsAt;

  /// Validates the time-sensitive rule separately so callers can inject a
  /// deterministic clock. The start must be strictly later than [now].
  void validateForCreation({required DateTime now}) {
    if (!startsAt.isAfter(now.toUtc())) {
      throw ArgumentError.value(startsAt, 'startsAt', 'Must be in the future.');
    }
  }

  static bool _sameLocalDate(DateTime first, DateTime second) {
    final localStart = first.toLocal();
    final localEnd = second.toLocal();
    return localStart.year == localEnd.year &&
        localStart.month == localEnd.month &&
        localStart.day == localEnd.day;
  }

  static String _requiredText(String value, String name) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, name, 'Must not be empty.');
    }
    return value.trim();
  }
}
