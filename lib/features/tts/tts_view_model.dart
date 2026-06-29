// lib/features/tts/tts_view_model.dart
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import '../../src/bindings/tts_request.dart';
import '../../src/bindings/tts_chunk.dart';
import '../../src/bindings/engine_status.dart';

class TtsViewModel extends ChangeNotifier {
  String modelPath = '';
  String? referenceAudioPath;
  String? outputWavPath;
  List<double> waveformSamples = [];
  bool isGenerating = false;
  bool isReady = false;
  int latencyMs = 0;
  EngineStatus status = EngineStatus.empty();
  String? errorMessage;

  StreamSubscription<TtsChunk>? _chunkSub;
  StreamSubscription<EngineStatus>? _statusSub;

  // Raw PCM accumulator
  final List<double> _pcmBuffer = [];

  void init() {
    _statusSub = EngineStatus.stream.listen((s) {
      status = s;
      notifyListeners();
    });
  }

  void setReferenceAudio(String path) {
    referenceAudioPath = path;
    notifyListeners();
  }

  Future<void> synthesise(String text) async {
    if (text.trim().isEmpty) {
      errorMessage = 'Enter text to synthesise.';
      notifyListeners();
      return;
    }
    if (modelPath.isEmpty) {
      errorMessage = 'Set the TTS model directory first.';
      notifyListeners();
      return;
    }

    errorMessage = null;
    outputWavPath = null;
    waveformSamples = [];
    _pcmBuffer.clear();
    isReady = false;
    isGenerating = true;
    latencyMs = 0;
    notifyListeners();

    await _chunkSub?.cancel();

    TtsRequest(
      modelPath: modelPath,
      text: text.trim(),
      referenceAudioPath: referenceAudioPath,
    ).sendSignalToRust();

    bool firstChunk = true;

    _chunkSub = TtsChunk.stream.listen(
      (chunk) async {
        _pcmBuffer.addAll(chunk.pcmSamples);
        if (firstChunk) {
          latencyMs = chunk.latencyMs;
          firstChunk = false;
        }

        if (chunk.isDone) {
          isGenerating = false;
          _chunkSub?.cancel();
          _chunkSub = null;
          await _writeWav();
          _buildWaveform();
          isReady = true;
        }
        notifyListeners();
      },
      onError: (e) {
        isGenerating = false;
        errorMessage = 'TTS error: $e';
        notifyListeners();
      },
    );
  }

  /// Write accumulated PCM to a 16-bit 16kHz mono WAV file.
  Future<void> _writeWav() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/crane_tts_output.wav');
    final samples = _pcmBuffer;
    const sampleRate = 16000;
    const numChannels = 1;
    const bitsPerSample = 16;
    final dataSize = samples.length * 2;
    final totalSize = 36 + dataSize;

    final buffer = ByteData(44 + dataSize);
    // RIFF header
    buffer.setUint8(0, 0x52); buffer.setUint8(1, 0x49); // 'RI'
    buffer.setUint8(2, 0x46); buffer.setUint8(3, 0x46); // 'FF'
    buffer.setUint32(4, totalSize, Endian.little);
    buffer.setUint8(8, 0x57); buffer.setUint8(9, 0x41); // 'WA'
    buffer.setUint8(10, 0x56); buffer.setUint8(11, 0x45); // 'VE'
    // fmt chunk
    buffer.setUint8(12, 0x66); buffer.setUint8(13, 0x6D); // 'fm'
    buffer.setUint8(14, 0x74); buffer.setUint8(15, 0x20); // 't '
    buffer.setUint32(16, 16, Endian.little); // chunk size
    buffer.setUint16(20, 1, Endian.little);  // PCM
    buffer.setUint16(22, numChannels, Endian.little);
    buffer.setUint32(24, sampleRate, Endian.little);
    buffer.setUint32(28, sampleRate * numChannels * bitsPerSample ~/ 8, Endian.little);
    buffer.setUint16(32, numChannels * bitsPerSample ~/ 8, Endian.little);
    buffer.setUint16(34, bitsPerSample, Endian.little);
    // data chunk
    buffer.setUint8(36, 0x64); buffer.setUint8(37, 0x61); // 'da'
    buffer.setUint8(38, 0x74); buffer.setUint8(39, 0x61); // 'ta'
    buffer.setUint32(40, dataSize, Endian.little);
    for (var i = 0; i < samples.length; i++) {
      final clamped = samples[i].clamp(-1.0, 1.0);
      final pcm16 = (clamped * 32767).round();
      buffer.setInt16(44 + i * 2, pcm16, Endian.little);
    }
    await file.writeAsBytes(buffer.buffer.asUint8List());
    outputWavPath = file.path;
  }

  /// Downsample to ~200 bars for the waveform visualiser.
  void _buildWaveform() {
    const bars = 200;
    final step = (_pcmBuffer.length / bars).ceil().clamp(1, _pcmBuffer.length);
    waveformSamples = List.generate(bars, (i) {
      final start = i * step;
      final end = (start + step).clamp(0, _pcmBuffer.length);
      if (start >= _pcmBuffer.length) return 0.0;
      double max = 0;
      for (var j = start; j < end; j++) {
        final abs = _pcmBuffer[j].abs();
        if (abs > max) max = abs;
      }
      return max;
    });
  }

  void clear() {
    outputWavPath = null;
    waveformSamples = [];
    _pcmBuffer.clear();
    isReady = false;
    errorMessage = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _chunkSub?.cancel();
    _statusSub?.cancel();
    super.dispose();
  }
}
