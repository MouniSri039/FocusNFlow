import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/campus_rooms/models/room_request.dart';

void main() {
  final start = DateTime.utc(2030, 5, 2, 14);

  test('trims required fields, normalizes instants, and derives duration', () {
    final localStart = DateTime(2030, 5, 2, 10);
    final localEnd = DateTime(2030, 5, 2, 11, 30);
    final localCreated = DateTime(2030, 5, 1, 8);
    final request = RoomRequest(
      id: ' request-1 ',
      roomId: ' room-1 ',
      requesterId: ' user-1 ',
      purpose: '  Project planning  ',
      startsAt: localStart,
      endsAt: localEnd,
      createdAt: localCreated,
    );

    expect(request.id, 'request-1');
    expect(request.roomId, 'room-1');
    expect(request.requesterId, 'user-1');
    expect(request.purpose, 'Project planning');
    expect(request.startsAt.isUtc, isTrue);
    expect(request.endsAt.isUtc, isTrue);
    expect(request.createdAt.isUtc, isTrue);
    expect(request.startsAt.isAtSameMomentAs(localStart), isTrue);
    expect(request.endsAt.isAtSameMomentAs(localEnd), isTrue);
    expect(request.createdAt.isAtSameMomentAs(localCreated), isTrue);
    expect(request.duration, const Duration(minutes: 90));
    expect(request.isPending, isTrue);
    expect(request.isCancelled, isFalse);
  });

  test('rejects blank required fields and invalid intervals', () {
    RoomRequest build({
      String id = 'request',
      String roomId = 'room',
      String requesterId = 'user',
      String purpose = 'Study',
      DateTime? startsAt,
      DateTime? endsAt,
    }) => RoomRequest(
      id: id,
      roomId: roomId,
      requesterId: requesterId,
      purpose: purpose,
      startsAt: startsAt ?? start,
      endsAt: endsAt ?? start.add(const Duration(hours: 1)),
      createdAt: start.subtract(const Duration(days: 1)),
    );

    expect(() => build(id: '  '), throwsArgumentError);
    expect(() => build(roomId: '  '), throwsArgumentError);
    expect(() => build(requesterId: '  '), throwsArgumentError);
    expect(() => build(purpose: '  '), throwsArgumentError);
    expect(() => build(endsAt: start), throwsArgumentError);
    expect(
      () => build(startsAt: start.add(const Duration(hours: 1)), endsAt: start),
      throwsArgumentError,
    );
  });

  test('cancellation state and timestamp must agree', () {
    expect(
      () => RoomRequest(
        id: 'r',
        roomId: 'room',
        requesterId: 'user',
        purpose: 'Study',
        startsAt: start,
        endsAt: start.add(const Duration(hours: 1)),
        createdAt: start,
        status: RoomRequestStatus.cancelled,
      ),
      throwsArgumentError,
    );
    expect(
      () => RoomRequest(
        id: 'r',
        roomId: 'room',
        requesterId: 'user',
        purpose: 'Study',
        startsAt: start,
        endsAt: start.add(const Duration(hours: 1)),
        createdAt: start,
        cancelledAt: start,
      ),
      throwsArgumentError,
    );

    final cancelledAt = DateTime(2030, 5, 1, 8);
    final request = RoomRequest(
      id: 'r',
      roomId: 'room',
      requesterId: 'user',
      purpose: 'Study',
      startsAt: start,
      endsAt: start.add(const Duration(hours: 1)),
      createdAt: start,
      status: RoomRequestStatus.cancelled,
      cancelledAt: cancelledAt,
    );
    expect(request.isPending, isFalse);
    expect(request.isCancelled, isTrue);
    expect(request.cancelledAt!.isUtc, isTrue);
    expect(request.cancelledAt!.isAtSameMomentAs(cancelledAt), isTrue);
  });

  test('model fields cannot be changed after construction', () {
    final request = RoomRequest(
      id: 'r',
      roomId: 'room',
      requesterId: 'user',
      purpose: 'Study',
      startsAt: start,
      endsAt: start.add(const Duration(hours: 1)),
      createdAt: start,
    );
    expect(() => (request as dynamic).id = 'changed', throwsNoSuchMethodError);
    expect(request.id, 'r');
  });
}
