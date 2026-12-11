import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/fixed_commitment.dart';

class CommitmentService {
  CollectionReference<Map<String, dynamic>> get _collection {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw StateError('Authentication required.');

    return FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('commitments');
  }

  Stream<List<FixedCommitment>> watch() => _collection
      .orderBy('start')
      .snapshots()
      .map(
        (snapshot) => snapshot.docs
            .map((doc) => FixedCommitment.fromMap(doc.id, doc.data()))
            .toList(),
      );

  Future<List<FixedCommitment>> load() async {
    final snapshot = await _collection.orderBy('start').get();
    return snapshot.docs
        .map((doc) => FixedCommitment.fromMap(doc.id, doc.data()))
        .toList();
  }

  Future<void> save(FixedCommitment item) async {
    if (!item.isValid || item.title.trim().isEmpty) {
      throw ArgumentError('Invalid commitment.');
    }

    final ref = item.id.isEmpty ? _collection.doc() : _collection.doc(item.id);

    await ref.set({...item.toMap(), 'updatedAt': FieldValue.serverTimestamp()});
  }

  Future<void> delete(String id) => _collection.doc(id).delete();
}
