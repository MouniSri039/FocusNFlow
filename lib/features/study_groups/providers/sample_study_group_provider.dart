import '../models/study_group.dart';
import '../models/study_group_draft.dart';
import 'study_group_provider.dart';

/// In-memory sample implementation of [StudyGroupProvider].
///
/// This provider does not read from or write to Firebase. Each successful
/// membership mutation replaces a group with a new immutable instance.
class SampleStudyGroupProvider implements StudyGroupProvider {
  SampleStudyGroupProvider({
    Iterable<StudyGroup>? initialGroups,
    DateTime Function()? clock,
  }) : _groups = List<StudyGroup>.of(initialGroups ?? _sampleGroups),
       _clock = clock ?? DateTime.now {
    final ids = _groups.map((group) => group.id).toSet();
    if (ids.length != _groups.length) {
      throw ArgumentError.value(
        initialGroups,
        'initialGroups',
        'Group IDs must be unique.',
      );
    }
  }

  final List<StudyGroup> _groups;
  final DateTime Function() _clock;
  int _nextGroupNumber = 1;

  static final List<StudyGroup> _sampleGroups = List.unmodifiable([
    StudyGroup(
      id: 'sample-data-structures',
      name: 'Data Structures Study Circle',
      description: 'Work through algorithms and practice problems together.',
      subject: 'CS 210',
      creatorId: 'sample-student-1',
      memberIds: const ['sample-student-1', 'sample-student-2'],
      maxMembers: 8,
      createdAt: DateTime.utc(2026, 1, 12),
    ),
    StudyGroup(
      id: 'sample-biology-review',
      name: 'Biology Exam Review',
      description: 'Review lecture notes and prepare for the next exam.',
      subject: 'BIO 110',
      creatorId: 'sample-student-3',
      memberIds: const ['sample-student-3'],
      maxMembers: 6,
      createdAt: DateTime.utc(2026, 1, 14),
    ),
  ]);

  @override
  Future<List<StudyGroup>> loadGroups() async => List.unmodifiable(_groups);

  @override
  Future<StudyGroup?> getGroupById(String groupId) async {
    final normalizedId = _requiredText(groupId, 'groupId');
    final index = _indexOfGroup(normalizedId);
    return index == -1 ? null : _groups[index];
  }

  @override
  Future<StudyGroup> createGroup(
    StudyGroupDraft draft, {
    required String creatorId,
  }) async {
    final normalizedCreatorId = _requiredText(creatorId, 'creatorId');
    final group = StudyGroup(
      id: _newGroupId(),
      name: draft.name,
      description: draft.description,
      subject: draft.subject,
      creatorId: normalizedCreatorId,
      memberIds: [normalizedCreatorId],
      maxMembers: draft.maxMembers,
      meetingLocation: draft.meetingLocation,
      meetingSchedule: draft.meetingSchedule,
      createdAt: _clock().toUtc(),
    );
    _groups.add(group);
    return group;
  }

  @override
  Future<StudyGroup> joinGroup(String groupId, {required String userId}) async {
    final normalizedId = _requiredText(groupId, 'groupId');
    final normalizedUserId = _requiredText(userId, 'userId');
    final index = _requireGroupIndex(normalizedId);
    final group = _groups[index];

    // Check membership first so retries remain safe even when the group is full.
    if (group.memberIds.contains(normalizedUserId)) return group;
    if (group.memberCount >= group.maxMembers) {
      throw StudyGroupFullException(group.id);
    }

    final updatedGroup = _copyWithMembers(group, [
      ...group.memberIds,
      normalizedUserId,
    ]);
    _groups[index] = updatedGroup;
    return updatedGroup;
  }

  @override
  Future<StudyGroup> leaveGroup(
    String groupId, {
    required String userId,
  }) async {
    final normalizedId = _requiredText(groupId, 'groupId');
    final normalizedUserId = _requiredText(userId, 'userId');
    final index = _requireGroupIndex(normalizedId);
    final group = _groups[index];

    if (normalizedUserId == group.creatorId) {
      throw StudyGroupCreatorCannotLeaveException(group.id);
    }
    if (!group.memberIds.contains(normalizedUserId)) {
      throw StudyGroupNotMemberException(group.id, normalizedUserId);
    }

    final updatedGroup = _copyWithMembers(
      group,
      group.memberIds.where((memberId) => memberId != normalizedUserId),
    );
    _groups[index] = updatedGroup;
    return updatedGroup;
  }

  StudyGroup _copyWithMembers(StudyGroup group, Iterable<String> memberIds) {
    return StudyGroup(
      id: group.id,
      name: group.name,
      description: group.description,
      subject: group.subject,
      creatorId: group.creatorId,
      memberIds: memberIds,
      maxMembers: group.maxMembers,
      meetingLocation: group.meetingLocation,
      meetingSchedule: group.meetingSchedule,
      createdAt: group.createdAt,
    );
  }

  String _newGroupId() {
    while (_indexOfGroup('sample-group-$_nextGroupNumber') != -1) {
      _nextGroupNumber++;
    }
    return 'sample-group-${_nextGroupNumber++}';
  }

  int _requireGroupIndex(String groupId) {
    final index = _indexOfGroup(groupId);
    if (index == -1) throw StudyGroupNotFoundException(groupId);
    return index;
  }

  int _indexOfGroup(String groupId) {
    return _groups.indexWhere((group) => group.id == groupId);
  }

  static String _requiredText(String value, String name) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, name, 'Must not be empty.');
    }
    return value.trim();
  }
}
