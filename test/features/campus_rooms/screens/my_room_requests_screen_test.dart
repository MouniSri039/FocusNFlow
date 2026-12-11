import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/campus_rooms/models/room_request.dart';
import 'package:focus_n_flow/features/campus_rooms/models/room_catalog.dart';
import 'package:focus_n_flow/features/campus_rooms/providers/campus_room_provider.dart';
import 'package:focus_n_flow/features/campus_rooms/providers/sample_campus_room_provider.dart';
import 'package:focus_n_flow/features/campus_rooms/screens/my_room_requests_screen.dart';

import '../room_request_widget_test_support.dart';

void main() {
  testWidgets(
    'shows only the requester-scoped requests in chronological order',
    (tester) async {
      final later = _request('later', DateTime.utc(2030, 5, 4, 12));
      final earlier = _request('earlier', DateTime.utc(2030, 5, 3, 12));
      final otherUser = _request(
        'another-user',
        DateTime.utc(2030, 5, 2, 12),
        requester: 'different-user',
      );
      final requests = FakeRoomRequestProvider(
        requesterId: 'signed-in-user',
        initialRequests: [later, otherUser, earlier],
      );
      addTearDown(requests.dispose);
      await _open(tester, requests);

      expect(find.text('Quiet Study Room'), findsNWidgets(2));
      expect(find.text('Study purpose earlier'), findsOneWidget);
      expect(find.text('Study purpose later'), findsOneWidget);
      expect(find.text('Study purpose another-user'), findsNothing);
      final cards = tester.widgetList<Card>(find.byType(Card)).toList();
      final earlierRect = tester.getRect(
        find.byKey(const ValueKey('room-request-earlier')),
      );
      final laterRect = tester.getRect(
        find.byKey(const ValueKey('room-request-later')),
      );
      expect(earlierRect.top, lessThan(laterRect.top));
      expect(cards, isNotEmpty);
      expect(find.text('Pending'), findsNWidgets(2));
      expect(
        find.textContaining('do not reserve rooms or change availability'),
        findsOneWidget,
      );
    },
  );

  testWidgets('shows an empty state for a requester without requests', (
    tester,
  ) async {
    final requests = FakeRoomRequestProvider(requesterId: 'signed-in-user');
    addTearDown(requests.dispose);
    await _open(tester, requests);

    expect(find.text('No room requests yet'), findsOneWidget);
    expect(find.textContaining('do not reserve rooms'), findsOneWidget);
  });

  testWidgets('shows loading state while the room catalog is loading', (
    tester,
  ) async {
    final requests = FakeRoomRequestProvider(requesterId: 'user');
    addTearDown(requests.dispose);
    final pending = Completer<RoomCatalog>();
    await tester.pumpWidget(
      MaterialApp(
        home: MyRoomRequestsScreen(
          roomProvider: _PendingRoomProvider(pending.future),
          requestProvider: requests,
        ),
      ),
    );
    expect(find.text('Loading room requests…'), findsOneWidget);
    pending.complete(await const SampleCampusRoomProvider().loadCatalog());
    await tester.pumpAndSettle();
    expect(find.text('No room requests yet'), findsOneWidget);
  });

  testWidgets('shows an error state and retries loading', (tester) async {
    final requests = FakeRoomRequestProvider(requesterId: 'user');
    addTearDown(requests.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: MyRoomRequestsScreen(
          roomProvider: _BrokenOnceRoomProvider(),
          requestProvider: requests,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Room requests could not be loaded'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('No room requests yet'), findsOneWidget);
  });

  testWidgets('retries after the request stream returns an error', (
    tester,
  ) async {
    final requests = FakeRoomRequestProvider(requesterId: 'user')
      ..failNextWatches = 1;
    addTearDown(requests.dispose);
    await _open(tester, requests);

    expect(find.text('Room requests could not be loaded'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('No room requests yet'), findsOneWidget);
  });

  testWidgets('asks before cancellation and updates to cancelled status', (
    tester,
  ) async {
    final request = _request('cancel-me', DateTime.utc(2030, 5, 3, 12));
    final provider = FakeRoomRequestProvider(
      requesterId: 'signed-in-user',
      initialRequests: [request],
    );
    addTearDown(provider.dispose);
    await _open(tester, provider);

    await tester.tap(find.byKey(const ValueKey('cancel-request-cancel-me')));
    await tester.pumpAndSettle();
    expect(find.text('Cancel this request?'), findsOneWidget);
    await tester.tap(find.text('Keep request'));
    await tester.pumpAndSettle();
    expect(provider.cancelCalls, 0);

    await tester.tap(find.byKey(const ValueKey('cancel-request-cancel-me')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-cancel-request')));
    await tester.pumpAndSettle();

    expect(provider.cancelCalls, 1);
    expect(find.text('Cancelled'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('cancel-request-cancel-me')),
      findsNothing,
    );
    expect(find.text('Room request cancelled.'), findsOneWidget);
  });

  testWidgets('shows cancellation errors and keeps the request pending', (
    tester,
  ) async {
    final request = _request('will-fail', DateTime.utc(2030, 5, 3, 12));
    final provider = FakeRoomRequestProvider(
      requesterId: 'signed-in-user',
      initialRequests: [request],
    )..cancelError = StateError('temporary failure');
    addTearDown(provider.dispose);
    await _open(tester, provider);

    await tester.tap(find.byKey(const ValueKey('cancel-request-will-fail')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-cancel-request')));
    await tester.pumpAndSettle();

    expect(find.textContaining('temporary failure'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('cancel-request-will-fail')),
      findsOneWidget,
    );
  });

  testWidgets('prevents duplicate cancellation while the provider is pending', (
    tester,
  ) async {
    final request = _request('slow-cancel', DateTime.utc(2030, 5, 3, 12));
    final provider = FakeRoomRequestProvider(
      requesterId: 'signed-in-user',
      initialRequests: [request],
    )..cancelGate = Completer<void>();
    addTearDown(provider.dispose);
    await _open(tester, provider);

    await tester.tap(find.byKey(const ValueKey('cancel-request-slow-cancel')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-cancel-request')));
    await tester.pump();
    final cancelButton = tester.widget<OutlinedButton>(
      find.byKey(const ValueKey('cancel-request-slow-cancel')),
    );
    expect(cancelButton.onPressed, isNull);
    expect(provider.cancelCalls, 1);

    provider.cancelGate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Cancelled'), findsOneWidget);
  });

  testWidgets('already-cancelled requests have no cancellation action', (
    tester,
  ) async {
    final request = _request(
      'already-cancelled',
      DateTime.utc(2030, 5, 3, 12),
      cancelledAt: DateTime.utc(2030, 5, 1),
    );
    final provider = FakeRoomRequestProvider(
      requesterId: 'signed-in-user',
      initialRequests: [request],
    );
    addTearDown(provider.dispose);
    await _open(tester, provider);

    expect(find.text('Cancelled'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('cancel-request-already-cancelled')),
      findsNothing,
    );
  });

  testWidgets(
    'request cards remain usable on narrow screens with larger text',
    (tester) async {
      final provider = FakeRoomRequestProvider(
        requesterId: 'signed-in-user',
        initialRequests: [_request('narrow', DateTime.utc(2030, 5, 3, 12))],
      );
      addTearDown(provider.dispose);
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(useMaterial3: true),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: MyRoomRequestsScreen(
            roomProvider: const SampleCampusRoomProvider(),
            requestProvider: provider,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Quiet Study Room'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('cancel-request-narrow')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}

Future<void> _open(
  WidgetTester tester,
  FakeRoomRequestProvider provider,
) async {
  tester.view.physicalSize = const Size(800, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: MyRoomRequestsScreen(
        roomProvider: const SampleCampusRoomProvider(),
        requestProvider: provider,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

RoomRequest _request(
  String id,
  DateTime startsAt, {
  String requester = 'signed-in-user',
  DateTime? cancelledAt,
}) => RoomRequest(
  id: id,
  roomId: 'library-quiet-01',
  requesterId: requester,
  purpose: 'Study purpose $id',
  startsAt: startsAt,
  endsAt: startsAt.add(const Duration(hours: 1)),
  createdAt: DateTime.utc(2030, 5, 1, 10),
  status: cancelledAt == null
      ? RoomRequestStatus.pending
      : RoomRequestStatus.cancelled,
  cancelledAt: cancelledAt,
);

class _PendingRoomProvider implements CampusRoomProvider {
  const _PendingRoomProvider(this.future);
  final Future<RoomCatalog> future;

  @override
  Future<RoomCatalog> loadCatalog() => future;
}

class _BrokenOnceRoomProvider implements CampusRoomProvider {
  int calls = 0;

  @override
  Future<RoomCatalog> loadCatalog() async {
    calls++;
    if (calls == 1) throw StateError('offline');
    return const SampleCampusRoomProvider().loadCatalog();
  }
}
