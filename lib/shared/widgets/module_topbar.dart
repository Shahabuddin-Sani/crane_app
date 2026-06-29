// lib/shared/widgets/module_topbar.dart
import 'package:flutter/material.dart';
import '../../app/theme.dart';
import '../../src/bindings/engine_status.dart';

class ModuleTopbar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final String subtitle;
  final EngineStatus? status;
  final List<Widget>? trailing;

  const ModuleTopbar({
    super.key,
    required this.title,
    required this.subtitle,
    this.status,
    this.trailing,
  });

  @override
  Size get preferredSize => const Size.fromHeight(52);

  @override
  Widget build(BuildContext context) {
    final cc = Theme.of(context).extension<CraneColors>()!;
    final s = status;

    return Container(
      height: 52,
      decoration: BoxDecoration(
        color: cc.topbarBg,
        border: Border(bottom: BorderSide(color: cc.border, width: 0.5)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w600)),
              Text(subtitle,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurface.withOpacity(0.45),
                      )),
            ],
          ),
          const Spacer(),
          if (s != null && s.device != 'Initialising…') ...[
            _Chip(
              label: s.device,
              dotColor: const Color(0xFF1D9E75),
              bgColor: Theme.of(context).colorScheme.surface,
              borderColor: cc.border,
              textColor: Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
            ),
            const SizedBox(width: 6),
            if (s.tokensPerSec > 0)
              _Chip(
                label: '${s.tokensPerSec.toStringAsFixed(1)} tok/s',
                bgColor: cc.green50,
                borderColor: cc.green100,
                textColor: cc.green600,
              ),
            const SizedBox(width: 8),
          ],
          if (trailing != null) ...trailing!,
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final Color? dotColor;
  final Color bgColor;
  final Color borderColor;
  final Color textColor;

  const _Chip({
    required this.label,
    this.dotColor,
    required this.bgColor,
    required this.borderColor,
    required this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: borderColor, width: 0.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dotColor != null) ...[
            Container(
                width: 5, height: 5,
                decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle)),
            const SizedBox(width: 5),
          ],
          Text(label,
              style: TextStyle(fontSize: 11, color: textColor, fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }
}
