import 'package:flutter/material.dart';

import '../models/chat_message.dart';

/// A responsive, aligned message card for a group conversation.
class ChatMessageBubble extends StatelessWidget {
  const ChatMessageBubble({
    super.key,
    required this.message,
    required this.currentUserId,
  });

  final ChatMessage message;
  final String currentUserId;

  static const _academicBlue = Color(0xFF1D4E78);
  static const _receivedBlue = Color(0xFFEAF2F9);

  @override
  Widget build(BuildContext context) {
    final isMine = message.senderId == currentUserId;
    final localTime = message.createdAt.toLocal();
    final localizations = MaterialLocalizations.of(context);
    final timestamp =
        '${localizations.formatShortDate(localTime)} \u00B7 '
        '${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(localTime))}';
    final foregroundColor = isMine ? Colors.white : const Color(0xFF23394D);

    return Align(
      key: ValueKey('chat-message-align-${message.id}'),
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.78,
        ),
        child: Container(
          key: ValueKey('chat-message-bubble-${message.id}'),
          margin: const EdgeInsets.symmetric(vertical: 5),
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 9),
          decoration: BoxDecoration(
            color: isMine ? _academicBlue : _receivedBlue,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(isMine ? 18 : 5),
              bottomRight: Radius.circular(isMine ? 5 : 18),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                isMine ? 'You' : message.senderId,
                key: ValueKey('chat-message-sender-${message.id}'),
                style: TextStyle(
                  color: foregroundColor.withValues(alpha: 0.78),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                message.text,
                key: ValueKey('chat-message-text-${message.id}'),
                softWrap: true,
                style: TextStyle(color: foregroundColor, height: 1.35),
              ),
              const SizedBox(height: 5),
              Text(
                timestamp,
                key: ValueKey('chat-message-timestamp-${message.id}'),
                style: TextStyle(
                  color: foregroundColor.withValues(alpha: 0.72),
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
