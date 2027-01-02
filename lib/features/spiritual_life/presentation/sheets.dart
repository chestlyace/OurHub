import 'package:flutter/material.dart';

import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/neu_well.dart';
import '../../../shared/widgets/pressable.dart';

Future<void> showSheet(BuildContext context, Widget sheet) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: NeuColors.surfaceContainerLow,
      builder: (_) => sheet,
    );

/// What is in a sheet. It scrolls when there is no room, such as above the
/// keyboard.
class SheetBody extends StatelessWidget {
  const SheetBody({
    super.key,
    required this.title,
    required this.children,
    this.onBack,
  });

  final String title;
  final List<Widget> children;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final covered = MediaQuery.viewInsetsOf(context).bottom +
        MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: covered),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (onBack != null) BackButton(onPressed: onBack),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: AppTextStyles.headlineMd
                          .copyWith(color: NeuColors.onSurface),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }
}

InputDecoration sheetField(String label) => InputDecoration(
      labelText: label,
      labelStyle:
          AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant),
      counterText: '',
    );

/// Shows a value that is chosen in a dialog, such as a date.
class PickerField extends StatelessWidget {
  const PickerField({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
        label: '$label, $value',
        onTap: onTap,
        child: SizedBox(
          width: double.infinity,
          child: NeuWell(
            borderRadius: 12,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: AppTextStyles.labelCaps
                      .copyWith(color: NeuColors.onSurfaceVariant),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: AppTextStyles.bodyMd
                      .copyWith(color: NeuColors.onSurface),
                ),
              ],
            ),
          ),
        ),
      );
}

/// The "..." of a card: changes or deletes what the card is about.
class ItemMenuButton extends StatelessWidget {
  const ItemMenuButton({
    super.key,
    required this.name,
    required this.onDelete,
    this.onEdit,
  });

  final String name;
  final VoidCallback? onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Options for $name',
        icon: Icon(Icons.more_horiz, color: NeuColors.onSurface),
        onPressed: () => showSheet(
          context,
          SheetBody(
            title: name,
            children: [
              if (onEdit != null)
                _MenuItem(
                    icon: Icons.edit_outlined, text: 'Edit', onTap: onEdit!),
              _MenuItem(
                icon: Icons.delete_outline,
                text: 'Delete',
                color: NeuColors.error,
                onTap: onDelete,
              ),
            ],
          ),
        ),
      );
}

class _MenuItem extends StatelessWidget {
  const _MenuItem({
    required this.icon,
    required this.text,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String text;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: () {
          Navigator.pop(context);
          onTap();
        },
        child: Row(
          children: [
            Icon(icon, color: color ?? NeuColors.onSurface),
            const SizedBox(width: 16),
            Expanded(
              child: Text(text,
                  style: AppTextStyles.bodyLg
                      .copyWith(color: color ?? NeuColors.onSurface)),
            ),
          ],
        ),
      );
}
