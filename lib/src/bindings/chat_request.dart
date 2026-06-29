// lib/src/bindings/chat_request.dart
// DartSignal — Flutter sends this TO Rust.
// Mirrors: native/hub/src/messages.rs :: ChatRequest

import 'dart:convert';
import 'package:rinf/rinf.dart';

class ChatTurn {
  final String role;
  final String content;
  const ChatTurn({required this.role, required this.content});

  Map<String, dynamic> toJson() => {'role': role, 'content': content};
  factory ChatTurn.fromJson(Map<String, dynamic> j) =>
      ChatTurn(role: j['role'] as String, content: j['content'] as String);
}

class ChatRequest {
  final String modelPath;
  final String prompt;
  final List<ChatTurn> history;
  final double temperature;
  final int maxNewTokens;

  const ChatRequest({
    required this.modelPath,
    required this.prompt,
    required this.history,
    this.temperature = 0.7,
    this.maxNewTokens = 1024,
  });

  // Signal channel ID — must match Rust SignalPiece address.
  // After `rinf gen` this boilerplate is auto-generated.
  static const int _signalId = 0;

  void sendSignalToRust() {
    final payload = jsonEncode({
      'model_path': modelPath,
      'prompt': prompt,
      'history': history.map((t) => t.toJson()).toList(),
      'temperature': temperature,
      'max_new_tokens': maxNewTokens,
    });
    sendDartSignal(_signalId, utf8.encode(payload));
  }
}
