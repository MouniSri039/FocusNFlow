import 'package:focus_n_flow/features/study_groups/models/study_group.dart';
import 'package:focus_n_flow/features/study_groups/providers/sample_study_group_provider.dart';

SampleStudyGroupProvider focusTestGroups({
  List<String> members = const ['creator-1', 'member-1', 'member-2'],
}) => SampleStudyGroupProvider(
  initialGroups: [
    StudyGroup(
      id: 'group-1',
      name: 'Focus group',
      description: 'Test group',
      subject: 'Computing',
      creatorId: 'creator-1',
      memberIds: members,
      maxMembers: members.length,
      createdAt: DateTime.utc(2026, 1, 1),
    ),
    StudyGroup(
      id: 'group-2',
      name: 'Other group',
      description: 'Other test group',
      subject: 'Computing',
      creatorId: 'creator-2',
      memberIds: const ['creator-2', 'member-2'],
      maxMembers: 4,
      createdAt: DateTime.utc(2026, 1, 1),
    ),
  ],
);
