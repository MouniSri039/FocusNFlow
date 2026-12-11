import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/campus_rooms/providers/sample_room_request_provider.dart';
import 'package:focus_n_flow/features/campus_rooms/screens/campus_room_details_screen.dart';
import 'package:focus_n_flow/features/campus_rooms/screens/campus_room_discovery_screen.dart';
import 'package:focus_n_flow/features/campus_rooms/screens/create_room_request_screen.dart';
import 'package:focus_n_flow/features/campus_rooms/screens/my_room_requests_screen.dart';
import 'package:focus_n_flow/features/dashboard/dashboard_screen.dart';

void main() {
  testWidgets(
    'auth identity change closes the old requester-scoped route stack',
    (tester) async {
      final authUserIds = StreamController<String?>.broadcast();
      addTearDown(authUserIds.close);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(useMaterial3: true),
          home: DashboardScreen(
            user: const _TestUser(),
            authenticatedUserIds: authUserIds.stream,
          ),
        ),
      );
      final campusRoomTile = find.text('Campus room discovery');
      await tester.scrollUntilVisible(campusRoomTile, 150);
      await tester.pumpAndSettle();
      await tester.tap(campusRoomTile);
      await tester.pumpAndSettle();
      final discovery = tester.widget<CampusRoomDiscoveryScreen>(
        find.byType(CampusRoomDiscoveryScreen),
      );
      final requests = discovery.requestProvider as SampleRoomRequestProvider;
      addTearDown(requests.dispose);

      await tester.tap(find.byKey(const ValueKey('open-my-room-requests')));
      await tester.pumpAndSettle();
      expect(find.byType(MyRoomRequestsScreen), findsOneWidget);

      authUserIds.add('replacement-user-uid');
      await tester.pumpAndSettle();

      expect(find.byType(MyRoomRequestsScreen), findsNothing);
      expect(find.byType(CampusRoomDiscoveryScreen), findsNothing);
      expect(find.byType(DashboardScreen), findsOneWidget);
      expect(() => requests.watchRequests(), throwsStateError);
    },
  );

  testWidgets(
    'Dashboard binds the authenticated UID and shares room/request providers through the flow',
    (tester) async {
      final authUserIds = StreamController<String?>.broadcast();
      addTearDown(authUserIds.close);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(useMaterial3: true),
          home: DashboardScreen(
            user: const _TestUser(),
            authenticatedUserIds: authUserIds.stream,
          ),
        ),
      );
      final campusRoomTile = find.text('Campus room discovery');
      await tester.scrollUntilVisible(campusRoomTile, 150);
      await tester.pumpAndSettle();
      await tester.tap(campusRoomTile);
      await tester.pumpAndSettle();

      final discovery = tester.widget<CampusRoomDiscoveryScreen>(
        find.byType(CampusRoomDiscoveryScreen),
      );
      final requestProvider =
          discovery.requestProvider as SampleRoomRequestProvider;
      addTearDown(requestProvider.dispose);
      expect(requestProvider.requesterId, 'authenticated-room-user-uid');
      expect(
        identical(requestProvider.roomProvider, discovery.provider),
        isTrue,
      );

      final roomCard = find.byKey(const ValueKey('room-card-library-quiet-01'));
      await tester.ensureVisible(roomCard);
      await tester.tap(roomCard);
      await tester.pumpAndSettle();
      final details = tester.widget<CampusRoomDetailsScreen>(
        find.byType(CampusRoomDetailsScreen),
      );
      expect(details.room.id, 'library-quiet-01');
      expect(identical(details.requestProvider, requestProvider), isTrue);

      await tester.scrollUntilVisible(
        find.text('Request This Room'),
        150,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('request-this-room')));
      await tester.pumpAndSettle();
      final form = tester.widget<CreateRoomRequestScreen>(
        find.byType(CreateRoomRequestScreen),
      );
      expect(form.room.id, details.room.id);
      expect(identical(form.requestProvider, requestProvider), isTrue);
      await tester.enterText(
        find.byKey(const ValueKey('request-purpose')),
        'Focus session',
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('submit-room-request')),
      );
      await tester.tap(find.byKey(const ValueKey('submit-room-request')));
      await tester.pumpAndSettle();
      expect(find.text('Room request submitted successfully.'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('open-my-room-requests')));
      await tester.pumpAndSettle();
      final myRequests = tester.widget<MyRoomRequestsScreen>(
        find.byType(MyRoomRequestsScreen),
      );
      expect(identical(myRequests.requestProvider, requestProvider), isTrue);
      expect(identical(myRequests.roomProvider, discovery.provider), isTrue);
      expect(find.text('Focus session'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(() => requestProvider.watchRequests(), throwsStateError);
    },
  );
}

class _TestUser implements User {
  const _TestUser();

  @override
  String get uid => 'authenticated-room-user-uid';

  @override
  String? get displayName => 'Room Test Student';

  @override
  String? get email => 'room-test@example.edu';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
