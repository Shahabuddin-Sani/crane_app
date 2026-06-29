// lib/src/bindings/tts_chunk.dart
import 'dart:convert';
import 'package:rinf/rinf.dart';

class TtsChunk {
  final List<double> pcmSamples; // 16kHz mono float32 PCM
  final bool isDone;
  final int latencyMs;

  const TtsChunk({
    required this.pcmSamples,
    required this.isDone,
    required this.latencyMs,
  });

  factory TtsChunk.fromJson(Map<String, dynamic> j) => TtsChunk(
        pcmSamples:
            (j['pcm_samples'] as List<dynamic>? ?? []).map((v) => (v as num).toDouble()).toList(),
        isDone: j['is_done'] as bool? ?? false,
        latencyMs: j['latency_ms'] as int? ?? 0,
      );

  static const int _signalId = 5;

  static Stream<TtsChunk> get stream =>
      rustSignalStream(_signalId).map((bytes) {
        final json = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
        return TtsChunk.fromJson(json);
      });
}
