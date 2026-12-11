/// An immutable message belonging to one study group's conversation.
class ChatMessage {
  ChatMessage({
    required String id,
    required String groupId,
    required String senderId,
    required String text,
    required DateTime createdAt,
  }) : id = _requiredText(id, 'id'),
       groupId = _requiredText(groupId, 'groupId'),
       senderId = _requiredText(senderId, 'senderId'),
       text = _requiredText(text, 'text'),
       createdAt = createdAt.toUtc();

  final String id;
  final String groupId;
  final String senderId;
  final String text;
  final DateTime createdAt;

  static String _requiredText(String value, String name) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(value, name, 'Must not be empty.');
    }
    return trimmed;
  }
}
