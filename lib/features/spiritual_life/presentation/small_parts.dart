import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/push_reminders.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/theme/motion.dart';
import '../../../shared/widgets/app_page.dart';
import '../../../shared/widgets/loaded.dart';
import '../../../shared/widgets/neu_toggle.dart';
import '../../../shared/widgets/neu_well.dart';
import '../../../shared/widgets/pressable.dart';

/// Chooses one of a few things. The highlight moves to it.
class Choice<T> extends StatelessWidget {
  const Choice({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
  });

  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final index = options.keys.toList().indexOf(value);
    return NeuWell(
      borderRadius: 9999,
      padding: const EdgeInsets.all(4),
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedAlign(
              alignment: Alignment(index * 2 / (options.length - 1) - 1, 0),
              duration: Motion.of(context, Motion.tab),
              curve: Motion.curve,
              child: FractionallySizedBox(
                widthFactor: 1 / options.length,
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: neuExtruded(
                    radius: 9999,
                    color: NeuColors.surfaceContainerHigh,
                    spread: 3,
                    blur: 6,
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final MapEntry(key: option, value: name) in options.entries)
                Expanded(
                  child: Pressable(
                    selected: option == value,
                    radius: 24,
                    onTap: () => onChanged(option),
                    child: SizedBox(
                      width: double.infinity,
                      child: Text(
                        name,
                        textAlign: TextAlign.center,
                        style: AppTextStyles.bodyMd.copyWith(
                          color: option == value
                              ? NeuColors.onSurface
                              : NeuColors.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The heading of a list, with a quiet way to add to it.
class ListHeading extends StatelessWidget {
  const ListHeading({
    super.key,
    required this.title,
    required this.addLabel,
    required this.onAdd,
    this.streak,
  });

  final String title;

  /// What a screen reader calls the "+ Add" button.
  final String addLabel;
  final VoidCallback onAdd;
  final Widget? streak;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 4),
        child: SectionTitle(
          title,
          trailing: [
            ?streak,
            AddButton(label: 'Add', name: addLabel, onTap: onAdd),
          ],
        ),
      );
}

/// A word that does something small, such as "Move".
class QuietButton extends StatelessWidget {
  const QuietButton(
    this.text, {
    super.key,
    required this.onTap,
    this.label,
    this.icon,
  });

  final String text;
  final VoidCallback? onTap;

  /// Says for screen readers which item it is about.
  final String? label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        label: label,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 18, color: NeuColors.primary),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: Text(
                text,
                style: AppTextStyles.bodyMd.copyWith(
                  color: NeuColors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
}

/// Opens and closes the rest of a card.
class MoreButton extends StatelessWidget {
  const MoreButton(
    this.text, {
    super.key,
    required this.open,
    required this.onTap,
    this.about,
  });

  final String text;
  final bool open;
  final VoidCallback onTap;
  /// Which item it is about, for screen readers.
  final String? about;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: Semantics(
          expanded: open,
          child: QuietButton(
            text,
            label: about == null ? null : '$text, $about',
            icon: open ? Icons.expand_less : Icons.expand_more,
            onTap: onTap,
          ),
        ),
      );
}

/// Only there where this device can remind.
class ReminderRow extends ConsumerWidget {
  const ReminderRow({
    super.key,
    required this.about,
    required this.value,
    required this.onChanged,
  });

  final String about;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(remindersAvailableProvider)) return const SizedBox.shrink();
    return Row(
      children: [
        Expanded(
          child: ExcludeSemantics(
            child: Row(
              children: [
                Icon(
                  value
                      ? Icons.notifications_active_outlined
                      : Icons.notifications_off_outlined,
                  size: 20,
                  color: NeuColors.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Remind us',
                    style: AppTextStyles.bodyMd
                        .copyWith(color: NeuColors.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          ),
        ),
        NeuToggle(
          value: value,
          onChanged: onChanged,
          label: 'Reminder for $about',
        ),
      ],
    );
  }
}
