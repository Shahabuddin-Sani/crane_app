// lib/shared/widgets/app_shell.dart
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../app/theme.dart';
import '../../src/bindings/engine_status.dart';
import 'hardware_badge.dart';

class AppShell extends StatefulWidget {
  final Widget child;
  const AppShell({super.key, required this.child});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  EngineStatus _status = EngineStatus.empty();

  @override
  void initState() {
    super.initState();
    EngineStatus.stream.listen((s) {
      if (mounted) setState(() => _status = s);
    });
  }

  static const _routes = [
    ('/chat',   Icons.chat_bubble_outline_rounded,       'LLM chat',     'Qwen3'),
    ('/vision', Icons.image_search_rounded,              'Vision (VLM)', 'VL 2B'),
    ('/tts',    Icons.graphic_eq_rounded,                'Voice TTS',    '1.7B'),
    ('/ocr',    Icons.document_scanner_outlined,         'OCR',          'PaddleOCR'),
  ];

  static const _utilRoutes = [
    ('/settings', Icons.tune_rounded, 'Settings'),
  ];

  @override
  Widget build(BuildContext context) {
    final loc = GoRouterState.of(context).uri.toString();
    final cc = Theme.of(context).extension<CraneColors>()!;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      body: Row(
        children: [
          // ── Sidebar ──────────────────────────────────────────────
          Container(
            width: 220,
            decoration: BoxDecoration(
              color: cc.sidebarBg,
              border: Border(right: BorderSide(color: cc.border, width: 0.5)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Logo
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
                  child: Row(
                    children: [
                      Container(
                        width: 30, height: 30,
                        decoration: BoxDecoration(
                          color: const Color(0xFF1D9E75),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Center(
                          child: Text('🦩', style: TextStyle(fontSize: 16)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Crane',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w600)),
                          Text('Local inference',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: Theme.of(context).colorScheme.onSurface.withOpacity(0.45))),
                        ],
                      ),
                    ],
                  ),
                ),
                Divider(height: 0.5, thickness: 0.5, color: cc.border),
                const SizedBox(height: 8),
                // Capabilities section
                _SectionLabel('Capabilities'),
                ..._routes.map((r) => _NavItem(
                      icon: r.$2,
                      label: r.$3,
                      badge: r.$4,
                      active: loc.startsWith(r.$1),
                      onTap: () => context.go(r.$1),
                    )),
                const SizedBox(height: 12),
                Divider(height: 0.5, thickness: 0.5, color: cc.border),
                const SizedBox(height: 8),
                _SectionLabel('Tools'),
                ..._utilRoutes.map((r) => _NavItem(
                      icon: r.$2,
                      label: r.$3,
                      active: loc.startsWith(r.$1),
                      onTap: () {
                        // Settings screen — show dialog for now
                        _showSettings(context);
                      },
                    )),
                const Spacer(),
                // Hardware status footer
                Divider(height: 0.5, thickness: 0.5, color: cc.border),
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: HardwareBadge(status: _status),
                ),
              ],
            ),
          ),
          // ── Main content ─────────────────────────────────────────
          Expanded(child: widget.child),
        ],
      ),
    );
  }

  void _showSettings(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => const _SettingsDialog(),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String label;
  const _SectionLabel(this.label);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
      child: Text(
        label.toUpperCase(),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurface.withOpacity(0.38),
              letterSpacing: 0.08,
            ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? badge;
  final bool active;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.label,
    this.badge,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cc = Theme.of(context).extension<CraneColors>()!;
    final activeText = cc.green600;
    final activeBg = cc.green50;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: active ? activeBg : Colors.transparent,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              children: [
                Icon(icon,
                    size: 17,
                    color: active
                        ? activeText
                        : Theme.of(context).colorScheme.onSurface.withOpacity(0.55)),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: active
                              ? activeText
                              : Theme.of(context).colorScheme.onSurface.withOpacity(0.7),
                          fontWeight: active ? FontWeight.w600 : FontWeight.normal,
                        ),
                  ),
                ),
                if (badge != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: active ? cc.green100 : Theme.of(context).colorScheme.onSurface.withOpacity(0.07),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: active ? cc.green400.withOpacity(0.4) : cc.border,
                        width: 0.5,
                      ),
                    ),
                    child: Text(
                      badge!,
                      style: TextStyle(
                          fontSize: 10,
                          color: active
                              ? cc.green600
                              : Theme.of(context).colorScheme.onSurface.withOpacity(0.45)),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// Quick settings dialog
class _SettingsDialog extends StatelessWidget {
  const _SettingsDialog();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Settings'),
      content: const SizedBox(
        width: 400,
        child: Text(
            'Theme, model paths, and inference parameters are managed per-screen.\n\n'
            'Use the folder icon in each module to set the local model directory.'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
