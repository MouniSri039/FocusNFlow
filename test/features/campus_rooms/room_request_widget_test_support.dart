import 'dart:async';

import 'package:focus_n_flow/features/campus_rooms/models/room_request.dart';
import 'package:focus_n_flow/features/campus_rooms/models/room_request_draft.dart';
import 'package:focus_n_flow/features/campus_rooms/providers/room_request_provider.dart';

class FakeRoomRequestProvider implements RoomRequestProvider {
  FakeRoomRequestProvider({
    required this.requesterId,
    Iterable<RoomRequest> initialRequests = const [],
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    _requests.addAll(initialRequests);
  }

  @override
  final String requesterId;

  final DateTime Function() _clock;
  final List<RoomRequest> _requests = [];
  final StreamController<void> _changes = StreamController<void>.broadcast();
  int createCalls = 0;
  int cancelCalls = 0;
  int failNextWatches = 0;
  Object? createError;
  Object? cancelError;
  Completer<void>? createGate;
  Completer<void>? cancelGate;
  bool disposed = false;

  List<RoomRequest> get requests => List.unmodifiable(_requests);

  @override
  Stream<List<RoomRequest>> watchRequests() =>
      Stream<List<RoomRequest>>.multi((controller) {
        if (failNextWatches > 0) {
          failNextWatches--;
          controller.addError(StateError('request stream unavailable'));
          controller.close();
          return;
        }
        final subscription = _changes.stream.listen(
          (_) => controller.add(_snapshot()),
          onDone: controller.close,
        );
        controller.add(_snapshot());
        controller.onCancel = subscription.cancel;
      });

  @override
  Future<RoomRequest?> getRequestById(String requestId) async {
    final request = _requests.where((item) => item.id == requestId).firstOrNull;
    if (request == null) return null;
    if (request.requesterId != requesterId) {
      throw RoomRequestUnauthorizedException(requestId);
    }
    return request;
  }

  @override
  Future<RoomRequest> createRequest(RoomRequestDraft draft) async {
    createCalls++;
    final gate = createGate;
    if (gate != null) await gate.future;
    if (createError case final error?) throw error;
    final now = _clock().toUtc();
    draft.validateForCreation(now: now);
    final request = RoomRequest(
      id: 'widget-request-$createCalls',
      roomId: draft.roomId,
      requesterId: requesterId,
      purpose: draft.purpose,
      startsAt: draft.startsAt,
      endsAt: draft.endsAt,
      createdAt: now,
    );
    _requests.add(request);
    _publish();
    return request;
  }

  @override
  Future<RoomRequest> cancelRequest(String requestId) async {
    cancelCalls++;
    final gate = cancelGate;
    if (gate != null) await gate.future;
    await Future<void>.delayed(Duration.zero);
    if (cancelError case final error?) throw error;
    final index = _requests.indexWhere((request) => request.id == requestId);
    if (index < 0) throw RoomRequestNotFoundException(requestId);
    final existing = _requests[index];
    if (existing.requesterId != requesterId) {
      throw RoomRequestUnauthorizedException(requestId);
    }
    if (existing.isCancelled) {
      throw RoomRequestAlreadyCancelledException(requestId);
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
    _requests[index] = cancelled;
    _publish();
    return cancelled;
  }

  Future<void> dispose() async {
    if (disposed) return;
    disposed = true;
    await _changes.close();
  }

  List<RoomRequest> _snapshot() {
    final result =
        _requests.where((item) => item.requesterId == requesterId).toList()
          ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    return List.unmodifiable(result);
  }

  void _publish() {
    if (!disposed) _changes.add(null);
  }
}

extension<T> on Iterable<T> {
  T? get firstOrNull {
    final iterator = this.iterator;
    return iterator.moveNext() ? iterator.current : null;
  }
}
