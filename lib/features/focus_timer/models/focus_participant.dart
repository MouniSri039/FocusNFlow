enum FocusParticipantPresence { online, offline }

/// Session membership and transient presence are separate concepts:
/// [isMember] remains true while temporarily offline and becomes false only
/// after an explicit leave.
class FocusParticipant {
  FocusParticipant({
    required String userUid,
    required DateTime joinedAt,
    required this.presence,
    required DateTime lastSeenAt,
    DateTime? leftAt,
  }) : userUid = _requiredText(userUid, 'userUid'),
       joinedAt = joinedAt.toUtc(),
       lastSeenAt = lastSeenAt.toUtc(),
       leftAt = leftAt?.toUtc() {
    if (this.lastSeenAt.isBefore(this.joinedAt)) {
      throw ArgumentError.value(
        lastSeenAt,
        'lastSeenAt',
        'Must not precede joining.',
      );
    }
    if (this.leftAt != null && this.leftAt!.isBefore(this.joinedAt)) {
      throw ArgumentError.value(leftAt, 'leftAt', 'Must not precede joining.');
    }
    if (this.leftAt != null && this.lastSeenAt.isAfter(this.leftAt!)) {
      throw ArgumentError.value(
        lastSeenAt,
        'lastSeenAt',
        'Must not follow leaving.',
      );
    }
    if (this.leftAt != null && presence != FocusParticipantPresence.offline) {
      throw ArgumentError('A participant who left must be offline.');
    }
  }

  final String userUid;
  final DateTime joinedAt;
  final DateTime? leftAt;
  final FocusParticipantPresence presence;
  final DateTime lastSeenAt;

  bool get isMember => leftAt == null;

  static String _requiredText(String value, String name) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, name, 'Must not be empty.');
    }
    return value.trim();
  }
}
