import 'focus_session_duration_limits.dart';

/// Validated user choices for a new session. Durations are intentionally
/// configurable rather than restricted to preset values.
class FocusSessionDraft {
  FocusSessionDraft({
    required String groupId,
    required String creatorUid,
    required String name,
    required this.focusDuration,
    required this.breakDuration,
    required this.repeatCycles,
  }) : groupId = _requiredText(groupId, 'groupId'),
       creatorUid = _requiredText(creatorUid, 'creatorUid'),
       name = _requiredText(name, 'name') {
    _validateRange(
      focusDuration,
      minFocusDuration,
      maxFocusDuration,
      'focusDuration',
    );
    _validateRange(
      breakDuration,
      minBreakDuration,
      maxBreakDuration,
      'breakDuration',
    );
  }

  static const minFocusDuration = FocusSessionDurationLimits.minFocus;
  static const maxFocusDuration = FocusSessionDurationLimits.maxFocus;

  static const minBreakDuration = FocusSessionDurationLimits.minBreak;
  static const maxBreakDuration = FocusSessionDurationLimits.maxBreak;

  final String groupId;
  final String creatorUid;
  final String name;
  final Duration focusDuration;
  final Duration breakDuration;
  final bool repeatCycles;

  static void _validateRange(
    Duration value,
    Duration minimum,
    Duration maximum,
    String name,
  ) {
    if (value < minimum || value > maximum) {
      throw ArgumentError.value(
        value,
        name,
        'Must be from ${minimum.inMinutes} to ${maximum.inMinutes} minutes.',
      );
    }
  }

  static String _requiredText(String value, String name) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, name, 'Must not be empty.');
    }
    return value.trim();
  }
}
