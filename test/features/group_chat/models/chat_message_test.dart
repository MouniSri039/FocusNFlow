import 'package:flutter_test/flutter_test.dart';
import 'package:focus_n_flow/features/group_chat/models/chat_message.dart';

void main() {
  group('ChatMessage', () {
    test('stores required fields and trims IDs and message text', () {
      final message = ChatMessage(
        id: ' message-1 ',
        groupId: ' group-1 ',
        senderId: ' student-1 ',
        text: '  See you at the library.  ',
        createdAt: DateTime.utc(2026, 12, 10, 15),
      );

      expect(message.id, 'message-1');
      expect(message.groupId, 'group-1');
      expect(message.senderId, 'student-1');
      expect(message.text, 'See you at the library.');
      expect(message.createdAt, DateTime.utc(2026, 12, 10, 15));
      expect(message.createdAt.isUtc, isTrue);
    });

    test('normalizes timestamp to UTC without changing its instant', () {
      final localTime = DateTime(2026, 12, 10, 15, 30);
      final message = _message(createdAt: localTime);

      expect(message.createdAt.isUtc, isTrue);
      expect(
        message.createdAt.millisecondsSinceEpoch,
        localTime.millisecondsSinceEpoch,
      );
    });

    test('rejects blank IDs and blank message text', () {
      expect(() => _message(id: '  '), throwsArgumentError);
      expect(() => _message(groupId: '\n\t'), throwsArgumentError);
      expect(() => _message(senderId: ''), throwsArgumentError);
      expect(() => _message(text: '  \n '), throwsArgumentError);
    });
  });
}

ChatMessage _message({
  String id = 'message-1',
  String groupId = 'group-1',
  String senderId = 'student-1',
  String text = 'Let us study together.',
  DateTime? createdAt,
}) {
  return ChatMessage(
    id: id,
    groupId: groupId,
    senderId: senderId,
    text: text,
    createdAt: createdAt ?? DateTime.utc(2026, 12, 10),
  );
}
