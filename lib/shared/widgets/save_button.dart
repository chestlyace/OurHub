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
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave!();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _error = errorMessage(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_error != null) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              _error!,
              style: AppTextStyles.bodyMd.copyWith(color: NeuColors.error),
            ),
          ),
          const SizedBox(height: 12),
        ],
        MainButton(
          label: widget.label,
          busy: _saving,
          onTap: widget.onSave == null ? null : _save,
        ),
      ],
    );
  }
}
