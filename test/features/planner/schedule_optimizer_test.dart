import 'package:focus_n_flow/features/planner/logic/deadline_risk.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:focus_n_flow/features/profile/models/student_profile.dart';
import 'package:focus_n_flow/features/planner/models/study_task.dart';
import 'package:focus_n_flow/features/planner/models/fixed_commitment.dart';
import 'package:focus_n_flow/features/planner/models/schedule_result.dart';
import 'package:focus_n_flow/features/planner/logic/schedule_optimizer.dart';

void main() {
  final optimizer = ScheduleOptimizer();
  final now = DateTime(2026, 12, 7, 9);

  const profile = StudentProfile(
    name: 'Evaluation Student',
    availableDays: [1, 2, 3, 4, 5],
    startMinute: 540,
    endMinute: 1020,
    studyMinutes: 50,
    breakMinutes: 10,
  );

  StudyTask task(
    String id,
    int minutes, {
    DateTime? deadline,
    int difficulty = 2,
    List<String> prerequisites = const [],
  }) {
    return StudyTask(
      id: id,
      title: 'Task $id',
      course: 'Computer Science',
      deadline: deadline ?? DateTime(2026, 12, 11, 17),
      durationMinutes: minutes,
      difficulty: difficulty,
      prerequisites: prerequisites,
    );
  }

  ScheduleResult generate(
    List<StudyTask> tasks, {
    StudentProfile student = profile,
    List<FixedCommitment> commitments = const [],
    bool baseline = false,
  }) {
    return optimizer.generate(
      profile: student,
      tasks: tasks,
      commitments: commitments,
      now: now,
      baseline: baseline,
    );
  }

  void validate(
    ScheduleResult result,
    List<StudyTask> tasks,
    StudentProfile student,
    List<FixedCommitment> commitments, {
    bool baseline = false,
  }) {
    final byId = {for (final t in tasks) t.id: t};
    final totals = <String, int>{};

    for (var i = 0; i < result.blocks.length; i++) {
      final block = result.blocks[i];
      final t = byId[block.taskId]!;

      expect(block.end.isAfter(block.start), isTrue);
      expect(block.start.isBefore(now), isFalse);
      expect(block.end.isAfter(t.deadline), isFalse);
      expect(student.availableDays, contains(block.start.weekday));

      final startMinute = block.start.hour * 60 + block.start.minute;
      final endMinute = block.end.hour * 60 + block.end.minute;

      expect(startMinute, greaterThanOrEqualTo(student.startMinute));
      expect(endMinute, lessThanOrEqualTo(student.endMinute));

      totals.update(
        block.taskId,
        (value) => value + block.minutes,
        ifAbsent: () => block.minutes,
      );

      for (final commitment in commitments.where((c) => c.isValid)) {
        final overlap =
            block.start.isBefore(commitment.end) &&
            commitment.start.isBefore(block.end);
        expect(overlap, isFalse);
      }

      if (i > 0) {
        final previous = result.blocks[i - 1];
        expect(block.start.isBefore(previous.end), isFalse);

        if (!baseline) {
          expect(
            block.start.difference(previous.end).inMinutes,
            greaterThanOrEqualTo(student.breakMinutes),
          );
        }
      }

      for (final dependency in t.prerequisites) {
        if (byId[dependency]?.completed == true) continue;

        final dependencyBlocks = result.blocks
            .where((b) => b.taskId == dependency)
            .toList();

        expect(dependencyBlocks, isNotEmpty);

        for (final earlier in dependencyBlocks) {
          expect(earlier.end.isAfter(block.start), isFalse);
        }
      }
    }

    for (final t in tasks.where((t) => !t.completed)) {
      if (result.unscheduled.containsKey(t.id)) {
        expect(totals[t.id] ?? 0, 0);
      } else {
        expect(totals[t.id], t.durationMinutes);
      }
    }
  }

  void report(String name, ScheduleResult result, List<StudyTask> tasks) {
    // ignore: avoid_print
    print(
      'EVAL | $name | ${result.algorithm} | '
      'feasible=${result.feasible} | '
      'unscheduled=${result.unscheduled.length} | '
      'conflicts=${result.conflicts.length} | '
      'minutes=${result.totalMinutes} | '
      'imbalance=${result.workloadImbalance} | '
      'deadline_risk=${DeadlineRisk.count(result, tasks, now)} | '
      'runtime_us=${result.runtimeMicroseconds}',
    );
  }

  void compare(
    String name,
    List<StudyTask> tasks, {
    StudentProfile student = profile,
    List<FixedCommitment> commitments = const [],
    required bool expectedFeasible,
  }) {
    final personalized = generate(
      tasks,
      student: student,
      commitments: commitments,
    );

    final baseline = generate(
      tasks,
      student: student,
      commitments: commitments,
      baseline: true,
    );

    validate(personalized, tasks, student, commitments);
    validate(baseline, tasks, student, commitments, baseline: true);

    expect(personalized.feasible, expectedFeasible);

    report(name, personalized, tasks);
    report(name, baseline, tasks);
  }

  test('S1: feasible weekly schedule', () {
    compare('S1 Feasible week', [
      task('A', 120),
      task('B', 180),
      task('C', 90),
    ], expectedFeasible: true);
  });

  test('S2: insufficient time and competing deadlines', () {
    compare('S2 Competing deadlines', [
      task('A', 180, deadline: DateTime(2026, 12, 7, 10)),
      task('B', 120, deadline: DateTime(2026, 12, 7, 10)),
    ], expectedFeasible: false);
  });

  test('S3: prerequisite ordering', () {
    compare('S3 Prerequisites', [
      task('B', 60, prerequisites: ['A']),
      task('A', 60),
    ], expectedFeasible: true);
  });

  test('S4: no available scheduling window', () {
    const unavailable = StudentProfile(
      name: 'Unavailable student',
      availableDays: [],
    );

    compare(
      'S4 No availability',
      [task('A', 60)],
      student: unavailable,
      expectedFeasible: false,
    );
  });

  test('S5: missing duration estimate', () {
    final tasks = [task('A', 0)];
    final result = generate(tasks);

    expect(result.unscheduled['A'], contains('duration'));

    compare('S5 Missing duration', tasks, expectedFeasible: false);
  });

  test('S6: overlapping fixed commitments', () {
    compare(
      'S6 Overlapping commitments',
      [task('A', 60)],
      commitments: [
        FixedCommitment(
          id: 'C1',
          title: 'Lecture',
          start: DateTime(2026, 12, 7, 10),
          end: DateTime(2026, 12, 7, 12),
        ),
        FixedCommitment(
          id: 'C2',
          title: 'Meeting',
          start: DateTime(2026, 12, 7, 11),
          end: DateTime(2026, 12, 7, 13),
        ),
      ],
      expectedFeasible: false,
    );
  });

  test('S7: sudden availability reduction', () {
    final tasks = [task('A', 180), task('B', 180)];

    expect(generate(tasks).feasible, isTrue);

    const reduced = StudentProfile(
      name: 'Reduced availability',
      availableDays: [1],
      startMinute: 540,
      endMinute: 600,
    );

    compare(
      'S7 Reduced availability',
      tasks,
      student: reduced,
      expectedFeasible: false,
    );
  });

  test('Missing prerequisite is not silently ignored', () {
    final result = generate([
      task('A', 60, prerequisites: ['missing']),
    ]);

    expect(result.feasible, isFalse);
    expect(result.unscheduled, contains('A'));
    expect(result.blocks, isEmpty);
  });

  test('Cyclic dependencies are rejected', () {
    final result = generate([
      task('A', 60, prerequisites: ['B']),
      task('B', 60, prerequisites: ['A']),
    ]);

    expect(result.feasible, isFalse);
    expect(result.unscheduled.length, 2);
    expect(result.blocks, isEmpty);
  });

  test('Recovery preference is respected', () {
    final tasks = [task('A', 120, difficulty: 3)];
    final result = generate(tasks);

    expect(result.feasible, isTrue);
    validate(result, tasks, profile, []);
  });

  test('Expired deadline remains unchanged', () {
    final deadline = DateTime(2026, 12, 6, 17);
    final t = task('A', 60, deadline: deadline);
    final result = generate([t]);

    expect(result.feasible, isFalse);
    expect(result.unscheduled, contains('A'));
    expect(t.deadline, deadline);
  });

  test('Personalized workload balancing comparison', () {
    final tasks = [task('A', 180), task('B', 180), task('C', 180)];

    final personalized = generate(tasks);
    final baseline = generate(tasks, baseline: true);

    expect(personalized.feasible, isTrue);
    expect(baseline.feasible, isTrue);

    expect(
      personalized.workloadImbalance,
      lessThanOrEqualTo(baseline.workloadImbalance),
    );

    report('Workload comparison', personalized, tasks);
    report('Workload comparison', baseline, tasks);
  });
}
