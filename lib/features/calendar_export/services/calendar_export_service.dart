import '../logic/ics_calendar_builder.dart';
import '../models/calendar_event.dart';
import 'calendar_file_saver.dart';

enum CalendarExportStatus {
  /// The file was saved or the download was started.
  saved,

  /// The user dismissed the save dialog.
  cancelled,

  /// No valid events remained, so no file was created.
  nothingToExport,
}

class CalendarExportOutcome {
  const CalendarExportOutcome({
    required this.status,
    required this.exportedCount,
    required this.skippedCount,
    this.fileName,
  });

  final CalendarExportStatus status;
  final int exportedCount;

  /// Events left out as invalid or duplicate.
  final int skippedCount;
  final String? fileName;
}

/// Builds an `.ics` file from [CalendarEvent]s and hands it to a
/// [CalendarFileSaver].
///
/// Failures from the saver are not swallowed; callers decide how to report
/// them.
class CalendarExportService {
  CalendarExportService({CalendarFileSaver? saver, DateTime Function()? clock})
    : _saver = saver ?? FilePickerCalendarFileSaver(),
      _clock = clock ?? DateTime.now;

  final CalendarFileSaver _saver;
  final IcsCalendarBuilder _builder = const IcsCalendarBuilder();
  final DateTime Function() _clock;

  Future<CalendarExportOutcome> export(Iterable<CalendarEvent> events) async {
    final now = _clock();
    final result = _builder.build(events, generatedAt: now);

    if (result.isEmpty) {
      return CalendarExportOutcome(
        status: CalendarExportStatus.nothingToExport,
        exportedCount: 0,
        skippedCount: result.skippedCount,
      );
    }

    final fileName = fileNameFor(now);
    final outcome = await _saver.save(fileName: fileName, bytes: result.bytes);

    return CalendarExportOutcome(
      status: outcome == CalendarSaveOutcome.saved
          ? CalendarExportStatus.saved
          : CalendarExportStatus.cancelled,
      exportedCount: result.eventCount,
      skippedCount: result.skippedCount,
      fileName: fileName,
    );
  }

  /// `focusnflow-study-plan-YYYYMMDD.ics`, using the local date. The name
  /// carries no account or personal information.
  static String fileNameFor(DateTime date) {
    final local = date.toLocal();
    String two(int number) => number.toString().padLeft(2, '0');

    return 'focusnflow-study-plan-'
        '${local.year.toString().padLeft(4, '0')}${two(local.month)}'
        '${two(local.day)}.ics';
  }
}
