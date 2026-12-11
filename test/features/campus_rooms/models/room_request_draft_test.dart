import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/campus_rooms/models/room_request_draft.dart';

void main() {
  test('trims required text and stores UTC instants', () {
    final localStart = DateTime(2030, 5, 2, 10, 15);
    final localEnd = DateTime(2030, 5, 2, 11, 45);
    final draft = RoomRequestDraft(
      roomId: '  room-1  ',
      purpose: '  Group project  ',
      startsAt: localStart,
      endsAt: localEnd,
    );

    expect(draft.roomId, 'room-1');
    expect(draft.purpose, 'Group project');
    expect(draft.startsAt.isUtc, isTrue);
    expect(draft.endsAt.isUtc, isTrue);
    expect(draft.startsAt.isAtSameMomentAs(localStart), isTrue);
    expect(draft.endsAt.isAtSameMomentAs(localEnd), isTrue);
  });

  test('rejects blank room identifiers and purpose', () {
    expect(() => _draft(roomId: '  '), throwsArgumentError);
    expect(() => _draft(purpose: '\n  '), throwsArgumentError);
  });

  test('rejects equal or reversed intervals', () {
    final start = DateTime.utc(2030, 5, 2, 14);
    expect(() => _draft(startsAt: start, endsAt: start), throwsArgumentError);
    expect(
      () =>
          _draft(startsAt: start.add(const Duration(hours: 1)), endsAt: start),
      throwsArgumentError,
    );
  });

  test('rejects requests crossing local calendar dates', () {
    final localStart = DateTime(2030, 5, 2, 23);
    final localEnd = DateTime(2030, 5, 3, 1);
    expect(
      () => _draft(startsAt: localStart, endsAt: localEnd),
      throwsArgumentError,
    );
  });

  test('future start is strict and uses the supplied clock value', () {
    final now = DateTime.utc(2030, 5, 2, 12);
    expect(
      () => _draft(startsAt: now).validateForCreation(now: now),
      throwsArgumentError,
    );
    expect(
      () =>
          _draft(startsAt: now.subtract(const Duration(seconds: 1)))
              .validateForCreation(now: now),
      throwsArgumentError,
    );
    expect(
      () =>
          _draft(startsAt: now.add(const Duration(seconds: 1)))
              .validateForCreation(now: now),
      returnsNormally,
    );
  });
}

RoomRequestDraft _draft({
  String roomId = 'room-1',
  String purpose = 'Study group meeting',
  DateTime? startsAt,
  DateTime? endsAt,
}) {
  final start = startsAt ?? DateTime.utc(2030, 5, 2, 14);
  return RoomRequestDraft(
    roomId: roomId,
    purpose: purpose,
    startsAt: start,
    endsAt: endsAt ?? start.add(const Duration(hours: 1)),
  );
}
