import '../models/room_request.dart';
import '../models/room_request_draft.dart';

/// Room request operations scoped to one authenticated requester identity.
///
/// Implementations should bind the identity at the dependency boundary rather
/// than accepting a caller-selected user ID for each operation.
abstract interface class RoomRequestProvider {
  String get requesterId;

  Stream<List<RoomRequest>> watchRequests();

  Future<RoomRequest?> getRequestById(String requestId);

  Future<RoomRequest> createRequest(RoomRequestDraft draft);

  Future<RoomRequest> cancelRequest(String requestId);
}

class RoomRequestNotFoundException implements Exception {
  const RoomRequestNotFoundException(this.requestId);

  final String requestId;

  @override
  String toString() => 'Room request "$requestId" was not found.';
}

class RoomRequestUnauthorizedException implements Exception {
  const RoomRequestUnauthorizedException(this.requestId);

  final String requestId;

  @override
  String toString() => 'You cannot access room request "$requestId".';
}

class RoomRequestRoomNotFoundException implements Exception {
  const RoomRequestRoomNotFoundException(this.roomId);

  final String roomId;

  @override
  String toString() => 'Campus room "$roomId" was not found.';
}

class RoomRequestAlreadyCancelledException implements Exception {
  const RoomRequestAlreadyCancelledException(this.requestId);

  final String requestId;

  @override
  String toString() => 'Room request "$requestId" is already cancelled.';
}
