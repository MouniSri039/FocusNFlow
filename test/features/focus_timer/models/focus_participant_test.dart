import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/focus_timer/models/focus_participant.dart';

void main() {
  final joinedAt = DateTime.utc(2026, 12, 11, 12);

  test('offline is still membership until explicit leave', () {
    final offline = FocusParticipant(
      userUid: 'member-1',
      joinedAt: joinedAt,
      presence: FocusParticipantPresence.offline,
      lastSeenAt: joinedAt.add(const Duration(minutes: 2)),
    );
    expect(offline.isMember, isTrue);
    expect(offline.leftAt, isNull);

    final left = FocusParticipant(
      userUid: 'member-1',
      joinedAt: joinedAt,
      leftAt: joinedAt.add(const Duration(minutes: 3)),
      presence: FocusParticipantPresence.offline,
      lastSeenAt: joinedAt.add(const Duration(minutes: 3)),
    );
    expect(left.isMember, isFalse);
  });

  test('normalizes times and rejects invalid identity or timestamps', () {
    expect(
      () => FocusParticipant(
        userUid: ' ',
        joinedAt: joinedAt,
        presence: FocusParticipantPresence.online,
        lastSeenAt: joinedAt,
      ),
      throwsArgumentError,
    );
    expect(
      () => FocusParticipant(
        userUid: 'u',
        joinedAt: joinedAt,
        presence: FocusParticipantPresence.online,
        lastSeenAt: joinedAt.subtract(const Duration(seconds: 1)),
      ),
      throwsArgumentError,
    );
    final value = FocusParticipant(
      userUid: 'u',
      joinedAt: joinedAt.toLocal(),
      presence: FocusParticipantPresence.online,
      lastSeenAt: joinedAt.toLocal(),
    );
    expect(value.joinedAt.isUtc, isTrue);
    expect(value.lastSeenAt, joinedAt);
    expect(
      () => FocusParticipant(
        userUid: 'u',
        joinedAt: joinedAt,
        leftAt: joinedAt.add(const Duration(minutes: 2)),
        presence: FocusParticipantPresence.offline,
        lastSeenAt: joinedAt.add(const Duration(minutes: 3)),
      ),
      throwsArgumentError,
    );
  });
}
