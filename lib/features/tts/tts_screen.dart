// lib/features/tts/tts_screen.dart
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:just_audio/just_audio.dart';
import 'package:provider/provider.dart';

import '../../app/theme.dart';
import '../../shared/models/settings_model.dart';
import '../../shared/widgets/module_topbar.dart';
import '../../shared/widgets/metrics_row.dart';
import '../../shared/widgets/model_path_picker.dart';
import 'tts_view_model.dart';
import 'waveform_painter.dart';

class TtsScreen extends StatefulWidget {
  const TtsScreen({super.key});

  @override
  State<TtsScreen> createState() => _TtsScreenState();
}

class _TtsScreenState extends State<TtsScreen> {
  final _textController = TextEditingController();
  final _player = AudioPlayer();
  bool _isPlaying = false;
  double _playbackPosition = 0; // 0.0 – 1.0

  @override
  void initState() {
    super.initState();
    _player.playerStateStream.listen((state) {
      if (mounted) {
        setState(() {
          _isPlaying = state.playing;
        });
      }
    });
    _player.positionStream.listen((pos) {
      final dur = _player.duration;
      if (dur != null && dur.inMilliseconds > 0 && mounted) {
        setState(() {
          _playbackPosition = (pos.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0);
        });
      }
    });
  }

  @override
  void dispose() {
    _textController.dispose();
    _player.dispose();
    super.dispose();
  }

