// lib/features/chat/chat_view_model.dart
import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../shared/models/chat_message.dart';
import '../../src/bindings/chat_request.dart';
import '../../src/bindings/chat_chunk.dart';
import '../../src/bindings/engine_status.dart';

class ChatViewModel extends ChangeNotifier {
  final List<ChatMessage> messages = [];
  bool isStreaming = false;
  EngineStatus status = EngineStatus.empty();
  String modelPath = '';
  double temperature = 0.7;
  int maxNewTokens = 1024;
  String? errorMessage;

  StreamSubscription<ChatChunk>? _chunkSub;
  StreamSubscription<EngineStatus>? _statusSub;

  void init() {
    _statusSub = EngineStatus.stream.listen((s) {
      status = s;
      if (s.errorMessage != null) errorMessage = s.errorMessage;
      notifyListeners();
    });
  }

  Future<void> send(String text) async {
    if (text.trim().isEmpty) return;
    if (modelPath.isEmpty) {
      errorMessage = 'Set the LLM model directory first.';
      notifyListeners();
      return;
    }

    errorMessage = null;
    messages.add(ChatMessage(role: MessageRole.user, content: text.trim()));
    final assistant = ChatMessage(role: MessageRole.assistant, content: '');
    messages.add(assistant);
    isStreaming = true;
    notifyListeners();

    // Cancel any previous stream
    await _chunkSub?.cancel();

    ChatRequest(
      modelPath: modelPath,
      prompt: text.trim(),
      history: messages
          .where((m) => m != assistant)
          .map((m) => ChatTurn(
                role: m.isUser ? 'user' : 'assistant',
                content: m.content,
              ))
          .toList(),
      temperature: temperature,
      maxNewTokens: maxNewTokens,
    ).sendSignalToRust();

    _chunkSub = ChatChunk.stream.listen(
      (chunk) {
        assistant.content += chunk.delta;
        if (chunk.isDone) {
          isStreaming = false;
          _chunkSub?.cancel();
          _chunkSub = null;
        }
        notifyListeners();
      },
      onError: (e) {
        isStreaming = false;
        errorMessage = 'Stream error: $e';
        notifyListeners();
      },
    );
  }

  void clearHistory() {
    messages.clear();
    errorMessage = null;
    notifyListeners();
  }

  void stopGeneration() {
    if (isStreaming) {
      _chunkSub?.cancel();
      _chunkSub = null;
      isStreaming = false;
      if (messages.isNotEmpty && messages.last.isAssistant) {
        messages.last.content += ' [stopped]';
      }
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _chunkSub?.cancel();
    _statusSub?.cancel();
    super.dispose();
  }
}
