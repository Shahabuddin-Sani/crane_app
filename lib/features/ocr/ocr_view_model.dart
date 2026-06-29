// lib/features/ocr/ocr_view_model.dart
import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../src/bindings/ocr_request.dart';
import '../../src/bindings/ocr_result.dart';
import '../../src/bindings/engine_status.dart';

class OcrViewModel extends ChangeNotifier {
  String modelPath = '';
  String? imagePath;
  String extractedText = '';
  double confidence = 0;
  bool isProcessing = false;
  EngineStatus status = EngineStatus.empty();
  String? errorMessage;

  StreamSubscription<OcrResult>? _resultSub;
  StreamSubscription<EngineStatus>? _statusSub;

  void init() {
    _statusSub = EngineStatus.stream.listen((s) {
      status = s;
      notifyListeners();
    });
  }

  void setImage(String path) {
    imagePath = path;
    extractedText = '';
    confidence = 0;
    notifyListeners();
  }

  Future<void> extract() async {
    if (imagePath == null) {
      errorMessage = 'Upload an image first.';
      notifyListeners();
      return;
    }
    if (modelPath.isEmpty) {
      errorMessage = 'Set the OCR model directory first.';
      notifyListeners();
      return;
    }

    errorMessage = null;
    extractedText = '';
    confidence = 0;
    isProcessing = true;
    notifyListeners();

    await _resultSub?.cancel();

    OcrRequest(modelPath: modelPath, imagePath: imagePath!).sendSignalToRust();

    _resultSub = OcrResult.stream.listen(
      (result) {
        extractedText = result.text;
        confidence = result.confidence;
        isProcessing = false;
        _resultSub?.cancel();
        _resultSub = null;
        notifyListeners();
      },
      onError: (e) {
        isProcessing = false;
        errorMessage = 'OCR error: $e';
        notifyListeners();
      },
    );
  }

  void clear() {
    imagePath = null;
    extractedText = '';
    confidence = 0;
    errorMessage = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _resultSub?.cancel();
    _statusSub?.cancel();
    super.dispose();
  }
}
