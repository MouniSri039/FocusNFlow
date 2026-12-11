import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/campus_rooms/models/room_catalog.dart';
import 'package:focus_n_flow/features/campus_rooms/models/room_request.dart';
import 'package:focus_n_flow/features/campus_rooms/models/room_request_draft.dart';
import 'package:focus_n_flow/features/campus_rooms/providers/campus_room_provider.dart';
import 'package:focus_n_flow/features/campus_rooms/providers/room_request_provider.dart';
import 'package:focus_n_flow/features/campus_rooms/providers/sample_campus_room_provider.dart';
import 'package:focus_n_flow/features/campus_rooms/providers/sample_room_request_provider.dart';

void main() {
  final now = DateTime.utc(2030, 5, 2, 12);

  test(
    'creates requests, streams updates, and keeps sorted immutable data',
    () async {
      final later = _request(
        id: 'later',
        startsAt: now.add(const Duration(days: 2)),
      );
      final earlier = _request(
        id: 'earlier',
        startsAt: now.add(const Duration(days: 1)),
      );
      final provider = _provider(
        initialRequests: [later, earlier],
        clock: () => now,
      );
      addTearDown(provider.dispose);

      final snapshots = StreamIterator(provider.watchRequests());
      addTearDown(snapshots.cancel);
      expect(await snapshots.moveNext(), isTrue);
      expect(snapshots.current.map((item) => item.id), ['earlier', 'later']);
      expect(() => snapshots.current.clear(), throwsUnsupportedError);

      final nextSnapshot = snapshots.moveNext();
      final created = await provider.createRequest(_draft());
      expect(await nextSnapshot, isTrue);
      expect(snapshots.current.map((item) => item.id), [
        'earlier',
        'later',
        created.id,
      ]);
      expect(created.requesterId, 'requester-a');
      expect(created.createdAt, now);
      expect(created.purpose, 'Study session');
    },
  );

  test(
    'requester scope limits watches and protects lookup/cancellation',
    () async {
      final own = _request(id: 'own', requesterId: 'requester-a');
      final other = _request(id: 'other', requesterId: 'requester-b');
      final provider = _provider(initialRequests: [own, other]);
      addTearDown(provider.dispose);

      expect(await provider.watchRequests().first, [own]);
      expect(await provider.getRequestById('own'), same(own));
      await expectLater(
        provider.getRequestById('other'),
        throwsA(isA<RoomRequestUnauthorizedException>()),
      );
      await expectLater(
        provider.cancelRequest('other'),
        throwsA(isA<RoomRequestUnauthorizedException>()),
      );
      expect(provider.requesterId, 'requester-a');
    },
  );

  test(
    'creates only for a known room and rejects missing request IDs',
    () async {
      final provider = _provider(clock: () => now);
      addTearDown(provider.dispose);

      await expectLater(provider.getRequestById('missing'), completes);
      expect(await provider.getRequestById('missing'), isNull);
      await expectLater(
        provider.cancelRequest('missing'),
        throwsA(isA<RoomRequestNotFoundException>()),
      );
      await expectLater(
        provider.createRequest(_draft(roomId: 'unknown-room')),
        throwsA(isA<RoomRequestRoomNotFoundException>()),
      );
      final created = await provider.createRequest(_draft());
      expect(created.roomId, _roomId);
    },
  );

  test(
    'cancellation is requester-only, retains history, and cannot repeat',
    () async {
      final original = _request(id: 'cancel-me');
      final provider = _provider(initialRequests: [original], clock: () => now);
      addTearDown(provider.dispose);

      final cancelled = await provider.cancelRequest(original.id);
      expect(cancelled.isCancelled, isTrue);
      expect(cancelled.cancelledAt, now);
      expect(await provider.getRequestById(original.id), same(cancelled));
      expect(await provider.watchRequests().first, [cancelled]);
      await expectLater(
        provider.cancelRequest(original.id),
        throwsA(isA<RoomRequestAlreadyCancelledException>()),
      );
    },
  );

  test(
    'injected clock controls future validation and creation timestamp',
    () async {
      final provider = _provider(clock: () => now);
      addTearDown(provider.dispose);

      await expectLater(
        provider.createRequest(
          _draft(startsAt: now, endsAt: now.add(const Duration(hours: 1))),
        ),
        throwsArgumentError,
      );
      final request = await provider.createRequest(
        _draft(startsAt: now.add(const Duration(seconds: 1))),
      );
      expect(request.createdAt, now);
    },
  );

  test(
    'generated request IDs are unique across requester-scoped providers',
    () async {
      final requesterA = _provider(clock: () => now);
      final requesterB = SampleRoomRequestProvider(
        roomProvider: SampleCampusRoomProvider(),
        requesterId: 'requester-b',
        clock: () => now,
      );
      addTearDown(requesterA.dispose);
      addTearDown(requesterB.dispose);

      final first = await requesterA.createRequest(_draft());
      final second = await requesterB.createRequest(_draft());
      expect(first.id, isNot(second.id));
    },
  );

  test(
    'overlapping pending requests do not block or change room availability',
    () async {
      final roomProvider = SampleCampusRoomProvider();
      final before = await roomProvider.loadCatalog();
      final availabilityBefore = before.availabilityByRoomId[_roomId];
      final provider = _provider(roomProvider: roomProvider, clock: () => now);
      addTearDown(provider.dispose);
      final startsAt = now.add(const Duration(days: 1));

      final first = await provider.createRequest(
        _draft(
          startsAt: startsAt,
          endsAt: startsAt.add(const Duration(hours: 2)),
        ),
      );
      final second = await provider.createRequest(
        _draft(
          startsAt: startsAt.add(const Duration(minutes: 30)),
          endsAt: startsAt.add(const Duration(hours: 1, minutes: 30)),
        ),
      );
      final after = await roomProvider.loadCatalog();

      expect(first.isPending, isTrue);
      expect(second.isPending, isTrue);
      expect(first.roomId, second.roomId);
      expect(after.availabilityByRoomId[_roomId], availabilityBefore);
    },
  );

  test('stream starts with requester snapshot and closes when provider is disposed', () async {
    final provider = _provider(clock: () => now);
    final iterator = StreamIterator(provider.watchRequests());
    expect(await iterator.moveNext(), isTrue);
    expect(iterator.current, isEmpty);

    await provider.dispose();
    expect(await iterator.moveNext(), isFalse);
    await iterator.cancel();
    expect(() => provider.watchRequests(), throwsStateError);
  });

  test(
    'disposal during room lookup prevents a late request creation',
    () async {
      final pendingCatalog = Completer<RoomCatalog>();
      final provider = SampleRoomRequestProvider(
        roomProvider: _DeferredCatalogProvider(pendingCatalog.future),
        requesterId: 'requester-a',
        clock: () => now,
      );
      final create = provider.createRequest(_draft());

      await provider.dispose();
      pendingCatalog.complete(
        await const SampleCampusRoomProvider().loadCatalog(),
      );

      await expectLater(create, throwsStateError);
    },
  );

  test('rejects blank requester identity and duplicate seeded IDs', () {
    expect(
      () => SampleRoomRequestProvider(
        roomProvider: SampleCampusRoomProvider(),
        requesterId: '  ',
      ),
      throwsArgumentError,
    );
    final duplicate = _request(id: 'same');
    expect(
      () => _provider(initialRequests: [duplicate, duplicate]),
      throwsArgumentError,
    );
  });
}

