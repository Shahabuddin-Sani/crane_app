// lib/src/bindings/tts_request.dart
import 'dart:convert';
import 'package:rinf/rinf.dart';

class TtsRequest {
  final String modelPath;
  final String text;
  final String? referenceAudioPath;

  const TtsRequest({
    required this.modelPath,
    required this.text,
    this.referenceAudioPath,
  });

  static const int _signalId = 4;

  void sendSignalToRust() {
    final payload = jsonEncode({
      'model_path': modelPath,
      'text': text,
      'reference_audio_path': referenceAudioPath,
    });
    sendDartSignal(_signalId, utf8.encode(payload));
  }
}
