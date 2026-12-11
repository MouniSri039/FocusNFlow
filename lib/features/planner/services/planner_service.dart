import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/study_task.dart';

class PlannerService {
  CollectionReference<Map<String, dynamic>> get _tasks {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw StateError('Authentication required.');
    }

    return FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('tasks');
  }

  Stream<List<StudyTask>> watchTasks() {
    return _tasks
        .orderBy('deadline')
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => StudyTask.fromMap(doc.id, doc.data()))
              .toList(),
        );
  }

  Future<List<StudyTask>> loadTasks() async {
    final snapshot = await _tasks.orderBy('deadline').get();

    return snapshot.docs
        .map((doc) => StudyTask.fromMap(doc.id, doc.data()))
        .toList();
  }

  Future<void> saveTask(StudyTask task) async {
    final ref = task.id.isEmpty ? _tasks.doc() : _tasks.doc(task.id);

    await ref.set({
      ...task.toMap(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> setCompleted(String id, bool completed) async {
    await _tasks.doc(id).update({
      'completed': completed,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteTask(String id) async {
    await _tasks.doc(id).delete();
  }
}
