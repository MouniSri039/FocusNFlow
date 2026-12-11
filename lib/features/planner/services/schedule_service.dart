import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/schedule_result.dart';

class ScheduleService {
  CollectionReference<Map<String, dynamic>> get _plans {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      throw StateError('Authentication required.');
    }

    return FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('plans');
  }

  Future<void> save(ScheduleResult result, DateTime generatedAt) async {
    await _plans.doc('latest').set({
      ...result.toMap(),
      'generatedAt': Timestamp.fromDate(generatedAt),
      'savedAt': FieldValue.serverTimestamp(),
      'horizonDays': 7,
      'schemaVersion': 1,
    });
  }

  Future<Map<String, dynamic>?> loadLatest() async {
    final snapshot = await _plans.doc('latest').get();
    return snapshot.data();
  }
}
