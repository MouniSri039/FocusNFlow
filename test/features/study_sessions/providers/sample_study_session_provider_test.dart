import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group_meeting_schedule.dart';
import 'package:focus_n_flow/features/study_groups/providers/sample_study_group_provider.dart';
import 'package:focus_n_flow/features/study_sessions/models/study_session.dart';
import 'package:focus_n_flow/features/study_sessions/models/study_session_draft.dart';
import 'package:focus_n_flow/features/study_sessions/providers/sample_study_session_provider.dart';
import 'package:focus_n_flow/features/study_sessions/providers/study_session_provider.dart';

void main() {
  final now = DateTime.utc(2026, 12, 10, 12);

  test(
    'separates group sessions and returns immutable sorted snapshots',
    () async {
      final provider = _provider(
        initialSessions: [
          _session('later', 'group-a', DateTime.utc(2027, 1, 2)),
          _session('other', 'group-b', DateTime.utc(2027, 1, 1)),
          _session('earlier', 'group-a', DateTime.utc(2027, 1, 1)),
        ],
      );
      final sessions = await provider
          .watchSessions('group-a', userId: 'member-a')
          .first;
      expect(sessions.map((session) => session.id), ['earlier', 'later']);
      expect(() => sessions.clear(), throwsUnsupportedError);
      expect(
        await provider.watchSessions('group-b', userId: 'member-b').first,
        hasLength(1),
      );
    },
  );

  test(
    'sample provider has clearly identified in-memory demonstration sessions',
    () async {
      final groups = SampleStudyGroupProvider();
      final provider = SampleStudySessionProvider(studyGroupProvider: groups);
      final sessions = await provider
          .watchSessions(
            'sample-data-structures',
            userId: 'sample-dsa-student-2',
          )
          .first;
      expect(sessions, isNotEmpty);
      expect(
        sessions.every((session) => session.id.startsWith('sample-session-')),
        isTrue,
      );
    },
  );

  test('creates a session for a member and publishes an update', () async {
    final provider = _provider(clock: () => now);
    final iterator = StreamIterator(
      provider.watchSessions('group-a', userId: 'member-a'),
    );
    addTearDown(iterator.cancel);
    expect(await iterator.moveNext(), isTrue);
    expect(iterator.current, isEmpty);
    final nextSnapshot = iterator.moveNext();
    final created = await provider.createSession(
      'group-a',
      _draft(location: '  Library  '),
      userId: 'member-a',
    );
    expect(await nextSnapshot, isTrue);
    expect(iterator.current.single, same(created));
    expect(created.createdById, 'member-a');
    expect(created.createdAt, now);
    expect(created.location!.label, 'Library');
  });

  test('rejects nonmembers and missing groups for reads and writes', () async {
    final provider = _provider();
    await expectLater(
      provider.watchSessions('group-a', userId: 'outsider').first,
      throwsA(isA<StudySessionUnauthorizedException>()),
    );
    await expectLater(
      provider.createSession('group-a', _draft(), userId: 'outsider'),
      throwsA(isA<StudySessionUnauthorizedException>()),
    );
    await expectLater(
      provider.watchSessions('missing', userId: 'x').first,
      throwsA(isA<StudySessionGroupNotFoundException>()),
    );
    await expectLater(
      provider.getSessionById('missing', 's', userId: 'x'),
      throwsA(isA<StudySessionGroupNotFoundException>()),
    );
  });

  test('rejects blank identity and nonfuture create', () async {
    final provider = _provider(clock: () => now);
    await expectLater(
      provider.createSession('group-a', _draft(), userId: ' '),
      throwsArgumentError,
    );
    await expectLater(
      provider.createSession(
        'group-a',
        _draft(startsAt: now, endsAt: now.add(const Duration(hours: 1))),
        userId: 'member-a',
      ),
      throwsArgumentError,
    );
  });

  test(
    'only creator can edit; update preserves ID and creation time',
    () async {
      final original = _session(
        's',
        'group-a',
        now.add(const Duration(days: 2)),
        creator: 'member-a',
      );
      final provider = _provider(initialSessions: [original], clock: () => now);
      await expectLater(
        provider.updateSession('group-a', 's', _draft(), userId: 'member-b'),
        throwsA(isA<StudySessionCreatorOnlyException>()),
      );
      final updated = await provider.updateSession(
        'group-a',
        's',
        _draft(title: 'Updated'),
        userId: 'member-a',
      );
      expect(updated.id, original.id);
      expect(updated.createdAt, original.createdAt);
      expect(updated.updatedAt, now);
      expect(updated.title, 'Updated');
    },
  );

  test(
    'current membership is required for lookup, edit, and cancellation',
    () async {
      final original = _session(
        's',
        'group-a',
        now.add(const Duration(days: 2)),
        creator: 'outsider',
      );
      final provider = _provider(initialSessions: [original], clock: () => now);
      await expectLater(
        provider.getSessionById('group-a', 's', userId: 'outsider'),
        throwsA(isA<StudySessionUnauthorizedException>()),
      );
      await expectLater(
        provider.updateSession('group-a', 's', _draft(), userId: 'outsider'),
        throwsA(isA<StudySessionUnauthorizedException>()),
      );
      await expectLater(
        provider.cancelSession('group-a', 's', userId: 'outsider'),
        throwsA(isA<StudySessionUnauthorizedException>()),
      );
    },
  );

  test(
    'denies editing past or cancelled sessions and duplicate cancellation',
    () async {
      final past = _session(
        'past',
        'group-a',
        now.subtract(const Duration(days: 1)),
      );
      final cancelled = _session(
        'cancelled',
        'group-a',
        now.add(const Duration(days: 1)),
        cancelledAt: now,
      );
      final provider = _provider(
        initialSessions: [past, cancelled],
        clock: () => now,
      );
      await expectLater(
        provider.updateSession(
          'group-a',
          'past',
          _draft(),
          userId: 'creator-a',
        ),
        throwsA(isA<StudySessionPastException>()),
      );
      await expectLater(
        provider.updateSession(
          'group-a',
          'cancelled',
          _draft(),
          userId: 'creator-a',
        ),
        throwsA(isA<StudySessionCancelledException>()),
      );
      await expectLater(
        provider.cancelSession('group-a', 'cancelled', userId: 'creator-a'),
        throwsA(isA<StudySessionAlreadyCancelledException>()),
      );
    },
  );

  test('denies cancellation of a past session', () async {
    final past = _session(
      'past-cancel',
      'group-a',
      now.subtract(const Duration(days: 1)),
    );
    final provider = _provider(initialSessions: [past], clock: () => now);

    await expectLater(
      provider.cancelSession('group-a', 'past-cancel', userId: 'creator-a'),
      throwsA(isA<StudySessionPastException>()),
    );
    expect(
      await provider.getSessionById(
        'group-a',
        'past-cancel',
        userId: 'member-a',
      ),
      same(past),
    );
  });

  test('cancellation retains the record and only creator may cancel', () async {
    final provider = _provider(
      initialSessions: [
        _session('s', 'group-a', now.add(const Duration(days: 1))),
      ],
      clock: () => now,
    );
    await expectLater(
      provider.cancelSession('group-a', 's', userId: 'member-a'),
      throwsA(isA<StudySessionCreatorOnlyException>()),
    );
    final cancelled = await provider.cancelSession(
      'group-a',
      's',
      userId: 'creator-a',
    );
    expect(cancelled.isCancelled, isTrue);
    expect(cancelled.cancelledAt, now);
    expect(
      await provider.getSessionById('group-a', 's', userId: 'member-a'),
      same(cancelled),
    );
    expect(await provider.watchSessions('group-a', userId: 'member-a').first, [
      cancelled,
    ]);
  });

  test(
    'rejects session lookup in the wrong group and unknown IDs for mutation',
    () async {
      final provider = _provider(
        initialSessions: [
          _session('s', 'group-a', now.add(const Duration(days: 1))),
        ],
        clock: () => now,
      );
      expect(
        await provider.getSessionById('group-b', 's', userId: 'member-b'),
        isNull,
      );
      await expectLater(
        provider.cancelSession('group-a', 'unknown', userId: 'creator-a'),
        throwsA(isA<StudySessionNotFoundException>()),
      );
    },
  );

  test(
    'active stream revokes access after member leaves without session update',
    () async {
      final groups = _groups();
      final provider = SampleStudySessionProvider(
        studyGroupProvider: groups,
        initialSessions: const [],
        clock: () => now,
        membershipCheckInterval: const Duration(milliseconds: 10),
      );
      final iterator = StreamIterator(
        provider.watchSessions('group-a', userId: 'member-a'),
      );
      addTearDown(iterator.cancel);
      expect(await iterator.moveNext(), isTrue);
      final deniedNext = iterator.moveNext();
      await groups.leaveGroup('group-a', userId: 'member-a');
      await expectLater(
        deniedNext,
        throwsA(isA<StudySessionUnauthorizedException>()),
      );
    },
  );

  test(
    'cancelling one listener keeps another listener active and cleans up last',
    () async {
      final provider = _provider(clock: () => now);
      final first = StreamIterator(
        provider.watchSessions('group-a', userId: 'member-a'),
      );
      final second = StreamIterator(
        provider.watchSessions('group-a', userId: 'member-a'),
      );
      addTearDown(first.cancel);
      addTearDown(second.cancel);
      expect(await first.moveNext(), isTrue);
      expect(await second.moveNext(), isTrue);

      await first.cancel();
      final nextSnapshot = second.moveNext();
      await provider.createSession('group-a', _draft(), userId: 'member-a');
      expect(await nextSnapshot, isTrue);
      expect(second.current, hasLength(1));

      await second.cancel();
      expect(
        await provider.watchSessions('group-a', userId: 'member-a').first,
        hasLength(1),
      );
    },
  );

  test(
    'membership polling stops when its stream subscription is cancelled',
    () async {
      final groups = _CountingGroups();
      final provider = SampleStudySessionProvider(
        studyGroupProvider: groups,
        initialSessions: const [],
        clock: () => now,
        membershipCheckInterval: const Duration(milliseconds: 8),
      );
      final iterator = StreamIterator(
        provider.watchSessions('group-a', userId: 'member-a'),
      );
      expect(await iterator.moveNext(), isTrue);
      final checksAtStart = groups.groupReadCount;
      await iterator.cancel();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(groups.groupReadCount, checksAtStart);
    },
  );

  test('rejects duplicate sample IDs', () {
    final session = _session(
      'same',
      'group-a',
      now.add(const Duration(days: 1)),
    );
    expect(
      () => _provider(initialSessions: [session, session]),
      throwsArgumentError,
    );
  });
}

