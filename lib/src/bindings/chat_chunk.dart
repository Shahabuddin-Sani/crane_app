// lib/src/bindings/chat_chunk.dart
// RustSignal — Rust streams these TO Flutter.
// Mirrors: native/hub/src/messages.rs :: ChatChunk

import 'dart:convert';
import 'package:rinf/rinf.dart';

class ChatChunk {
  final String delta;
  final bool isDone;
  final double tokensPerSec;

  const ChatChunk({
    required this.delta,
    required this.isDone,
    required this.tokensPerSec,
  });

  factory ChatChunk.fromJson(Map<String, dynamic> j) => ChatChunk(
        delta: j['delta'] as String? ?? '',
        isDone: j['is_done'] as bool? ?? false,
        tokensPerSec: (j['tokens_per_sec'] as num?)?.toDouble() ?? 0.0,
      );

  static const int _signalId = 1;

  /// Stream of ChatChunk signals from Rust.
  static Stream<ChatChunk> get stream =>
      rustSignalStream(_signalId).map((bytes) {
        final json = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
        return ChatChunk.fromJson(json);
      });
}
