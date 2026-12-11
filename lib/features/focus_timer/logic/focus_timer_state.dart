import '../models/focus_session.dart';

/// Timer values derived from the persisted timestamp anchor at one instant.
class FocusTimerState {
  const FocusTimerState({
    required this.phase,
    required this.isRunning,
    required this.remaining,
    required this.phaseStartedAt,
    required this.phaseDuration,
    required this.cycleCount,
  });

  final FocusSessionPhase phase;
  final bool isRunning;
  final Duration? remaining;
  final DateTime? phaseStartedAt;
  final Duration? phaseDuration;
  final int cycleCount;
}

/// Derives the effective timer state from UTC timestamps.
///
/// Refresh frequency has no effect on the result. Long suspensions are
/// calculated by skipping whole repeated focus/break cycles arithmetically.
FocusTimerState calculateFocusTimerState(
  FocusSession session, {
  required DateTime now,
}) {
  if (session.status == FocusSessionStatus.waiting) {
    return FocusTimerState(
      phase: FocusSessionPhase.waiting,
      isRunning: false,
      remaining: null,
      phaseStartedAt: null,
      phaseDuration: null,
      cycleCount: 0,
    );
  }
  if (session.status == FocusSessionStatus.paused) {
    return FocusTimerState(
      phase: session.phase,
      isRunning: false,
      remaining: session.pausedRemainingDuration,
      phaseStartedAt: null,
      phaseDuration: session.pausedRemainingDuration,
      cycleCount: session.cycleCount,
    );
  }
  if (session.status == FocusSessionStatus.completed ||
      session.status == FocusSessionStatus.cancelled) {
    return FocusTimerState(
      phase: session.phase,
      isRunning: false,
      remaining: Duration.zero,
      phaseStartedAt: null,
      phaseDuration: null,
      cycleCount: session.cycleCount,
    );
  }

  final nowUtc = now.toUtc();
  var phase = session.phase;
  var phaseStart = session.phaseStartedAt!;
  var duration = session.phaseDuration!;
  var cycleCount = session.cycleCount;
  var elapsed = nowUtc.difference(phaseStart);
  if (elapsed.isNegative) elapsed = Duration.zero;

  while (elapsed >= duration) {
    elapsed -= duration;
    phaseStart = phaseStart.add(duration);

    if (phase == FocusSessionPhase.focus) {
      phase = FocusSessionPhase.breakTime;
      duration = session.breakDuration;
      continue;
    }

    if (phase == FocusSessionPhase.breakTime) {
      if (!session.repeatCycles) {
        return FocusTimerState(
          phase: FocusSessionPhase.completed,
          isRunning: false,
          remaining: Duration.zero,
          phaseStartedAt: null,
          phaseDuration: null,
          cycleCount: cycleCount,
        );
      }

      phase = FocusSessionPhase.focus;
      duration = session.focusDuration;
      cycleCount++;

      final cycleDuration = session.focusDuration + session.breakDuration;
      if (elapsed >= cycleDuration) {
        final skippedCycles =
            elapsed.inMicroseconds ~/ cycleDuration.inMicroseconds;
        final skippedDuration = Duration(
          microseconds: cycleDuration.inMicroseconds * skippedCycles,
        );
        elapsed -= skippedDuration;
        phaseStart = phaseStart.add(skippedDuration);
        cycleCount += skippedCycles;
      }
      continue;
    }
  }

  return FocusTimerState(
    phase: phase,
    isRunning: true,
    remaining: duration - elapsed,
    phaseStartedAt: phaseStart,
    phaseDuration: duration,
    cycleCount: cycleCount,
  );
}
