import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_button.dart';
import 'package:ourhub/shared/widgets/neu_card.dart';
import '../data/spiritual_life_providers.dart';
import '../domain/prayer_point.dart';

class AddPrayerPointSheet extends ConsumerStatefulWidget {
  const AddPrayerPointSheet({super.key, this.initial});
  final PrayerPoint? initial;

  @override
  ConsumerState<AddPrayerPointSheet> createState() =>
      _AddPrayerPointSheetState();
}

class _AddPrayerPointSheetState extends ConsumerState<AddPrayerPointSheet> {
  late final _controller = TextEditingController(text: widget.initial?.title);
  late final _noteController = TextEditingController(text: widget.initial?.note);

  bool get _isEditing => widget.initial != null;

  @override
  void dispose() {
    _controller.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canSave = _controller.text.trim().isNotEmpty;
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, bottomPadding + 20),
      child: NeuCard(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_isEditing ? 'Edit Intention' : 'Add Intention',
                style:
                    AppTextStyles.headlineMd.copyWith(color: NeuColors.onSurface)),
            const SizedBox(height: 20),
            TextField(
              controller: _controller,
              autofocus: true,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'What to pray for?',
                hintStyle: AppTextStyles.bodyMd.copyWith(
                  color: NeuColors.onSurfaceVariant.withValues(alpha: 0.5),
                ),
              ),
              style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurface),
            ),
            if (_isEditing) ...[
              const SizedBox(height: 16),
              TextField(
                controller: _noteController,
                decoration: InputDecoration(
                  hintText: 'Notes (optional)',
                  hintStyle: AppTextStyles.bodyMd.copyWith(
                    color: NeuColors.onSurfaceVariant.withValues(alpha: 0.5),
                  ),
                ),
                style:
                    AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurface),
              ),
            ],
            const SizedBox(height: 24),
            NeuButton(
              expanded: true,
              circle: false,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              onTap: () {
                final text = _controller.text.trim();
                if (text.isNotEmpty) {
                  if (_isEditing) {
                    ref.read(prayerPointsProvider.notifier).update(
                          widget.initial!.id,
                          title: text,
                          note: _noteController.text,
                        );
                  } else {
                    ref.read(prayerPointsProvider.notifier).add(text);
                  }
                }
                Navigator.pop(context);
              },
              color: canSave ? NeuColors.primary : NeuColors.surfaceContainerHigh,
              child: Text(
                _isEditing ? 'Save' : 'Add',
                style: AppTextStyles.bodyMd.copyWith(
                  color: canSave ? NeuColors.onPrimary : NeuColors.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}