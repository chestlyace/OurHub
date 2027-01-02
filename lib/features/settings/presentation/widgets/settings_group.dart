import 'package:flutter/material.dart';

import '../../../../shared/theme/app_theme.dart';
import '../../../../shared/theme/motion.dart';
import '../../../../shared/widgets/app_page.dart';
import '../../../../shared/widgets/neu_card.dart';
import '../../../../shared/widgets/neu_toggle.dart';
import '../../../../shared/widgets/pressable.dart';

/// Settings that belong together, with lines between them.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, this.title, required this.rows});

  final String? title;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title case final title?) ...[
            SectionTitle(title),
            const SizedBox(height: 4),
          ],
          NeuCard(
            borderRadius: 24,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, row) in rows.indexed) ...[
                  if (i > 0) const Divider(height: 1),
                  row,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RowText extends StatelessWidget {
  const _RowText(this.title, this.about,
      {this.trailing, this.icon, this.color});

  final String title;
  final String? about;
  final Widget? trailing;
  final IconData? icon;

  /// Of the title and icon, instead of the usual ones.
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, color: color ?? NeuColors.onSurfaceVariant),
              const SizedBox(width: 16),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: AppTextStyles.bodyLg
                          .copyWith(color: color ?? NeuColors.onSurface)),
                  if (about != null) ...[
                    const SizedBox(height: 2),
                    Text(about!,
                        style: AppTextStyles.bodyMd
                            .copyWith(color: NeuColors.onSurfaceVariant)),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 12), trailing!],
          ],
        ),
      );
}

/// Opens something.
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.title,
    required this.onTap,
    this.about,
    this.icon,
    this.selected,
  });

  final String title;
  final String? about;
  final VoidCallback? onTap;
  final IconData? icon;

  /// Whether what it opens is shown beside it.
  final bool? selected;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        selected: selected,
        child: _RowText(
          title,
          about,
          icon: icon,
          color: selected == true ? NeuColors.primary : null,
          trailing: Icon(Icons.chevron_right,
              color: NeuColors.onSurfaceVariant),
        ),
      );
}

/// Turned on and off by tapping anywhere on it.
class SwitchRow extends StatelessWidget {
  const SwitchRow({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.about,
  });

  final String title;
  final String? about;
  final bool value;

  /// Without it there is no switch, and [about] says why.
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    if (onChanged == null) return _RowText(title, about);
    void change() {
      lightTap();
      onChanged(!value);
    }

    return Semantics(
      container: true,
      toggled: value,
      enabled: true,
      label: title,
      hint: about,
      onTap: change,
      excludeSemantics: true,
      child: Pressable(
        onTap: change,
        child: _RowText(
          title,
          about,
          trailing: ExcludeFocus(
            child: IgnorePointer(
              child: NeuToggle(value: value, onChanged: (_) {}, label: title),
            ),
          ),
        ),
      ),
    );
  }
}

/// One of several that exclude each other.
class ChoiceRow extends StatelessWidget {
  const ChoiceRow({
    super.key,
    required this.title,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
        selected: selected,
        onTap: onTap,
        child: _RowText(
          title,
          null,
          trailing: selected
              ? Icon(Icons.check, color: NeuColors.primary)
              : null,
        ),
      );
}
