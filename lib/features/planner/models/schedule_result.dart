class StudyBlock {
  final String taskId;
  final String title;
  final DateTime start;
  final DateTime end;
  final int difficulty;

  const StudyBlock({
    required this.taskId,
    required this.title,
    required this.start,
    required this.end,
    required this.difficulty,
  });

  int get minutes => end.difference(start).inMinutes;

  Map<String, dynamic> toMap() => {
    'taskId': taskId,
    'title': title,
    'start': start.toIso8601String(),
    'end': end.toIso8601String(),
    'difficulty': difficulty,
  };
}

class ScheduleResult {
  final List<StudyBlock> blocks;
  final Map<String, String> unscheduled;
  final List<String> conflicts;
  final List<String> alternatives;
  final Map<String, int> dailyMinutes;
  final int runtimeMicroseconds;
  final String algorithm;

  const ScheduleResult({
    required this.blocks,
    required this.unscheduled,
    required this.conflicts,
    required this.alternatives,
    required this.dailyMinutes,
    required this.runtimeMicroseconds,
    required this.algorithm,
  });

  bool get feasible => unscheduled.isEmpty && conflicts.isEmpty;

  int get totalMinutes => blocks.fold(0, (sum, block) => sum + block.minutes);

  int get workloadImbalance {
    if (dailyMinutes.isEmpty) return 0;
    final values = dailyMinutes.values.toList()..sort();
    return values.last - values.first;
  }

  Map<String, dynamic> toMap() => {
    'algorithm': algorithm,
    'feasible': feasible,
    'blocks': blocks.map((block) => block.toMap()).toList(),
    'unscheduled': unscheduled,
    'conflicts': conflicts,
    'alternatives': alternatives,
    'dailyMinutes': dailyMinutes,
    'runtimeMicroseconds': runtimeMicroseconds,
  };
}
