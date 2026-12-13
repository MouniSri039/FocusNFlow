import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

enum CalendarSaveOutcome {
  /// The file was written, or the browser was told to download it.
  saved,

  /// The user dismissed the save dialog; nothing was written.
  cancelled,
}

/// Puts a finished calendar file where the user can reach it.
abstract interface class CalendarFileSaver {
  Future<CalendarSaveOutcome> save({
    required String fileName,
    required Uint8List bytes,
  });
}

typedef CalendarSaveFileCall = Future<String?> Function({
  required String fileName,
  required Uint8List bytes,
});

/// Saves through the `file_picker` package the app already depends on:
/// the system "create document" dialog on Android, a browser download on web.
class FilePickerCalendarFileSaver implements CalendarFileSaver {
  /// [saveFile] and [isWeb] exist so tests can exercise the result handling
  /// without a platform dialog.
  FilePickerCalendarFileSaver({CalendarSaveFileCall? saveFile, bool? isWeb})
    : _saveFile = saveFile ?? _saveWithFilePicker,
      _isWeb = isWeb ?? kIsWeb;

  final CalendarSaveFileCall _saveFile;
  final bool _isWeb;

  @override
  Future<CalendarSaveOutcome> save({
    required String fileName,
    required Uint8List bytes,
  }) async {
    final path = await _saveFile(fileName: fileName, bytes: bytes);

    // On web file_picker starts a browser download and always returns null, so
    // null only means "cancelled" on the other platforms.
    if (_isWeb || path != null) return CalendarSaveOutcome.saved;

    return CalendarSaveOutcome.cancelled;
  }

  static Future<String?> _saveWithFilePicker({
    required String fileName,
    required Uint8List bytes,
  }) {
    return FilePicker.platform.saveFile(
      dialogTitle: 'Save study calendar',
      fileName: fileName,
      type: FileType.custom,
      allowedExtensions: const ['ics'],
      bytes: bytes,
    );
  }
}
