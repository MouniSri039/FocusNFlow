class StudentProfile {
  final String name;
  final String program;
  final String contact;
  final List<String> courses;
  final List<int> availableDays;
  final int startMinute;
  final int endMinute;
  final int studyMinutes;
  final int breakMinutes;

  const StudentProfile({
    required this.name,
    this.program = '',
    this.contact = '',
    this.courses = const [],
    this.availableDays = const [],
    this.startMinute = 540,
    this.endMinute = 1020,
    this.studyMinutes = 50,
    this.breakMinutes = 10,
  });

  bool get hasAvailability =>
      availableDays.isNotEmpty && endMinute > startMinute;

  Map<String, dynamic> toMap() => {
    'name': name,
    'program': program,
    'contact': contact,
    'courses': courses,
    'availableDays': availableDays,
    'startMinute': startMinute,
    'endMinute': endMinute,
    'studyMinutes': studyMinutes,
    'breakMinutes': breakMinutes,
  };

  factory StudentProfile.fromMap(Map<String, dynamic> map) {
    return StudentProfile(
      name: map['name'] as String? ?? '',
      program: map['program'] as String? ?? '',
      contact: map['contact'] as String? ?? '',
      courses: List<String>.from(map['courses'] ?? []),
      availableDays: List<int>.from(map['availableDays'] ?? []),
      startMinute: map['startMinute'] as int? ?? 540,
      endMinute: map['endMinute'] as int? ?? 1020,
      studyMinutes: map['studyMinutes'] as int? ?? 50,
      breakMinutes: map['breakMinutes'] as int? ?? 10,
    );
  }
}