const _roomId = 'library-quiet-01';

SampleRoomRequestProvider _provider({
  Iterable<RoomRequest> initialRequests = const [],
  DateTime Function()? clock,
  SampleCampusRoomProvider? roomProvider,
}) => SampleRoomRequestProvider(
  roomProvider: roomProvider ?? SampleCampusRoomProvider(),
  requesterId: 'requester-a',
  initialRequests: initialRequests,
  clock: clock,
);

RoomRequest _request({
  required String id,
  String requesterId = 'requester-a',
  DateTime? startsAt,
}) {
  final start = startsAt ?? DateTime.utc(2030, 5, 3, 14);
  return RoomRequest(
    id: id,
    roomId: _roomId,
    requesterId: requesterId,
    purpose: 'Study session',
    startsAt: start,
    endsAt: start.add(const Duration(hours: 1)),
    createdAt: DateTime.utc(2030, 5, 1),
  );
}

RoomRequestDraft _draft({
  String roomId = _roomId,
  DateTime? startsAt,
  DateTime? endsAt,
}) {
  final start = startsAt ?? DateTime.utc(2030, 5, 4, 14);
  return RoomRequestDraft(
    roomId: roomId,
    purpose: 'Study session',
    startsAt: start,
    endsAt: endsAt ?? start.add(const Duration(hours: 1)),
  );
}

class _DeferredCatalogProvider implements CampusRoomProvider {
  const _DeferredCatalogProvider(this.catalogFuture);

  final Future<RoomCatalog> catalogFuture;

  @override
  Future<RoomCatalog> loadCatalog() => catalogFuture;
}
