import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/neu_card.dart';
import '../../../shared/widgets/neu_well.dart';
import '../data/goals_providers.dart';
import '../data/goals_repository.dart';
import '../domain/goal.dart';

class GoalFormScreen extends ConsumerStatefulWidget {
  const GoalFormScreen({super.key, this.goal});

  /// Non-null switches the form into edit mode.
  final Goal? goal;

  @override
  ConsumerState<GoalFormScreen> createState() => _GoalFormScreenState();
}

class _GoalFormScreenState extends ConsumerState<GoalFormScreen> {
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;

  bool get _isEditing => widget.goal != null;

  late GoalOwnerType _ownerType;
  late GoalPeriod _period;
  DateTime? _deadline;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final goal = widget.goal;
    _titleController = TextEditingController(text: goal?.title ?? '');
    _descriptionController =
        TextEditingController(text: goal?.description ?? '');
    _ownerType = goal?.ownerType ?? GoalOwnerType.mine;
    _period = goal?.period ?? GoalPeriod.monthly;
    _deadline = goal?.deadline;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final title = _titleController.text.trim();
    if (title.isEmpty) return;

    setState(() => _saving = true);

    try {
      if (_isEditing) {
        await ref.read(goalDetailProvider(widget.goal!.id).notifier).saveEdits(
              title: title,
              description: _descriptionController.text.trim(),
              period: _period,
              deadline: _deadline,
              clearDeadline: _deadline == null && widget.goal!.deadline != null,
            );
      } else {
        final goal = await ref.read(goalsRepositoryProvider).createGoal(
              title: title,
              description: _descriptionController.text.trim(),
              joint: _ownerType == GoalOwnerType.joint,
              period: _period,
              deadline: _deadline,
            );
        ref.read(goalsProvider.notifier).upsert(goal);
      }
      if (!mounted) return;
      context.pop();
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: NeuColors.errorContainer,
          content: Text(
            'Could not save. Try again.',
            style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onErrorContainer),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: NeuColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 24),
              Row(
                children: [
                  GestureDetector(
                    onTap: () => context.pop(),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration:
                          neuInverted(radius: 12),
                      child: const Icon(Icons.close,
                          color: NeuColors.onSurface, size: 20),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    _isEditing ? 'Edit Goal' : 'New Goal',
                    style: AppTextStyles.headlineMd.copyWith(color: NeuColors.onSurface),
                  ),
                ],
              ),
              const SizedBox(height: 32),
              Text(
                'TITLE',
                style: AppTextStyles.labelCaps.copyWith(color: NeuColors.primary),
              ),
              const SizedBox(height: 8),
              NeuCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: TextField(
                  controller: _titleController,
                  autofocus: !_isEditing,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: 'What do you want to achieve?',
                    border: InputBorder.none,
                    hintStyle: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant),
                  ),
                  style: AppTextStyles.bodyLg.copyWith(color: NeuColors.onSurface),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'DESCRIPTION',
                style: AppTextStyles.labelCaps.copyWith(color: NeuColors.primary),
              ),
              const SizedBox(height: 8),
              NeuCard(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: TextField(
                  controller: _descriptionController,
                  maxLines: 3,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: 'Add some details...',
                    border: InputBorder.none,
                    hintStyle: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant),
                  ),
                  style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurface),
                ),
              ),
              if (!_isEditing) ...[
                const SizedBox(height: 24),
                Text(
                  'WHO IS THIS GOAL FOR?',
                  style: AppTextStyles.labelCaps.copyWith(color: NeuColors.primary),
                ),
                const SizedBox(height: 8),
                _buildOwnerSelector(),
              ],
              const SizedBox(height: 24),
              Text(
                'PERIOD',
                style: AppTextStyles.labelCaps.copyWith(color: NeuColors.primary),
              ),
              const SizedBox(height: 8),
              _buildPeriodSelector(),
              const SizedBox(height: 24),
              Text(
                'DEADLINE',
                style: AppTextStyles.labelCaps.copyWith(color: NeuColors.primary),
              ),
              const SizedBox(height: 8),
              _buildDeadlineRow(),
              const SizedBox(height: 40),
              _buildSaveButton(),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOwnerSelector() {
    return NeuWell(
      borderRadius: 9999,
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          Expanded(child: _buildSegment('Just Me', _ownerType == GoalOwnerType.mine,
              () => setState(() => _ownerType = GoalOwnerType.mine))),
          Expanded(child: _buildSegment('Together', _ownerType == GoalOwnerType.joint,
              () => setState(() => _ownerType = GoalOwnerType.joint))),
        ],
      ),
    );
  }

  Widget _buildPeriodSelector() {
    return NeuWell(
      borderRadius: 9999,
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          for (final period in GoalPeriod.values)
            Expanded(
              child: _buildSegment(
                period.name[0].toUpperCase() + period.name.substring(1),
                _period == period,
                () => setState(() => _period = period),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSegment(String label, bool isActive, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: isActive ? NeuColors.surfaceContainerHighest : Colors.transparent,
          borderRadius: BorderRadius.circular(9999),
        ),
        child: Center(
          child: Text(
            label,
            style: AppTextStyles.bodyMd.copyWith(
              color: isActive ? NeuColors.primary : NeuColors.onSurfaceVariant,
              fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDeadlineRow() {
    return GestureDetector(
      onTap: _pickDeadline,
      child: NeuCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            const Icon(Icons.calendar_today_outlined,
                color: NeuColors.tertiaryContainer, size: 18),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                _deadline == null
                    ? 'No deadline'
                    : '${_deadline!.month}/${_deadline!.day}/${_deadline!.year}',
                style: AppTextStyles.bodyMd.copyWith(
                  color: _deadline == null
                      ? NeuColors.onSurfaceVariant
                      : NeuColors.onSurface,
                ),
              ),
            ),
            if (_deadline != null)
              GestureDetector(
                onTap: () => setState(() => _deadline = null),
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.close, size: 16, color: NeuColors.onSurfaceVariant),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickDeadline() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _deadline ?? now.add(const Duration(days: 30)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365 * 5)),
    );
    if (picked != null) setState(() => _deadline = picked);
  }

  Widget _buildSaveButton() {
    return GestureDetector(
      onTap: _saving ? null : _save,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 150),
        opacity: _saving ? 0.6 : 1.0,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            color: NeuColors.primaryContainer,
            borderRadius: BorderRadius.circular(16),
            boxShadow: _saving
                ? NeuShadows.pressed()
                : NeuShadows.extrudedSmall(),
          ),
          child: Center(
            child: _saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: NeuColors.onPrimaryContainer,
                    ),
                  )
                : Text(
                    _isEditing ? 'Save Changes' : 'Create Goal',
                    style: AppTextStyles.headlineSm.copyWith(
                      color: NeuColors.onPrimaryContainer,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
