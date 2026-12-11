import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/campus_rooms/models/campus_room.dart';
import 'package:focus_n_flow/features/campus_rooms/models/room_request.dart';
import 'package:focus_n_flow/features/campus_rooms/providers/room_request_provider.dart';
import 'package:focus_n_flow/features/campus_rooms/screens/create_room_request_screen.dart';
import 'package:focus_n_flow/features/campus_rooms/models/room_availability.dart';
import 'package:focus_n_flow/features/campus_rooms/models/room_catalog.dart';
import 'package:focus_n_flow/features/campus_rooms/providers/campus_room_provider.dart';
import 'package:focus_n_flow/features/campus_rooms/screens/campus_room_discovery_screen.dart';

import '../room_request_widget_test_support.dart';

void main() {
  final room = CampusRoom(
    id: 'request-room-1',
    name: 'Quiet Library Room',
    building: 'University Library',
    capacity: 8,
    roomType: CampusRoomType.studyRoom,
    floor: 2,
    amenities: const ['Whiteboard'],
  );
  final now = DateTime(2030, 5, 2, 8);

  testWidgets(
    'details opens the request form for the selected room and provider',
    (tester) async {
      final roomProvider = _RoomProvider(room);
      final requests = FakeRoomRequestProvider(requesterId: 'signed-in-uid');
      addTearDown(requests.dispose);
      tester.view.physicalSize = const Size(800, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: CampusRoomDiscoveryScreen(
            provider: roomProvider,
            requestProvider: requests,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(room.name));
      await tester.tap(find.text(room.name));
      await tester.pumpAndSettle();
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
      expect(form.room.id, room.id);
      expect(form.room.name, room.name);
      expect(identical(form.requestProvider, requests), isTrue);
      expect(find.text(room.name), findsOneWidget);
      expect(find.textContaining('University Library'), findsOneWidget);
    },
  );

  testWidgets('submits a valid request and returns the created request', (
    tester,
  ) async {
    final provider = FakeRoomRequestProvider(
      requesterId: 'signed-in-uid',
      clock: () => now,
    );
    addTearDown(provider.dispose);
    await _openForm(tester, room, provider, clock: () => now);

    await tester.enterText(
      find.byKey(const ValueKey('request-purpose')),
      '  Team project planning  ',
    );
    await _submit(tester);

    expect(provider.createCalls, 1);
    expect(provider.requests.single.roomId, room.id);
    expect(provider.requests.single.requesterId, 'signed-in-uid');
    expect(provider.requests.single.purpose, 'Team project planning');
    expect(find.text('Created widget-request-1'), findsOneWidget);
  });

  testWidgets(
    'uses the selected local calendar date and native picker values',
    (tester) async {
      final provider = FakeRoomRequestProvider(
        requesterId: 'signed-in-uid',
        clock: () => now,
      );
      addTearDown(provider.dispose);
      await _openForm(tester, room, provider, clock: () => now);
      await tester.enterText(
        find.byKey(const ValueKey('request-purpose')),
        'Study',
      );
      final selectedLocalDate = DateTime(2030, 5, 4);
      await _selectDate(tester, selectedLocalDate);
      await _submit(tester);

      final submittedStart = provider.requests.single.startsAt.toLocal();
      final submittedEnd = provider.requests.single.endsAt.toLocal();
      expect(
        DateTime(submittedStart.year, submittedStart.month, submittedStart.day),
        selectedLocalDate,
      );
      expect(submittedStart.hour, 9);
      expect(submittedEnd.hour, 10);
    },
  );

  testWidgets('requires a nonblank purpose before provider submission', (
    tester,
  ) async {
    final provider = FakeRoomRequestProvider(
      requesterId: 'user',
      clock: () => now,
    );
    addTearDown(provider.dispose);
    await _openForm(tester, room, provider, clock: () => now);

    await _submit(tester);
    expect(find.text('Enter a purpose for the request.'), findsOneWidget);
    expect(provider.createCalls, 0);
  });

  testWidgets('rejects a selected date after it has become past', (
    tester,
  ) async {
    var clockNow = now;
    final provider = FakeRoomRequestProvider(
      requesterId: 'user',
      clock: () => clockNow,
    );
    addTearDown(provider.dispose);
    await _openForm(tester, room, provider, clock: () => clockNow);
    // The form defaults to tomorrow at 9 AM. Simulate the form remaining open
    // until after that start time, then make another submission attempt.
    clockNow = DateTime(2030, 5, 3, 10);
    await tester.enterText(
      find.byKey(const ValueKey('request-purpose')),
      'Study',
    );
    await _submit(tester);

    expect(find.text('Choose a start time in the future.'), findsOneWidget);
    expect(provider.createCalls, 0);
  });

  testWidgets('rejects an end time equal to the start time', (tester) async {
    final provider = FakeRoomRequestProvider(
      requesterId: 'user',
      clock: () => now,
    );
    addTearDown(provider.dispose);
    await _openForm(tester, room, provider, clock: () => now);
    await tester.enterText(
      find.byKey(const ValueKey('request-purpose')),
      'Study',
    );
    await _setTime(
      tester,
      const ValueKey('request-end-time'),
      '09',
      '00',
      'AM',
    );
    await _submit(tester);

    expect(
      find.text('End time must be later than start time.'),
      findsOneWidget,
    );
    expect(provider.createCalls, 0);
  });

  testWidgets('rejects a request that crosses local midnight', (tester) async {
    final provider = FakeRoomRequestProvider(
      requesterId: 'user',
      clock: () => now,
    );
    addTearDown(provider.dispose);
    await _openForm(tester, room, provider, clock: () => now);
    await tester.enterText(
      find.byKey(const ValueKey('request-purpose')),
      'Study',
    );
    await _setTime(
      tester,
      const ValueKey('request-start-time'),
      '11',
      '00',
      'PM',
    );
    await _setTime(
      tester,
      const ValueKey('request-end-time'),
      '01',
      '00',
      'AM',
    );
    await _submit(tester);

    expect(
      find.text('End time must be later than start time.'),
      findsOneWidget,
    );
    expect(provider.createCalls, 0);
  });

  testWidgets('rejects a nonexistent local time at a daylight-saving gap', (
    tester,
  ) async {
    final gap = _findLocalTimeGap();
    if (gap == null) {
      expect(true, isTrue, reason: 'The test timezone has no DST gap in 2030.');
      return;
    }
    final clockNow = DateTime(2029, 1, 1, 8);
    final provider = FakeRoomRequestProvider(
      requesterId: 'user',
      clock: () => clockNow,
    );
    addTearDown(provider.dispose);
    await _openForm(tester, room, provider, clock: () => clockNow);
    await tester.enterText(
      find.byKey(const ValueKey('request-purpose')),
      'Study',
    );
    await _selectDate(tester, gap.date);
    final hour = gap.time.hour % 12 == 0 ? 12 : gap.time.hour % 12;
    await _setTime(
      tester,
      const ValueKey('request-start-time'),
      hour.toString().padLeft(2, '0'),
      gap.time.minute.toString().padLeft(2, '0'),
      gap.time.period == DayPeriod.am ? 'AM' : 'PM',
    );
    await _submit(tester);

    expect(
      find.textContaining(
        'does not exist because of a daylight-saving transition',
      ),
      findsOneWidget,
    );
    expect(provider.createCalls, 0);
  });

  testWidgets('disables duplicate submissions while the provider is pending', (
    tester,
  ) async {
    final provider = FakeRoomRequestProvider(
      requesterId: 'user',
      clock: () => now,
    )..createGate = Completer<void>();
    addTearDown(provider.dispose);
    await _openForm(tester, room, provider, clock: () => now);
    await tester.enterText(
      find.byKey(const ValueKey('request-purpose')),
      'Study',
    );

    await tester.tap(find.byKey(const ValueKey('submit-room-request')));
    await tester.pump();
    final submit = tester.widget<FilledButton>(
      find.byKey(const ValueKey('submit-room-request')),
    );
    expect(submit.onPressed, isNull);
    expect(provider.createCalls, 1);

    provider.createGate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Created widget-request-1'), findsOneWidget);
  });

  testWidgets('keeps the form open and shows provider errors', (tester) async {
    final provider = FakeRoomRequestProvider(
      requesterId: 'user',
      clock: () => now,
    )..createError = StateError('sample provider unavailable');
    addTearDown(provider.dispose);
    await _openForm(tester, room, provider, clock: () => now);
    await tester.enterText(
      find.byKey(const ValueKey('request-purpose')),
      'Study',
    );
    await _submit(tester);

    expect(find.byType(CreateRoomRequestScreen), findsOneWidget);
    expect(find.textContaining('sample provider unavailable'), findsOneWidget);
  });

  testWidgets('form remains usable on a narrow screen with larger text', (
    tester,
  ) async {
    final provider = FakeRoomRequestProvider(requesterId: 'user');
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
        home: CreateRoomRequestScreen(
          room: room,
          requestProvider: provider,
          clock: () => now,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('request-start-time')),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const ValueKey('request-start-time')), findsOneWidget);
    expect(find.byKey(const ValueKey('request-end-time')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _openForm(
  WidgetTester tester,
  CampusRoom room,
  RoomRequestProvider provider, {
  required DateTime Function() clock,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: _FormHost(room: room, provider: provider, clock: clock),
    ),
  );
  await tester.tap(find.text('Open request form'));
  await tester.pumpAndSettle();
}

Future<void> _submit(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const ValueKey('submit-room-request')));
  await tester.tap(find.byKey(const ValueKey('submit-room-request')));
  await tester.pumpAndSettle();
}

Future<void> _setTime(
  WidgetTester tester,
  Key key,
  String hour,
  String minute,
  String period,
) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
  final keyboardMode = find.byIcon(Icons.keyboard_outlined);
  if (keyboardMode.evaluate().isNotEmpty) {
    await tester.tap(keyboardMode);
    await tester.pumpAndSettle();
  }
  final fields = find.descendant(
    of: find.byType(TimePickerDialog),
    matching: find.byType(TextField),
  );
  await tester.enterText(fields.first, hour);
  await tester.enterText(fields.at(1), minute);
  await tester.tap(find.text(period));
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
}

