// lib/src/bindings/engine_status.dart
import 'dart:convert';
import 'package:rinf/rinf.dart';

class EngineStatus {
  final String device;
  final double vramUsedGb;
  final double vramTotalGb;
  final double tokensPerSec;
  final int timeToFirstTokenMs;
  final int contextTokens;
  final String? errorMessage;

  const EngineStatus({
    required this.device,
    required this.vramUsedGb,
    required this.vramTotalGb,
    required this.tokensPerSec,
    required this.timeToFirstTokenMs,
    required this.contextTokens,
    this.errorMessage,
  });

  factory EngineStatus.empty() => const EngineStatus(
        device: 'Initialising…',
        vramUsedGb: 0,
        vramTotalGb: 0,
        tokensPerSec: 0,
        timeToFirstTokenMs: 0,
        contextTokens: 0,
      );

  factory EngineStatus.fromJson(Map<String, dynamic> j) => EngineStatus(
        device: j['device'] as String? ?? 'unknown',
        vramUsedGb: (j['vram_used_gb'] as num?)?.toDouble() ?? 0.0,
        vramTotalGb: (j['vram_total_gb'] as num?)?.toDouble() ?? 0.0,
        tokensPerSec: (j['tokens_per_sec'] as num?)?.toDouble() ?? 0.0,
        timeToFirstTokenMs: j['time_to_first_token_ms'] as int? ?? 0,
        contextTokens: j['context_tokens'] as int? ?? 0,
        errorMessage: j['error_message'] as String?,
      );

  static const int _signalId = 8;

  static Stream<EngineStatus> get stream =>
      rustSignalStream(_signalId).map((bytes) {
        final json = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
        return EngineStatus.fromJson(json);
      });

  double get vramPercent =>
      vramTotalGb > 0 ? (vramUsedGb / vramTotalGb).clamp(0.0, 1.0) : 0.0;
}
