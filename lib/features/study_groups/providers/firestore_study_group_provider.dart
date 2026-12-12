import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../data/firestore_study_group_mapper.dart';
import '../models/study_group.dart';
import '../models/study_group_draft.dart';
import 'study_group_provider.dart';

/// Firestore-backed Study Groups provider.
///
/// Public group fields are read from `studyGroups/{groupId}`. Member records
/// live in `studyGroups/{groupId}/members/{uid}` and are only returned to
/// their owner. Create, join, and leave are callable transactions; clients
/// cannot write group or membership documents directly.
class FirestoreStudyGroupProvider implements StudyGroupProvider {
  FirestoreStudyGroupProvider({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
    FirebaseFunctions? functions,
  }) : _auth = auth ?? FirebaseAuth.instance,
       _firestore = firestore ?? FirebaseFirestore.instance,
       _functions =
           functions ?? FirebaseFunctions.instanceFor(region: 'us-central1');

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final FirebaseFunctions _functions;
  final Map<String, String> _pendingCreationIds = {};

  CollectionReference<Map<String, dynamic>> get _groups =>
      _firestore.collection('studyGroups');

  @override
  Future<List<StudyGroup>> loadGroups() async {
    final viewerUid = _authenticatedUid();
    final results = await Future.wait([
      _groups.orderBy('createdAt', descending: true).get(),
      _firestore
          .collectionGroup('members')
          .where('userUid', isEqualTo: viewerUid)
          .get(),
    ]);
    final groups = results[0];
    final memberships = results[1];
    final memberGroupIds = memberships.docs
        .map((membership) => membership.reference.parent.parent)
        .whereType<DocumentReference<Map<String, dynamic>>>()
        .where((group) => group.parent.id == 'studyGroups')
        .map((group) => group.id)
        .toSet();

    return List.unmodifiable(
      groups.docs.map(
        (document) => FirestoreStudyGroupMapper.fromDocument(
          id: document.id,
          data: document.data(),
          viewerUid: viewerUid,
          viewerIsMember:
              document.data()['creatorId'] == viewerUid ||
              memberGroupIds.contains(document.id),
        ),
      ),
    );
  }

  @override
  Future<StudyGroup?> getGroupById(String groupId) async {
    final id = _requiredText(groupId, 'groupId');
    final viewerUid = _authenticatedUid();
    return _loadGroup(id, viewerUid);
  }

  @override
  Future<StudyGroup> createGroup(
    StudyGroupDraft draft, {
    required String creatorId,
  }) async {
    final viewerUid = _authenticatedUid();
    _requireSameUser(creatorId, viewerUid, 'creatorId');
    final fingerprint = _draftFingerprint(draft);
    final groupId = _pendingCreationIds.putIfAbsent(
      fingerprint,
      () => _groups.doc().id,
    );
    final payload = <String, Object?>{
      'groupId': groupId,
      'name': draft.name,
      'description': draft.description,
      'subject': draft.subject,
      'maxMembers': draft.maxMembers,
      'meetingLocation': draft.meetingLocation == null
          ? null
          : {
              'label': draft.meetingLocation!.label,
              'campusRoomId': draft.meetingLocation!.campusRoomId,
            },
      'meetingSchedule': draft.meetingSchedule == null
          ? null
          : {
              'startsAtMillis':
                  draft.meetingSchedule!.startsAt.millisecondsSinceEpoch,
              'endsAtMillis':
                  draft.meetingSchedule!.endsAt.millisecondsSinceEpoch,
            },
    };
    await _call('createStudyGroup', payload);
    final created = await _requireGroup(groupId, viewerUid);
    _pendingCreationIds.remove(fingerprint);
    return created;
  }

  @override
  Future<StudyGroup> joinGroup(String groupId, {required String userId}) async {
    final id = _requiredText(groupId, 'groupId');
    final viewerUid = _authenticatedUid();
    _requireSameUser(userId, viewerUid, 'userId');
    await _call('joinStudyGroup', {'groupId': id});
    return _requireGroup(id, viewerUid);
  }

  @override
  Future<StudyGroup> leaveGroup(
    String groupId, {
    required String userId,
  }) async {
    final id = _requiredText(groupId, 'groupId');
    final viewerUid = _authenticatedUid();
    _requireSameUser(userId, viewerUid, 'userId');
    await _call('leaveStudyGroup', {'groupId': id});
    final group = await _loadGroup(id, viewerUid);
    if (group == null) throw StudyGroupNotFoundException(id);
    return group;
  }

  Future<Map<String, dynamic>> _call(
    String name,
    Map<String, Object?> payload,
  ) async {
    _authenticatedUid();
    try {
      final result = await _functions.httpsCallable(name).call(payload);
      final data = result.data;
      if (data is! Map) {
        throw const FormatException('Invalid Study Groups function response.');
      }
      return Map<String, dynamic>.from(data);
    } on FirebaseFunctionsException catch (error) {
      throw _mapFunctionError(error, payload['groupId'] as String?);
    }
  }

  Future<StudyGroup> _requireGroup(String groupId, String viewerUid) async {
    final group = await _loadGroup(groupId, viewerUid);
    if (group == null) throw StudyGroupNotFoundException(groupId);
    if (!group.memberIds.contains(viewerUid)) {
      throw StudyGroupNotMemberException(groupId, viewerUid);
    }
    return group;
  }

  Future<StudyGroup?> _loadGroup(String groupId, String viewerUid) async {
    final document = await _groups.doc(groupId).get();
    if (!document.exists) return null;
    final membership = await _groups
        .doc(groupId)
        .collection('members')
        .doc(viewerUid)
        .get();
    return FirestoreStudyGroupMapper.fromDocument(
      id: document.id,
      data: document.data()!,
      viewerUid: viewerUid,
      viewerIsMember: membership.exists,
    );
  }

  String _authenticatedUid() {
    final uid = _auth.currentUser?.uid;
    if (uid == null || uid.trim().isEmpty) {
      throw const StudyGroupAuthenticationException();
    }
    return uid;
  }

  void _requireSameUser(String supplied, String authenticated, String field) {
    if (supplied.trim() != authenticated) {
      throw StudyGroupIdentityMismatchException(field);
    }
  }

  static Object _mapFunctionError(
    FirebaseFunctionsException error,
    String? groupId,
  ) {
    final id = groupId ?? 'unknown';
    final details = error.details;
    final reason = details is Map ? details['reason'] : null;
    return switch (error.code) {
      'unauthenticated' => const StudyGroupAuthenticationException(),
      'not-found' => StudyGroupNotFoundException(id),
      'resource-exhausted' => StudyGroupFullException(id),
      'permission-denied' => StudyGroupNotMemberException(id, 'current user'),
      'failed-precondition' when reason == 'creator-cannot-leave' =>
        StudyGroupCreatorCannotLeaveException(id),
      'failed-precondition' when reason == 'not-a-member' =>
        StudyGroupNotMemberException(id, 'current user'),
      'invalid-argument' => ArgumentError(
        error.message ?? 'Invalid group data.',
      ),
      _ => error,
    };
  }

  static String _requiredText(String value, String field) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, field, 'Must not be blank.');
    }
    return value.trim();
  }

  static String _draftFingerprint(StudyGroupDraft draft) => jsonEncode([
    draft.name,
    draft.description,
    draft.subject,
    draft.maxMembers,
    draft.meetingLocation?.label,
    draft.meetingLocation?.campusRoomId,
    draft.meetingSchedule?.startsAt.millisecondsSinceEpoch,
    draft.meetingSchedule?.endsAt.millisecondsSinceEpoch,
  ]);
}
