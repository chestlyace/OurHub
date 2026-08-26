import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_button.dart';
import 'package:ourhub/shared/widgets/neu_card.dart';
import '../data/spiritual_life_providers.dart';

class AddPrayerPointSheet extends ConsumerStatefulWidget {
  const AddPrayerPointSheet({super.key});

  @override
  ConsumerState<AddPrayerPointSheet> createState() =>
      _AddPrayerPointSheetState();
}

class _AddPrayerPointSheetState extends ConsumerState<AddPrayerPointSheet> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, bottomPadding + 20),
      child: NeuCard(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Add Intention',
                style:
                    AppTextStyles.headlineMd.copyWith(color: NeuColors.onSurface)),
            const SizedBox(height: 20),
            TextField(
              controller: _controller,
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'What to pray for?',
                hintStyle: AppTextStyles.bodyMd.copyWith(
                  color: NeuColors.onSurfaceVariant.withValues(alpha: 0.5),
                ),
              ),
              style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurface),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: NeuButton(
                onTap: () {
                  final text = _controller.text.trim();
                  if (text.isNotEmpty) {
                    ref.read(prayerPointsProvider.notifier).add(text);
                  }
                  Navigator.pop(context);
                },
                color: _controller.text.trim().isEmpty
                    ? NeuColors.surfaceContainerHigh
                    : NeuColors.primary,
                child: Text(
                  'Add',
                  style: AppTextStyles.bodyMd.copyWith(
                    color: _controller.text.trim().isEmpty
                        ? NeuColors.onSurfaceVariant
                        : NeuColors.onPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
