import '../models/study_group.dart';
import '../models/study_group_draft.dart';
import '../models/study_group_location.dart';
import '../models/study_group_meeting_schedule.dart';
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
      description: 'Compare trees and graph algorithms, then work through timed coding problems.',
      subject: 'Data Structures and Algorithms',
      creatorId: 'sample-dsa-creator',
      memberIds: const [
        'sample-dsa-creator',
        'sample-dsa-student-2',
        'sample-dsa-student-3',
        'sample-dsa-student-4',
        'sample-dsa-student-5',
      ],
      maxMembers: 5,
      meetingLocation: StudyGroupLocation(label: 'CS Building, Lab 2A'),
      meetingSchedule: StudyGroupMeetingSchedule(
        startsAt: DateTime.utc(2027, 1, 11, 14),
        endsAt: DateTime.utc(2027, 1, 11, 15),
      ),
      createdAt: DateTime.utc(2027, 1, 1),
    ),
    StudyGroup(
      id: 'sample-mobile-app-development',
      name: 'MAD App Studio',
      description: 'Plan, build, and test mobile app features while sharing feedback on usability.',
      subject: 'Mobile Application Development (MAD)',
      creatorId: 'sample-mad-creator',
      memberIds: const [
        'sample-mad-creator',
        'sample-mad-student-2',
        'sample-mad-student-3',
      ],
      maxMembers: 6,
      meetingLocation: StudyGroupLocation(
        label: 'Mobile Innovation Lab, Room 214',
      ),
      meetingSchedule: StudyGroupMeetingSchedule(
        startsAt: DateTime.utc(2027, 1, 12, 15),
        endsAt: DateTime.utc(2027, 1, 12, 16),
      ),
      createdAt: DateTime.utc(2027, 1, 2),
    ),
    StudyGroup(
      id: 'sample-web-development',
      name: 'Full-Stack Web Builders',
      description:
          'Practice responsive interfaces and connect them to small REST APIs.',
      subject: 'Web Development',
      creatorId: 'sample-web-creator',
      memberIds: const [
        'sample-web-creator',
        'sample-web-student-2',
        'sample-web-student-3',
      ],
      maxMembers: 6,
      meetingLocation: StudyGroupLocation(label: 'Engineering Hall, Lab 310'),
      meetingSchedule: StudyGroupMeetingSchedule(
        startsAt: DateTime.utc(2027, 1, 13, 16),
        endsAt: DateTime.utc(2027, 1, 13, 17),
      ),
      createdAt: DateTime.utc(2027, 1, 3),
    ),
    StudyGroup(
      id: 'sample-ai-ml',
      name: 'Applied AI Reading Lab',
      description: 'Discuss model evaluation, feature selection, and practical machine learning experiments.',
      subject: 'AI/ML',
      creatorId: 'sample-ai-creator',
      memberIds: const ['sample-ai-creator', 'sample-ai-student-2'],
      maxMembers: 5,
      meetingLocation: StudyGroupLocation(label: 'Research Center, Lab 301'),
      meetingSchedule: StudyGroupMeetingSchedule(
        startsAt: DateTime.utc(2027, 1, 14, 17),
        endsAt: DateTime.utc(2027, 1, 14, 18, 30),
      ),
      createdAt: DateTime.utc(2027, 1, 4),
    ),
    StudyGroup(
      id: 'sample-database-management',
      name: 'Database Systems Design Group',
      description: 'Sketch relational schemas and compare query plans using realistic datasets.',
      subject: 'Database Management Systems',
      creatorId: 'sample-database-creator',
      memberIds: const [
        'sample-database-creator',
        'sample-database-student-2',
        'sample-database-student-3',
        'sample-database-student-4',
      ],
      maxMembers: 6,
      meetingLocation: StudyGroupLocation(label: 'Data Systems Lab, Room 205'),
      meetingSchedule: StudyGroupMeetingSchedule(
        startsAt: DateTime.utc(2027, 1, 15, 13),
        endsAt: DateTime.utc(2027, 1, 15, 14),
      ),
      createdAt: DateTime.utc(2027, 1, 5),
    ),
    StudyGroup(
      id: 'sample-computer-networks',
      name: 'Network Protocol Study Team',
      description: 'Trace packet flow and review routing, transport, and network security concepts.',
      subject: 'Computer Networks',
      creatorId: 'sample-network-creator',
      memberIds: const ['sample-network-creator', 'sample-network-student-2'],
      maxMembers: 4,
      meetingLocation: StudyGroupLocation(label: 'Networking Lab, Room 118'),
      meetingSchedule: StudyGroupMeetingSchedule(
        startsAt: DateTime.utc(2027, 1, 16, 11),
        endsAt: DateTime.utc(2027, 1, 16, 12),
      ),
      createdAt: DateTime.utc(2027, 1, 6),
    ),
    StudyGroup(
      id: 'sample-operating-systems',
      name: 'OS Internals Circle',
      description: 'Work through scheduling, synchronization, and virtual memory exercises.',
      subject: 'Operating Systems',
      creatorId: 'sample-os-creator',
      memberIds: const [
        'sample-os-creator',
        'sample-os-student-2',
        'sample-os-student-3',
      ],
      maxMembers: 5,
      meetingLocation: StudyGroupLocation(label: 'Systems Lab, Room 220'),
      meetingSchedule: StudyGroupMeetingSchedule(
        startsAt: DateTime.utc(2027, 1, 17, 14),
        endsAt: DateTime.utc(2027, 1, 17, 15),
      ),
      createdAt: DateTime.utc(2027, 1, 7),
    ),
    StudyGroup(
      id: 'sample-software-engineering',
      name: 'Software Engineering Project Clinic',
      description: 'Review requirements, design tradeoffs, and pull requests for course projects.',
      subject: 'Software Engineering',
      creatorId: 'sample-se-creator',
      memberIds: const [
        'sample-se-creator',
        'sample-se-student-2',
        'sample-se-student-3',
      ],
      maxMembers: 7,
      meetingLocation: StudyGroupLocation(
        label: 'Collaborative Project Studio, Room 4',
      ),
      meetingSchedule: StudyGroupMeetingSchedule(
        startsAt: DateTime.utc(2027, 1, 18, 16),
        endsAt: DateTime.utc(2027, 1, 18, 17),
      ),
      createdAt: DateTime.utc(2027, 1, 8),
    ),
    StudyGroup(
      id: 'sample-cloud-computing',
      name: 'Cloud Native Computing Circle',
      description: 'Compare deployment patterns, containers, and scalable cloud architectures.',
      subject: 'Cloud Computing',
      creatorId: 'sample-cloud-creator',
      memberIds: const [
        'sample-cloud-creator',
        'sample-cloud-student-2',
        'sample-cloud-student-3',
      ],
      maxMembers: 6,
      meetingLocation: StudyGroupLocation(label: 'Cloud Lab, Room 330'),
      meetingSchedule: StudyGroupMeetingSchedule(
        startsAt: DateTime.utc(2027, 1, 19, 15),
        endsAt: DateTime.utc(2027, 1, 19, 16),
      ),
      createdAt: DateTime.utc(2027, 1, 9),
    ),
    StudyGroup(
      id: 'sample-cybersecurity',
      name: 'Cybersecurity Practice Lab',
      description: 'Explore threat modeling and defensive security through guided lab exercises.',
      subject: 'Cybersecurity',
      creatorId: 'sample-cyber-creator',
      memberIds: const [
        'sample-cyber-creator',
        'sample-cyber-student-2',
        'sample-cyber-student-3',
        'sample-cyber-student-4',
      ],
      maxMembers: 4,
      meetingLocation: StudyGroupLocation(label: 'Cyber Range, Room 120'),
      meetingSchedule: StudyGroupMeetingSchedule(
        startsAt: DateTime.utc(2027, 1, 20, 17),
        endsAt: DateTime.utc(2027, 1, 20, 18),
      ),
      createdAt: DateTime.utc(2027, 1, 10),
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
