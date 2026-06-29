// lib/shared/widgets/metrics_row.dart
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../app/theme.dart';
import '../../src/bindings/engine_status.dart';

class MetricsRow extends StatelessWidget {
  final EngineStatus status;
  const MetricsRow({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final cc = Theme.of(context).extension<CraneColors>()!;

    return Row(
      children: [
        _MetricCard(
          label: 'Context used',
          value: NumberFormat.compact().format(status.contextTokens),
          sub: 'of 32 768 tokens',
        ),
        const SizedBox(width: 8),
        _MetricCard(
          label: 'Tokens / sec',
          value: status.tokensPerSec > 0
              ? status.tokensPerSec.toStringAsFixed(1)
              : '—',
          valueColor: cc.green600,
        ),
        const SizedBox(width: 8),
        _MetricCard(
          label: 'VRAM usage',
          value: status.vramTotalGb > 0
              ? '${status.vramUsedGb.toStringAsFixed(1)} GB'
              : '—',
          valueColor: status.vramPercent > 0.8
              ? const Color(0xFFBA7517)
              : null,
        ),
        const SizedBox(width: 8),
        _MetricCard(
          label: 'Time to first tok',
          value: status.timeToFirstTokenMs > 0
              ? '${status.timeToFirstTokenMs} ms'
              : '—',
        ),
      ],
    );
  }
}

class _MetricCard extends StatelessWidget {
  final String label;
  final String value;
  final String? sub;
  final Color? valueColor;

  const _MetricCard({
    required this.label,
    required this.value,
    this.sub,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final cc = Theme.of(context).extension<CraneColors>()!;

    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: cc.metricCard,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: cc.border, width: 0.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurface.withOpacity(0.45),
                    )),
            const SizedBox(height: 3),
            Text(value,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontSize: 18,
                      fontWeight: FontWeight.w500,
                      color: valueColor,
                    )),
            if (sub != null)
              Text(sub!,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: 10,
                        color: Theme.of(context).colorScheme.onSurface.withOpacity(0.38),
                      )),
          ],
        ),
      ),
    );
  }
}
