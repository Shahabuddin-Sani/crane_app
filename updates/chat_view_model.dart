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
      // Surface engine-level errors to the UI
      if (s.errorMessage != null && s.errorMessage!.isNotEmpty) {
        errorMessage = s.errorMessage;
      }
      notifyListeners();
    });
  }

  Future<void> send(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    if (modelPath.isEmpty) {
      errorMessage = 'Select an LLM model directory first.';
      notifyListeners();
      return;
    }

    errorMessage = null;

    // Snapshot of history BEFORE adding the new turns.
    final history = messages
        .map((m) => ChatTurn(
              role: m.isUser ? 'user' : 'assistant',
              content: m.content,
            ))
        .toList();

    messages.add(ChatMessage(role: MessageRole.user, content: trimmed));
    final assistant = ChatMessage(role: MessageRole.assistant, content: '');
    messages.add(assistant);
    isStreaming = true;
    notifyListeners();

    // Cancel any in-flight stream before starting a new one.
    await _chunkSub?.cancel();
    _chunkSub = null;

    ChatRequest(
      modelPath: modelPath,
      prompt: trimmed,
      history: history,
      temperature: temperature,
      maxNewTokens: maxNewTokens,
    ).sendSignalToRust();

    _chunkSub = ChatChunk.stream.listen(
      (chunk) {
        if (chunk.delta.isNotEmpty) {
          assistant.content += chunk.delta;
        }
        if (chunk.isDone) {
          isStreaming = false;
          _chunkSub?.cancel();
          _chunkSub = null;
        }
        notifyListeners();
      },
      onError: (Object e) {
        isStreaming = false;
        errorMessage = 'Stream error: $e';
        notifyListeners();
      },
      cancelOnError: true,
    );
  }

  void clearHistory() {
    messages.clear();
    errorMessage = null;
    notifyListeners();
  }

  void clearError() {
    errorMessage = null;
    notifyListeners();
  }

  void stopGeneration() {
    if (!isStreaming) return;
    _chunkSub?.cancel();
    _chunkSub = null;
    isStreaming = false;
    if (messages.isNotEmpty && messages.last.isAssistant) {
      if (messages.last.content.isNotEmpty) {
        messages.last.content += ' ▪';
      } else {
        // Remove empty assistant bubble if nothing was generated
        messages.removeLast();
      }
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _chunkSub?.cancel();
    _statusSub?.cancel();
    super.dispose();
  }
}
