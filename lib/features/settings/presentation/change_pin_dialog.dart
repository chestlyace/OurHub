import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/theme/app_theme.dart';
import '../../auth/data/couple_repository.dart';

/// Pops with true once the PIN has changed.
class ChangePinDialog extends ConsumerStatefulWidget {
  const ChangePinDialog({super.key});

  @override
  ConsumerState<ChangePinDialog> createState() => _ChangePinDialogState();
}

class _ChangePinDialogState extends ConsumerState<ChangePinDialog> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _repeat = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _repeat.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_current.text.length != 4 || _next.text.length != 4) {
      return setState(() => _error = 'PINs have 4 digits');
    }
    if (_next.text != _repeat.text) {
      return setState(() => _error = "The new PINs don't match");
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(coupleRepositoryProvider)
          .changePin(current: _current.text, next: _next.text);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = pinErrorMessage(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: NeuColors.surfaceContainer,
      title: const Text('Change shared PIN'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _field('Current PIN', _current),
            _field('New PIN', _next),
            _field('Repeat new PIN', _repeat),
            if (_error != null)
              Text(
                _error!,
                style: AppTextStyles.bodyMd.copyWith(color: NeuColors.error),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: const Text('Change PIN'),
        ),
      ],
    );
  }

  Widget _field(String label, TextEditingController controller) => TextField(
        controller: controller,
        obscureText: true,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        maxLength: 4,
        decoration: InputDecoration(labelText: label, counterText: ''),
      );
}
