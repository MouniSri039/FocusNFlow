import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/focus_timer/logic/focus_timer_state.dart';
import 'package:focus_n_flow/features/focus_timer/models/focus_session.dart';
import 'package:focus_n_flow/features/focus_timer/widgets/focus_timer_display.dart';

void main() {
  group('formatFocusTimerRemaining', () {
    test('formats minutes, seconds, zero and negative durations', () {
      expect(formatFocusTimerRemaining(const Duration(minutes: 25)), '25:00');
      expect(formatFocusTimerRemaining(const Duration(seconds: 61)), '01:01');
      expect(
        formatFocusTimerRemaining(const Duration(milliseconds: 1)),
        '00:01',
      );
      expect(formatFocusTimerRemaining(Duration.zero), '00:00');
      expect(formatFocusTimerRemaining(const Duration(seconds: -3)), '00:00');
      expect(formatFocusTimerRemaining(null), '--:--');
    });
  });

  testWidgets('shows waiting, focus, break, paused and completed states', (
    tester,
  ) async {
    await _pump(
      tester,
      _timerState(FocusSessionPhase.waiting, null),
      FocusSessionStatus.waiting,
    );
    expect(find.text('Ready to focus'), findsOneWidget);
    expect(find.text('--:--'), findsOneWidget);
    expect(find.text('Waiting for the creator to start'), findsOneWidget);

    await _pump(
      tester,
      _timerState(
        FocusSessionPhase.focus,
        const Duration(minutes: 12, seconds: 34),
        isRunning: true,
      ),
      FocusSessionStatus.running,
    );
    expect(find.text('Focus'), findsOneWidget);
    expect(find.text('12:34'), findsOneWidget);
    expect(find.text('Running'), findsOneWidget);

    await _pump(
      tester,
      _timerState(
        FocusSessionPhase.breakTime,
        const Duration(seconds: 45),
        isRunning: true,
      ),
      FocusSessionStatus.running,
    );
    expect(find.text('Break'), findsOneWidget);
    expect(find.text('00:45'), findsOneWidget);

    await _pump(
      tester,
      _timerState(FocusSessionPhase.focus, const Duration(seconds: 9)),
      FocusSessionStatus.paused,
    );
    expect(find.text('Focus'), findsOneWidget);
    expect(find.text('Paused'), findsOneWidget);
    expect(find.text('00:09'), findsOneWidget);

    await _pump(
      tester,
      _timerState(FocusSessionPhase.completed, Duration.zero),
      FocusSessionStatus.completed,
    );
    expect(find.text('Completed'), findsOneWidget);
    expect(find.text('Session complete'), findsOneWidget);
    expect(find.text('00:00'), findsOneWidget);
  });
}

Future<void> _pump(
  WidgetTester tester,
  FocusTimerState timerState,
  FocusSessionStatus status,
) => tester.pumpWidget(
  MaterialApp(
    home: Scaffold(
      body: FocusTimerDisplay(timerState: timerState, sessionStatus: status),
    ),
  ),
);

FocusTimerState _timerState(
  FocusSessionPhase phase,
  Duration? remaining, {
  bool isRunning = false,
}) => FocusTimerState(
  phase: phase,
  isRunning: isRunning,
  remaining: remaining,
  phaseStartedAt: null,
  phaseDuration: remaining,
  cycleCount: 1,
);
