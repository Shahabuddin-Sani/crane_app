// lib/features/vision/vision_screen.dart
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:file_picker/file_picker.dart';
import 'package:provider/provider.dart';

import '../../app/theme.dart';
import '../../shared/models/settings_model.dart';
import '../../shared/widgets/module_topbar.dart';
import '../../shared/widgets/metrics_row.dart';
import '../../shared/widgets/model_path_picker.dart';
import 'vision_view_model.dart';

class VisionScreen extends StatefulWidget {
  const VisionScreen({super.key});

  @override
  State<VisionScreen> createState() => _VisionScreenState();
}

class _VisionScreenState extends State<VisionScreen> {
  final _promptController = TextEditingController();

  @override
  void dispose() {
    _promptController.dispose();
    super.dispose();
  }

  Future<void> _pickImage(VisionViewModel vm) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      dialogTitle: 'Select image for vision analysis',
    );
    if (result != null && result.files.single.path != null) {
      vm.setImage(result.files.single.path!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<VisionViewModel>();
    final settings = context.watch<SettingsModel>();
    final cc = Theme.of(context).extension<CraneColors>()!;

    if (vm.modelPath != settings.vlmModelPath) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        vm.modelPath = settings.vlmModelPath;
      });
    }

    return Column(
      children: [
        ModuleTopbar(
          title: 'Vision (VLM)',
          subtitle: 'Qwen3-VL — image analysis and description',
          status: vm.status,
          trailing: [
            if (vm.imagePath != null || vm.outputText.isNotEmpty)
              IconButton(
                tooltip: 'Clear',
                icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                onPressed: vm.clear,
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
            label: 'VLM',
            currentPath: settings.vlmModelPath,
            onPathSelected: (p) {
              settings.setVlmModelPath(p);
              vm.modelPath = p;
            },
          ),
        ),
        if (vm.errorMessage != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: _ErrorBanner(message: vm.errorMessage!, onDismiss: () {
              vm.clearError();
            }),
          ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Image panel
                SizedBox(
                  width: 280,
                  child: Column(
                    children: [
                      Expanded(
                        child: vm.imagePath != null
                            ? _ImagePreview(
                                path: vm.imagePath!,
                                onSwap: () => _pickImage(vm),
                              )
                            : _ImageDropZone(onTap: () => _pickImage(vm)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                // Output + prompt
                Expanded(
                  child: Column(
                    children: [
                      // Output area
                      Expanded(
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: cc.assistBubble,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: cc.border, width: 0.5),
                          ),
                          child: vm.outputText.isEmpty
                              ? Center(
                                  child: Text(
                                    vm.imagePath == null
                                        ? 'Upload an image, then enter a prompt below'
                                        : 'Enter a prompt and press Analyse',
                                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38),
                                        ),
                                    textAlign: TextAlign.center,
                                  ),
                                )
                              : SingleChildScrollView(
                                  child: MarkdownBody(data: vm.outputText),
                                ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      // Prompt input
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _promptController,
                              decoration: const InputDecoration(
                                hintText: 'Describe this image in detail…',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _AnalyseButton(
                            isStreaming: vm.isStreaming,
                            onTap: () => vm.analyse(_promptController.text),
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

class _ImageDropZone extends StatelessWidget {
  final VoidCallback onTap;
  const _ImageDropZone({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cc = Theme.of(context).extension<CraneColors>()!;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: cc.borderStrong,
            width: 0.5,
            style: BorderStyle.solid,
          ),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.add_photo_alternate_outlined,
                  size: 36, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.35)),
              const SizedBox(height: 10),
              Text('Drop an image here',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500)),
              const SizedBox(height: 4),
              Text('PNG, JPG, WebP',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38),
                      )),
              const SizedBox(height: 4),
              Text('Path passed directly to Crane via path_provider',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: 10,
                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.28),
                      )),
            ],
          ),
        ),
      ),
    );
  }
}

class _ImagePreview extends StatelessWidget {
  final String path;
  final VoidCallback onSwap;
  const _ImagePreview({required this.path, required this.onSwap});

  @override
  Widget build(BuildContext context) {
    final cc = Theme.of(context).extension<CraneColors>()!;
    return Stack(
      fit: StackFit.expand,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Image.file(File(path), fit: BoxFit.cover),
        ),
        Positioned(
          top: 8, right: 8,
          child: GestureDetector(
            onTap: onSwap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(5),
              ),
              child: const Text('Swap', style: TextStyle(color: Colors.white, fontSize: 11)),
            ),
          ),
        ),
      ],
    );
  }
}

class _AnalyseButton extends StatelessWidget {
  final bool isStreaming;
  final VoidCallback onTap;
  const _AnalyseButton({required this.isStreaming, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      onPressed: isStreaming ? null : onTap,
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFF1D9E75),
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        elevation: 0,
      ),
      child: isStreaming
          ? const SizedBox(
              width: 16, height: 16,
              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
          : const Text('Analyse', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
    );
  }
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
          Expanded(
            child: Text(message,
                style: const TextStyle(fontSize: 12, color: Color(0xFFA32D2D))),
          ),
          GestureDetector(
            onTap: onDismiss,
            child: const Icon(Icons.close, size: 14, color: Color(0xFFA32D2D)),
          ),
        ],
      ),
    );
  }
}
