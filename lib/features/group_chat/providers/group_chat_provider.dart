import '../models/chat_message.dart';
import '../../study_groups/providers/study_group_provider.dart';

/// Provides each study group's conversation independently of its storage.
abstract interface class GroupChatProvider {
  /// Emits the current conversation and subsequent immutable snapshots.
  ///
  /// Implementations must reject users who are not current group members.
  Stream<List<ChatMessage>> watchMessages(
    String groupId, {
    required String userId,
  });

  /// Adds a message after validating membership and nonblank text.
  Future<ChatMessage> sendMessage(
    String groupId, {
    required String userId,
    required String text,
  });
}

/// Shared authorization helper for providers using [StudyGroupProvider].
Future<void> requireGroupChatMembership(
  StudyGroupProvider studyGroupProvider, {
  required String groupId,
  required String userId,
}) async {
  final normalizedGroupId = _requiredId(groupId, 'groupId');
  final normalizedUserId = _requiredId(userId, 'userId');
  final group = await studyGroupProvider.getGroupById(normalizedGroupId);
  if (group == null) throw GroupChatGroupNotFoundException(normalizedGroupId);
  if (!group.memberIds.contains(normalizedUserId)) {
    throw GroupChatUnauthorizedException(normalizedGroupId, normalizedUserId);
  }
}

String _requiredId(String value, String name) {
  if (value.trim().isEmpty) {
    throw ArgumentError.value(value, name, 'Must not be empty.');
  }
  return value.trim();
}

/// Thrown when a conversation's study group does not exist.
class GroupChatGroupNotFoundException implements Exception {
  const GroupChatGroupNotFoundException(this.groupId);

  final String groupId;

  @override
  String toString() => 'Study group "$groupId" was not found.';
}

/// Thrown when a user who is not a member requests group conversation access.
class GroupChatUnauthorizedException implements Exception {
  const GroupChatUnauthorizedException(this.groupId, this.userId);

  final String groupId;
  final String userId;

  @override
  String toString() =>
      'User "$userId" is not authorized to access group "$groupId" chat.';
}
