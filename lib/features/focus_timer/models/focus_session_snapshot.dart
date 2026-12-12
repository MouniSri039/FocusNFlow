import 'focus_participant.dart';
import 'focus_session.dart';

/// A session and its participants captured together for provider consumers.
class FocusSessionSnapshot {
  FocusSessionSnapshot({
    required this.session,
    required Iterable<FocusParticipant> participants,
  }) : participants = List.unmodifiable(participants) {
    final ids = this.participants
        .map((participant) => participant.userUid)
        .toSet();
    if (ids.length != this.participants.length) {
      throw ArgumentError.value(
        participants,
        'participants',
        'User IDs must be unique.',
      );
    }
  }

  final FocusSession session;
  final List<FocusParticipant> participants;

  List<FocusParticipant> get activeParticipants => List.unmodifiable(
    participants.where((participant) => participant.isMember),
  );
}
