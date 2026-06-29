// lib/src/bindings/vlm_request.dart
import 'dart:convert';
import 'package:rinf/rinf.dart';

class VlmRequest {
  final String modelPath;
  final String imagePath;
  final String prompt;

  const VlmRequest({
    required this.modelPath,
    required this.imagePath,
    required this.prompt,
  });

  static const int _signalId = 2;

  void sendSignalToRust() {
    final payload = jsonEncode({
      'model_path': modelPath,
      'image_path': imagePath,
      'prompt': prompt,
    });
    sendDartSignal(_signalId, utf8.encode(payload));
  }
}
