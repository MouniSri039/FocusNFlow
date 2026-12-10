import 'package:cloud_firestore/cloud_firestore.dart';

class StudyTask {
  final String id;
  final String title;
  final String course;
  final DateTime deadline;
  final int durationMinutes;
  final int difficulty;
  final bool completed;
  final List<String> prerequisites;

  const StudyTask({
    required this.id,
    required this.title,
    required this.course,
    required this.deadline,
    required this.durationMinutes,
    this.difficulty = 2,
    this.completed = false,
    this.prerequisites = const [],
  });

  String get difficultyLabel => difficulty == 1
      ? 'Easy'
      : difficulty == 3
      ? 'Hard'
      : 'Medium';

  bool get isOverdue => !completed && deadline.isBefore(DateTime.now());

  Map<String, dynamic> toMap() => {
    'title': title,
    'course': course,
    'deadline': Timestamp.fromDate(deadline),
    'durationMinutes': durationMinutes,
    'difficulty': difficulty,
    'completed': completed,
    'prerequisites': prerequisites,
  };

  factory StudyTask.fromMap(String id, Map<String, dynamic> map) {
    return StudyTask(
      id: id,
      title: map['title'] as String? ?? '',
      course: map['course'] as String? ?? '',
      deadline: (map['deadline'] as Timestamp).toDate(),
      durationMinutes: map['durationMinutes'] as int? ?? 0,
      difficulty: map['difficulty'] as int? ?? 2,
      completed: map['completed'] as bool? ?? false,
      prerequisites: List<String>.from(map['prerequisites'] ?? []),
    );
  }
}
