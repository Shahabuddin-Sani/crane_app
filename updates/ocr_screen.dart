// lib/features/ocr/ocr_screen.dart
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:provider/provider.dart';

import '../../app/theme.dart';
import '../../shared/models/settings_model.dart';
import '../../shared/widgets/module_topbar.dart';
import '../../shared/widgets/metrics_row.dart';
import '../../shared/widgets/model_path_picker.dart';
import 'ocr_view_model.dart';

class OcrScreen extends StatelessWidget {
  const OcrScreen({super.key});

  Future<void> _pickImage(OcrViewModel vm) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      dialogTitle: 'Select image for OCR',
    );
    if (result != null && result.files.single.path != null) {
      vm.setImage(result.files.single.path!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<OcrViewModel>();
    final settings = context.watch<SettingsModel>();
    final cc = Theme.of(context).extension<CraneColors>()!;

    if (vm.modelPath != settings.ocrModelPath) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        vm.modelPath = settings.ocrModelPath;
      });
    }

    return Column(
      children: [
        ModuleTopbar(
          title: 'OCR',
          subtitle: 'PaddleOCR-VL — extract text from any image',
          status: vm.status,
          trailing: [
            if (vm.imagePath != null || vm.extractedText.isNotEmpty)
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
            label: 'OCR',
            currentPath: settings.ocrModelPath,
            onPathSelected: (p) {
              settings.setOcrModelPath(p);
              vm.modelPath = p;
            },
          ),
        ),

        if (vm.errorMessage != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: _ErrorBanner(message: vm.errorMessage!, onDismiss: vm.clearError),
          ),

        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Left: image panel
                SizedBox(
                  width: 300,
                  child: Column(
                    children: [
                      Expanded(
                        child: vm.imagePath != null
                            ? _ImagePanel(
                                path: vm.imagePath!,
                                onSwap: () => _pickImage(vm),
                              )
                            : _DropZone(onTap: () => _pickImage(vm)),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed:
                              vm.imagePath == null || vm.isProcessing ? null : vm.extract,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF1D9E75),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8)),
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                          ),
                          icon: vm.isProcessing
                              ? const SizedBox(
                                  width: 15, height: 15,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2, color: Colors.white))
                              : const Icon(Icons.document_scanner_outlined, size: 17),
                          label: Text(
                            vm.isProcessing ? 'Extracting…' : 'Extract text',
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 14),

                // Right: output panel
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header with confidence + copy button
                      Row(
                        children: [
                          Text(
                            'Extracted text',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.45),
                                  fontWeight: FontWeight.w500,
                                ),
                          ),
                          if (vm.confidence > 0) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: vm.confidence > 0.85 ? cc.green50 : const Color(0xFFFFF3E0),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: vm.confidence > 0.85 ? cc.green100 : const Color(0xFFFFCC80),
                                  width: 0.5,
                                ),
                              ),
                              child: Text(
                                '${(vm.confidence * 100).toStringAsFixed(1)}% confidence',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: vm.confidence > 0.85 ? cc.green600 : const Color(0xFFE65100),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                          const Spacer(),
                          if (vm.extractedText.isNotEmpty)
                            TextButton.icon(
                              onPressed: () {
                                Clipboard.setData(ClipboardData(text: vm.extractedText));
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Copied to clipboard'),
                                    duration: Duration(seconds: 1),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.copy_outlined, size: 13),
                              label: const Text('Copy', style: TextStyle(fontSize: 12)),
                              style: TextButton.styleFrom(
                                foregroundColor: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: cc.border, width: 0.5),
                          ),
                          child: vm.extractedText.isEmpty
                              ? Center(
                                  child: Text(
                                    vm.isProcessing
                                        ? 'Running OCR…'
                                        : vm.imagePath == null
                                            ? 'Upload an image and press Extract text'
                                            : 'Press Extract text to begin',
                                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.35),
                                        ),
                                    textAlign: TextAlign.center,
                                  ),
                                )
                              : SelectableText(
                                  vm.extractedText,
                                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                        fontFamily: 'monospace',
                                        height: 1.7,
                                      ),
                                ),
                        ),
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

class _DropZone extends StatelessWidget {
  final VoidCallback onTap;
  const _DropZone({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cc = Theme.of(context).extension<CraneColors>()!;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: cc.borderStrong, width: 0.5),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.document_scanner_outlined,
                  size: 36,
                  color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3)),
              const SizedBox(height: 10),
              Text('Drop an image here',
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w500)),
              const SizedBox(height: 4),
              Text('PNG, JPG, WebP, PDF scans',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.38),
                      )),
            ],
          ),
        ),
      ),
    );
  }
}

class _ImagePanel extends StatelessWidget {
  final String path;
  final VoidCallback onSwap;
  const _ImagePanel({required this.path, required this.onSwap});

  @override
  Widget build(BuildContext context) {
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
