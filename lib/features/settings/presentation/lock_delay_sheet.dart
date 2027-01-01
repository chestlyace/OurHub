import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../routing/app_lock.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/pressable.dart';

String lockDelayName(Duration delay) => switch (delay.inMinutes) {
      0 => 'Immediately',
      1 => '1 minute',
      final minutes => '$minutes minutes',
    };

/// How long Twofold may be away before it asks for the PIN again.
class LockDelaySheet extends ConsumerWidget {
  const LockDelaySheet({super.key});

  static Future<void> show(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: NeuColors.surfaceContainerLow,
        builder: (_) => const LockDelaySheet(),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chosen = ref.watch(lockDelayProvider);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Lock after',
                style: AppTextStyles.headlineMd
                    .copyWith(color: NeuColors.onSurface),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'How long Twofold can be out of sight before it asks for the PIN. '
              '“Immediately” also asks after you pick a photo.',
              style: AppTextStyles.bodyMd
                  .copyWith(color: NeuColors.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            for (final minutes in const [0, 1, 2, 5, 15])
              _option(context, ref, Duration(minutes: minutes), chosen),
          ],
        ),
      ),
    );
  }

  Widget _option(
      BuildContext context, WidgetRef ref, Duration delay, Duration chosen) {
    final selected = delay == chosen;
    return Pressable(
      selected: selected,
      onTap: () {
        ref.read(lockDelayProvider.notifier).set(delay);
        Navigator.of(context).pop();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Text(
                lockDelayName(delay),
                style:
                    AppTextStyles.bodyLg.copyWith(color: NeuColors.onSurface),
              ),
            ),
            if (selected) const Icon(Icons.check, color: NeuColors.primary),
          ],
        ),
      ),
    );
  }
}
