import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/study_groups/logic/study_group_filter.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group_draft.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group_location.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group_meeting_schedule.dart';
import 'package:focus_n_flow/features/study_groups/providers/sample_study_group_provider.dart';
import 'package:focus_n_flow/features/study_groups/providers/study_group_provider.dart';

void main() {
  final createdAt = DateTime.utc(2026, 6, 1, 12);

  group('SampleStudyGroupProvider', () {
    test('loads its in-memory sample groups', () async {
      final provider = SampleStudyGroupProvider(clock: () => createdAt);

      final groups = await provider.loadGroups();
      final ids = groups.map((group) => group.id).toSet();
      final names = groups.map((group) => group.name).toSet();
      final subjects = groups.map((group) => group.subject).toSet();
      final descriptions = groups.map((group) => group.description).toSet();

      expect(groups, hasLength(10));
      expect(groups.every((group) => group.id.startsWith('sample-')), isTrue);
      expect(ids, hasLength(groups.length));
      expect(names, hasLength(groups.length));
      expect(subjects, hasLength(groups.length));
      expect(descriptions, hasLength(groups.length));

      for (final group in groups) {
        expect(group.name.trim(), isNotEmpty);
        expect(group.description.trim(), isNotEmpty);
        expect(group.subject.trim(), isNotEmpty);
        expect(group.creatorId, isNotEmpty);
        expect(group.memberIds, contains(group.creatorId));
        expect(group.memberIds.toSet(), hasLength(group.memberIds.length));
        expect(group.maxMembers, greaterThan(0));
        expect(group.memberCount, lessThanOrEqualTo(group.maxMembers));
        expect(group.meetingLocation, isNotNull);
        expect(group.meetingSchedule, isNotNull);
        expect(
          group.meetingSchedule!.endsAt.isAfter(
            group.meetingSchedule!.startsAt,
          ),
          isTrue,
        );
      }

      expect(
        groups.map((group) => group.creatorId).toSet(),
        hasLength(groups.length),
      );
      expect(
        groups.any((group) => group.memberCount == group.maxMembers),
        isTrue,
      );
      expect(
        groups.any((group) => group.memberCount < group.maxMembers),
        isTrue,
      );
    });

    test(
      'sample catalog works with subject and availability filters',
      () async {
        final groups = await SampleStudyGroupProvider().loadGroups();
        const expectedSubjects = {
          'Mobile Application Development (MAD)',
          'Web Development',
          'Data Structures and Algorithms',
          'AI/ML',
          'Database Management Systems',
          'Computer Networks',
          'Operating Systems',
          'Software Engineering',
          'Cloud Computing',
          'Cybersecurity',
        };

        expect(groups.map((group) => group.subject).toSet(), expectedSubjects);

        for (final subject in expectedSubjects) {
          final matches = filterStudyGroups(
            groups,
            filters: StudyGroupFilters(subject: subject),
          );
          expect(matches, hasLength(1));
          expect(matches.single.subject, subject);
        }

        final openGroups = filterStudyGroups(
          groups,
          filters: StudyGroupFilters(onlyWithAvailableCapacity: true),
        );
        final groupsWithAtLeastThreeSeats = filterStudyGroups(
          groups,
          filters: StudyGroupFilters(minimumAvailableSeats: 3),
        );

        expect(openGroups, isNotEmpty);
        expect(openGroups.length, lessThan(groups.length));
        expect(
          openGroups.every((group) => group.memberCount < group.maxMembers),
          isTrue,
        );
        expect(
          groupsWithAtLeastThreeSeats.every(
            (group) => group.maxMembers - group.memberCount >= 3,
          ),
          isTrue,
        );
      },
    );

    test(
      'returns an unmodifiable group list without exposing provider state',
      () async {
        final original = _group(id: 'group-1');
        final provider = SampleStudyGroupProvider(
          initialGroups: [original],
          clock: () => createdAt,
        );

        final groups = await provider.loadGroups();
        expect(() => groups.add(_group(id: 'group-2')), throwsUnsupportedError);
        expect(await provider.loadGroups(), [original]);
      },
    );

    test('copies the initial iterable into its own state', () async {
      final source = [_group(id: 'group-1')];
      final provider = SampleStudyGroupProvider(
        initialGroups: source,
        clock: () => createdAt,
      );

      source.clear();

      expect((await provider.loadGroups()).map((group) => group.id), [
        'group-1',
      ]);
    });

    test('rejects duplicate IDs in initial groups', () {
      expect(
        () => SampleStudyGroupProvider(
          initialGroups: [
            _group(id: 'same'),
            _group(id: 'same'),
          ],
        ),
        throwsArgumentError,
      );
    });

    test('gets a group by ID and returns null when it is missing', () async {
      final group = _group(id: 'group-1');
      final provider = _provider([group]);

      expect(await provider.getGroupById(' group-1 '), same(group));
      expect(await provider.getGroupById('missing'), isNull);
    });

    test('rejects a blank group ID', () async {
      final provider = _provider([_group(id: 'group-1')]);

      await expectLater(provider.getGroupById('  '), throwsArgumentError);
    });

    test('creates a group with system fields and creator membership', () async {
      final provider = SampleStudyGroupProvider(
        initialGroups: [_group(id: 'sample-group-1')],
        clock: () => createdAt,
      );
      final draft = _draft(
        maxMembers: 3,
        meetingLocation: StudyGroupLocation(
          label: 'Library Room 5',
          campusRoomId: 'room-5',
        ),
        meetingSchedule: StudyGroupMeetingSchedule(
          startsAt: DateTime.utc(2026, 6, 2, 10),
          endsAt: DateTime.utc(2026, 6, 2, 11),
        ),
      );

      final created = await provider.createGroup(
        draft,
        creatorId: ' creator-1 ',
      );

      expect(created.id, 'sample-group-2');
      expect(created.name, draft.name);
      expect(created.description, draft.description);
      expect(created.subject, draft.subject);
      expect(created.creatorId, 'creator-1');
      expect(created.memberIds, ['creator-1']);
      expect(created.maxMembers, 3);
      expect(created.meetingLocation, same(draft.meetingLocation));
      expect(created.meetingSchedule, same(draft.meetingSchedule));
      expect(created.createdAt, createdAt);
      expect(await provider.getGroupById(created.id), same(created));
    });

    test('rejects a blank creator ID when creating a group', () async {
      final provider = _provider([]);

      await expectLater(
        provider.createGroup(_draft(), creatorId: '  '),
        throwsArgumentError,
      );
      expect(await provider.loadGroups(), isEmpty);
    });

    test('joins a group by returning a new immutable group instance', () async {
      final original = _group(id: 'open', maxMembers: 3);
      final provider = _provider([original]);

      final updated = await provider.joinGroup('open', userId: 'new-member');

      expect(updated, isNot(same(original)));
      expect(updated.memberIds, ['creator-1', 'member-1', 'new-member']);
      expect(updated.memberCount, 3);
      expect(original.memberIds, ['creator-1', 'member-1']);
      expect(await provider.getGroupById('open'), same(updated));
    });

    test(
      'makes duplicate joins idempotent when the first join fills the group',
      () async {
        final original = _group(
          id: 'full',
          memberIds: const ['creator-1', 'member-1'],
          maxMembers: 3,
        );
        final provider = _provider([original]);

        final firstResult = await provider.joinGroup(
          'full',
          userId: 'new-member',
        );
        final retryResult = await provider.joinGroup(
          'full',
          userId: 'new-member',
        );

        expect(firstResult, isNot(same(original)));
        expect(retryResult, same(firstResult));
        expect(retryResult.memberIds, ['creator-1', 'member-1', 'new-member']);
      },
    );

    test('rejects joining a full group without changing it', () async {
      final fullGroup = _group(
        id: 'full',
        memberIds: const ['creator-1', 'member-1'],
        maxMembers: 2,
      );
      final provider = _provider([fullGroup]);

      await expectLater(
        provider.joinGroup('full', userId: 'new-member'),
        throwsA(isA<StudyGroupFullException>()),
      );
      expect(await provider.getGroupById('full'), same(fullGroup));
    });

    test(
      'leaves a group by returning a new instance without the member',
      () async {
        final original = _group(id: 'group-1');
        final provider = _provider([original]);

        final updated = await provider.leaveGroup(
          'group-1',
          userId: 'member-1',
        );

        expect(updated, isNot(same(original)));
        expect(updated.memberIds, ['creator-1']);
        expect(original.memberIds, ['creator-1', 'member-1']);
        expect(await provider.getGroupById('group-1'), same(updated));
      },
    );

    test('rejects leaving a group when the user is not a member', () async {
      final group = _group(id: 'group-1');
      final provider = _provider([group]);

      await expectLater(
        provider.leaveGroup('group-1', userId: 'outsider'),
        throwsA(isA<StudyGroupNotMemberException>()),
      );
      expect(await provider.getGroupById('group-1'), same(group));
    });

    test('rejects creator departure and preserves the group', () async {
      final group = _group(id: 'group-1');
      final provider = _provider([group]);

      await expectLater(
        provider.leaveGroup('group-1', userId: 'creator-1'),
        throwsA(isA<StudyGroupCreatorCannotLeaveException>()),
      );
      expect(await provider.getGroupById('group-1'), same(group));
    });

    test(
      'reports missing group IDs clearly for membership operations',
      () async {
        final provider = _provider([]);

        await expectLater(
          provider.joinGroup('missing', userId: 'user-1'),
          throwsA(isA<StudyGroupNotFoundException>()),
        );
        await expectLater(
          provider.leaveGroup('missing', userId: 'user-1'),
          throwsA(isA<StudyGroupNotFoundException>()),
        );
      },
    );

    test('rejects blank IDs for membership operations', () async {
      final provider = _provider([_group(id: 'group-1')]);

      await expectLater(
        provider.joinGroup(' ', userId: 'user-1'),
        throwsArgumentError,
      );
      await expectLater(
        provider.joinGroup('group-1', userId: ' '),
        throwsArgumentError,
      );
      await expectLater(
        provider.leaveGroup('group-1', userId: ' '),
        throwsArgumentError,
      );
    });
  });
}

SampleStudyGroupProvider _provider(Iterable<StudyGroup> groups) {
  return SampleStudyGroupProvider(
    initialGroups: groups,
    clock: () => DateTime.utc(2026, 6, 1, 12),
  );
}

StudyGroupDraft _draft({
  int maxMembers = 4,
  StudyGroupLocation? meetingLocation,
  StudyGroupMeetingSchedule? meetingSchedule,
}) {
  return StudyGroupDraft(
    name: 'Chemistry Study Group',
    description: 'Review chemistry together.',
    subject: 'CHEM 101',
    maxMembers: maxMembers,
    meetingLocation: meetingLocation,
    meetingSchedule: meetingSchedule,
  );
}

StudyGroup _group({
  required String id,
  String creatorId = 'creator-1',
  Iterable<String> memberIds = const ['creator-1', 'member-1'],
  int maxMembers = 4,
}) {
  return StudyGroup(
    id: id,
    name: 'Test Group',
    description: 'A test group.',
    subject: 'TEST 100',
    creatorId: creatorId,
    memberIds: memberIds,
    maxMembers: maxMembers,
    createdAt: DateTime.utc(2026, 1, 1),
  );
}
