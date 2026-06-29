// lib/shared/models/chat_message.dart

enum MessageRole { user, assistant }

class ChatMessage {
  final MessageRole role;
  String content;
  final DateTime timestamp;

  ChatMessage({
    required this.role,
    required this.content,
  }) : timestamp = DateTime.now();

  bool get isUser => role == MessageRole.user;
  bool get isAssistant => role == MessageRole.assistant;
}