  Future<void> _pickReference(TtsViewModel vm) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.audio,
      dialogTitle: 'Select reference voice audio (≥3 seconds)',
    );
    if (result != null && result.files.single.path != null) {
      vm.setReferenceAudio(result.files.single.path!);
    }
  }

  Future<void> _playOutput(String path) async {
    await _player.setFilePath(path);
    await _player.play();
  }

  Future<void> _togglePlayback(String path) async {
    if (_isPlaying) {
      await _player.pause();
    } else {
      if (_player.processingState == ProcessingState.completed) {
        await _player.seek(Duration.zero);
      }
      await _playOutput(path);
    }
  }

  Future<void> _exportWav(String path) async {
    // On desktop, copy to Downloads. On Android/iOS path is already accessible.
    // We surface the path so the user can copy it.
    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Export path'),
        content: SelectableText(path),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<TtsViewModel>();
    final settings = context.watch<SettingsModel>();
    final cc = Theme.of(context).extension<CraneColors>()!;

    if (vm.modelPath != settings.ttsModelPath) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        vm.modelPath = settings.ttsModelPath;
      });
    }

    return Column(
      children: [
        ModuleTopbar(
          title: 'Voice TTS',
          subtitle: 'Qwen3-TTS 1.7B — voice cloning from 3 s reference',
          status: vm.status,
          trailing: [
            if (vm.latencyMs > 0)
              Container(
                margin: const EdgeInsets.only(right: 4),
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: cc.green50,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: cc.green100, width: 0.5),
                ),
                child: Text(
                  '${vm.latencyMs} ms latency',
                  style: TextStyle(fontSize: 11, color: cc.green600, fontWeight: FontWeight.w500),
                ),
              ),
          ],
        ),

        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: MetricsRow(status: vm.status),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: ModelPathPicker(
            label: 'TTS',
            currentPath: settings.ttsModelPath,
            onPathSelected: (p) {
              settings.setTtsModelPath(p);
              vm.modelPath = p;
            },
          ),
        ),

        if (vm.errorMessage != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: _ErrorBanner(
              message: vm.errorMessage!,
              onDismiss: () {
                vm.errorMessage = null;
                vm.notifyListeners();
              },
            ),
          ),

        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                // Top row: reference audio + text input
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Reference audio card
                    SizedBox(
                      width: 220,
                      child: _SectionCard(
                        title: 'Reference voice',
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Upload 3 s or more of the target voice',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: Theme.of(context).colorScheme.onSurface.withOpacity(0.45),
                                  ),
                            ),
                            const SizedBox(height: 10),
                            GestureDetector(
                              onTap: () => _pickReference(vm),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).scaffoldBackgroundColor,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: vm.referenceAudioPath != null
                                        ? cc.green100
                                        : cc.borderStrong,
                                    width: 0.5,
                                    style: BorderStyle.solid,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.audio_file_rounded,
                                      size: 16,
                                      color: vm.referenceAudioPath != null
                                          ? cc.green600
                                          : Theme.of(context).colorScheme.onSurface.withOpacity(0.4),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        vm.referenceAudioPath != null
                                            ? vm.referenceAudioPath!.split('/').last
                                            : 'Upload .wav or .mp3',
                                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                              color: vm.referenceAudioPath != null
                                                  ? Theme.of(context).colorScheme.onSurface.withOpacity(0.7)
                                                  : Theme.of(context).colorScheme.onSurface.withOpacity(0.35),
                                            ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (vm.referenceAudioPath == null) ...[
                              const SizedBox(height: 8),
                              Text(
                                'Leave empty to use the default preset voice',
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                      fontSize: 10,
                                      color: Theme.of(context).colorScheme.onSurface.withOpacity(0.3),
                                    ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    // Text input card
                    Expanded(
                      child: _SectionCard(
                        title: 'Text to synthesise',
                        child: Column(
                          children: [
                            TextField(
                              controller: _textController,
                              minLines: 4,
                              maxLines: 6,
                              decoration: const InputDecoration(
                                hintText: 'Enter text here — Crane will synthesise it in the reference voice…',
                              ),
                            ),
                            const SizedBox(height: 10),
                            Align(
                              alignment: Alignment.centerRight,
                              child: ElevatedButton.icon(
                                onPressed: vm.isGenerating
                                    ? null
                                    : () => vm.synthesise(_textController.text),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF1D9E75),
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(8)),
                                  elevation: 0,
                                ),
                                icon: vm.isGenerating
                                    ? const SizedBox(
                                        width: 14, height: 14,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2, color: Colors.white))
                                    : const Icon(Icons.record_voice_over_rounded, size: 16),
                                label: Text(
                                  vm.isGenerating ? 'Synthesising…' : 'Synthesise',
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 14),

                // Waveform player card
                _SectionCard(
                  title: 'Output',
                  child: Column(
                    children: [
                      // Waveform + playback
                      Row(
                        children: [
                          // Play/pause button
                          GestureDetector(
                            onTap: vm.outputWavPath != null
                                ? () => _togglePlayback(vm.outputWavPath!)
                                : null,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 150),
                              width: 36, height: 36,
                              decoration: BoxDecoration(
                                color: vm.outputWavPath != null ? cc.green50 : cc.metricCard,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: vm.outputWavPath != null ? cc.green100 : cc.border,
                                  width: 0.5,
                                ),
                              ),
                              child: Center(
                                child: Icon(
                                  _isPlaying
                                      ? Icons.pause_rounded
                                      : Icons.play_arrow_rounded,
                                  size: 20,
                                  color: vm.outputWavPath != null
                                      ? cc.green600
                                      : Theme.of(context).colorScheme.onSurface.withOpacity(0.3),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          // Waveform painter
                          Expanded(
                            child: SizedBox(
                              height: 48,
                              child: vm.isGenerating
                                  ? _GeneratingWaveform()
                                  : CustomPaint(
                                      painter: WaveformPainter(
                                        samples: vm.waveformSamples,
                                        playbackPosition: _playbackPosition,
                                        activeColor: cc.green400,
                                        inactiveColor: cc.border,
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          // Duration / export
                          if (vm.outputWavPath != null) ...[
                            StreamBuilder(
                              stream: _player.positionStream,
                              builder: (ctx, snap) {
                                final pos = snap.data ?? Duration.zero;
                                final dur = _player.duration ?? Duration.zero;
                                String fmt(Duration d) =>
                                    '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
                                return Text(
                                  '${fmt(pos)} / ${fmt(dur)}',
                                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                        color: Theme.of(context).colorScheme.onSurface.withOpacity(0.45),
                                      ),
                                );
                              },
                            ),
                            const SizedBox(width: 10),
                            GestureDetector(
                              onTap: () => _exportWav(vm.outputWavPath!),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.surface,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: cc.border, width: 0.5),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.download_rounded, size: 13,
                                        color: Theme.of(context).colorScheme.onSurface.withOpacity(0.5)),
                                    const SizedBox(width: 4),
                                    Text('.wav',
                                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                              color: Theme.of(context).colorScheme.onSurface.withOpacity(0.5),
                                            )),
                                  ],
                                ),
                              ),
                            ),
                          ] else
                            Text(
                              vm.isGenerating ? 'Generating…' : 'No output yet',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: Theme.of(context).colorScheme.onSurface.withOpacity(0.35),
                                  ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final Widget child;
  const _SectionCard({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    final cc = Theme.of(context).extension<CraneColors>()!;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cc.border, width: 0.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurface.withOpacity(0.45),
                    fontWeight: FontWeight.w500,
                  )),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _GeneratingWaveform extends StatefulWidget {
  @override
  State<_GeneratingWaveform> createState() => _GeneratingWaveformState();
}

class _GeneratingWaveformState extends State<_GeneratingWaveform>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))
      ..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) => CustomPaint(
        painter: _PulsingBarsPainter(
          progress: _ctrl.value,
          color: Theme.of(context).extension<CraneColors>()!.green400,
        ),
      ),
    );
  }
}

class _PulsingBarsPainter extends CustomPainter {
  final double progress;
  final Color color;
  const _PulsingBarsPainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    const barCount = 40;
    final barWidth = size.width / barCount * 0.6;
    final gap = size.width / barCount * 0.4;
    final paint = Paint()..color = color.withOpacity(0.6)..strokeCap = StrokeCap.round;

    for (var i = 0; i < barCount; i++) {
      final phase = (i / barCount + progress) % 1.0;
      final height = size.height * (0.15 + 0.7 * (0.5 + 0.5 * _sin(phase * 2 * 3.14159)));
      final x = i * (barWidth + gap) + barWidth / 2;
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(x, size.height / 2), width: barWidth, height: height),
        const Radius.circular(2),
      );
      canvas.drawRRect(rect, paint);
    }
  }

  double _sin(double x) {
    // Simple sine approximation
    final t = x / (2 * 3.14159);
    final t2 = t - t.floor();
    return 4 * t2 * (1 - t2);
  }

  @override
  bool shouldRepaint(_PulsingBarsPainter old) => old.progress != progress;
}

class _ErrorBanner extends StatelessWidget {
  final String message;
  final VoidCallback onDismiss;
  const _ErrorBanner({required this.message, required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFFCEBEB),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFF09595), width: 0.5),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, size: 15, color: Color(0xFFA32D2D)),
          const SizedBox(width: 8),
          Expanded(child: Text(message, style: const TextStyle(fontSize: 12, color: Color(0xFFA32D2D)))),
          GestureDetector(onTap: onDismiss, child: const Icon(Icons.close, size: 14, color: Color(0xFFA32D2D))),
        ],
      ),
    );
  }
}
