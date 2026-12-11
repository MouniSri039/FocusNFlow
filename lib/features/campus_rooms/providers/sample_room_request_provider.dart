import 'dart:async';

import '../models/room_request.dart';
import '../models/room_request_draft.dart';
import 'campus_room_provider.dart';
import 'room_request_provider.dart';

/// In-memory, nonpersistent room request demonstration provider.
///
/// The requester identity is bound when this provider is constructed. A future
/// app dependency boundary should supply the authenticated user's UID here.
/// Pending requests are intentionally nonbinding and never change room
/// availability or prevent overlapping requests.
class SampleRoomRequestProvider implements RoomRequestProvider {
  static final Set<String> _usedRequestIds = {};
  static int _nextRequestNumber = 1;

  SampleRoomRequestProvider({
    required this.roomProvider,
    required String requesterId,
    Iterable<RoomRequest> initialRequests = const [],
    DateTime Function()? clock,
  }) : requesterId = _requiredText(requesterId, 'requesterId'),
       _clock = clock ?? DateTime.now {
    for (final request in initialRequests) {
      if (_requestsById.containsKey(request.id)) {
        throw ArgumentError.value(
          request.id,
          'initialRequests',
          'Request IDs must be unique.',
        );
      }
      _requestsById[request.id] = request;
      _usedRequestIds.add(request.id);
    }
  }

  final CampusRoomProvider roomProvider;

  @override
  final String requesterId;

  final DateTime Function() _clock;
  final Map<String, RoomRequest> _requestsById = {};
  final StreamController<void> _changes = StreamController<void>.broadcast();
  bool _disposed = false;

  @override
  Stream<List<RoomRequest>> watchRequests() {
    _ensureOpen();
    return Stream<List<RoomRequest>>.multi((controller) {
      final subscription = _changes.stream.listen(
        (_) => controller.add(_snapshot()),
        onError: controller.addError,
        onDone: controller.close,
      );
      controller.add(_snapshot());
      controller.onCancel = subscription.cancel;
    });
  }

  @override
  Future<RoomRequest?> getRequestById(String requestId) async {
    _ensureOpen();
    final id = _requiredText(requestId, 'requestId');
    final request = _requestsById[id];
    if (request == null) return null;
    _requireOwner(request);
    return request;
  }

  @override
  Future<RoomRequest> createRequest(RoomRequestDraft draft) async {
    _ensureOpen();
    var now = _clock().toUtc();
    draft.validateForCreation(now: now);
    final catalog = await roomProvider.loadCatalog();
    _ensureOpen();
    if (!catalog.rooms.any((room) => room.id == draft.roomId)) {
      throw RoomRequestRoomNotFoundException(draft.roomId);
    }
    // Catalog providers may complete asynchronously. Recheck the start time at
    // the point where the in-memory request is accepted.
    now = _clock().toUtc();
    draft.validateForCreation(now: now);

    final request = RoomRequest(
      id: _newRequestId(),
      roomId: draft.roomId,
      requesterId: requesterId,
      purpose: draft.purpose,
      startsAt: draft.startsAt,
      endsAt: draft.endsAt,
      createdAt: now,
    );
    _requestsById[request.id] = request;
    _publish();
    return request;
  }

  @override
  Future<RoomRequest> cancelRequest(String requestId) async {
    _ensureOpen();
    final id = _requiredText(requestId, 'requestId');
    final existing = _requestsById[id];
    if (existing == null) throw RoomRequestNotFoundException(id);
    _requireOwner(existing);
    if (existing.isCancelled) {
      throw RoomRequestAlreadyCancelledException(id);
    }

    final cancelled = RoomRequest(
      id: existing.id,
      roomId: existing.roomId,
      requesterId: existing.requesterId,
      purpose: existing.purpose,
      startsAt: existing.startsAt,
      endsAt: existing.endsAt,
      createdAt: existing.createdAt,
      status: RoomRequestStatus.cancelled,
      cancelledAt: _clock().toUtc(),
    );
    _requestsById[id] = cancelled;
    _publish();
    return cancelled;
  }

  /// Closes provider-owned stream resources. Existing watchers complete.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _changes.close();
  }

  List<RoomRequest> _snapshot() {
    final requests =
        _requestsById.values
            .where((request) => request.requesterId == requesterId)
            .toList()
          ..sort(_compareRequests);
    return List.unmodifiable(requests);
  }

  static int _compareRequests(RoomRequest first, RoomRequest second) {
    final byStart = first.startsAt.compareTo(second.startsAt);
    return byStart != 0 ? byStart : first.id.compareTo(second.id);
  }

  void _requireOwner(RoomRequest request) {
    if (request.requesterId != requesterId) {
      throw RoomRequestUnauthorizedException(request.id);
    }
  }

  void _publish() {
    if (!_disposed) _changes.add(null);
  }

  String _newRequestId() {
    var id = 'sample-room-request-$_nextRequestNumber';
    while (_requestsById.containsKey(id) || _usedRequestIds.contains(id)) {
      _nextRequestNumber++;
      id = 'sample-room-request-$_nextRequestNumber';
    }
    _nextRequestNumber++;
    _usedRequestIds.add(id);
    return id;
  }

  void _ensureOpen() {
    if (_disposed) throw StateError('Room request provider is disposed.');
  }

  static String _requiredText(String value, String name) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, name, 'Must not be empty.');
    }
    return value.trim();
  }
}
