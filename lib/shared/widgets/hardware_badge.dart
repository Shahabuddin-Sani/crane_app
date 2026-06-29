// lib/shared/widgets/hardware_badge.dart
import 'package:flutter/material.dart';
import '../../app/theme.dart';
import '../../src/bindings/engine_status.dart';

class HardwareBadge extends StatelessWidget {
  final EngineStatus status;
  const HardwareBadge({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final cc = Theme.of(context).extension<CraneColors>()!;
    final hasVram = status.vramTotalGb > 0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: cc.border, width: 0.5),
      ),
      child: Row(
        children: [
          Container(
            width: 7, height: 7,
            decoration: BoxDecoration(
              color: const Color(0xFF1D9E75),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  status.device,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w500,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                  overflow: TextOverflow.ellipsis,
                ),
                if (hasVram) ...[
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LinearProgressIndicator(
                            value: status.vramPercent,
                            minHeight: 3,
                            backgroundColor: cc.border,
                            valueColor: AlwaysStoppedAnimation(cc.green400),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${status.vramUsedGb.toStringAsFixed(1)} / ${status.vramTotalGb.toStringAsFixed(0)} GB',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              fontSize: 10,
                              color: Theme.of(context).colorScheme.onSurface.withOpacity(0.45),
                            ),
                      ),
                    ],
                  ),
                ] else
                  Text(
                    'Waiting for engine…',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontSize: 10,
                          color: Theme.of(context).colorScheme.onSurface.withOpacity(0.45),
                        ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
