// lib/src/bindings/vlm_chunk.dart
import 'dart:convert';
import 'package:rinf/rinf.dart';

class VlmChunk {
  final String delta;
  final bool isDone;

  const VlmChunk({required this.delta, required this.isDone});

  factory VlmChunk.fromJson(Map<String, dynamic> j) => VlmChunk(
        delta: j['delta'] as String? ?? '',
        isDone: j['is_done'] as bool? ?? false,
      );

  static const int _signalId = 3;

  static Stream<VlmChunk> get stream =>
      rustSignalStream(_signalId).map((bytes) {
        final json = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
        return VlmChunk.fromJson(json);
      });
}
