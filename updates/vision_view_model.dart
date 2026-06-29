// lib/features/vision/vision_view_model.dart
import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../src/bindings/vlm_request.dart';
import '../../src/bindings/vlm_chunk.dart';
import '../../src/bindings/engine_status.dart';

class VisionViewModel extends ChangeNotifier {
  String modelPath = '';
  String? imagePath;
  String outputText = '';
  bool isStreaming = false;
  EngineStatus status = EngineStatus.empty();
  String? errorMessage;

  StreamSubscription<VlmChunk>? _chunkSub;
  StreamSubscription<EngineStatus>? _statusSub;

  void init() {
    _statusSub = EngineStatus.stream.listen((s) {
      status = s;
      notifyListeners();
    });
  }

  void setImage(String path) {
    imagePath = path;
    outputText = '';
    errorMessage = null;
    notifyListeners();
  }

  Future<void> analyse(String prompt) async {
    if (imagePath == null) {
      errorMessage = 'Upload an image first.';
      notifyListeners();
      return;
    }
    if (modelPath.isEmpty) {
      errorMessage = 'Select a VLM model directory first.';
      notifyListeners();
      return;
    }

    // Use a default prompt if user left it empty
    final effectivePrompt =
        prompt.trim().isEmpty ? 'Describe this image in detail.' : prompt.trim();

    errorMessage = null;
    outputText = '';
    isStreaming = true;
    notifyListeners();

    await _chunkSub?.cancel();
    _chunkSub = null;

    VlmRequest(
      modelPath: modelPath,
      imagePath: imagePath!,
      prompt: effectivePrompt,
    ).sendSignalToRust();

    _chunkSub = VlmChunk.stream.listen(
      (chunk) {
        if (chunk.delta.isNotEmpty) {
          outputText += chunk.delta;
        }
        if (chunk.isDone) {
          isStreaming = false;
          _chunkSub?.cancel();
          _chunkSub = null;
        }
        notifyListeners();
      },
      onError: (Object e) {
        isStreaming = false;
        errorMessage = 'Stream error: $e';
        notifyListeners();
      },
      cancelOnError: true,
    );
  }

  void clearError() {
    errorMessage = null;
    notifyListeners();
  }

  void clear() {
    imagePath = null;
    outputText = '';
    errorMessage = null;
    isStreaming = false;
    _chunkSub?.cancel();
    _chunkSub = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _chunkSub?.cancel();
    _statusSub?.cancel();
    super.dispose();
  }
}
