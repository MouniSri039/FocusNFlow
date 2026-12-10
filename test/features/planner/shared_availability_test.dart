import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/planner/logic/shared_availability.dart';

void main() {
  AvailabilityWindow window(int start, int end) {
    return AvailabilityWindow(
      DateTime.utc(2026, 12, 7, start),
      DateTime.utc(2026, 12, 7, end),
    );
  }

  test('S4: group members have no shared availability', () {
    final result = SharedAvailability.find(
      members: {
        'memberA': [window(9, 11)],
        'memberB': [window(12, 14)],
      },
      durationMinutes: 60,
    );

    expect(result.feasible, isFalse);
    expect(result.status, 'no_shared_window');
    expect(result.windows, isEmpty);
  });

  test('Shared availability across three members', () {
    final result = SharedAvailability.find(
      members: {
        'memberA': [window(9, 13)],
        'memberB': [window(10, 14)],
        'memberC': [window(11, 15)],
      },
      durationMinutes: 60,
    );

    expect(result.feasible, isTrue);
    expect(result.windows.single.start.hour, 11);
    expect(result.windows.single.end.hour, 13);
    expect(result.windows.single.minutes, 120);
  });

  test('Missing member availability is never assumed', () {
    final result = SharedAvailability.find(
      members: {
        'memberA': [window(9, 13)],
        'memberB': null,
      },
      durationMinutes: 60,
    );

    expect(result.feasible, isFalse);
    expect(result.status, 'missing_availability');
    expect(result.missingMembers, ['memberB']);
  });

  test('Shared window must satisfy requested duration', () {
    final result = SharedAvailability.find(
      members: {
        'memberA': [window(9, 11)],
        'memberB': [window(10, 12)],
      },
      durationMinutes: 90,
    );

    expect(result.feasible, isFalse);
  });

  test('Multiple valid alternatives are returned chronologically', () {
    final result = SharedAvailability.find(
      members: {
        'memberA': [window(9, 11), window(14, 17)],
        'memberB': [window(10, 12), window(15, 18)],
      },
      durationMinutes: 60,
    );

    expect(result.feasible, isTrue);
    expect(result.windows.length, 2);
    expect(result.windows.first.start.hour, 10);
    expect(result.windows.last.start.hour, 15);
  });

  test('Adjacent windows are combined', () {
    final result = SharedAvailability.find(
      members: {
        'memberA': [window(9, 10), window(10, 11)],
        'memberB': [window(9, 12)],
      },
      durationMinutes: 120,
    );

    expect(result.feasible, isTrue);
    expect(result.windows.single.minutes, 120);
  });

  test('Explicitly unavailable member prevents scheduling', () {
    final result = SharedAvailability.find(
      members: {
        'memberA': [window(9, 13)],
        'memberB': [],
      },
      durationMinutes: 60,
    );

    expect(result.status, 'no_shared_window');
  });

  test('Invalid meeting duration is rejected', () {
    expect(
      () => SharedAvailability.find(
        members: {
          'memberA': [window(9, 11)],
        },
        durationMinutes: 0,
      ),
      throwsArgumentError,
    );
  });
}
