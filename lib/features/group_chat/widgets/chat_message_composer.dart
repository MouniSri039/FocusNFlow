import 'package:flutter/material.dart';

/// Validates and submits text while preventing duplicate pending sends.
class ChatMessageComposer extends StatefulWidget {
  const ChatMessageComposer({super.key, required this.onSend});

  final Future<void> Function(String text) onSend;

  @override
  State<ChatMessageComposer> createState() => _ChatMessageComposerState();
}

class _ChatMessageComposerState extends State<ChatMessageComposer> {
  final _controller = TextEditingController();
  bool _isSending = false;
  String? _validationMessage;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSending) return;
    final text = _controller.text.trim();
    if (text.isEmpty) {
      setState(() => _validationMessage = 'Message cannot be blank.');
      return;
    }

    setState(() {
      _isSending = true;
      _validationMessage = null;
    });
    try {
      await widget.onSend(text);
      if (!mounted) return;
      _controller.clear();
    } catch (error) {
      if (!mounted) return;
      final message = error is ArgumentError
          ? 'Message cannot be blank.'
          : 'Could not send your message. Please try again.';
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('chat-message-input'),
                  controller: _controller,
                  minLines: 1,
                  maxLines: 4,
                  enabled: !_isSending,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) {
                    if (_validationMessage != null) {
                      setState(() => _validationMessage = null);
                    }
                  },
                  decoration: InputDecoration(
                    hintText: 'Write a message',
                    errorText: _validationMessage,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 9),
              IconButton.filled(
                key: const ValueKey('chat-send-button'),
                tooltip: 'Send message',
                onPressed: _isSending ? null : _submit,
                icon: _isSending
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.send_rounded),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
