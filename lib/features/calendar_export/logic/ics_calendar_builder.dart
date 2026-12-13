import 'dart:convert';
import 'dart:typed_data';

import '../models/calendar_event.dart';

/// The result of building an iCalendar document.
class IcsExportResult {
  const IcsExportResult({
    required this.content,
    required this.eventCount,
    required this.skippedInvalid,
    required this.skippedDuplicates,
  });

  /// The complete iCalendar text, using CRLF line endings.
  final String content;

  /// Number of `VEVENT`s written.
  final int eventCount;

  /// Events left out because required data was missing or the dates were bad.
  final int skippedInvalid;

  /// Events left out because they repeated one that was already included.
  final int skippedDuplicates;

  int get skippedCount => skippedInvalid + skippedDuplicates;

  bool get isEmpty => eventCount == 0;

  Uint8List get bytes => utf8.encoder.convert(content);
}

/// Builds an RFC 5545 iCalendar document from [CalendarEvent]s.
///
/// All instants are written in UTC (`...Z` form), so no `VTIMEZONE` is needed
/// and Google Calendar, Apple Calendar and Outlook convert them to the
/// viewer's local time zone on import.
class IcsCalendarBuilder {
  const IcsCalendarBuilder();

  static const productId = '-//FocusNFlow//Study Plan Export//EN';

  /// Domain part of each `UID`. `.invalid` is reserved (RFC 2606) so this never
  /// claims a domain FocusNFlow does not own.
  static const uidDomain = 'focusnflow.invalid';

  /// Years that fit the four-digit year of an iCalendar DATE-TIME. Anything
  /// outside this range is treated as an invalid date, not exported.
  static const minYear = 1000;
  static const maxYear = 9999;

  static const _maxLineOctets = 75;
  static const _lineBreak = '\r\n';

  /// Builds a calendar from [events].
  ///
  /// Events are skipped, not thrown on, when they are incomplete or invalid
  /// (blank id or title, end not after start, year out of range) or when they
  /// duplicate an earlier event (same UID, or same title and time span, each
  /// compared as written to the file). The first occurrence wins. Output is sorted by start time so it is
  /// deterministic. [generatedAt] becomes each event's `DTSTAMP`.
  IcsExportResult build(
    Iterable<CalendarEvent> events, {
    required DateTime generatedAt,
  }) {
    final seenUids = <String>{};
    final seenSpans = <String>{};
    final accepted = <_ValidEvent>[];
    var skippedInvalid = 0;
    var skippedDuplicates = 0;

    for (final event in events) {
      final valid = _validate(event);

      if (valid == null) {
        skippedInvalid++;
        continue;
      }

      if (seenUids.contains(valid.uid) || seenSpans.contains(valid.spanKey)) {
        skippedDuplicates++;
        continue;
      }

      seenUids.add(valid.uid);
      seenSpans.add(valid.spanKey);
      accepted.add(valid);
    }

    accepted.sort((a, b) {
      final byStart = a.start.compareTo(b.start);
      if (byStart != 0) return byStart;
      final byEnd = a.end.compareTo(b.end);
      if (byEnd != 0) return byEnd;
      return a.uid.compareTo(b.uid);
    });

    final stamp = formatUtc(generatedAt);
    final lines = <String>[
      'BEGIN:VCALENDAR',
      'VERSION:2.0',
      'PRODID:$productId',
      'CALSCALE:GREGORIAN',
      'METHOD:PUBLISH',
    ];

    for (final event in accepted) {
      lines
        ..add('BEGIN:VEVENT')
        ..add('UID:${event.uid}@$uidDomain')
        ..add('DTSTAMP:$stamp')
        ..add('DTSTART:${formatUtc(event.start)}')
        ..add('DTEND:${formatUtc(event.end)}')
        ..add('SUMMARY:${escapeText(event.title)}');

      final description = event.description;
      if (description != null) {
        lines.add('DESCRIPTION:${escapeText(description)}');
      }

      final location = event.location;
      if (location != null) {
        lines.add('LOCATION:${escapeText(location)}');
      }

      lines.add('END:VEVENT');
    }

    lines.add('END:VCALENDAR');

    final content = StringBuffer();
    for (final line in lines) {
      content
        ..write(foldLine(line))
        ..write(_lineBreak);
    }

    return IcsExportResult(
      content: content.toString(),
      eventCount: accepted.length,
      skippedInvalid: skippedInvalid,
      skippedDuplicates: skippedDuplicates,
    );
  }

