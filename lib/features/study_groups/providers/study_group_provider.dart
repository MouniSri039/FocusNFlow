import '../models/study_group.dart';
import '../models/study_group_draft.dart';

/// Supplies study groups and membership operations to the presentation layer.
///
/// Implementations may use in-memory sample data or a coordinated persistent
/// data source. A missing group returns null from [getGroupById]; mutations on
/// missing groups throw [StudyGroupNotFoundException].
abstract interface class StudyGroupProvider {
  Future<List<StudyGroup>> loadGroups();

  Future<StudyGroup?> getGroupById(String groupId);

  Future<StudyGroup> createGroup(
    StudyGroupDraft draft, {
    required String creatorId,
  });

  Future<StudyGroup> joinGroup(String groupId, {required String userId});

  Future<StudyGroup> leaveGroup(String groupId, {required String userId});
}

/// Thrown when a signed-in user is required for a persistent group operation.
class StudyGroupAuthenticationException implements Exception {
  const StudyGroupAuthenticationException();

  @override
  String toString() => 'Authentication is required for this operation.';
}

/// Thrown when a caller-provided identity does not match Firebase Auth.
class StudyGroupIdentityMismatchException implements Exception {
  const StudyGroupIdentityMismatchException(this.field);

  final String field;

  @override
  String toString() => 'The supplied $field does not match the signed-in user.';
}

/// Thrown when a requested study group does not exist.
class StudyGroupNotFoundException implements Exception {
  const StudyGroupNotFoundException(this.groupId);

  final String groupId;

  @override
  String toString() => 'Study group "$groupId" was not found.';
}

/// Thrown when a user tries to join a group that has reached capacity.
class StudyGroupFullException implements Exception {
  const StudyGroupFullException(this.groupId);

  final String groupId;

  @override
  String toString() => 'Study group "$groupId" is full.';
}

/// Thrown when a user tries to leave a group they have not joined.
class StudyGroupNotMemberException implements Exception {
  const StudyGroupNotMemberException(this.groupId, this.userId);

  final String groupId;
  final String userId;

  @override
  String toString() =>
      'User "$userId" is not a member of study group "$groupId".';
}

/// Thrown when the creator attempts to leave without transferring ownership.
class StudyGroupCreatorCannotLeaveException implements Exception {
  const StudyGroupCreatorCannotLeaveException(this.groupId);

  final String groupId;

  @override
  String toString() =>
      'The creator cannot leave study group "$groupId" without transferring ownership.';
}
