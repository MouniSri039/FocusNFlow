import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/focus_timer/logic/focus_session_transitions.dart';
import 'package:focus_n_flow/features/focus_timer/logic/focus_timer_state.dart';
import 'package:focus_n_flow/features/focus_timer/models/focus_session.dart';
import 'package:focus_n_flow/features/focus_timer/models/focus_session_draft.dart';

void main() {
  final start = DateTime.utc(2026, 12, 11, 15);

  test('waiting state has no countdown until creator starts it', () {
    final waiting = _waiting(start);
    final state = calculateFocusTimerState(
      waiting,
      now: start.add(const Duration(days: 1)),
    );
    expect(state.phase, FocusSessionPhase.waiting);
    expect(state.remaining, isNull);
    expect(state.isRunning, isFalse);
  });

  test('countdown is timestamp based and independent of refresh frequency', () {
    final running = _running(start);
    final first = calculateFocusTimerState(
      running,
      now: start.add(const Duration(minutes: 7)),
    );
    final laterRefresh = calculateFocusTimerState(
      running,
      now: start.add(const Duration(minutes: 7, seconds: 20)),
    );
    expect(first.remaining, const Duration(minutes: 18));
    expect(laterRefresh.remaining, const Duration(minutes: 17, seconds: 40));
    expect(
      calculateFocusTimerState(running, now: start).remaining,
      const Duration(minutes: 25),
    );
  });

  test('pause freezes remaining time and resume starts a fresh anchor', () {
    final running = _running(start);
    final paused = pauseFocusSession(
      running,
      now: start.add(const Duration(minutes: 7)),
    );
    expect(paused.status, FocusSessionStatus.paused);
    expect(paused.pausedRemainingDuration, const Duration(minutes: 18));
    expect(
      calculateFocusTimerState(
        paused,
        now: start.add(const Duration(days: 1)),
      ).remaining,
      const Duration(minutes: 18),
    );

    final resumedAt = start.add(const Duration(hours: 3));
    final resumed = resumeFocusSession(paused, now: resumedAt);
    expect(resumed.phaseStartedAt, resumedAt);
    expect(resumed.phaseDuration, const Duration(minutes: 18));
    expect(
      calculateFocusTimerState(
        resumed,
        now: resumedAt.add(const Duration(minutes: 2)),
      ).remaining,
      const Duration(minutes: 16),
    );
  });

  test('focus transitions to break at the exact anchored boundary', () {
    final running = _running(start);
    final state = calculateFocusTimerState(
      running,
      now: start.add(const Duration(minutes: 25)),
    );
    expect(state.phase, FocusSessionPhase.breakTime);
    expect(state.phaseStartedAt, start.add(const Duration(minutes: 25)));
    expect(state.remaining, const Duration(minutes: 5));
    final advanced = advanceFocusSession(
      running,
      now: start.add(const Duration(minutes: 27)),
    );
    expect(advanced.phase, FocusSessionPhase.breakTime);
    expect(advanced.phaseStartedAt, start.add(const Duration(minutes: 25)));
  });

  test('repeating break automatically advances to next focus cycle', () {
    final running = _running(start, repeat: true);
    final state = calculateFocusTimerState(
      running,
      now: start.add(const Duration(minutes: 31)),
    );
    expect(state.phase, FocusSessionPhase.focus);
    expect(state.cycleCount, 2);
    expect(state.phaseStartedAt, start.add(const Duration(minutes: 30)));
    expect(state.remaining, const Duration(minutes: 24));
  });

  test('non-repeating session completes after its break', () {
    final running = _running(start);
    final state = calculateFocusTimerState(
      running,
      now: start.add(const Duration(minutes: 30)),
    );
    expect(state.phase, FocusSessionPhase.completed);
    expect(state.remaining, Duration.zero);
    final completed = advanceFocusSession(
      running,
      now: start.add(const Duration(minutes: 31)),
    );
    expect(completed.status, FocusSessionStatus.completed);
    expect(completed.isTerminal, isTrue);
  });

  test(
    'delayed resume skips elapsed cycles without shifting their schedule',
    () {
      final running = _running(start, repeat: true);
      final delayed = start.add(const Duration(days: 10, minutes: 3));
      final state = calculateFocusTimerState(running, now: delayed);
      final expectedElapsed = delayed.difference(start);
      const cycleDuration = Duration(minutes: 30);
      final completedCycles =
          expectedElapsed.inMicroseconds ~/ cycleDuration.inMicroseconds;
      final intoCycle = expectedElapsed - cycleDuration * completedCycles;
      expect(state.cycleCount, completedCycles + 1);
      expect(state.phase, FocusSessionPhase.focus);
      expect(state.remaining, const Duration(minutes: 25) - intoCycle);
      expect(state.phaseStartedAt, start.add(cycleDuration * completedCycles));
    },
  );

  test('creator may end from waiting, paused, or running but not terminal', () {
    final cancelled = endFocusSession(_waiting(start), now: start);
    expect(cancelled.status, FocusSessionStatus.cancelled);
    expect(cancelled.phase, FocusSessionPhase.cancelled);
    expect(() => endFocusSession(cancelled, now: start), throwsStateError);
  });
}

FocusSession _waiting(DateTime now, {bool repeat = false}) =>
    createWaitingFocusSession(
      id: 'session-1',
      draft: FocusSessionDraft(
        groupId: 'group-1',
        creatorUid: 'creator-1',
        name: 'Focus',
        focusDuration: const Duration(minutes: 25),
        breakDuration: const Duration(minutes: 5),
        repeatCycles: repeat,
      ),
      now: now,
    );

FocusSession _running(DateTime now, {bool repeat = false}) =>
    startFocusSession(_waiting(now, repeat: repeat), now: now);
