// lib/shared/widgets/model_path_picker.dart
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import '../../app/theme.dart';

class ModelPathPicker extends StatelessWidget {
  final String label;
  final String currentPath;
  final ValueChanged<String> onPathSelected;

  const ModelPathPicker({
    super.key,
    required this.label,
    required this.currentPath,
    required this.onPathSelected,
  });

  Future<void> _pick(BuildContext context) async {
    final result = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'Select $label model directory',
    );
    if (result != null) onPathSelected(result);
  }

  @override
  Widget build(BuildContext context) {
    final cc = Theme.of(context).extension<CraneColors>()!;
    final hasPath = currentPath.isNotEmpty;

    return InkWell(
      onTap: () => _pick(context),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: hasPath ? cc.green100 : cc.border,
            width: 0.5,
          ),
        ),
        child: Row(
          children: [
            Icon(
              hasPath ? Icons.folder_rounded : Icons.folder_open_rounded,
              size: 16,
              color: hasPath ? cc.green600 : Theme.of(context).colorScheme.onSurface.withOpacity(0.45),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                hasPath ? currentPath : 'Select $label model directory…',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: hasPath
                          ? Theme.of(context).colorScheme.onSurface.withOpacity(0.7)
                          : Theme.of(context).colorScheme.onSurface.withOpacity(0.4),
                      fontFamily: hasPath ? 'monospace' : null,
                    ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              'Change',
              style: TextStyle(fontSize: 11, color: cc.green600),
            ),
          ],
        ),
      ),
    );
  }
}
