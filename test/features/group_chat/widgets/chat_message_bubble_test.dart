import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/group_chat/models/chat_message.dart';
import 'package:focus_n_flow/features/group_chat/widgets/chat_message_bubble.dart';

void main() {
  testWidgets('aligns and labels current and other member messages', (
    tester,
  ) async {
    final ownMessage = _message('own-message', 'current-user');
    final otherMessage = _message('other-message', 'member-42');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              ChatMessageBubble(
                message: ownMessage,
                currentUserId: 'current-user',
              ),
              ChatMessageBubble(
                message: otherMessage,
                currentUserId: 'current-user',
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.text('You'), findsOneWidget);
    expect(find.text('member-42'), findsOneWidget);
    expect(
      find.text('A long discussion message with details.'),
      findsNWidgets(2),
    );
    expect(
      tester
          .widget<Align>(
            find.byKey(const ValueKey('chat-message-align-own-message')),
          )
          .alignment,
      Alignment.centerRight,
    );
    expect(
      tester
          .widget<Align>(
            find.byKey(const ValueKey('chat-message-align-other-message')),
          )
          .alignment,
      Alignment.centerLeft,
    );
  });

  testWidgets('formats UTC timestamp as the local date and time', (
    tester,
  ) async {
    final timestamp = DateTime.utc(2026, 12, 10, 16, 35);
    final local = timestamp.toLocal();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChatMessageBubble(
            message: _message('dated-message', 'member-42', timestamp),
            currentUserId: 'current-user',
          ),
        ),
      ),
    );

    final localizations = MaterialLocalizations.of(
      tester.element(find.byType(ChatMessageBubble)),
    );
    final expectedTimestamp =
        '${localizations.formatShortDate(local)} \u00B7 '
        '${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
    expect(
      find.byKey(const ValueKey('chat-message-timestamp-dated-message')),
      findsOneWidget,
    );
    expect(find.text(expectedTimestamp), findsOneWidget);
  });
}

ChatMessage _message(String id, String senderId, [DateTime? createdAt]) {
  return ChatMessage(
    id: id,
    groupId: 'group-1',
    senderId: senderId,
    text: 'A long discussion message with details.',
    createdAt: createdAt ?? DateTime.utc(2026, 12, 10, 16),
  );
}
