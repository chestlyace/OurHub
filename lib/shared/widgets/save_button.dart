import 'package:flutter/material.dart';

import '../../core/network/error_message.dart';
import '../theme/app_theme.dart';
import 'neu_button.dart';

/// The button at the bottom of a sheet. Closes the sheet once [onSave] has
/// worked; when it fails, the sheet stays open and says why. Greyed out while
/// [onSave] is null.
class SaveButton extends StatefulWidget {
  const SaveButton({super.key, required this.label, required this.onSave});

  final String label;
  final Future<void> Function()? onSave;

  @override
  State<SaveButton> createState() => _SaveButtonState();
}

class _SaveButtonState extends State<SaveButton> {
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    final save = widget.onSave;
    if (save == null || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await save();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _error = errorMessage(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onSave != null && !_saving;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_error != null) ...[
          Text(
            _error!,
            style: AppTextStyles.bodyMd.copyWith(color: NeuColors.error),
          ),
          const SizedBox(height: 12),
        ],
        NeuButton(
          expanded: true,
          circle: false,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          onTap: _save,
          color: enabled ? NeuColors.primary : NeuColors.surfaceContainerHigh,
          child: Text(
            widget.label,
            style: AppTextStyles.bodyMd.copyWith(
              color: enabled ? NeuColors.onPrimary : NeuColors.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
