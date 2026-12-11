import 'package:flutter_test/flutter_test.dart';

import 'package:focus_n_flow/features/profile/models/student_profile.dart';
import 'package:focus_n_flow/features/planner/models/study_task.dart';
import 'package:focus_n_flow/features/planner/models/fixed_commitment.dart';
import 'package:focus_n_flow/features/planner/logic/schedule_optimizer.dart';

void main() {
  final now = DateTime(2026, 12, 7, 9);
  final deadline = now.add(const Duration(minutes: 100));

  const profile = StudentProfile(
    name: 'Test Student',
    availableDays: [1],
    startMinute: 540,
    endMinute: 640,
    studyMinutes: 50,
    breakMinutes: 10,
  );

  StudyTask task(int minutes) => StudyTask(
    id: 'task1',
    title: 'Exam preparation',
    course: 'Computer Science',
    deadline: deadline,
    durationMinutes: minutes,
  );

  test('Recovery preview identifies an improved schedule', () {
    final result = ScheduleOptimizer().generate(
      profile: profile,
      tasks: [task(100)],
      commitments: [],
      now: now,
    );

    expect(result.feasible, isFalse);
    expect(result.unscheduled.length, 1);
    expect(
      result.alternatives.any((text) => text.startsWith('Rank 1:')),
      isTrue,
    );
  });

  test('Recovery preview never changes original preferences', () {
    final input = task(100);

    ScheduleOptimizer().generate(
      profile: profile,
      tasks: [input],
      commitments: [],
      now: now,
    );

    expect(profile.breakMinutes, 10);
    expect(profile.endMinute, 640);
    expect(input.deadline, deadline);
    expect(input.durationMinutes, 100);
  });

  test('Missing duration cannot be resolved by reducing breaks', () {
    final result = ScheduleOptimizer().generate(
      profile: profile,
      tasks: [task(0)],
      commitments: [],
      now: now,
    );

    expect(result.feasible, isFalse);
    expect(
      result.alternatives.any((text) => text.startsWith('Rank 1:')),
      isFalse,
    );
  });

  test('Fixed commitments remain protected in recovery previews', () {
    final result = ScheduleOptimizer().generate(
      profile: profile,
      tasks: [task(100)],
      commitments: [
        FixedCommitment(
          id: 'class1',
          title: 'Mandatory class',
          start: now,
          end: now.add(const Duration(minutes: 30)),
        ),
      ],
      now: now,
    );

    expect(result.feasible, isFalse);
    expect(
      result.alternatives.any((text) => text.startsWith('Rank 1:')),
      isFalse,
    );
  });

  test('Feasible schedules do not recommend reducing recovery', () {
    final result = ScheduleOptimizer().generate(
      profile: profile,
      tasks: [task(40)],
      commitments: [],
      now: now,
    );

    expect(result.feasible, isTrue);
    expect(
      result.alternatives.any((text) => text.startsWith('Rank 1:')),
      isFalse,
    );
  });

  test('Missing availability does not generate recovery previews', () {
    final result = ScheduleOptimizer().generate(
      profile: const StudentProfile(name: 'Test Student'),
      tasks: [task(100)],
      commitments: [],
      now: now,
    );

    expect(result.feasible, isFalse);
    expect(result.conflicts, isNotEmpty);
    expect(
      result.alternatives.any((text) => text.startsWith('Rank 1:')),
      isFalse,
    );
  });
}
