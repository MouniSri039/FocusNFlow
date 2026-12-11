import '../models/focus_session.dart';
import '../models/focus_session_draft.dart';
import 'focus_timer_state.dart';

FocusSession createWaitingFocusSession({
  required String id,
  required FocusSessionDraft draft,
  required DateTime now,
}) => FocusSession(
  id: id,
  groupId: draft.groupId,
  creatorUid: draft.creatorUid,
  name: draft.name,
  status: FocusSessionStatus.waiting,
  phase: FocusSessionPhase.waiting,
  focusDuration: draft.focusDuration,
  breakDuration: draft.breakDuration,
  repeatCycles: draft.repeatCycles,
  createdAt: now,
  updatedAt: now,
);

FocusSession startFocusSession(FocusSession session, {required DateTime now}) {
  if (session.status != FocusSessionStatus.waiting) {
    throw StateError('Only a waiting focus session can be started.');
  }
  return _copy(
    session,
    now: now,
    status: FocusSessionStatus.running,
    phase: FocusSessionPhase.focus,
    phaseStartedAt: now,
    phaseDuration: session.focusDuration,
    pausedRemainingDuration: null,
    cycleCount: 1,
  );
}

FocusSession pauseFocusSession(FocusSession session, {required DateTime now}) {
  if (session.status != FocusSessionStatus.running) {
    throw StateError('Only a running focus session can be paused.');
  }
  final current = advanceFocusSession(session, now: now);
  if (current.status != FocusSessionStatus.running) {
    throw StateError('A completed focus session cannot be paused.');
  }
  final timer = calculateFocusTimerState(current, now: now);
  return _copy(
    current,
    now: now,
    status: FocusSessionStatus.paused,
    phase: timer.phase,
    phaseStartedAt: timer.phaseStartedAt,
    phaseDuration: timer.phaseDuration,
    pausedRemainingDuration: timer.remaining,
    cycleCount: timer.cycleCount,
  );
}

FocusSession resumeFocusSession(FocusSession session, {required DateTime now}) {
  if (session.status != FocusSessionStatus.paused) {
    throw StateError('Only a paused focus session can be resumed.');
  }
  return _copy(
    session,
    now: now,
    status: FocusSessionStatus.running,
    phaseStartedAt: now,
    phaseDuration: session.pausedRemainingDuration,
    pausedRemainingDuration: null,
  );
}

FocusSession endFocusSession(FocusSession session, {required DateTime now}) {
  if (session.isTerminal) {
    throw StateError('A completed or cancelled session cannot be ended again.');
  }
  return _copy(
    session,
    now: now,
    status: FocusSessionStatus.cancelled,
    phase: FocusSessionPhase.cancelled,
    phaseStartedAt: null,
    phaseDuration: null,
    pausedRemainingDuration: null,
  );
}

/// Persists elapsed phase transitions while preserving their original clock
/// anchors. Calling this after a delayed resume never shifts later phases.
FocusSession advanceFocusSession(
  FocusSession session, {
  required DateTime now,
}) {
  if (session.status != FocusSessionStatus.running) return session;
  final timer = calculateFocusTimerState(session, now: now);
  if (timer.phase == session.phase &&
      timer.phaseStartedAt == session.phaseStartedAt &&
      timer.cycleCount == session.cycleCount) {
    return session;
  }
  if (timer.phase == FocusSessionPhase.completed) {
    return _copy(
      session,
      now: now,
      status: FocusSessionStatus.completed,
      phase: FocusSessionPhase.completed,
      phaseStartedAt: null,
      phaseDuration: null,
      pausedRemainingDuration: null,
      cycleCount: timer.cycleCount,
    );
  }
  return _copy(
    session,
    now: now,
    phase: timer.phase,
    phaseStartedAt: timer.phaseStartedAt,
    phaseDuration: timer.phaseDuration,
    pausedRemainingDuration: null,
    cycleCount: timer.cycleCount,
  );
}

FocusSession _copy(
  FocusSession session, {
  required DateTime now,
  FocusSessionStatus? status,
  FocusSessionPhase? phase,
  DateTime? phaseStartedAt,
  Duration? phaseDuration,
  Duration? pausedRemainingDuration,
  int? cycleCount,
}) => FocusSession(
  id: session.id,
  groupId: session.groupId,
  creatorUid: session.creatorUid,
  name: session.name,
  status: status ?? session.status,
  phase: phase ?? session.phase,
  focusDuration: session.focusDuration,
  breakDuration: session.breakDuration,
  repeatCycles: session.repeatCycles,
  phaseStartedAt: phaseStartedAt,
  phaseDuration: phaseDuration,
  pausedRemainingDuration: pausedRemainingDuration,
  createdAt: session.createdAt,
  updatedAt: now,
  cycleCount: cycleCount ?? session.cycleCount,
  version: session.version + 1,
);
