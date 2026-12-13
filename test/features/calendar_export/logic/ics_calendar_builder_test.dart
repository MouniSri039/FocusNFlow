import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/calendar_export/logic/ics_calendar_builder.dart';
import 'package:focus_n_flow/features/calendar_export/models/calendar_event.dart';

void main() {
  const builder = IcsCalendarBuilder();
  final generatedAt = DateTime.utc(2026, 12, 7, 8);

  CalendarEvent event({
    String id = 'task-1',
    String title = 'Read chapter 3',
    DateTime? start,
    DateTime? end,
    String? description,
    String? location,
  }) {
    return CalendarEvent(
      id: id,
      title: title,
      start: start ?? DateTime.utc(2026, 12, 7, 14),
      end: end ?? DateTime.utc(2026, 12, 7, 14, 50),
      description: description,
      location: location,
    );
  }

  IcsExportResult build(Iterable<CalendarEvent> events) =>
      builder.build(events, generatedAt: generatedAt);

  /// Physical lines of [content], without their CRLF terminators.
  List<String> physicalLines(String content) {
    final lines = content.split('\r\n');
    expect(lines.last, isEmpty, reason: 'content must end with CRLF');
    return lines..removeLast();
  }

  /// Logical content lines after RFC 5545 unfolding.
  List<String> logicalLines(String content) {
    final lines = <String>[];
    for (final line in physicalLines(content)) {
      if (line.startsWith(' ') && lines.isNotEmpty) {
        lines[lines.length - 1] += line.substring(1);
      } else {
        lines.add(line);
      }
    }
    return lines;
  }

  /// The unfolded lines of every VEVENT in [content].
  List<List<String>> vevents(String content) {
    final events = <List<String>>[];
    List<String>? current;
    for (final line in logicalLines(content)) {
      if (line == 'BEGIN:VEVENT') {
        expect(current, isNull, reason: 'nested or unterminated VEVENT');
        current = [];
      } else if (line == 'END:VEVENT') {
        expect(current, isNotNull, reason: 'END:VEVENT without BEGIN');
        events.add(current!);
        current = null;
      } else {
        current?.add(line);
      }
    }
    expect(current, isNull, reason: 'unterminated VEVENT');
    return events;
  }

  String? property(List<String> lines, String name) {
    for (final line in lines) {
      if (line.startsWith('$name:')) return line.substring(name.length + 1);
    }
    return null;
  }

  /// Structural checks that every generated calendar must satisfy.
  void expectWellFormed(IcsExportResult result) {
    final content = result.content;

    expect(content, endsWith('\r\n'));
    expect(
      RegExp(r'(?<!\r)\n').hasMatch(content),
      isFalse,
      reason: 'bare LF line ending',
    );
    expect(
      RegExp(r'\r(?!\n)').hasMatch(content),
      isFalse,
      reason: 'bare CR line ending',
    );

    for (final line in physicalLines(content)) {
      expect(
        utf8.encode(line).length,
        lessThanOrEqualTo(75),
        reason: 'line exceeds 75 octets: $line',
      );
    }

    final lines = logicalLines(content);
    expect(lines.first, 'BEGIN:VCALENDAR');
    expect(lines.last, 'END:VCALENDAR');
    expect(lines, contains('VERSION:2.0'));
    expect(lines.any((l) => l.startsWith('PRODID:')), isTrue);

    final events = vevents(content);
    expect(events, hasLength(result.eventCount));

    final uids = <String>{};
    for (final eventLines in events) {
      for (final name in ['UID', 'DTSTAMP', 'DTSTART', 'DTEND', 'SUMMARY']) {
        expect(
          eventLines.where((l) => l.startsWith('$name:')),
          hasLength(1),
          reason: 'each VEVENT needs exactly one $name',
        );
      }
      final uid = property(eventLines, 'UID')!;
      expect(uid, matches(RegExp(r'^.+@focusnflow\.invalid$')));
      expect(uids.add(uid), isTrue, reason: 'UID reused');
    }
  }

  group('single scheduled event', () {
    test('produces the exact expected iCalendar text', () {
      final result = build([
        event(
          description: 'Study block planned in FocusNFlow.\nCourse: CS 101',
          location: 'Library, Room 2',
        ),
      ]);

      expect(
        result.content,
        [
          'BEGIN:VCALENDAR',
          'VERSION:2.0',
          'PRODID:-//FocusNFlow//Study Plan Export//EN',
          'CALSCALE:GREGORIAN',
          'METHOD:PUBLISH',
          'BEGIN:VEVENT',
          'UID:task-1@focusnflow.invalid',
          'DTSTAMP:20261207T080000Z',
          'DTSTART:20261207T140000Z',
          'DTEND:20261207T145000Z',
          'SUMMARY:Read chapter 3',
          r'DESCRIPTION:Study block planned in FocusNFlow.\nCourse: CS 101',
          r'LOCATION:Library\, Room 2',
          'END:VEVENT',
          'END:VCALENDAR',
          '',
        ].join('\r\n'),
      );
      expect(result.eventCount, 1);
      expect(result.skippedCount, 0);
      expect(result.isEmpty, isFalse);
      expectWellFormed(result);
    });

    test('bytes are the UTF-8 encoding of the content', () {
      final result = build([event(title: 'Étude de cas')]);

      expect(utf8.decode(result.bytes), result.content);
    });
  });

  group('multiple scheduled events', () {
    test('exports every event, sorted by start time, with unique UIDs', () {
      final result = build([
        event(
          id: 'c',
          title: 'Third',
          start: DateTime.utc(2026, 12, 9, 9),
          end: DateTime.utc(2026, 12, 9, 10),
        ),
        event(
          id: 'a',
          title: 'First',
          start: DateTime.utc(2026, 12, 7, 9),
          end: DateTime.utc(2026, 12, 7, 10),
        ),
        event(
          id: 'b',
          title: 'Second',
          start: DateTime.utc(2026, 12, 8, 9),
          end: DateTime.utc(2026, 12, 8, 10),
        ),
      ]);

      expect(result.eventCount, 3);
      expectWellFormed(result);

      final events = vevents(result.content);
      expect(events.map((e) => property(e, 'SUMMARY')), [
        'First',
        'Second',
        'Third',
      ]);
      expect(events.map((e) => property(e, 'UID')), [
        'a@focusnflow.invalid',
        'b@focusnflow.invalid',
        'c@focusnflow.invalid',
      ]);
    });

    test('output does not depend on input order', () {
      final first = event(id: 'a', title: 'A');
      final second = event(
        id: 'b',
        title: 'B',
        start: DateTime.utc(2026, 12, 8, 9),
        end: DateTime.utc(2026, 12, 8, 10),
      );

      expect(build([first, second]).content, build([second, first]).content);
    });
  });

  group('empty schedule', () {
    test('returns a valid calendar with no events and reports empty', () {
      final result = build(const []);

      expect(result.isEmpty, isTrue);
      expect(result.eventCount, 0);
      expect(result.skippedCount, 0);
      expect(result.content, isNot(contains('BEGIN:VEVENT')));
      expectWellFormed(result);
    });
  });

  group('missing optional fields', () {
    test('omits DESCRIPTION and LOCATION when they are null', () {
      final result = build([event()]);
      final lines = vevents(result.content).single;

      expect(property(lines, 'DESCRIPTION'), isNull);
      expect(property(lines, 'LOCATION'), isNull);
      expect(property(lines, 'SUMMARY'), 'Read chapter 3');
      expectWellFormed(result);
    });

    test('treats blank and control-only optional text as missing', () {
      final result = build([
        event(description: '   \n  ', location: '\u0001\u0002'),
      ]);
      final lines = vevents(result.content).single;

      expect(result.eventCount, 1);
      expect(property(lines, 'DESCRIPTION'), isNull);
      expect(property(lines, 'LOCATION'), isNull);
      expectWellFormed(result);
    });

    test('keeps a description and location when only one is given', () {
      final withLocation = vevents(build([event(location: 'Room 4')]).content)
          .single;
      final withDescription = vevents(
        build([event(description: 'Bring notes')]).content,
      ).single;

      expect(property(withLocation, 'LOCATION'), 'Room 4');
      expect(property(withLocation, 'DESCRIPTION'), isNull);
      expect(property(withDescription, 'DESCRIPTION'), 'Bring notes');
      expect(property(withDescription, 'LOCATION'), isNull);
    });
  });

  group('special characters', () {
    test('escapes backslashes, semicolons and commas', () {
      final result = build([
        event(
          title: r'Lab; report, part 1 \ final',
          description: r'Chapters 1,2;3 in C:\notes',
          location: r'Hall A, Floor 2; East \ Wing',
        ),
      ]);
      final lines = vevents(result.content).single;

      expect(property(lines, 'SUMMARY'), r'Lab\; report\, part 1 \\ final');
      expect(property(lines, 'DESCRIPTION'), r'Chapters 1\,2\;3 in C:\\notes');
      expect(property(lines, 'LOCATION'), r'Hall A\, Floor 2\; East \\ Wing');
      expectWellFormed(result);
    });

    test('turns every kind of newline into an escaped \\n', () {
      final result = build([event(description: 'a\r\nb\nc\rd\u2028e\u0085f')]);
      final lines = vevents(result.content).single;

      expect(property(lines, 'DESCRIPTION'), r'a\nb\nc\nd\ne\nf');
      expectWellFormed(result);
    });

    test('user text cannot inject extra properties or events', () {
      final result = build([
        event(
          title: 'Quiz\r\nBEGIN:VEVENT\r\nUID:evil@example.com',
          description: 'x\r\nEND:VCALENDAR\r\nBEGIN:VEVENT',
          location: 'y\nATTENDEE:mailto:someone@example.com',
        ),
      ]);

      expect(result.eventCount, 1);
      expectWellFormed(result);

      final lines = vevents(result.content).single;
      expect(lines.where((l) => l.startsWith('UID:')), hasLength(1));
      expect(lines.any((l) => l.startsWith('ATTENDEE')), isFalse);
      expect(
        property(lines, 'SUMMARY'),
        r'Quiz\nBEGIN:VEVENT\nUID:evil@example.com',
      );
    });

    test('drops control characters and unpaired surrogates', () {
      final result = build([
        event(title: 'a\u0000b\u0007c\u007fd\ud800e', description: 'tab\there'),
      ]);
      final lines = vevents(result.content).single;

      expect(property(lines, 'SUMMARY'), 'abcde');
      expect(property(lines, 'DESCRIPTION'), 'tab\there');
      // An unpaired surrogate would be replaced by U+FFFD when encoded, so a
      // lossless round trip proves none reached the output.
      expect(utf8.decode(utf8.encode(result.content)), result.content);
      expect(result.content, isNot(contains('\ufffd')));
      expectWellFormed(result);
    });

    test('keeps non-ASCII text intact', () {
      final result = build([event(title: 'Étude 日本語 📚')]);

      expect(
        property(vevents(result.content).single, 'SUMMARY'),
        'Étude 日本語 📚',
      );
    });

    test('folds long ASCII lines at 75 octets and unfolds losslessly', () {
      final description = List.filled(40, 'word').join(' ');
      final result = build([event(description: description)]);

      expect(
        physicalLines(result.content).any((l) => l.startsWith(' ')),
        isTrue,
        reason: 'a 200+ character description must be folded',
      );
      expect(
        property(vevents(result.content).single, 'DESCRIPTION'),
        description,
      );
      expectWellFormed(result);
    });

    test('folds multi-byte text without splitting a character', () {
      final description = '日本語📚é' * 40;
      final result = build([event(description: description)]);

      expect(
        property(vevents(result.content).single, 'DESCRIPTION'),
        description,
      );
      expectWellFormed(result);
    });

    test('foldLine leaves a line of exactly 75 octets unfolded', () {
      final line = 'X' * 75;

      expect(IcsCalendarBuilder.foldLine(line), line);
      expect(IcsCalendarBuilder.foldLine('X' * 76), '${'X' * 75}\r\n X');
    });
  });

  group('date and time conversion', () {
    test('formats UTC input as an iCalendar UTC date-time', () {
      final result = build([
        event(
          start: DateTime.utc(2026, 3, 10, 14, 30, 5),
          end: DateTime.utc(2026, 3, 10, 15, 45, 59),
        ),
      ]);
      final lines = vevents(result.content).single;

      expect(property(lines, 'DTSTART'), '20260310T143005Z');
      expect(property(lines, 'DTEND'), '20260310T154559Z');
    });

    test('a local DateTime is written as the same instant in UTC', () {
      // .toLocal() makes these local-flavoured on any machine; the expected
      // text is fixed, so the assertion holds in every time zone. The instants
      // sit near midnight so formatting local fields would change the date.
      final result = build([
        event(
          start: DateTime.utc(2026, 7, 4, 23, 15).toLocal(),
          end: DateTime.utc(2026, 7, 5, 0, 5).toLocal(),
        ),
      ]);
      final lines = vevents(result.content).single;

      expect(property(lines, 'DTSTART'), '20260704T231500Z');
      expect(property(lines, 'DTEND'), '20260705T000500Z');
    });

    test('a local wall-clock time is converted with its UTC offset', () {
      final start = DateTime(2026, 12, 7, 9);
      final end = DateTime(2026, 12, 7, 9, 50);
      final result = build([event(start: start, end: end)]);
      final lines = vevents(result.content).single;

      String stamp(DateTime utc) =>
          '${utc.year}${utc.month.toString().padLeft(2, '0')}'
          '${utc.day.toString().padLeft(2, '0')}T'
          '${utc.hour.toString().padLeft(2, '0')}'
          '${utc.minute.toString().padLeft(2, '0')}'
          '${utc.second.toString().padLeft(2, '0')}Z';

      expect(property(lines, 'DTSTART'), stamp(start.toUtc()));
      expect(property(lines, 'DTEND'), stamp(end.toUtc()));
      expect(property(lines, 'DTSTART'), endsWith('Z'));
    });

    test('DTSTAMP is the generation time in UTC', () {
      final result = builder.build([
        event(),
      ], generatedAt: DateTime.utc(2027, 1, 2, 3, 4, 5).toLocal());

      expect(
        property(vevents(result.content).single, 'DTSTAMP'),
        '20270102T030405Z',
      );
    });

    test('drops fractions of a second', () {
      final result = build([
        event(
          start: DateTime.utc(2026, 12, 7, 14, 0, 0, 999),
          end: DateTime.utc(2026, 12, 7, 14, 50, 0, 1),
        ),
      ]);
      final lines = vevents(result.content).single;

      expect(property(lines, 'DTSTART'), '20261207T140000Z');
      expect(property(lines, 'DTEND'), '20261207T145000Z');
    });

    test('pads years and fields to fixed width', () {
      expect(
        IcsCalendarBuilder.formatUtc(DateTime.utc(2026, 1, 2, 3, 4, 5)),
        '20260102T030405Z',
      );
      expect(
        IcsCalendarBuilder.formatUtc(DateTime.utc(1000, 1, 1)),
        '10000101T000000Z',
      );
    });
  });

  group('invalid or incomplete events', () {
    test('skips an event that ends at or before its start', () {
      final sameInstant = DateTime.utc(2026, 12, 7, 14);
      final result = build([
        event(id: 'equal', start: sameInstant, end: sameInstant),
        event(
          id: 'backwards',
          start: DateTime.utc(2026, 12, 7, 15),
          end: DateTime.utc(2026, 12, 7, 14),
        ),
        event(id: 'good', title: 'Good'),
      ]);

      expect(result.eventCount, 1);
      expect(result.skippedInvalid, 2);
      expect(property(vevents(result.content).single, 'SUMMARY'), 'Good');
      expectWellFormed(result);
    });

    test('skips an event whose span is under one second after rounding', () {
      final result = build([
        event(
          start: DateTime.utc(2026, 12, 7, 14, 0, 0, 100),
          end: DateTime.utc(2026, 12, 7, 14, 0, 0, 900),
        ),
      ]);

      expect(result.eventCount, 0);
      expect(result.skippedInvalid, 1);
    });

    test('skips blank, whitespace-only and control-only titles', () {
      final result = build([
        event(id: 'a', title: ''),
        event(id: 'b', title: '   \t '),
        event(id: 'c', title: '\u0001\u0002'),
      ]);

      expect(result.eventCount, 0);
      expect(result.skippedInvalid, 3);
    });

    test('skips an event with a blank id', () {
      final result = build([event(id: ''), event(id: '   ')]);

      expect(result.eventCount, 0);
      expect(result.skippedInvalid, 2);
    });

    test('skips an id that is only control characters', () {
      // Such an id would escape to nothing, leaving an empty UID.
      final result = build([event(id: '\u0001\u0002'), event(id: 'a\n')]);

      expect(result.eventCount, 1);
      expect(result.skippedInvalid, 1);
      expect(
        property(vevents(result.content).single, 'UID'),
        'a@focusnflow.invalid',
      );
      expectWellFormed(result);
    });

    test('skips years that do not fit a four-digit iCalendar year', () {
      final result = build([
        event(
          id: 'old',
          start: DateTime.utc(999, 1, 1),
          end: DateTime.utc(999, 1, 2),
        ),
        event(
          id: 'far',
          start: DateTime.utc(10000, 1, 1),
          end: DateTime.utc(10000, 1, 2),
        ),
      ]);

      expect(result.eventCount, 0);
      expect(result.skippedInvalid, 2);
    });

    test('keeps valid events when others in the list are invalid', () {
      final result = build([
        event(id: 'bad', title: ''),
        event(id: 'good-1', title: 'One'),
        event(
          id: 'good-2',
          title: 'Two',
          start: DateTime.utc(2026, 12, 8, 9),
          end: DateTime.utc(2026, 12, 8, 10),
        ),
      ]);

      expect(result.eventCount, 2);
      expect(result.skippedInvalid, 1);
      expectWellFormed(result);
    });

    test('a list with only invalid events still yields a valid calendar', () {
      final result = build([event(title: ''), event(id: '')]);

      expect(result.isEmpty, isTrue);
      expect(result.skippedInvalid, 2);
      expectWellFormed(result);
    });
  });

  group('duplicate events', () {
    test('keeps the first event when an id is repeated', () {
      final result = build([
        event(title: 'Original'),
        event(
          title: 'Changed',
          start: DateTime.utc(2026, 12, 8, 9),
          end: DateTime.utc(2026, 12, 8, 10),
        ),
      ]);

      expect(result.eventCount, 1);
      expect(result.skippedDuplicates, 1);
      expect(result.skippedInvalid, 0);
      expect(property(vevents(result.content).single, 'SUMMARY'), 'Original');
      expectWellFormed(result);
    });

    test('removes events with different ids but the same title and time', () {
      final result = build([
        event(id: 'a', title: 'Revise notes'),
        event(id: 'b', title: 'Revise notes'),
      ]);

      expect(result.eventCount, 1);
      expect(result.skippedDuplicates, 1);
    });

    test('compares titles case-insensitively', () {
      final result = build([
        event(id: 'a', title: 'Revise Notes'),
        event(id: 'b', title: 'revise notes'),
      ]);

      expect(result.eventCount, 1);
      expect(result.skippedDuplicates, 1);
    });

    test('recognises the same instant given as UTC and as local time', () {
      final utcStart = DateTime.utc(2026, 12, 7, 14);
      final utcEnd = DateTime.utc(2026, 12, 7, 14, 50);
      final result = build([
        event(id: 'a', start: utcStart, end: utcEnd),
        event(id: 'b', start: utcStart.toLocal(), end: utcEnd.toLocal()),
      ]);

      expect(result.eventCount, 1);
      expect(result.skippedDuplicates, 1);
    });

    test('keeps same-titled events at different times', () {
      final result = build([
        event(id: 'a', title: 'Revise notes'),
        event(
          id: 'b',
          title: 'Revise notes',
          start: DateTime.utc(2026, 12, 8, 14),
          end: DateTime.utc(2026, 12, 8, 14, 50),
        ),
      ]);

      expect(result.eventCount, 2);
      expect(result.skippedDuplicates, 0);
      expectWellFormed(result);
    });

    test('treats ids that escape to the same UID as duplicates', () {
      // escapeText drops control characters, so these would otherwise share a
      // UID and a calendar app would overwrite the first with the second.
      final result = build([
        event(id: 'a', title: 'First'),
        event(
          id: 'a\u0001',
          title: 'Second',
          start: DateTime.utc(2026, 12, 8, 14),
          end: DateTime.utc(2026, 12, 8, 14, 50),
        ),
      ]);

      expect(result.eventCount, 1);
      expect(result.skippedDuplicates, 1);
      expect(property(vevents(result.content).single, 'SUMMARY'), 'First');
      expectWellFormed(result);
    });

    test('treats titles that only differ by dropped characters as one', () {
      final result = build([
        event(id: 'a', title: 'Revise notes'),
        event(id: 'b', title: 'Revise\u0001 notes'),
      ]);

      expect(result.eventCount, 1);
      expect(result.skippedDuplicates, 1);
    });

    test('counts invalid and duplicate events separately', () {
      final result = build([
        event(id: 'a'),
        event(id: 'a'),
        event(id: 'b', title: ''),
      ]);

      expect(result.eventCount, 1);
      expect(result.skippedDuplicates, 1);
      expect(result.skippedInvalid, 1);
      expect(result.skippedCount, 2);
    });
  });
}
