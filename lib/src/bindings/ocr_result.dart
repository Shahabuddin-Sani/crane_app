// lib/src/bindings/ocr_result.dart
import 'dart:convert';
import 'package:rinf/rinf.dart';

class OcrResult {
  final String text;
  final double confidence;

  const OcrResult({required this.text, required this.confidence});

  factory OcrResult.fromJson(Map<String, dynamic> j) => OcrResult(
        text: j['text'] as String? ?? '',
        confidence: (j['confidence'] as num?)?.toDouble() ?? 0.0,
      );

  static const int _signalId = 7;

  static Stream<OcrResult> get stream =>
      rustSignalStream(_signalId).map((bytes) {
        final json = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
        return OcrResult.fromJson(json);
      });
}
