import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/student_profile.dart';

class ProfileService {
  DocumentReference<Map<String, dynamic>> get _document {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw StateError('Authentication required.');
    }
    return FirebaseFirestore.instance.collection('users').doc(user.uid);
  }

  Future<StudentProfile> load() async {
    final snapshot = await _document.get();
    final data = snapshot.data();

    if (data != null) {
      return StudentProfile.fromMap(data);
    }

    final user = FirebaseAuth.instance.currentUser!;

    return StudentProfile(
      name: user.displayName ?? '',
      contact: user.email ?? '',
    );
  }

  Future<void> save(StudentProfile profile) async {
    await _document.set({
      ...profile.toMap(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }
}
