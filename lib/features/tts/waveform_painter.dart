// lib/features/tts/waveform_painter.dart
import 'package:flutter/material.dart';

class WaveformPainter extends CustomPainter {
  final List<double> samples;
  final double playbackPosition; // 0.0 – 1.0
  final Color activeColor;
  final Color inactiveColor;

  const WaveformPainter({
    required this.samples,
    required this.playbackPosition,
    required this.activeColor,
    required this.inactiveColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (samples.isEmpty) return;

    final barCount = samples.length;
    final totalWidth = size.width;
    final barWidth = (totalWidth / barCount * 0.55).clamp(1.0, 8.0);
    final gap = totalWidth / barCount - barWidth;
    final playedX = totalWidth * playbackPosition;

    final activePaint = Paint()
      ..color = activeColor
      ..strokeCap = StrokeCap.round;
    final inactivePaint = Paint()
      ..color = inactiveColor
      ..strokeCap = StrokeCap.round;

    for (var i = 0; i < barCount; i++) {
      final amplitude = samples[i].clamp(0.0, 1.0);
      final minHeight = 3.0;
      final barHeight = (minHeight + (size.height - minHeight) * amplitude).clamp(minHeight, size.height);
      final x = i * (barWidth + gap);
      final isPlayed = x <= playedX;

      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(x + barWidth / 2, size.height / 2),
          width: barWidth,
          height: barHeight,
        ),
        const Radius.circular(2),
      );
      canvas.drawRRect(rect, isPlayed ? activePaint : inactivePaint);
    }
  }

  @override
  bool shouldRepaint(WaveformPainter old) =>
      old.playbackPosition != playbackPosition ||
      old.samples.length != samples.length;
}
