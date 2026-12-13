import 'package:flutter/material.dart';

import '../models/calendar_event.dart';
import '../services/calendar_export_service.dart';

/// "Export to Calendar" action for a list of scheduled study events.
///
/// It states what will be exported, disables itself while the file is being
/// prepared so one tap cannot export twice, and reports the result in a
/// snack bar.
class CalendarExportCard extends StatefulWidget {
  const CalendarExportCard({super.key, required this.events, this.service});

  final List<CalendarEvent> events;

  /// Overridable so tests can use a fake file saver.
  final CalendarExportService? service;

  @override
  State<CalendarExportCard> createState() => _CalendarExportCardState();
}

class _CalendarExportCardState extends State<CalendarExportCard> {
  late final CalendarExportService _service =
      widget.service ?? CalendarExportService();

  bool _exporting = false;

  static String _blocks(int count) =>
      count == 1 ? '1 study block' : '$count study blocks';

  void _message(String text) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _export() async {
    if (_exporting) return;

    setState(() => _exporting = true);

    try {
      final outcome = await _service.export(widget.events);

      switch (outcome.status) {
        case CalendarExportStatus.saved:
          final skipped = outcome.skippedCount == 0
              ? ''
              : ' ${outcome.skippedCount} duplicate or invalid '
                    'item(s) were left out.';
          _message(
            'Exported ${_blocks(outcome.exportedCount)} to '
            '${outcome.fileName}. Open the file in your calendar app '
            'to import it.$skipped',
          );
        case CalendarExportStatus.cancelled:
          _message('Export cancelled. No file was saved.');
        case CalendarExportStatus.nothingToExport:
          _message('There are no valid study blocks to export.');
      }
    } catch (_) {
      _message('Unable to export the calendar file. Please try again.');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.events.length;
    final hasEvents = count > 0;

    return Card(
      key: const ValueKey('calendar-export-card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Export to calendar',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              hasEvents
                  ? 'Exports ${_blocks(count)} from this plan as an .ics '
                        'file you can import into Google Calendar, Apple '
                        'Calendar or Outlook. Unscheduled tasks, deadlines '
                        'and fixed commitments are not included.'
                  : 'No scheduled study blocks to export yet.',
              key: const ValueKey('calendar-export-description'),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              key: const ValueKey('calendar-export-button'),
              onPressed: hasEvents && !_exporting ? _export : null,
              icon: _exporting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.event_available_outlined),
              label: Text(
                _exporting ? 'Preparing file...' : 'Export to Calendar',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
