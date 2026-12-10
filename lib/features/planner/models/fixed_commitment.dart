import 'package:cloud_firestore/cloud_firestore.dart';

class FixedCommitment {
  final String id;
  final String title;
  final DateTime start;
  final DateTime end;

  const FixedCommitment({
    required this.id,
    required this.title,
    required this.start,
    required this.end,
  });

  bool get isValid => end.isAfter(start);

  Map<String, dynamic> toMap() => {
    'title': title,
    'start': Timestamp.fromDate(start),
    'end': Timestamp.fromDate(end),
  };

  factory FixedCommitment.fromMap(String id, Map<String, dynamic> map) =>
      FixedCommitment(
        id: id,
        title: map['title'] as String,
        start: (map['start'] as Timestamp).toDate(),
        end: (map['end'] as Timestamp).toDate(),
      );
}
