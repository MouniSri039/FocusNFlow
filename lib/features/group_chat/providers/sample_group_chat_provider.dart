import 'dart:async';

import '../models/chat_message.dart';
import '../../study_groups/providers/study_group_provider.dart';
import 'group_chat_provider.dart';

/// In-memory sample conversations. Messages are not stored in Firebase.
class SampleGroupChatProvider implements GroupChatProvider {
  SampleGroupChatProvider({
    required this.studyGroupProvider,
    Iterable<ChatMessage>? initialMessages,
    DateTime Function()? clock,
    this.membershipCheckInterval = const Duration(seconds: 1),
  }) : _clock = clock ?? DateTime.now {
    if (membershipCheckInterval <= Duration.zero) {
      throw ArgumentError.value(
        membershipCheckInterval,
        'membershipCheckInterval',
        'Must be greater than zero.',
      );
    }
    final samples = initialMessages ?? _sampleMessages;
    for (final message in samples) {
      if (_messagesById.containsKey(message.id)) {
        throw ArgumentError.value(
          message.id,
          'initialMessages',
          'Message IDs must be unique.',
        );
      }
      _messagesById[message.id] = message;
      _messagesByGroupId.putIfAbsent(message.groupId, () => []).add(message);
    }
  }

  final StudyGroupProvider studyGroupProvider;
  final DateTime Function() _clock;
  final Duration membershipCheckInterval;
  final Map<String, List<ChatMessage>> _messagesByGroupId = {};
  final Map<String, ChatMessage> _messagesById = {};
  final Map<String, StreamController<List<ChatMessage>>> _updatesByGroupId = {};
  int _nextMessageNumber = 1;

  // These clearly labeled examples use IDs and members from the sample group
  // catalog. They are only demonstration content held in memory.
  static final List<ChatMessage> _sampleMessages = List.unmodifiable([
    ChatMessage(
      id: 'sample-chat-message-dsa-1',
      groupId: 'sample-data-structures',
      senderId: 'sample-dsa-creator',
      text: 'Welcome! We will start with graph traversal this week.',
      createdAt: DateTime.utc(2026, 12, 8, 14),
    ),
    ChatMessage(
      id: 'sample-chat-message-dsa-2',
      groupId: 'sample-data-structures',
      senderId: 'sample-dsa-student-2',
      text: 'I can bring a few BFS and DFS practice problems.',
      createdAt: DateTime.utc(2026, 12, 8, 14, 5),
    ),
    ChatMessage(
      id: 'sample-chat-message-mad-1',
      groupId: 'sample-mobile-app-development',
      senderId: 'sample-mad-creator',
      text: 'Share your prototype ideas before our next studio session.',
      createdAt: DateTime.utc(2026, 12, 9, 16),
    ),
  ]);

  @override
  Stream<List<ChatMessage>> watchMessages(
    String groupId, {
    required String userId,
  }) {
    final normalizedGroupId = _requiredId(groupId, 'groupId');
    final normalizedUserId = _requiredId(userId, 'userId');
    return Stream<List<ChatMessage>>.multi((controller) {
      var cancelled = false;
      var checks = Future<void>.value();
      StreamSubscription<List<ChatMessage>>? messageSubscription;
      Timer? membershipTimer;

      Future<void> cleanup() async {
        membershipTimer?.cancel();
        await messageSubscription?.cancel();
      }

      Future<void> closeWithError(Object error, StackTrace stackTrace) async {
        if (cancelled) return;
        cancelled = true;
        await cleanup();
        controller.addError(error, stackTrace);
        await controller.close();
      }

      void queueMembershipCheck({required bool emitSnapshot}) {
        checks = checks.then((_) async {
          if (cancelled) return;
          try {
            await _requireMembership(normalizedGroupId, normalizedUserId);
            if (emitSnapshot && !cancelled) {
              controller.add(_snapshot(normalizedGroupId));
            }
          } catch (error, stackTrace) {
            await closeWithError(error, stackTrace);
          }
        });
      }

      controller.onCancel = () {
        cancelled = true;
        return cleanup();
      };

      unawaited(() async {
        try {
          await _requireMembership(normalizedGroupId, normalizedUserId);
          if (cancelled) return;

          final updates = _updatesByGroupId.putIfAbsent(
            normalizedGroupId,
            () => StreamController<List<ChatMessage>>.broadcast(),
          );
          messageSubscription = updates.stream.listen(
            (_) => queueMembershipCheck(emitSnapshot: true),
            onError: (Object error, StackTrace stackTrace) {
              unawaited(closeWithError(error, stackTrace));
            },
          );
          membershipTimer = Timer.periodic(
            membershipCheckInterval,
            (_) => queueMembershipCheck(emitSnapshot: false),
          );
          controller.add(_snapshot(normalizedGroupId));
        } catch (error, stackTrace) {
          await closeWithError(error, stackTrace);
        }
      }());
    });
  }

  @override
  Future<ChatMessage> sendMessage(
    String groupId, {
    required String userId,
    required String text,
  }) async {
    final normalizedGroupId = _requiredId(groupId, 'groupId');
    final normalizedUserId = _requiredId(userId, 'userId');
    final normalizedText = text.trim();
    if (normalizedText.isEmpty) {
      throw ArgumentError.value(text, 'text', 'Must not be empty.');
    }
    await _requireMembership(normalizedGroupId, normalizedUserId);

    final message = ChatMessage(
      id: _newMessageId(),
      groupId: normalizedGroupId,
      senderId: normalizedUserId,
      text: normalizedText,
      createdAt: _clock().toUtc(),
    );
    _messagesById[message.id] = message;
    _messagesByGroupId.putIfAbsent(normalizedGroupId, () => []).add(message);
    _updatesByGroupId[normalizedGroupId]?.add(_snapshot(normalizedGroupId));
    return message;
  }

  Future<void> _requireMembership(String groupId, String userId) {
    return requireGroupChatMembership(
      studyGroupProvider,
      groupId: groupId,
      userId: userId,
    );
  }

  List<ChatMessage> _snapshot(String groupId) {
    final messages = List<ChatMessage>.of(_messagesByGroupId[groupId] ?? [])
      ..sort((first, second) {
        final byTimestamp = first.createdAt.compareTo(second.createdAt);
        return byTimestamp != 0 ? byTimestamp : first.id.compareTo(second.id);
      });
    return List.unmodifiable(messages);
  }

  String _newMessageId() {
    while (_messagesById.containsKey(
      'sample-chat-message-$_nextMessageNumber',
    )) {
      _nextMessageNumber++;
    }
    return 'sample-chat-message-${_nextMessageNumber++}';
  }

  static String _requiredId(String value, String name) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, name, 'Must not be empty.');
    }
    return value.trim();
  }
}