Future<void> _selectDate(WidgetTester tester, DateTime date) async {
  await tester.tap(find.byKey(const ValueKey('request-date')));
  await tester.pumpAndSettle();
  await tester.tap(find.byIcon(Icons.edit_outlined));
  await tester.pumpAndSettle();
  final dateField = find.descendant(
    of: find.byType(DatePickerDialog),
    matching: find.byType(TextField),
  );
  final localizations = MaterialLocalizations.of(
    tester.element(find.byType(DatePickerDialog)),
  );
  await tester.enterText(dateField, localizations.formatCompactDate(date));
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
}

class _FormHost extends StatefulWidget {
  const _FormHost({
    required this.room,
    required this.provider,
    required this.clock,
  });

  final CampusRoom room;
  final RoomRequestProvider provider;
  final DateTime Function() clock;

  @override
  State<_FormHost> createState() => _FormHostState();
}

class _FormHostState extends State<_FormHost> {
  String? _createdId;

  Future<void> _open() async {
    final request = await Navigator.of(context).push<RoomRequest>(
      MaterialPageRoute(
        builder: (_) => CreateRoomRequestScreen(
          room: widget.room,
          requestProvider: widget.provider,
          clock: widget.clock,
        ),
      ),
    );
    if (request != null && mounted) setState(() => _createdId = request.id);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ElevatedButton(
            onPressed: _open,
            child: const Text('Open request form'),
          ),
          if (_createdId case final id?) Text('Created $id'),
        ],
      ),
    ),
  );
}

class _RoomProvider implements CampusRoomProvider {
  _RoomProvider(this.room);
  final CampusRoom room;

  @override
  Future<RoomCatalog> loadCatalog() async => RoomCatalog(
    rooms: [room],
    availabilityByRoomId: {room.id: RoomAvailabilityStatus.available},
    isMockData: true,
  );
}

({DateTime date, TimeOfDay time})? _findLocalTimeGap() {
  final firstDay = DateTime(2030, 1, 1);
  for (var dayOffset = 0; dayOffset < 365; dayOffset++) {
    final date = firstDay.add(Duration(days: dayOffset));
    for (var hour = 0; hour < 24; hour++) {
      const minute = 30;
      final candidate = DateTime(date.year, date.month, date.day, hour, minute);
      if (candidate.year != date.year ||
          candidate.month != date.month ||
          candidate.day != date.day ||
          candidate.hour != hour ||
          candidate.minute != minute) {
        return (date: date, time: TimeOfDay(hour: hour, minute: minute));
      }
    }
  }
  return null;
}
