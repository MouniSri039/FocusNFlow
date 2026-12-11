import 'dart:async';

import 'package:flutter/material.dart';

import '../../study_groups/models/study_group.dart';
import '../models/chat_message.dart';
import '../providers/group_chat_provider.dart';
import '../widgets/chat_message_bubble.dart';
import '../widgets/chat_message_composer.dart';

/// Shows one group's in-memory or future-backed conversation.
class GroupChatScreen extends StatefulWidget {
  const GroupChatScreen({
    super.key,
    required this.group,
    required this.currentUserId,
    required this.provider,
  });

  final StudyGroup group;
  final String currentUserId;
  final GroupChatProvider provider;

  static const _academicBlue = Color(0xFF1D4E78);

  @override
  State<GroupChatScreen> createState() => _GroupChatScreenState();
}

class _GroupChatScreenState extends State<GroupChatScreen> {
  final _scrollController = ScrollController();
  StreamSubscription<List<ChatMessage>>? _subscription;
  List<ChatMessage> _messages = const [];
  Object? _streamError;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _subscribe();
  }

  @override
  void didUpdateWidget(covariant GroupChatScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.group.id != widget.group.id ||
        oldWidget.currentUserId != widget.currentUserId ||
        oldWidget.provider != widget.provider) {
      _subscribe();
    }
  }

  void _subscribe() {
    unawaited(_subscription?.cancel());
    setState(() {
      _messages = const [];
      _streamError = null;
      _isLoading = true;
    });

    try {
      _subscription = widget.provider
          .watchMessages(widget.group.id, userId: widget.currentUserId)
          .listen(
            (messages) {
              if (!mounted) return;
              final orderedMessages = List<ChatMessage>.of(messages)
                ..sort((first, second) {
                  final byTime = first.createdAt.compareTo(second.createdAt);
                  return byTime != 0 ? byTime : first.id.compareTo(second.id);
                });
              setState(() {
                _messages = orderedMessages;
                _streamError = null;
                _isLoading = false;
              });
              _scrollToLatestMessage();
            },
            onError: (Object error, StackTrace stackTrace) {
              if (!mounted) return;
              setState(() {
                _messages = const [];
                _streamError = error;
                _isLoading = false;
              });
            },
            onDone: () {
              if (mounted && _isLoading) {
                setState(() => _isLoading = false);
              }
            },
          );
    } catch (error) {
      setState(() {
        _streamError = error;
        _isLoading = false;
      });
    }
  }

  void _scrollToLatestMessage() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _sendMessage(String text) async {
    await widget.provider.sendMessage(
      widget.group.id,
      userId: widget.currentUserId,
      text: text,
    );
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isUnauthorized = _streamError is GroupChatUnauthorizedException;

    return Scaffold(
      appBar: AppBar(title: Text(widget.group.name)),
      body: SafeArea(
        child: Column(
          children: [
            _buildSampleNotice(context),
            Expanded(child: _buildConversation(context)),
            if (!isUnauthorized) ChatMessageComposer(onSend: _sendMessage),
          ],
        ),
      ),
    );
  }

  Widget _buildSampleNotice(BuildContext context) {
    return Container(
      key: const ValueKey('group-chat-demo-disclaimer'),
      width: double.infinity,
      color: const Color(0xFFEAF2F9),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          const Icon(
            Icons.science_outlined,
            color: GroupChatScreen._academicBlue,
            size: 19,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              'DEMO CHAT \u00B7 In-memory sample data. Messages are not persistent.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: const Color(0xFF294B68),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConversation(BuildContext context) {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(key: ValueKey('group-chat-loading')),
      );
    }

    final error = _streamError;
    if (error != null) return _buildErrorState(context, error);

    if (_messages.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            key: const ValueKey('group-chat-empty'),
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.forum_outlined,
                size: 42,
                color: GroupChatScreen._academicBlue,
              ),
              const SizedBox(height: 12),
              Text(
                'No messages yet',
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 5),
              const Text('Start the conversation with your study group.'),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      key: const ValueKey('group-chat-messages'),
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      itemCount: _messages.length,
      itemBuilder: (context, index) => ChatMessageBubble(
        message: _messages[index],
        currentUserId: widget.currentUserId,
      ),
    );
  }

  Widget _buildErrorState(BuildContext context, Object error) {
    final isUnauthorized = error is GroupChatUnauthorizedException;
    final message = isUnauthorized
        ? 'Only current study group members can view this conversation.'
        : error is GroupChatGroupNotFoundException
        ? 'This study group conversation is no longer available.'
        : 'Could not load messages. Check your connection and try again.';

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          key: ValueKey(
            isUnauthorized ? 'group-chat-unauthorized' : 'group-chat-error',
          ),
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isUnauthorized ? Icons.lock_outline : Icons.cloud_off_outlined,
              size: 40,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            if (!isUnauthorized) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                key: const ValueKey('group-chat-retry'),
                onPressed: _subscribe,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Try again'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
