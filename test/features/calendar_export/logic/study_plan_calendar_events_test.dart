import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/calendar_export/logic/ics_calendar_builder.dart';
import 'package:focus_n_flow/features/calendar_export/logic/study_plan_calendar_events.dart';
import 'package:focus_n_flow/features/planner/logic/schedule_optimizer.dart';
import 'package:focus_n_flow/features/planner/models/schedule_result.dart';
import 'package:focus_n_flow/features/planner/models/study_task.dart';
import 'package:focus_n_flow/features/profile/models/student_profile.dart';

void main() {
  const builder = IcsCalendarBuilder();
  final generatedAt = DateTime.utc(2026, 12, 7, 8);

  StudyBlock block({
    String taskId = 'task-a',
    String title = 'Read chapter 3',
    DateTime? start,
    DateTime? end,
    int difficulty = 2,
  }) {
    return StudyBlock(
      taskId: taskId,
      title: title,
      start: start ?? DateTime.utc(2026, 12, 7, 14),
      end: end ?? DateTime.utc(2026, 12, 7, 14, 50),
      difficulty: difficulty,
    );
  }

  StudyTask task({
    String id = 'task-a',
    String course = 'CS 101',
    int difficulty = 3,
    DateTime? deadline,
    int minutes = 100,
  }) {
    return StudyTask(
      id: id,
      title: 'Read chapter 3',
      course: course,
      deadline: deadline ?? DateTime(2026, 12, 11, 17),
      durationMinutes: minutes,
      difficulty: difficulty,
    );
  }

  group('studyBlocksToCalendarEvents', () {
    test('maps a block and its task to an event', () {
      final events = studyBlocksToCalendarEvents(
        [block(difficulty: 3)],
        tasksById: {'task-a': task()},
      );

      expect(events, hasLength(1));
      final event = events.single;
      expect(event.title, 'Read chapter 3');
      expect(event.start, DateTime.utc(2026, 12, 7, 14));
      expect(event.end, DateTime.utc(2026, 12, 7, 14, 50));
      expect(event.location, isNull, reason: 'planner blocks have no place');
      expect(
        event.description,
        'Study block planned in FocusNFlow.\nCourse: CS 101\nDifficulty: Hard',
      );
    });

    test('uses a generic description when the task is unknown', () {
      final event = studyBlocksToCalendarEvents([block()]).single;

      expect(event.description, 'Study block planned in FocusNFlow.');
    });

    test('omits a blank course but keeps the difficulty', () {
      final event = studyBlocksToCalendarEvents(
        [block()],
        tasksById: {'task-a': task(course: '   ', difficulty: 1)},
      ).single;

      expect(
        event.description,
        'Study block planned in FocusNFlow.\nDifficulty: Easy',
      );
    });

    test('gives each block of a task its own stable id', () {
      final first = block();
      final second = block(
        start: DateTime.utc(2026, 12, 8, 14),
        end: DateTime.utc(2026, 12, 8, 14, 50),
      );

      final once = studyBlocksToCalendarEvents([first, second]);
      final again = studyBlocksToCalendarEvents([first, second]);

      expect(once[0].id, isNot(once[1].id));
      expect(once.map((e) => e.id), again.map((e) => e.id));
      expect(
        once[0].id,
        'task-a-${DateTime.utc(2026, 12, 7, 14).millisecondsSinceEpoch}',
      );
    });

    test('returns no events for an empty plan', () {
      expect(studyBlocksToCalendarEvents(const []), isEmpty);
    });

    test('a block with a blank task id is rejected by the builder', () {
      final events = studyBlocksToCalendarEvents([block(taskId: '  ')]);
      final result = builder.build(events, generatedAt: generatedAt);

      expect(events.single.id, isEmpty);
      expect(result.eventCount, 0);
      expect(result.skippedInvalid, 1);
    });

    test('exporting the same plan twice gives identical files', () {
      final blocks = [block(), block(taskId: 'task-b', title: 'Essay outline')];
      final tasks = {'task-a': task()};

      String export() => builder
          .build(
            studyBlocksToCalendarEvents(blocks, tasksById: tasks),
            generatedAt: generatedAt,
          )
          .content;

      expect(export(), export());
    });
  });

  group('with the real schedule optimizer', () {
    // Monday 2026-12-07 09:00 local time, as in the optimizer's own tests.
    final now = DateTime(2026, 12, 7, 9);

    const profile = StudentProfile(
      name: 'Private Person Name',
      program: 'Secret Program',
      contact: 'private.person@example.com',
      courses: ['CS 101'],
      availableDays: [1, 2, 3, 4, 5],
      startMinute: 540,
      endMinute: 1020,
      studyMinutes: 50,
      breakMinutes: 10,
    );

    final tasks = [
      StudyTask(
        id: 'essay',
        title: 'Essay; draft, outline',
        course: 'ENG 200',
        deadline: DateTime(2026, 12, 10, 17),
        durationMinutes: 120,
        difficulty: 2,
      ),
      StudyTask(
        id: 'lab',
        title: 'Lab report',
        course: 'CS 101',
        deadline: DateTime(2026, 12, 11, 17),
        durationMinutes: 90,
        difficulty: 3,
      ),
      StudyTask(
        id: 'late',
        title: 'Already overdue task',
        course: 'MATH 10',
        deadline: DateTime(2026, 12, 1, 17),
        durationMinutes: 60,
      ),
    ];

    final plan = ScheduleOptimizer().generate(
      profile: profile,
      tasks: tasks,
      commitments: const [],
      now: now,
    );

    test('the fixture produces both scheduled and unscheduled work', () {
      expect(plan.blocks, isNotEmpty);
      expect(plan.unscheduled.keys, contains('late'));
    });

    test('exports exactly the scheduled blocks and nothing else', () {
      final events = studyBlocksToCalendarEvents(
        plan.blocks,
        tasksById: {for (final t in tasks) t.id: t},
      );
      final result = builder.build(events, generatedAt: generatedAt);

      expect(events, hasLength(plan.blocks.length));
      expect(result.eventCount, plan.blocks.length);
      expect(result.skippedCount, 0);
      expect(result.content, isNot(contains('Already overdue task')));
    });

    test('every exported span matches a planned block', () {
      final events = studyBlocksToCalendarEvents(plan.blocks);
      final result = builder.build(events, generatedAt: generatedAt);

      for (final planned in plan.blocks) {
        expect(
          result.content,
          contains('DTSTART:${IcsCalendarBuilder.formatUtc(planned.start)}'),
        );
        expect(
          result.content,
          contains('DTEND:${IcsCalendarBuilder.formatUtc(planned.end)}'),
        );
      }
    });

    test('escapes planner titles that contain separators', () {
      final events = studyBlocksToCalendarEvents(plan.blocks);
      final result = builder.build(events, generatedAt: generatedAt);

      expect(result.content, contains(r'SUMMARY:Essay\; draft\, outline'));
    });

    test('never includes profile, account or contact details', () {
      final events = studyBlocksToCalendarEvents(
        plan.blocks,
        tasksById: {for (final t in tasks) t.id: t},
      );
      final content = builder.build(events, generatedAt: generatedAt).content;

      expect(content, isNot(contains('Private Person Name')));
      expect(content, isNot(contains('Secret Program')));
      expect(content, isNot(contains('private.person@example.com')));
      expect(content, contains('Course: ENG 200'));
    });
  });
}
