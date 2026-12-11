/// Lifecycle state for an in-memory room request.
enum RoomRequestStatus { pending, cancelled }

/// A request for a room and time interval.
///
/// Requests are separate from room availability: a pending request does not
/// reserve a room. This is a domain model, not a persistence schema.
class RoomRequest {
  RoomRequest({
    required String id,
    required String roomId,
    required String requesterId,
    required String purpose,
    required DateTime startsAt,
    required DateTime endsAt,
    required DateTime createdAt,
    this.status = RoomRequestStatus.pending,
    DateTime? cancelledAt,
  }) : id = _requiredText(id, 'id'),
       roomId = _requiredText(roomId, 'roomId'),
       requesterId = _requiredText(requesterId, 'requesterId'),
       purpose = _requiredText(purpose, 'purpose'),
       startsAt = startsAt.toUtc(),
       endsAt = endsAt.toUtc(),
       createdAt = createdAt.toUtc(),
       cancelledAt = cancelledAt?.toUtc() {
    if (!this.endsAt.isAfter(this.startsAt)) {
      throw ArgumentError.value(endsAt, 'endsAt', 'Must be after startsAt.');
    }
    if (status == RoomRequestStatus.cancelled && this.cancelledAt == null) {
      throw ArgumentError.value(
        cancelledAt,
        'cancelledAt',
        'A cancelled request must have a cancellation timestamp.',
      );
    }
    if (status == RoomRequestStatus.pending && this.cancelledAt != null) {
      throw ArgumentError.value(
        cancelledAt,
        'cancelledAt',
        'A pending request cannot have a cancellation timestamp.',
      );
    }
  }

  final String id;
  final String roomId;
  final String requesterId;
  final String purpose;
  final DateTime startsAt;
  final DateTime endsAt;
  final DateTime createdAt;
  final RoomRequestStatus status;
  final DateTime? cancelledAt;

  Duration get duration => endsAt.difference(startsAt);

  bool get isPending => status == RoomRequestStatus.pending;

  bool get isCancelled => status == RoomRequestStatus.cancelled;

  static String _requiredText(String value, String name) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, name, 'Must not be empty.');
    }
    return value.trim();
  }
}
