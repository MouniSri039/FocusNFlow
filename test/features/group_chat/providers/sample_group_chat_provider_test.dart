import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/group_chat/models/chat_message.dart';
import 'package:focus_n_flow/features/group_chat/providers/group_chat_provider.dart';
import 'package:focus_n_flow/features/group_chat/providers/sample_group_chat_provider.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group.dart';
import 'package:focus_n_flow/features/study_groups/providers/sample_study_group_provider.dart';

void main() {
  group('SampleGroupChatProvider', () {
    test('keeps conversation messages separate by group', () async {
      final provider = _provider();

      final groupAInitial = await provider
          .watchMessages('group-a', userId: 'student-1')
          .first;
      expect(groupAInitial, isEmpty);
      await provider.sendMessage(
        'group-a',
        userId: 'student-1',
        text: 'Only for group A',
      );

      expect(
        await provider.watchMessages('group-a', userId: 'student-1').first,
        hasLength(1),
      );
      expect(
        await provider.watchMessages('group-b', userId: 'student-2').first,
        isEmpty,
      );
    });

    test('emits messages in chronological order', () async {
      final later = _message('later', 'group-a', 'student-1', 12);
      final earlier = _message('earlier', 'group-a', 'student-2', 10);
      final provider = _provider(initialMessages: [later, earlier]);

      final messages = await provider
          .watchMessages('group-a', userId: 'student-1')
          .first;

      expect(messages.map((message) => message.id), ['earlier', 'later']);
    });

    test('emits an updated immutable snapshot after sending', () async {
      final provider = _provider(clock: () => DateTime.utc(2026, 12, 10, 11));
      final iterator = StreamIterator(
        provider.watchMessages('group-a', userId: 'student-1'),
      );
      addTearDown(iterator.cancel);

      expect(await iterator.moveNext(), isTrue);
      final initialMessages = iterator.current;
      expect(initialMessages, isEmpty);
      expect(
        () => initialMessages.add(_message('bad', 'group-a', 'student-1', 9)),
        throwsUnsupportedError,
      );

      final nextSnapshot = iterator.moveNext();
      final sent = await provider.sendMessage(
        'group-a',
        userId: 'student-1',
        text: '  Reviewing the notes now.  ',
      );

      expect(await nextSnapshot, isTrue);
      expect(iterator.current, hasLength(1));
      expect(iterator.current.single, same(sent));
      expect(sent.text, 'Reviewing the notes now.');
      expect(sent.createdAt, DateTime.utc(2026, 12, 10, 11));
      expect(sent.senderId, 'student-1');
    });

    test(
      'includes clearly identified sample messages in sample groups',
      () async {
        final studyGroups = SampleStudyGroupProvider();
        final provider = SampleGroupChatProvider(
          studyGroupProvider: studyGroups,
        );

        final messages = await provider
            .watchMessages(
              'sample-data-structures',
              userId: 'sample-dsa-student-2',
            )
            .first;

        expect(messages, hasLength(2));
        expect(
          messages.every((message) => message.id.startsWith('sample-chat-')),
          isTrue,
        );
        expect(messages.first.text, contains('Welcome!'));
      },
    );

    test('rejects blank messages', () async {
      final provider = _provider();

      await expectLater(
        provider.sendMessage('group-a', userId: 'student-1', text: ' \n '),
        throwsArgumentError,
      );
    });

    test('rejects missing groups for reads and sends', () async {
      final provider = SampleGroupChatProvider(
        studyGroupProvider: SampleStudyGroupProvider(initialGroups: const []),
        initialMessages: const [],
      );

      await expectLater(
        provider.watchMessages('missing-group', userId: 'student-1').first,
        throwsA(isA<GroupChatGroupNotFoundException>()),
      );
      await expectLater(
        provider.sendMessage(
          'missing-group',
          userId: 'student-1',
          text: 'Hello',
        ),
        throwsA(isA<GroupChatGroupNotFoundException>()),
      );
    });

    test('rejects nonmembers for reads and sends', () async {
      final provider = _provider();

      await expectLater(
        provider.watchMessages('group-a', userId: 'outsider').first,
        throwsA(isA<GroupChatUnauthorizedException>()),
      );
      await expectLater(
        provider.sendMessage('group-a', userId: 'outsider', text: 'Hello'),
        throwsA(isA<GroupChatUnauthorizedException>()),
      );
    });

    test(
      'active stream stops emitting after its user leaves the group',
      () async {
        final studyGroups = _studyGroupProvider();
        final provider = SampleGroupChatProvider(
          studyGroupProvider: studyGroups,
          initialMessages: const [],
          membershipCheckInterval: const Duration(milliseconds: 10),
        );
        final iterator = StreamIterator(
          provider.watchMessages('group-a', userId: 'student-1'),
        );
        addTearDown(iterator.cancel);

        expect(await iterator.moveNext(), isTrue);
        final forbiddenNextSnapshot = iterator.moveNext();
        await studyGroups.leaveGroup('group-a', userId: 'student-1');

        await expectLater(
          forbiddenNextSnapshot,
          throwsA(isA<GroupChatUnauthorizedException>()),
        );
        await expectLater(
          provider.sendMessage(
            'group-a',
            userId: 'student-1',
            text: 'A message after leaving.',
          ),
          throwsA(isA<GroupChatUnauthorizedException>()),
        );
      },
    );

    test('rejects duplicate IDs in initial sample messages', () {
      final duplicate = _message('duplicate', 'group-a', 'student-1', 9);
      expect(
        () => _provider(initialMessages: [duplicate, duplicate]),
        throwsArgumentError,
      );
    });
  });
}

SampleGroupChatProvider _provider({
  Iterable<ChatMessage>? initialMessages = const [],
  DateTime Function()? clock,
}) {
  return SampleGroupChatProvider(
    studyGroupProvider: _studyGroupProvider(),
    initialMessages: initialMessages,
    clock: clock,
  );
}

SampleStudyGroupProvider _studyGroupProvider() {
  return SampleStudyGroupProvider(
    initialGroups: [
      _group('group-a', 'creator-a', ['creator-a', 'student-1']),
      _group('group-b', 'creator-b', ['creator-b', 'student-2']),
    ],
  );
}

StudyGroup _group(String id, String creator, Iterable<String> members) {
  return StudyGroup(
    id: id,
    name: 'Study group $id',
    description: 'Sample test group.',
    subject: 'Computer Science',
    creatorId: creator,
    memberIds: members,
    maxMembers: 5,
    createdAt: DateTime.utc(2026, 12, 1),
  );
}

ChatMessage _message(String id, String groupId, String senderId, int hour) {
  return ChatMessage(
    id: id,
    groupId: groupId,
    senderId: senderId,
    text: 'Message $id',
    createdAt: DateTime.utc(2026, 12, 10, hour),
  );
}