SampleStudySessionProvider _provider({
  Iterable<StudySession>? initialSessions = const [],
  DateTime Function()? clock,
}) => SampleStudySessionProvider(
  studyGroupProvider: _groups(),
  initialSessions: initialSessions,
  clock: clock,
);

SampleStudyGroupProvider _groups() => SampleStudyGroupProvider(
  initialGroups: [
    _group('group-a', 'creator-a', ['creator-a', 'member-a', 'member-b']),
    _group('group-b', 'creator-b', ['creator-b', 'member-b']),
  ],
);

StudyGroup _group(String id, String creator, List<String> members) =>
    StudyGroup(
      id: id,
      name: id,
      description: 'Group description',
      subject: 'Computing',
      creatorId: creator,
      memberIds: members,
      maxMembers: 5,
      createdAt: DateTime.utc(2026),
    );

StudySession _session(
  String id,
  String groupId,
  DateTime startsAt, {
  String creator = 'creator-a',
  DateTime? cancelledAt,
}) => StudySession(
  id: id,
  groupId: groupId,
  title: 'Session $id',
  description: 'Description',
  createdById: creator,
  schedule: StudyGroupMeetingSchedule(
    startsAt: startsAt,
    endsAt: startsAt.add(const Duration(hours: 1)),
  ),
  createdAt: DateTime.utc(2026, 12, 1),
  updatedAt: DateTime.utc(2026, 12, 1),
  cancelledAt: cancelledAt,
);

StudySessionDraft _draft({
  String title = 'Review',
  DateTime? startsAt,
  DateTime? endsAt,
  String? location,
}) {
  final start = startsAt ?? DateTime.utc(2026, 12, 11, 12);
  return StudySessionDraft(
    title: title,
    description: 'Prepare together',
    startsAt: start,
    endsAt: endsAt ?? start.add(const Duration(hours: 1)),
    location: location,
  );
}

class _CountingGroups extends SampleStudyGroupProvider {
  _CountingGroups()
    : super(
        initialGroups: [
          _group('group-a', 'creator-a', ['creator-a', 'member-a']),
        ],
      );

  int groupReadCount = 0;

  @override
  Future<StudyGroup?> getGroupById(String groupId) {
    groupReadCount++;
    return super.getGroupById(groupId);
  }
}
