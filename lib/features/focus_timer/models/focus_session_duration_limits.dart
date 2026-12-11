/// Shared validation bounds for configurable focus and break blocks.
class FocusSessionDurationLimits {
  const FocusSessionDurationLimits._();

  /// Focus blocks range from one minute to four hours.
  static const minFocus = Duration(minutes: 1);
  static const maxFocus = Duration(hours: 4);

  /// Breaks range from one minute to one hour.
  static const minBreak = Duration(minutes: 1);
  static const maxBreak = Duration(hours: 1);
}
