import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/focus_timer/models/focus_session.dart';

void main() {
  final now = DateTime.utc(2026, 12, 11, 15);

  test('trims identities and normalizes timestamps to UTC', () {
    final local = now.toLocal();
    final session = FocusSession(
      id: ' session-1 ',
      groupId: ' group-1 ',
      creatorUid: ' creator-1 ',
      name: ' Quiet work ',
      status: FocusSessionStatus.waiting,
      phase: FocusSessionPhase.waiting,
      focusDuration: const Duration(minutes: 30),
      breakDuration: const Duration(minutes: 5),
      repeatCycles: true,
      createdAt: local,
      updatedAt: local,
    );
    expect(session.id, 'session-1');
    expect(session.name, 'Quiet work');
    expect(session.createdAt.isUtc, isTrue);
    expect(session.createdAt, now);
    expect(session.updatedAt, now);
  });

  test(
    'normalizes current phase anchor to UTC without changing its instant',
    () {
      final localStart = now.add(const Duration(minutes: 4)).toLocal();
      final running = FocusSession(
        id: 'session-1',
        groupId: 'group-1',
        creatorUid: 'creator-1',
        name: 'Focus',
        status: FocusSessionStatus.running,
        phase: FocusSessionPhase.focus,
        focusDuration: const Duration(minutes: 25),
        breakDuration: const Duration(minutes: 5),
        repeatCycles: false,
        phaseStartedAt: localStart,
        phaseDuration: const Duration(minutes: 25),
        createdAt: now,
        updatedAt: localStart,
        cycleCount: 1,
      );
      expect(running.phaseStartedAt!.isUtc, isTrue);
      expect(running.phaseStartedAt, localStart.toUtc());
    },
  );

  test('rejects blank identifiers and invalid durations', () {
    expect(() => _waiting(id: ' '), throwsArgumentError);
    expect(() => _waiting(groupId: ''), throwsArgumentError);
    expect(() => _waiting(creatorUid: ' '), throwsArgumentError);
    expect(() => _waiting(name: '  '), throwsArgumentError);
    expect(() => _waiting(focusDuration: Duration.zero), throwsArgumentError);
    expect(
      () => _waiting(breakDuration: const Duration(seconds: -1)),
      throwsArgumentError,
    );
    expect(
      () => _waiting(focusDuration: const Duration(hours: 4, seconds: 1)),
      throwsArgumentError,
    );
  });

  test('rejects inconsistent lifecycle and timer fields', () {
    expect(
      () => FocusSession(
        id: 's',
        groupId: 'g',
        creatorUid: 'u',
        name: 'Name',
        status: FocusSessionStatus.running,
        phase: FocusSessionPhase.focus,
        focusDuration: const Duration(minutes: 25),
        breakDuration: const Duration(minutes: 5),
        repeatCycles: false,
        createdAt: now,
        updatedAt: now,
        cycleCount: 1,
      ),
      throwsArgumentError,
    );
    expect(() => _waiting(version: -1), throwsArgumentError);
    expect(() => _waiting(cycleCount: -1), throwsArgumentError);
    final referenceTime = DateTime.utc(2026, 12, 11, 15);
    expect(
      () => FocusSession(
        id: 's',
        groupId: 'g',
        creatorUid: 'u',
        name: 'Name',
        status: FocusSessionStatus.running,
        phase: FocusSessionPhase.focus,
        focusDuration: const Duration(minutes: 25),
        breakDuration: const Duration(minutes: 5),
        repeatCycles: false,
        phaseStartedAt: referenceTime,
        phaseDuration: const Duration(hours: 1),
        createdAt: referenceTime,
        updatedAt: referenceTime,
        cycleCount: 1,
      ),
      throwsArgumentError,
    );
    expect(
      () => FocusSession(
        id: 's',
        groupId: 'g',
        creatorUid: 'u',
        name: 'Name',
        status: FocusSessionStatus.running,
        phase: FocusSessionPhase.focus,
        focusDuration: const Duration(minutes: 25),
        breakDuration: const Duration(minutes: 5),
        repeatCycles: false,
        phaseStartedAt: referenceTime.add(const Duration(minutes: 1)),
        phaseDuration: const Duration(minutes: 25),
        createdAt: referenceTime,
        updatedAt: referenceTime,
        cycleCount: 1,
      ),
      throwsArgumentError,
    );
  });

  test('terminal and waiting derived flags are correct', () {
    expect(_waiting().isTerminal, isFalse);
    final completed = FocusSession(
      id: 's',
      groupId: 'g',
      creatorUid: 'u',
      name: 'Name',
      status: FocusSessionStatus.completed,
      phase: FocusSessionPhase.completed,
      focusDuration: const Duration(minutes: 25),
      breakDuration: const Duration(minutes: 5),
      repeatCycles: false,
      createdAt: now,
      updatedAt: now,
      cycleCount: 1,
    );
    expect(completed.isTerminal, isTrue);
  });
}

FocusSession _waiting({
  String id = 'session-1',
  String groupId = 'group-1',
  String creatorUid = 'creator-1',
  String name = 'Focus session',
  Duration focusDuration = const Duration(minutes: 25),
  Duration breakDuration = const Duration(minutes: 5),
  int cycleCount = 0,
  int version = 0,
}) => FocusSession(
  id: id,
  groupId: groupId,
  creatorUid: creatorUid,
  name: name,
  status: FocusSessionStatus.waiting,
  phase: FocusSessionPhase.waiting,
  focusDuration: focusDuration,
  breakDuration: breakDuration,
  repeatCycles: false,
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  cycleCount: cycleCount,
  version: version,
);
