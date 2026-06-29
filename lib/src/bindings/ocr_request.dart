// lib/src/bindings/ocr_request.dart
import 'dart:convert';
import 'package:rinf/rinf.dart';

class OcrRequest {
  final String modelPath;
  final String imagePath;

  const OcrRequest({required this.modelPath, required this.imagePath});

  static const int _signalId = 6;

  void sendSignalToRust() {
    final payload = jsonEncode({'model_path': modelPath, 'image_path': imagePath});
    sendDartSignal(_signalId, utf8.encode(payload));
  }
}
