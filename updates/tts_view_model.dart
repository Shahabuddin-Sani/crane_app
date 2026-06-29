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

  // Raw f32 PCM accumulator (24 kHz mono from Parler-TTS)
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

  void clearError() {
    errorMessage = null;
    notifyListeners();
  }

  Future<void> synthesise(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      errorMessage = 'Enter text to synthesise.';
      notifyListeners();
      return;
    }
    if (modelPath.isEmpty) {
      errorMessage = 'Select a TTS model directory first.';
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
    _chunkSub = null;

    TtsRequest(
      modelPath: modelPath,
      text: trimmed,
      referenceAudioPath: referenceAudioPath,
    ).sendSignalToRust();

    bool firstChunk = true;

    _chunkSub = TtsChunk.stream.listen(
      (chunk) {
        if (chunk.pcmSamples.isNotEmpty) {
          _pcmBuffer.addAll(chunk.pcmSamples);
        }
        if (firstChunk && chunk.latencyMs > 0) {
          latencyMs = chunk.latencyMs;
          firstChunk = false;
        }

        if (chunk.isDone) {
          _chunkSub?.cancel();
          _chunkSub = null;
          isGenerating = false;
          // Write WAV and build waveform synchronously-ish via a separate async chain
          _finaliseTts();
        } else {
          notifyListeners();
        }
      },
      onError: (Object e) {
        isGenerating = false;
        errorMessage = 'TTS error: $e';
        _chunkSub = null;
        notifyListeners();
      },
      cancelOnError: true,
    );
  }

  // Separated from the listen callback so we can safely await without the
  // "async in stream listener" anti-pattern.
  void _finaliseTts() {
    _writeWavAndNotify();
  }

  Future<void> _writeWavAndNotify() async {
    try {
      await _writeWav();
      _buildWaveform();
      isReady = true;
    } catch (e) {
      errorMessage = 'Failed to write audio file: $e';
    }
    notifyListeners();
  }

  /// Write accumulated f32 PCM to a 16-bit 24 kHz mono WAV file.
  Future<void> _writeWav() async {
    if (_pcmBuffer.isEmpty) return;

    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/crane_tts_output.wav');

    const sampleRate = 24000;   // Parler-TTS outputs 24 kHz
    const numChannels = 1;
    const bitsPerSample = 16;
    final numSamples = _pcmBuffer.length;
    final dataSize = numSamples * 2;    // 2 bytes per int16 sample
    final totalSize = 36 + dataSize;    // RIFF chunk size

    final buf = ByteData(44 + dataSize);

    // RIFF
    _writeAscii(buf, 0, 'RIFF');
    buf.setUint32(4, totalSize, Endian.little);
    _writeAscii(buf, 8, 'WAVE');

    // fmt chunk
    _writeAscii(buf, 12, 'fmt ');
    buf.setUint32(16, 16, Endian.little);           // subchunk size
    buf.setUint16(20, 1, Endian.little);            // PCM = 1
    buf.setUint16(22, numChannels, Endian.little);
    buf.setUint32(24, sampleRate, Endian.little);
    buf.setUint32(                                  // byteRate
      28,
      sampleRate * numChannels * bitsPerSample ~/ 8,
      Endian.little,
    );
    buf.setUint16(                                  // blockAlign
      32,
      numChannels * bitsPerSample ~/ 8,
      Endian.little,
    );
    buf.setUint16(34, bitsPerSample, Endian.little);

    // data chunk
    _writeAscii(buf, 36, 'data');
    buf.setUint32(40, dataSize, Endian.little);

    for (var i = 0; i < numSamples; i++) {
      final s = (_pcmBuffer[i].clamp(-1.0, 1.0) * 32767.0).round();
      buf.setInt16(44 + i * 2, s, Endian.little);
    }

    await file.writeAsBytes(buf.buffer.asUint8List());
    outputWavPath = file.path;
  }

  void _writeAscii(ByteData buf, int offset, String s) {
    for (var i = 0; i < s.length; i++) {
      buf.setUint8(offset + i, s.codeUnitAt(i));
    }
  }

  /// Downsample to ~200 amplitude bars for the waveform painter.
  void _buildWaveform() {
    const bars = 200;
    if (_pcmBuffer.isEmpty) {
      waveformSamples = List.filled(bars, 0.0);
      return;
    }
    final step = (_pcmBuffer.length / bars).ceil().clamp(1, _pcmBuffer.length);
    waveformSamples = List.generate(bars, (i) {
      final start = i * step;
      if (start >= _pcmBuffer.length) return 0.0;
      final end = (start + step).clamp(0, _pcmBuffer.length);
      double peak = 0;
      for (var j = start; j < end; j++) {
        final abs = _pcmBuffer[j].abs();
        if (abs > peak) peak = abs;
      }
      return peak;
    });
  }

  void clear() {
    _chunkSub?.cancel();
    _chunkSub = null;
    outputWavPath = null;
    waveformSamples = [];
    _pcmBuffer.clear();
    isReady = false;
    isGenerating = false;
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
