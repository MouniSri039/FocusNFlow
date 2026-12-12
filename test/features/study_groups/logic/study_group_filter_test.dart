import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/study_groups/logic/study_group_filter.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group.dart';

void main() {
  final groups = [
    _group(
      id: 'g1',
      name: 'Calculus Workshop',
      subject: 'MATH 201',
      description: 'Practice derivatives and integrals.',
      creatorId: 'alice',
      memberIds: const ['alice', 'bob'],
      maxMembers: 4,
    ),
    _group(
      id: 'g2',
      name: 'Biology Circle',
      subject: 'BIO 110',
      description: 'Review lab concepts together.',
      creatorId: 'carol',
      memberIds: const ['carol', 'alice'],
      maxMembers: 2,
    ),
    _group(
      id: 'g3',
      name: 'History Reading Group',
      subject: 'HIST 300',
      description: 'Discuss medieval texts.',
      creatorId: 'dave',
      memberIds: const ['dave'],
      maxMembers: 4,
    ),
    _group(
      id: 'g4',
      name: 'Literature Lab',
      subject: 'ENG 210',
      description: 'Read and analyze poetry.',
      creatorId: 'erin',
      memberIds: const ['erin', 'frank', 'grace'],
      maxMembers: 3,
    ),
  ];

  group('filterStudyGroups search', () {
    test('searches by group name', () {
      final result = filterStudyGroups(
        groups,
        filters: StudyGroupFilters(searchQuery: 'calculus'),
      );

      expect(result.map((group) => group.id), ['g1']);
    });

    test('searches by subject', () {
      final result = filterStudyGroups(
        groups,
        filters: StudyGroupFilters(searchQuery: 'bio 110'),
      );

      expect(result.map((group) => group.id), ['g2']);
    });

    test('searches by description', () {
      final result = filterStudyGroups(
        groups,
        filters: StudyGroupFilters(searchQuery: 'medieval texts'),
      );

      expect(result.map((group) => group.id), ['g3']);
    });

    test('search is case-insensitive and trims surrounding whitespace', () {
      final result = filterStudyGroups(
        groups,
        filters: StudyGroupFilters(searchQuery: '  CALCULUS WORKSHOP  '),
      );

      expect(result.map((group) => group.id), ['g1']);
    });

    test('null or blank search text does not filter groups', () {
      for (final query in [null, '', '   ']) {
        final result = filterStudyGroups(
          groups,
          filters: StudyGroupFilters(searchQuery: query),
        );

        expect(
          result.map((group) => group.id),
          groups.map((group) => group.id),
        );
      }
    });
  });

  group('filterStudyGroups criteria', () {
    test('matches subject exactly without case sensitivity', () {
      final result = filterStudyGroups(
        groups,
        filters: StudyGroupFilters(subject: ' math 201 '),
      );

      expect(result.map((group) => group.id), ['g1']);
    });

    test('filters by minimum available seats, including zero', () {
      final groupsWithTwoOrMoreSeats = filterStudyGroups(
        groups,
        filters: StudyGroupFilters(minimumAvailableSeats: 2),
      );
      final withZeroSeatMinimum = filterStudyGroups(
        groups,
        filters: StudyGroupFilters(minimumAvailableSeats: 0),
      );

      expect(groupsWithTwoOrMoreSeats.map((group) => group.id), ['g1', 'g3']);
      expect(
        withZeroSeatMinimum.map((group) => group.id),
        groups.map((group) => group.id),
      );
    });

    test(
      'uses the persisted aggregate count when the visible roster is partial',
      () {
        final group = _group(
          id: 'private-roster',
          name: 'Private Roster',
          subject: 'CS 101',
          description: 'Roster is private.',
          creatorId: 'creator',
          memberIds: const ['creator', 'viewer'],
          memberCount: 4,
          maxMembers: 5,
        );

        expect(group.memberCount, 4);
        expect(
          filterStudyGroups([
            group,
          ], filters: StudyGroupFilters(minimumAvailableSeats: 2)),
          isEmpty,
        );
        expect(
          filterStudyGroups([
            group,
          ], filters: StudyGroupFilters(minimumAvailableSeats: 1)),
          [group],
        );
      },
    );

    test(
      'zero available seats meet a zero threshold but not a positive one',
      () {
        final zeroThreshold = filterStudyGroups([
          groups[1],
          groups[3],
        ], filters: StudyGroupFilters(minimumAvailableSeats: 0));
        final oneSeatThreshold = filterStudyGroups([
          groups[1],
          groups[3],
        ], filters: StudyGroupFilters(minimumAvailableSeats: 1));

        expect(zeroThreshold.map((group) => group.id), ['g2', 'g4']);
        expect(oneSeatThreshold, isEmpty);
      },
    );

    test('filters groups joined by the specified user', () {
      final joinedByAlice = filterStudyGroups(
        groups,
        filters: StudyGroupFilters(joinedByUserId: ' alice '),
      );
      final joinedByNobody = filterStudyGroups(
        groups,
        filters: StudyGroupFilters(joinedByUserId: 'nobody'),
      );

      expect(joinedByAlice.map((group) => group.id), ['g1', 'g2']);
      expect(joinedByNobody, isEmpty);
    });

    test('excludes groups the specified user has not joined', () {
      final notJoinedByAlice = filterStudyGroups(
        groups,
        filters: StudyGroupFilters(
          searchQuery: 'history',
          joinedByUserId: 'alice',
        ),
      );

      expect(notJoinedByAlice, isEmpty);
    });

    test('filters out full groups when available capacity is required', () {
      final result = filterStudyGroups(
        groups,
        filters: StudyGroupFilters(onlyWithAvailableCapacity: true),
      );

      expect(result.map((group) => group.id), ['g1', 'g3']);
    });

    test(
      'combines search, subject, seat, membership, and capacity filters',
      () {
        final result = filterStudyGroups(
          groups,
          filters: StudyGroupFilters(
            searchQuery: '  reading ',
            subject: 'hist 300',
            minimumAvailableSeats: 3,
            joinedByUserId: 'dave',
            onlyWithAvailableCapacity: true,
          ),
        );

        expect(result.map((group) => group.id), ['g3']);
      },
    );

    test('returns an empty list for empty input', () {
      final result = filterStudyGroups(const [], filters: StudyGroupFilters());

      expect(result, isEmpty);
    });

    test('returns an empty list when no group matches', () {
      final result = filterStudyGroups(
        groups,
        filters: StudyGroupFilters(subject: 'PHYS 999'),
      );

      expect(result, isEmpty);
    });

    test('no filters return all groups in original order', () {
      final result = filterStudyGroups(groups, filters: StudyGroupFilters());

      expect(result.map((group) => group.id), ['g1', 'g2', 'g3', 'g4']);
      expect(identical(result, groups), isFalse);
    });

    test('does not mutate the input list', () {
      final input = List<StudyGroup>.of(groups);

      filterStudyGroups(
        input,
        filters: StudyGroupFilters(
          searchQuery: 'study',
          onlyWithAvailableCapacity: true,
        ),
      );

      expect(input.map((group) => group.id), ['g1', 'g2', 'g3', 'g4']);
    });
  });

  group('StudyGroupFilters validation', () {
    test('rejects a blank subject filter', () {
      expect(() => StudyGroupFilters(subject: '  '), throwsArgumentError);
    });

    test('rejects a blank joined user ID', () {
      expect(
        () => StudyGroupFilters(joinedByUserId: '  '),
        throwsArgumentError,
      );
    });

    test('rejects a negative minimum available seat count', () {
      expect(
        () => StudyGroupFilters(minimumAvailableSeats: -1),
        throwsArgumentError,
      );
    });
  });
}

StudyGroup _group({
  required String id,
  required String name,
  required String subject,
  required String description,
  required String creatorId,
  required Iterable<String> memberIds,
  int? memberCount,
  required int maxMembers,
}) {
  return StudyGroup(
    id: id,
    name: name,
    subject: subject,
    description: description,
    creatorId: creatorId,
    memberIds: memberIds,
    memberCount: memberCount,
    maxMembers: maxMembers,
    createdAt: DateTime.utc(2026, 1, 1),
  );
}
