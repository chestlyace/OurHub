import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/couple_provider.dart';
import '../../../shared/dates.dart';
import '../../../shared/theme/app_theme.dart';
import '../../auth/domain/models.dart';
import '../../../shared/widgets/avatar.dart';
import '../../../shared/widgets/pressable.dart';

String dueLabel(DateTime due, {bool hasTime = false, DateTime? now}) {
  final today = now ?? DateTime.now();
  final day = switch (daysUntil(due, now: today)) {
    0 => 'Today',
    1 => 'Tomorrow',
    -1 => 'Yesterday',
    > 1 && < 7 => weekdayNames[due.weekday - 1],
    _ => formatShortDate(due, now: today),
  };
  return hasTime ? '$day ${formatTime(due)}' : day;
}

/// When something was last changed.
String changedLabel(DateTime time, {DateTime? now}) =>
    sameDay(time, now ?? DateTime.now())
        ? formatTime(time)
        : dueLabel(time, now: now);

IconData noteIcon(String kind) => switch (kind) {
      'goal' => Icons.flag_outlined,
      'todo' => Icons.check_box_outlined,
      'shopping' => Icons.shopping_cart_outlined,
      'trip' => Icons.luggage_outlined,
      'date_night' => Icons.favorite_border,
      'check_in' => Icons.forum_outlined,
      'meal_plan' => Icons.restaurant_outlined,
      'study' => Icons.menu_book_outlined,
      _ => Icons.description_outlined,
    };

/// The two people who share the notes.
class Pair {
  const Pair(this.me, this.partner);

  final OurUser? me;
  final OurUser? partner;

  String get partnerName => partner?.name ?? 'Partner';

  OurUser? byId(int? id) => id == null
      ? null
      : id == me?.id
          ? me
          : id == partner?.id
              ? partner
              : null;

  /// "You", the partner's name, or null for nobody.
  String? nameOf(int? id) => id != null && id == me?.id ? 'You' : byId(id)?.name;

  Color colorOf(int? id) => favoriteInk(byId(id)?.favoriteColor);
}

final pairProvider = Provider<Pair>((ref) =>
    Pair(ref.watch(currentUserProvider), ref.watch(currentPartnerProvider)));

class PersonAvatar extends ConsumerWidget {
  const PersonAvatar(this.userId, {super.key, this.size = 24});

  final int? userId;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pair = ref.watch(pairProvider);
    final user = pair.byId(userId);
    if (user == null) return const SizedBox.shrink();
    return Semantics(
      label: pair.nameOf(userId),
      child: Avatar(
          name: user.name,
          color: user.favoriteColor,
          photo: user.photo,
          radius: size / 2),
    );
  }
}

Color onColor(Color color) =>
    color.computeLuminance() > 0.4 ? Colors.black87 : Colors.white;

/// A small rounded label.
class NoteChip extends StatelessWidget {
  const NoteChip(this.label,
      {super.key, this.icon, this.onTap, this.color, this.selected = false});

  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final Color? color;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final ink = selected
        ? NeuColors.onPrimary
        : color ?? NeuColors.onSurfaceVariant;
    final chip = Container(
      padding: EdgeInsets.symmetric(
          horizontal: 12, vertical: onTap == null ? 5 : 8),
      decoration: BoxDecoration(
        color: selected ? NeuColors.primary : NeuColors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(9999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 16, color: ink),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.bodyMd
                  .copyWith(color: ink, fontSize: 13, height: 1.3),
            ),
          ),
        ],
      ),
    );
    return onTap == null
        ? chip
        : Pressable(
            onTap: onTap,
            selected: selected ? true : null,
            radius: 24,
            child: chip,
          );
  }
}

/// One of several choices, side by side.
class NoteChoice<T> extends StatelessWidget {
  const NoteChoice(
      {super.key,
      required this.choices,
      required this.value,
      required this.onChanged});

  final Map<T, String> choices;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final MapEntry(key: choice, value: label) in choices.entries)
            NoteChip(label,
                selected: choice == value, onTap: () => onChanged(choice)),
        ],
      );
}

/// Opens [child] from the bottom, no wider than reads well.
Future<T?> showNoteSheet<T>(BuildContext context, WidgetBuilder builder) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: NeuColors.surfaceContainerLow,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (context) => Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: builder(context),
      ),
    );

class SheetTitle extends StatelessWidget {
  const SheetTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Semantics(
          header: true,
          child: Text(text,
              style: AppTextStyles.headlineSm
                  .copyWith(color: NeuColors.onSurface)),
        ),
      );
}

class SheetLabel extends StatelessWidget {
  const SheetLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 8),
        child: Text(text.toUpperCase(),
            style: AppTextStyles.labelCaps.copyWith(color: NeuColors.primary)),
      );
}

/// Says what was done, with a way back. Completes once that is gone.
Future<void> showUndo(
    BuildContext context, String message, VoidCallback undo) {
  final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
  return messenger
      .showSnackBar(SnackBar(
        content: Text(message, maxLines: 2, overflow: TextOverflow.ellipsis),
        persist: false,
        action: SnackBarAction(label: 'Undo', onPressed: undo),
      ))
      .closed;
}
