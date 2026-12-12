import 'focus_session_duration_limits.dart';

/// Lifecycle state for one shared focus session.
enum FocusSessionStatus { waiting, running, paused, completed, cancelled }

/// The timer phase currently displayed to participants.
enum FocusSessionPhase { waiting, focus, breakTime, completed, cancelled }

/// Immutable timer state shared by every member of a study group.
class FocusSession {
  FocusSession({
    required String id,
    required String groupId,
    required String creatorUid,
    required String name,
    required this.status,
    required this.phase,
    required this.focusDuration,
    required this.breakDuration,
    required this.repeatCycles,
    required DateTime createdAt,
    required DateTime updatedAt,
    DateTime? phaseStartedAt,
    this.phaseDuration,
    this.pausedRemainingDuration,
    this.cycleCount = 0,
    this.version = 0,
  }) : id = _requiredText(id, 'id'),
       groupId = _requiredText(groupId, 'groupId'),
       creatorUid = _requiredText(creatorUid, 'creatorUid'),
       name = _requiredText(name, 'name'),
       createdAt = createdAt.toUtc(),
       updatedAt = updatedAt.toUtc(),
       phaseStartedAt = phaseStartedAt?.toUtc() {
    _validateDuration(
      focusDuration,
      FocusSessionDurationLimits.minFocus,
      FocusSessionDurationLimits.maxFocus,
      'focusDuration',
    );
    _validateDuration(
      breakDuration,
      FocusSessionDurationLimits.minBreak,
      FocusSessionDurationLimits.maxBreak,
      'breakDuration',
    );
    if (cycleCount < 0) {
      throw ArgumentError.value(
        cycleCount,
        'cycleCount',
        'Must not be negative.',
      );
    }
    if (version < 0) {
      throw ArgumentError.value(version, 'version', 'Must not be negative.');
    }
    if (this.updatedAt.isBefore(this.createdAt)) {
      throw ArgumentError.value(
        updatedAt,
        'updatedAt',
        'Must not precede creation.',
      );
    }
    _validateState();
  }

  final String id;
  final String groupId;
  final String creatorUid;
  final String name;
  final FocusSessionStatus status;
  final FocusSessionPhase phase;
  final Duration focusDuration;
  final Duration breakDuration;
  final bool repeatCycles;
  final DateTime? phaseStartedAt;

  /// Duration of the current timer segment. On resume, this is the saved
  /// remaining duration for that segment.
  final Duration? phaseDuration;
  final Duration? pausedRemainingDuration;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int cycleCount;
  final int version;

  bool get isTerminal =>
      status == FocusSessionStatus.completed ||
      status == FocusSessionStatus.cancelled;

  void _validateState() {
    final valid = switch (status) {
      FocusSessionStatus.waiting =>
        phase == FocusSessionPhase.waiting &&
            phaseStartedAt == null &&
            phaseDuration == null &&
            pausedRemainingDuration == null &&
            cycleCount == 0,
      FocusSessionStatus.running =>
        (phase == FocusSessionPhase.focus ||
                phase == FocusSessionPhase.breakTime) &&
            phaseStartedAt != null &&
            _phaseTimestampIsValid &&
            _isPositive(phaseDuration) &&
            phaseDuration!.compareTo(_configuredPhaseDuration) <= 0 &&
            pausedRemainingDuration == null &&
            cycleCount > 0,
      FocusSessionStatus.paused =>
        (phase == FocusSessionPhase.focus ||
                phase == FocusSessionPhase.breakTime) &&
            phaseStartedAt != null &&
            _phaseTimestampIsValid &&
            _isPositive(phaseDuration) &&
            phaseDuration!.compareTo(_configuredPhaseDuration) <= 0 &&
            _isPositive(pausedRemainingDuration) &&
            pausedRemainingDuration!.compareTo(phaseDuration!) <= 0 &&
            cycleCount > 0,
      FocusSessionStatus.completed =>
        phase == FocusSessionPhase.completed &&
            phaseStartedAt == null &&
            phaseDuration == null &&
            pausedRemainingDuration == null &&
            cycleCount > 0,
      FocusSessionStatus.cancelled =>
        phase == FocusSessionPhase.cancelled &&
            phaseStartedAt == null &&
            phaseDuration == null &&
            pausedRemainingDuration == null,
    };
    if (!valid) {
      throw ArgumentError(
        'The status, phase, and timing fields are inconsistent.',
      );
    }
  }

  bool get _phaseTimestampIsValid =>
      !phaseStartedAt!.isBefore(createdAt) &&
      !phaseStartedAt!.isAfter(updatedAt);

  Duration get _configuredPhaseDuration =>
      phase == FocusSessionPhase.focus ? focusDuration : breakDuration;

  static bool _isPositive(Duration? value) =>
      value != null && value > Duration.zero;

  static void _validateDuration(
    Duration value,
    Duration minimum,
    Duration maximum,
    String name,
  ) {
    if (value < minimum || value > maximum) {
      throw ArgumentError.value(value, name, 'Is outside the supported range.');
    }
  }

  static String _requiredText(String value, String name) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, name, 'Must not be empty.');
    }
    return value.trim();
  }
}
