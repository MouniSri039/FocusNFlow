import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../logic/focus_timer_state.dart';
import '../models/focus_session.dart';

/// Displays the timer state derived from a shared session's timestamp anchors.
class FocusTimerDisplay extends StatelessWidget {
  const FocusTimerDisplay({
    super.key,
    required this.timerState,
    required this.sessionStatus,
  });

  final FocusTimerState timerState;
  final FocusSessionStatus sessionStatus;

  @override
  Widget build(BuildContext context) {
    return Card(
      key: const ValueKey('focus-session-timer-display'),
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: Color(0xFFE5EAF0)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 26, 20, 22),
        child: Column(
          children: [
            Text(
              _phaseLabel(timerState.phase),
              key: const ValueKey('focus-session-phase'),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: const Color(0xFF1D4E78),
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              formatFocusTimerRemaining(timerState.remaining),
              key: const ValueKey('focus-session-countdown'),
              style: Theme.of(context).textTheme.displayMedium?.copyWith(
                color: AppTheme.ink,
                fontFeatures: const [FontFeature.tabularFigures()],
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _statusLabel(timerState, sessionStatus),
              key: const ValueKey('focus-session-status'),
              style: const TextStyle(color: Color(0xFF626274)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Formats a non-negative timer duration as minutes and seconds.
String formatFocusTimerRemaining(Duration? remaining) {
  if (remaining == null) return '--:--';
  final seconds = (remaining.inMilliseconds / 1000).ceil().clamp(0, 1 << 31);
  final minutes = seconds ~/ 60;
  final remainder = seconds % 60;
  return '${minutes.toString().padLeft(2, '0')}:${remainder.toString().padLeft(2, '0')}';
}

String _phaseLabel(FocusSessionPhase phase) => switch (phase) {
  FocusSessionPhase.waiting => 'Ready to focus',
  FocusSessionPhase.focus => 'Focus',
  FocusSessionPhase.breakTime => 'Break',
  FocusSessionPhase.completed => 'Completed',
  FocusSessionPhase.cancelled => 'Ended',
};

String _statusLabel(FocusTimerState timer, FocusSessionStatus sessionStatus) {
  if (sessionStatus == FocusSessionStatus.cancelled ||
      timer.phase == FocusSessionPhase.cancelled) {
    return 'Ended by the creator';
  }
  if (sessionStatus == FocusSessionStatus.completed ||
      timer.phase == FocusSessionPhase.completed) {
    return 'Session complete';
  }
  if (sessionStatus == FocusSessionStatus.paused) return 'Paused';
  if (sessionStatus == FocusSessionStatus.waiting) {
    return 'Waiting for the creator to start';
  }
  return 'Running';
}
