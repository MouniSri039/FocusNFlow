import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/calendar_export/models/calendar_event.dart';
import 'package:focus_n_flow/features/calendar_export/services/calendar_export_service.dart';
import 'package:focus_n_flow/features/calendar_export/services/calendar_file_saver.dart';

class _SavedFile {
  _SavedFile(this.fileName, this.bytes);

  final String fileName;
  final Uint8List bytes;

  String get text => utf8.decode(bytes);
}

class _FakeSaver implements CalendarFileSaver {
  _FakeSaver({this.outcome = CalendarSaveOutcome.saved, this.error});

  final CalendarSaveOutcome outcome;
  final Object? error;
  final saved = <_SavedFile>[];

  @override
  Future<CalendarSaveOutcome> save({
    required String fileName,
    required Uint8List bytes,
  }) async {
    final failure = error;
    if (failure != null) throw failure;

    saved.add(_SavedFile(fileName, bytes));
    return outcome;
  }
}

CalendarEvent _event(
  String id, {
  String title = 'Revise notes',
  int day = 7,
  int hour = 14,
}) {
  return CalendarEvent(
    id: id,
    title: title,
    start: DateTime.utc(2026, 12, day, hour),
    end: DateTime.utc(2026, 12, day, hour, 50),
  );
}

void main() {
  // Local time, so the file name's local date does not depend on the machine's
  // time zone.
  final clockTime = DateTime(2026, 12, 7, 10, 30);

  CalendarExportService serviceWith(CalendarFileSaver saver) =>
      CalendarExportService(saver: saver, clock: () => clockTime);

  group('CalendarExportService', () {
    test('saves a real .ics file containing every event', () async {
      final saver = _FakeSaver();
      final outcome = await serviceWith(saver).export([
        _event('a', title: 'First'),
        _event('b', title: 'Second', day: 8),
      ]);

      expect(outcome.status, CalendarExportStatus.saved);
      expect(outcome.exportedCount, 2);
      expect(outcome.skippedCount, 0);
      expect(outcome.fileName, 'focusnflow-study-plan-20261207.ics');

      expect(saver.saved, hasLength(1));
      final file = saver.saved.single;
      expect(file.fileName, outcome.fileName);
      expect(file.text, startsWith('BEGIN:VCALENDAR\r\n'));
      expect(file.text, endsWith('END:VCALENDAR\r\n'));
      expect('BEGIN:VEVENT'.allMatches(file.text), hasLength(2));
      expect(file.text, contains('SUMMARY:First\r\n'));
      expect(file.text, contains('SUMMARY:Second\r\n'));
    });

    test('stamps the file with the clock time in UTC', () async {
      final saver = _FakeSaver();
      await serviceWith(saver).export([_event('a')]);

      final expected = clockTime.toUtc();
      String two(int n) => n.toString().padLeft(2, '0');

      expect(
        saver.saved.single.text,
        contains(
          'DTSTAMP:${expected.year}${two(expected.month)}${two(expected.day)}'
          'T${two(expected.hour)}${two(expected.minute)}'
          '${two(expected.second)}Z',
        ),
      );
    });

    test('does not create a file for an empty schedule', () async {
      final saver = _FakeSaver();
      final outcome = await serviceWith(saver).export(const []);

      expect(outcome.status, CalendarExportStatus.nothingToExport);
      expect(outcome.exportedCount, 0);
      expect(outcome.fileName, isNull);
      expect(saver.saved, isEmpty);
    });

    test('does not create a file when every event is invalid', () async {
      final saver = _FakeSaver();
      final outcome = await serviceWith(saver)
          .export([_event('', title: 'No id'), _event('b', title: '   ')]);

      expect(outcome.status, CalendarExportStatus.nothingToExport);
      expect(outcome.skippedCount, 2);
      expect(saver.saved, isEmpty);
    });

    test('reports skipped duplicates and invalid events', () async {
      final saver = _FakeSaver();
      final outcome = await serviceWith(saver)
          .export([_event('a'), _event('a'), _event('b', title: '')]);

      expect(outcome.status, CalendarExportStatus.saved);
      expect(outcome.exportedCount, 1);
      expect(outcome.skippedCount, 2);
      expect('BEGIN:VEVENT'.allMatches(saver.saved.single.text), hasLength(1));
    });

    test('reports a cancelled save without claiming success', () async {
      final saver = _FakeSaver(outcome: CalendarSaveOutcome.cancelled);
      final outcome = await serviceWith(saver).export([_event('a')]);

      expect(outcome.status, CalendarExportStatus.cancelled);
      expect(outcome.exportedCount, 1);
    });

    test('lets saver failures reach the caller', () async {
      final saver = _FakeSaver(error: StateError('disk full'));

      await expectLater(
        serviceWith(saver).export([_event('a')]),
        throwsA(isA<StateError>()),
      );
    });

    test('exporting twice yields byte-identical files', () async {
      final saver = _FakeSaver();
      final service = serviceWith(saver);
      final events = [_event('a'), _event('b', day: 8)];

      await service.export(events);
      await service.export(events);

      expect(saver.saved, hasLength(2));
      expect(saver.saved[0].bytes, saver.saved[1].bytes);
    });

    test('fileNameFor uses a padded local date and no personal data', () {
      expect(
        CalendarExportService.fileNameFor(DateTime(2026, 1, 5)),
        'focusnflow-study-plan-20260105.ics',
      );
    });
  });

  group('FilePickerCalendarFileSaver', () {
    final bytes = Uint8List.fromList(utf8.encode('BEGIN:VCALENDAR\r\n'));

    test('passes the file name and bytes through unchanged', () async {
      String? gotName;
      Uint8List? gotBytes;
      final saver = FilePickerCalendarFileSaver(
        isWeb: false,
        saveFile: ({required fileName, required bytes}) async {
          gotName = fileName;
          gotBytes = bytes;
          return '/storage/emulated/0/Download/plan.ics';
        },
      );

      final outcome = await saver.save(fileName: 'plan.ics', bytes: bytes);

      expect(outcome, CalendarSaveOutcome.saved);
      expect(gotName, 'plan.ics');
      expect(gotBytes, bytes);
    });

    test('a null path on Android means the user cancelled', () async {
      final saver = FilePickerCalendarFileSaver(
        isWeb: false,
        saveFile: ({required fileName, required bytes}) async => null,
      );

      expect(
        await saver.save(fileName: 'plan.ics', bytes: bytes),
        CalendarSaveOutcome.cancelled,
      );
    });

    test('a null path on web is a started download, not a cancel', () async {
      final saver = FilePickerCalendarFileSaver(
        isWeb: true,
        saveFile: ({required fileName, required bytes}) async => null,
      );

      expect(
        await saver.save(fileName: 'plan.ics', bytes: bytes),
        CalendarSaveOutcome.saved,
      );
    });

    test('platform errors are not swallowed', () async {
      final saver = FilePickerCalendarFileSaver(
        isWeb: false,
        saveFile: ({required fileName, required bytes}) async =>
            throw StateError('Error while saving file'),
      );

      await expectLater(
        saver.save(fileName: 'plan.ics', bytes: bytes),
        throwsA(isA<StateError>()),
      );
    });
  });
}
