import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/group_chat/models/chat_message.dart';
import 'package:focus_n_flow/features/group_chat/providers/group_chat_provider.dart';
import 'package:focus_n_flow/features/group_chat/providers/sample_group_chat_provider.dart';
import 'package:focus_n_flow/features/group_chat/screens/group_chat_screen.dart';
import 'package:focus_n_flow/features/study_groups/models/study_group.dart';
import 'package:focus_n_flow/features/study_groups/providers/sample_study_group_provider.dart';

void main() {
  testWidgets('shows loading, empty and demonstration states', (tester) async {
    final provider = _FakeGroupChatProvider();
    await _pumpChat(tester, provider);

    expect(find.byKey(const ValueKey('group-chat-loading')), findsOneWidget);
    expect(find.text('Operating Systems Study Circle'), findsOneWidget);
    expect(
      find.text(
        'DEMO CHAT \u00B7 In-memory sample data. Messages are not persistent.',
      ),
      findsOneWidget,
    );

    provider.emit(const []);
    await tester.pumpAndSettle();

    expect(find.text('No messages yet'), findsOneWidget);
    expect(
      find.text('Start the conversation with your study group.'),
      findsOneWidget,
    );
  });

  testWidgets('renders populated messages in chronological order', (
    tester,
  ) async {
    final provider = _FakeGroupChatProvider();
    await _pumpChat(tester, provider);
    provider.emit([
      _message('message-later', 'member-2', DateTime.utc(2026, 12, 10, 16)),
      _message(
        'message-earlier',
        'current-user',
        DateTime.utc(2026, 12, 10, 15),
      ),
    ]);
    await tester.pumpAndSettle();

    final earlierPosition = tester.getTopLeft(
      find.byKey(const ValueKey('chat-message-bubble-message-earlier')),
    );
    final laterPosition = tester.getTopLeft(
      find.byKey(const ValueKey('chat-message-bubble-message-later')),
    );
    expect(earlierPosition.dy, lessThan(laterPosition.dy));
    expect(find.text('You'), findsOneWidget);
    expect(find.text('member-2'), findsOneWidget);
    expect(find.text('Message message-earlier'), findsOneWidget);
    expect(find.text('Message message-later'), findsOneWidget);
  });

  testWidgets('sends a message and renders the provider stream update', (
    tester,
  ) async {
    final provider = _FakeGroupChatProvider();
    await _pumpChat(tester, provider);
    provider.emit(const []);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('chat-message-input')),
      '  I will review the notes.  ',
    );
    await tester.tap(find.byKey(const ValueKey('chat-send-button')));
    await tester.pumpAndSettle();

    expect(provider.sendCalls, 1);
    expect(provider.lastGroupId, 'group-1');
    expect(provider.lastUserId, 'current-user');
    expect(provider.lastText, 'I will review the notes.');
    expect(find.text('I will review the notes.'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('chat-message-input')))
          .controller!
          .text,
      isEmpty,
    );
  });

  testWidgets('prevents blank messages without calling the provider', (
    tester,
  ) async {
    final provider = _FakeGroupChatProvider();
    await _pumpChat(tester, provider);
    provider.emit(const []);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('chat-message-input')),
      '  \n ',
    );
    await tester.tap(find.byKey(const ValueKey('chat-send-button')));
    await tester.pumpAndSettle();

    expect(provider.sendCalls, 0);
    expect(find.text('Message cannot be blank.'), findsOneWidget);
  });

  testWidgets('shows send failure and retains the draft', (tester) async {
    final provider = _FakeGroupChatProvider(
      onSend: (_, _, _) async => throw StateError('temporary failure'),
    );
    await _pumpChat(tester, provider);
    provider.emit(const []);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('chat-message-input')),
      'Keep this draft',
    );
    await tester.tap(find.byKey(const ValueKey('chat-send-button')));
    await tester.pumpAndSettle();

    expect(
      find.text('Could not send your message. Please try again.'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('chat-message-input')))
          .controller!
          .text,
      'Keep this draft',
    );
  });

  testWidgets('prevents duplicate sends while one is pending', (tester) async {
    final completer = Completer<ChatMessage>();
    final provider = _FakeGroupChatProvider(
      onSend: (groupId, userId, text) => completer.future,
    );
    await _pumpChat(tester, provider);
    provider.emit(const []);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('chat-message-input')),
      'One send only',
    );

    final sendButton = find.byKey(const ValueKey('chat-send-button'));
    await tester.tap(sendButton);
    await tester.pump();
    await tester.tap(sendButton, warnIfMissed: false);
    await tester.pump();

    expect(provider.sendCalls, 1);
    expect(tester.widget<IconButton>(sendButton).onPressed, isNull);
    completer.complete(
      _message('sent-once', 'current-user', DateTime.utc(2026, 12, 10, 17)),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('chat-message-input')))
          .controller!
          .text,
      isEmpty,
    );
  });

  testWidgets('shows a clear unauthorized state and hides the composer', (
    tester,
  ) async {
    final provider = _FakeGroupChatProvider();
    await _pumpChat(tester, provider);
    provider.emitError(
      const GroupChatUnauthorizedException('group-1', 'current-user'),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Only current study group members can view this conversation.'),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('group-chat-unauthorized')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('chat-message-input')), findsNothing);
  });

  testWidgets('direct navigation by a nonmember is denied by real provider', (
    tester,
  ) async {
    final studyGroups = SampleStudyGroupProvider(initialGroups: [_group()]);
    final provider = SampleGroupChatProvider(
      studyGroupProvider: studyGroups,
      initialMessages: const [],
    );
    await _pumpAuthorizedChat(
      tester,
      provider: provider,
      currentUserId: 'outsider',
    );

    expect(
      find.byKey(const ValueKey('group-chat-unauthorized')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('chat-message-input')), findsNothing);
  });

  testWidgets('a member who leaves cannot reopen group chat', (tester) async {
    final studyGroups = SampleStudyGroupProvider(initialGroups: [_group()]);
    final provider = SampleGroupChatProvider(
      studyGroupProvider: studyGroups,
      initialMessages: const [],
    );
    await studyGroups.leaveGroup('group-1', userId: 'current-user');
    await _pumpAuthorizedChat(
      tester,
      provider: provider,
      currentUserId: 'current-user',
    );

    expect(
      find.byKey(const ValueKey('group-chat-unauthorized')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('chat-message-input')), findsNothing);
  });

  testWidgets('shows retryable stream errors', (tester) async {
    final provider = _FakeGroupChatProvider();
    await _pumpChat(tester, provider);
    provider.emitError(StateError('offline'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Could not load messages.'), findsOneWidget);
    expect(find.byKey(const ValueKey('group-chat-retry')), findsOneWidget);
  });
}

Future<void> _pumpChat(
  WidgetTester tester,
  _FakeGroupChatProvider provider,
) async {
  tester.view.physicalSize = const Size(430, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(provider.close);

  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: GroupChatScreen(
        group: _group(),
        currentUserId: 'current-user',
        provider: provider,
      ),
    ),
  );
  await tester.pump();
}

Future<void> _pumpAuthorizedChat(
  WidgetTester tester, {
  required GroupChatProvider provider,
  String currentUserId = 'current-user',
}) async {
  tester.view.physicalSize = const Size(430, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: GroupChatScreen(
        group: _group(),
        currentUserId: currentUserId,
        provider: provider,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

StudyGroup _group() {
  return StudyGroup(
    id: 'group-1',
    name: 'Operating Systems Study Circle',
    description: 'Review process scheduling.',
    subject: 'Operating Systems',
    creatorId: 'creator-1',
    memberIds: const ['creator-1', 'current-user', 'member-2'],
    maxMembers: 5,
    createdAt: DateTime.utc(2026, 12, 1),
  );
}

ChatMessage _message(String id, String senderId, DateTime createdAt) {
  return ChatMessage(
    id: id,
    groupId: 'group-1',
    senderId: senderId,
    text: 'Message $id',
    createdAt: createdAt,
  );
}

class _FakeGroupChatProvider implements GroupChatProvider {
  _FakeGroupChatProvider({this.onSend});

  final StreamController<List<ChatMessage>> _controller =
      StreamController<List<ChatMessage>>.broadcast(sync: true);
  final Future<ChatMessage> Function(
    String groupId,
    String userId,
    String text,
  )?
  onSend;
  int sendCalls = 0;
  String? lastGroupId;
  String? lastUserId;
  String? lastText;
  List<ChatMessage> _messages = const [];

  void emit(List<ChatMessage> messages) {
    _messages = List.unmodifiable(messages);
    _controller.add(_messages);
  }

  void emitError(Object error) => _controller.addError(error);

  Future<void> close() => _controller.close();

  @override
  Stream<List<ChatMessage>> watchMessages(
    String groupId, {
    required String userId,
  }) => _controller.stream;

  @override
  Future<ChatMessage> sendMessage(
    String groupId, {
    required String userId,
    required String text,
  }) async {
    sendCalls++;
    lastGroupId = groupId;
    lastUserId = userId;
    lastText = text;
    final send = onSend;
    if (send != null) return send(groupId, userId, text);

    final message = ChatMessage(
      id: 'sent-$sendCalls',
      groupId: groupId,
      senderId: userId,
      text: text,
      createdAt: DateTime.utc(2026, 12, 10, 18),
    );
    emit([..._messages, message]);
    return message;
  }
}
