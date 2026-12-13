import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/calendar_export/models/calendar_event.dart';
import 'package:focus_n_flow/features/calendar_export/services/calendar_export_service.dart';
import 'package:focus_n_flow/features/calendar_export/services/calendar_file_saver.dart';
import 'package:focus_n_flow/features/calendar_export/widgets/calendar_export_card.dart';

class _RecordingSaver implements CalendarFileSaver {
  _RecordingSaver({this.result, this.error});

  /// When set, [save] waits for it so a test can observe the loading state.
  final Completer<CalendarSaveOutcome>? result;
  final Object? error;
  final fileNames = <String>[];
  final contents = <String>[];

  @override
  Future<CalendarSaveOutcome> save({
    required String fileName,
    required Uint8List bytes,
  }) async {
    fileNames.add(fileName);
    contents.add(utf8.decode(bytes));

    final failure = error;
    if (failure != null) throw failure;

    return result?.future ?? CalendarSaveOutcome.saved;
  }
}

CalendarEvent _event(String id, {String title = 'Revise notes', int day = 7}) {
  return CalendarEvent(
    id: id,
    title: title,
    start: DateTime.utc(2026, 12, day, 14),
    end: DateTime.utc(2026, 12, day, 14, 50),
  );
}

void main() {
  final clockTime = DateTime(2026, 12, 7, 10);

  Future<void> pumpCard(
    WidgetTester tester, {
    required List<CalendarEvent> events,
    required CalendarFileSaver saver,
  }) {
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CalendarExportCard(
            events: events,
            service: CalendarExportService(
              saver: saver,
              clock: () => clockTime,
            ),
          ),
        ),
      ),
    );
  }

  final button = find.byKey(const ValueKey('calendar-export-button'));

  FilledButton buttonWidget(WidgetTester tester) =>
      tester.widget<FilledButton>(button);

  String snackBarText(WidgetTester tester) {
    final text = tester.widget<Text>(
      find.descendant(of: find.byType(SnackBar), matching: find.byType(Text)),
    );
    return text.data!;
  }

  testWidgets('says what will be exported and offers the action', (
    tester,
  ) async {
    await pumpCard(
      tester,
      events: [_event('a'), _event('b', day: 8), _event('c', day: 9)],
      saver: _RecordingSaver(),
    );

    final description = tester.widget<Text>(
      find.byKey(const ValueKey('calendar-export-description')),
    );

    expect(find.text('Export to calendar'), findsOneWidget);
    expect(find.text('Export to Calendar'), findsOneWidget);
    expect(description.data, contains('3 study blocks'));
    expect(description.data, contains('Google Calendar'));
    expect(description.data, contains('Apple'));
    expect(description.data, contains('Outlook'));
    expect(description.data, contains('Unscheduled tasks, deadlines'));
    expect(buttonWidget(tester).onPressed, isNotNull);
  });

  testWidgets('uses the singular for one study block', (tester) async {
    await pumpCard(tester, events: [_event('a')], saver: _RecordingSaver());

    final description = tester.widget<Text>(
      find.byKey(const ValueKey('calendar-export-description')),
    );

    expect(description.data, contains('Exports 1 study block from'));
  });

  testWidgets('shows an empty state and disables export with no events', (
    tester,
  ) async {
    final saver = _RecordingSaver();
    await pumpCard(tester, events: const [], saver: saver);

    expect(
      find.text('No scheduled study blocks to export yet.'),
      findsOneWidget,
    );
    expect(buttonWidget(tester).onPressed, isNull);

    await tester.tap(button, warnIfMissed: false);
    await tester.pump();

    expect(saver.fileNames, isEmpty);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('exporting saves the file and confirms with its name', (
    tester,
  ) async {
    final saver = _RecordingSaver();
    await pumpCard(
      tester,
      events: [_event('a'), _event('b', day: 8)],
      saver: saver,
    );

    await tester.tap(button);
    await tester.pump();
    await tester.pump();

    expect(saver.fileNames, ['focusnflow-study-plan-20261207.ics']);
    expect('BEGIN:VEVENT'.allMatches(saver.contents.single), hasLength(2));

    final message = snackBarText(tester);
    expect(message, contains('Exported 2 study blocks'));
    expect(message, contains('focusnflow-study-plan-20261207.ics'));
    expect(message, contains('import'));
    expect(message, isNot(contains('left out')));
    expect(buttonWidget(tester).onPressed, isNotNull);
  });

  testWidgets('mentions events that were left out', (tester) async {
    await pumpCard(
      tester,
      events: [
        _event('a'),
        _event('a'),
        _event('x', title: ''),
      ],
      saver: _RecordingSaver(),
    );

    await tester.tap(button);
    await tester.pump();
    await tester.pump();

    final message = snackBarText(tester);
    expect(message, contains('Exported 1 study block to'));
    expect(message, contains('2 duplicate or invalid item(s) were left out'));
  });

  testWidgets('shows progress and blocks a second tap while exporting', (
    tester,
  ) async {
    final pending = Completer<CalendarSaveOutcome>();
    final saver = _RecordingSaver(result: pending);
    await pumpCard(tester, events: [_event('a')], saver: saver);

    await tester.tap(button);
    await tester.pump();

    expect(find.text('Preparing file...'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(buttonWidget(tester).onPressed, isNull);

    await tester.tap(button, warnIfMissed: false);
    await tester.pump();
    expect(saver.fileNames, hasLength(1), reason: 'no second export');

    pending.complete(CalendarSaveOutcome.saved);
    await tester.pump();
    await tester.pump();

    expect(find.text('Export to Calendar'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(buttonWidget(tester).onPressed, isNotNull);
    expect(snackBarText(tester), contains('Exported 1 study block'));
  });

  testWidgets('reports cancellation without claiming a file was saved', (
    tester,
  ) async {
    final saver = _RecordingSaver(
      result: Completer<CalendarSaveOutcome>()
        ..complete(CalendarSaveOutcome.cancelled),
    );
    await pumpCard(tester, events: [_event('a')], saver: saver);

    await tester.tap(button);
    await tester.pump();
    await tester.pump();

    expect(snackBarText(tester), 'Export cancelled. No file was saved.');
    expect(buttonWidget(tester).onPressed, isNotNull);
  });

  testWidgets('shows a clear error and recovers when saving fails', (
    tester,
  ) async {
    await pumpCard(
      tester,
      events: [_event('a')],
      saver: _RecordingSaver(error: StateError('disk full')),
    );

    await tester.tap(button);
    await tester.pump();
    await tester.pump();

    final message = snackBarText(tester);
    expect(message, 'Unable to export the calendar file. Please try again.');
    expect(message, isNot(contains('disk full')));
    expect(find.text('Export to Calendar'), findsOneWidget);
    expect(buttonWidget(tester).onPressed, isNotNull);
  });

  testWidgets('says so when no valid study blocks remain', (tester) async {
    final saver = _RecordingSaver();
    await pumpCard(
      tester,
      events: [
        _event('', title: 'No id'),
        _event('b', title: '  '),
      ],
      saver: saver,
    );

    await tester.tap(button);
    await tester.pump();
    await tester.pump();

    expect(snackBarText(tester), 'There are no valid study blocks to export.');
    expect(saver.fileNames, isEmpty);
  });
}