  /// Formats [value] as an iCalendar UTC DATE-TIME, e.g. `20261207T140000Z`.
  /// Fractions of a second are dropped.
  static String formatUtc(DateTime value) {
    final utc = value.toUtc();
    String two(int number) => number.toString().padLeft(2, '0');

    return '${utc.year.toString().padLeft(4, '0')}${two(utc.month)}'
        '${two(utc.day)}T${two(utc.hour)}${two(utc.minute)}${two(utc.second)}Z';
  }

  /// Escapes [value] as an iCalendar TEXT value (RFC 5545 section 3.3.11).
  ///
  /// Backslashes, semicolons and commas are backslash-escaped; every kind of
  /// line break becomes the two characters `\n`. Other control characters and
  /// unpaired surrogates are dropped so user text can never end a content line
  /// early and inject extra properties or events.
  static String escapeText(String value) {
    final runes = value.runes.toList();
    final buffer = StringBuffer();

    for (var i = 0; i < runes.length; i++) {
      final rune = runes[i];

      if (rune == 0x5C) {
        buffer.write(r'\\');
      } else if (rune == 0x3B) {
        buffer.write(r'\;');
      } else if (rune == 0x2C) {
        buffer.write(r'\,');
      } else if (rune == 0x0D) {
        if (i + 1 < runes.length && runes[i + 1] == 0x0A) i++;
        buffer.write(r'\n');
      } else if (rune == 0x0A ||
          rune == 0x85 ||
          rune == 0x2028 ||
          rune == 0x2029) {
        buffer.write(r'\n');
      } else if (rune == 0x09) {
        buffer.write('\t');
      } else if (!_isDroppedRune(rune)) {
        buffer.writeCharCode(rune);
      }
    }

    return buffer.toString();
  }

  /// Folds [line] so no physical line exceeds 75 octets of UTF-8, as RFC 5545
  /// section 3.1 requires. Continuation lines begin with one space, and a
  /// multi-byte character is never split.
  static String foldLine(String line) {
    final buffer = StringBuffer();
    var octets = 0;

    for (final rune in line.runes) {
      final size = _utf8Length(rune);

      if (octets + size > _maxLineOctets) {
        buffer.write('$_lineBreak ');
        octets = 1;
      }

      buffer.writeCharCode(rune);
      octets += size;
    }

    return buffer.toString();
  }

  /// Control characters (other than the line breaks and tab handled by the
  /// caller) and unpaired surrogates have no valid place in TEXT.
  static bool _isDroppedRune(int rune) =>
      rune < 0x20 || rune == 0x7F || (rune >= 0xD800 && rune <= 0xDFFF);

  static int _utf8Length(int rune) {
    if (rune < 0x80) return 1;
    if (rune < 0x800) return 2;
    if (rune < 0x10000) return 3;
    return 4;
  }

  static DateTime _wholeSecondsUtc(DateTime value) {
    final utc = value.toUtc();
    return DateTime.utc(
      utc.year,
      utc.month,
      utc.day,
      utc.hour,
      utc.minute,
      utc.second,
    );
  }

  static bool _yearInRange(DateTime value) =>
      value.year >= minYear && value.year <= maxYear;

  /// Trimmed [value], or null when nothing printable is left (null, blank, or
  /// only control characters). Used for both required and optional text.
  static String? _cleanText(String? value) {
    if (value == null) return null;

    final trimmed = value.trim();
    if (trimmed.isEmpty || escapeText(trimmed).trim().isEmpty) return null;

    return trimmed;
  }

  static _ValidEvent? _validate(CalendarEvent event) {
    final id = _cleanText(event.id);
    final title = _cleanText(event.title);

    if (id == null || title == null) return null;

    final start = _wholeSecondsUtc(event.start);
    final end = _wholeSecondsUtc(event.end);

    if (!_yearInRange(start) || !_yearInRange(end) || !end.isAfter(start)) {
      return null;
    }

    final text = escapeText(title);

    return _ValidEvent(
      uid: escapeText(id),
      title: title,
      start: start,
      end: end,
      // Two events with the same title (ignoring case) and time span are the
      // same event to a person looking at a calendar, even if their ids
      // differ. The title is compared as it will be written.
      spanKey:
          '${text.toLowerCase()}|${start.millisecondsSinceEpoch}|'
          '${end.millisecondsSinceEpoch}',
      description: _cleanText(event.description),
      location: _cleanText(event.location),
    );
  }
}

class _ValidEvent {
  const _ValidEvent({
    required this.uid,
    required this.title,
    required this.start,
    required this.end,
    required this.spanKey,
    this.description,
    this.location,
  });

  /// The escaped id exactly as written before `@focusnflow.invalid`.
  final String uid;
  final String title;
  final DateTime start;
  final DateTime end;
  final String spanKey;
  final String? description;
  final String? location;
}
