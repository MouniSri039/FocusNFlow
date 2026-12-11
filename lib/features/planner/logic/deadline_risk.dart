import '../models/schedule_result.dart';
import '../models/study_task.dart';

class DeadlineRisk {
  static int count(
    ScheduleResult result,
    List<StudyTask> tasks,
    DateTime now, {
    int horizonDays = 7,
    int minimumSlackMinutes = 60,
  }) {
    final horizon = DateTime(now.year, now.month, now.day + horizonDays);

    var risk = 0;

    for (final task in tasks.where((t) => !t.completed)) {
      final blocks = result.blocks.where((b) => b.taskId == task.id).toList();

      if (result.unscheduled.containsKey(task.id) || blocks.isEmpty) {
        if (!task.deadline.isAfter(horizon)) risk++;
        continue;
      }

      final finish = blocks
          .map((b) => b.end)
          .reduce((a, b) => a.isAfter(b) ? a : b);

      if (task.deadline.difference(finish).inMinutes < minimumSlackMinutes) {
        risk++;
      }
    }

    return risk;
  }
}
