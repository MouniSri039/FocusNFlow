import '../../planner/models/schedule_result.dart';
import '../../planner/models/study_task.dart';
import '../models/calendar_event.dart';

/// Converts the planner's scheduled [StudyBlock]s into [CalendarEvent]s.
///
/// Only blocks the optimizer actually placed on the calendar are converted.
/// Unscheduled tasks, deadlines and fixed commitments are not study events and
/// are never included.
///
/// [tasksById] is optional. When a block's task is known, its course and
/// difficulty are added to the description; otherwise the description only
/// says the block was planned by FocusNFlow. Nothing from the user's profile,
/// account or contact details is included.
List<CalendarEvent> studyBlocksToCalendarEvents(
  Iterable<StudyBlock> blocks, {
  Map<String, StudyTask> tasksById = const {},
}) {
  return [
    for (final block in blocks)
      CalendarEvent(
        id: _eventId(block),
        title: block.title,
        start: block.start,
        end: block.end,
        description: _description(tasksById[block.taskId]),
      ),
  ];
}

/// Task id plus start instant: stable across exports of the same plan, and
/// different for each block of a task. A blank task id yields a blank event id
/// so the builder rejects the block as incomplete.
String _eventId(StudyBlock block) {
  final taskId = block.taskId.trim();
  if (taskId.isEmpty) return '';

  return '$taskId-${block.start.toUtc().millisecondsSinceEpoch}';
}

String _description(StudyTask? task) {
  final lines = <String>['Study block planned in FocusNFlow.'];

  if (task != null) {
    final course = task.course.trim();
    if (course.isNotEmpty) lines.add('Course: $course');
    lines.add('Difficulty: ${task.difficultyLabel}');
  }

  return lines.join('\n');
}
