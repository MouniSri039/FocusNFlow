import 'package:cloud_firestore/cloud_firestore.dart';

/// Immutable data returned by a session document source.
class FocusSessionDocument {
  FocusSessionDocument({required this.id, required Map<String, dynamic> data})
    : data = Map.unmodifiable(data);

  final String id;
  final Map<String, dynamic> data;
}

/// Stream boundary used by the Firestore reader and deterministic provider
/// tests. The production implementation below reads only group-scoped paths.
abstract interface class FocusSessionDocumentSource {
  Future<FocusSessionDocument?> getSession(String groupId, String sessionId);

  Future<List<FocusSessionDocument>> getParticipants(
    String groupId,
    String sessionId,
  );

  Stream<List<FocusSessionDocument>> watchSessions(String groupId);

  Stream<FocusSessionDocument?> watchSession(String groupId, String sessionId);

  Stream<List<FocusSessionDocument>> watchParticipants(
    String groupId,
    String sessionId,
  );
}

class FirestoreFocusSessionDocumentSource
    implements FocusSessionDocumentSource {
  FirestoreFocusSessionDocumentSource(this.firestore);

  final FirebaseFirestore firestore;

  CollectionReference<Map<String, dynamic>> _sessions(String groupId) =>
      firestore
          .collection('studyGroups')
          .doc(groupId)
          .collection('focusSessions');

  CollectionReference<Map<String, dynamic>> _participants(
    String groupId,
    String sessionId,
  ) => _sessions(groupId).doc(sessionId).collection('participants');

  @override
  Future<FocusSessionDocument?> getSession(
    String groupId,
    String sessionId,
  ) async {
    final document = await _sessions(groupId).doc(sessionId).get();
    if (!document.exists) return null;
    return FocusSessionDocument(id: document.id, data: document.data()!);
  }

  @override
  Future<List<FocusSessionDocument>> getParticipants(
    String groupId,
    String sessionId,
  ) async {
    final snapshot = await _participants(groupId, sessionId).get();
    return List.unmodifiable(
      snapshot.docs.map(
        (document) =>
            FocusSessionDocument(id: document.id, data: document.data()),
      ),
    );
  }

  @override
  Stream<List<FocusSessionDocument>> watchSessions(String groupId) =>
      _sessions(groupId).snapshots().map(
        (snapshot) => List.unmodifiable(
          snapshot.docs.map(
            (document) =>
                FocusSessionDocument(id: document.id, data: document.data()),
          ),
        ),
      );

  @override
  Stream<FocusSessionDocument?> watchSession(
    String groupId,
    String sessionId,
  ) => _sessions(groupId).doc(sessionId).snapshots().map((snapshot) {
    if (!snapshot.exists) return null;
    return FocusSessionDocument(id: snapshot.id, data: snapshot.data()!);
  });

  @override
  Stream<List<FocusSessionDocument>> watchParticipants(
    String groupId,
    String sessionId,
  ) => _participants(groupId, sessionId).snapshots().map(
    (snapshot) => List.unmodifiable(
      snapshot.docs.map(
        (document) =>
            FocusSessionDocument(id: document.id, data: document.data()),
      ),
    ),
  );
}
