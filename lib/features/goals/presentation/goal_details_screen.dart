import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/services/push_reminders.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/neu_button.dart';
import '../../../shared/widgets/neu_card.dart';
import '../../../shared/widgets/neu_well.dart';
import '../../../shared/widgets/try_save.dart';
import '../data/goals_providers.dart';
import '../data/goals_repository.dart';
import '../domain/goal.dart';
import '../domain/goal_task.dart';

class GoalDetailsScreen extends ConsumerStatefulWidget {
  const GoalDetailsScreen({super.key, required this.goalId});

  final int goalId;

  @override
  ConsumerState<GoalDetailsScreen> createState() => _GoalDetailsScreenState();
}

class _GoalDetailsScreenState extends ConsumerState<GoalDetailsScreen> {
  final _taskController = TextEditingController();

  @override
  void dispose() {
    _taskController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final detailAsync = ref.watch(goalDetailProvider(widget.goalId));

    return Scaffold(
      backgroundColor: NeuColors.background,
      body: detailAsync.when(
        loading: () => const Center(
          child: CircularProgressIndicator(color: NeuColors.primary),
        ),
        error: (error, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Could not load this goal',
                style: AppTextStyles.bodyMd.copyWith(
                  color: NeuColors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              NeuButton(
                onTap: () => Navigator.pop(context),
                child: Text(
                  'Go back',
                  style: AppTextStyles.bodyMd.copyWith(
                    color: NeuColors.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
        data: (detail) => _buildContent(detail),
      ),
    );
  }

  Widget _buildContent(GoalDetail detail) {
    final goal = detail.goal;
    final notifier = ref.read(goalDetailProvider(widget.goalId).notifier);

    return Column(
      children: [
        SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Row(
              children: [
                NeuButton(
                  onTap: () => Navigator.pop(context),
                  child: const Icon(
                    Icons.arrow_back,
                    color: NeuColors.onSurface,
                    size: 22,
                  ),
                ),
                const Spacer(),
                Text(
                  'Goal Details',
                  style: AppTextStyles.headlineSm.copyWith(
                    color: NeuColors.onSurface,
                  ),
                ),
                const Spacer(),
                NeuButton(
                  onTap: () => _showMoreMenu(notifier, goal),
                  child: const Icon(
                    Icons.more_horiz,
                    color: NeuColors.onSurface,
                    size: 22,
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 40),
            child: Column(
              children: [
                const SizedBox(height: 32),
                SizedBox(
                  width: 192,
                  height: 192,
                  child: CustomPaint(
                    painter: _ProgressRingPainter(
                      progress: detail.progress,
                      trackColor: NeuColors.surfaceContainerHigh,
                      fillColor: NeuColors.primaryContainer,
                      strokeWidth: 8,
                    ),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${goal.progressPct}%',
                            style: AppTextStyles.display.copyWith(
                              color: NeuColors.primary,
                            ),
                          ),
                          Text(
                            'COMPLETED',
                            style: AppTextStyles.labelCaps.copyWith(
                              color: NeuColors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Text(
                    goal.title,
                    textAlign: TextAlign.center,
                    style: AppTextStyles.headlineLgMobile.copyWith(
                      color: NeuColors.onSurface,
                    ),
                  ),
                ),
                if (goal.description != null &&
                    goal.description!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 40),
                    child: Text(
                      goal.description!,
                      textAlign: TextAlign.center,
                      style: AppTextStyles.bodyMd.copyWith(
                        color: NeuColors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: NeuColors.surfaceContainer,
                        border: Border.all(color: NeuColors.outlineVariant),
                        borderRadius: BorderRadius.circular(9999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.calendar_today,
                            color: NeuColors.tertiaryContainer,
                            size: 16,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Due: ${_formatDate(goal.deadline)}',
                            style: AppTextStyles.labelCaps.copyWith(
                              color: NeuColors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 32),
                if (ref.watch(remindersAvailableProvider)) ...[
                  _buildRemindersSection(goal),
                  const SizedBox(height: 32),
                ],
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    children: [
                      Text(
                        'Milestones',
                        style: AppTextStyles.headlineSm.copyWith(
                          color: NeuColors.onSurface,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${detail.doneCount} / ${detail.totalCount} Done',
                        style: AppTextStyles.labelCaps.copyWith(
                          color: NeuColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    children: [
                      for (final task in detail.tasks)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _buildMilestone(task, notifier),
                        ),
                      _buildAddTaskRow(notifier),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRemindersSection(Goal goal) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Reminders',
                style: AppTextStyles.headlineSm.copyWith(
                  color: NeuColors.onSurfaceVariant,
                ),
              ),
              const Spacer(),
              if (goal.hasReminder)
                GestureDetector(
                  onTap: () => _pickReminderTime(goal),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      border: Border.all(color: NeuColors.outlineVariant),
                      borderRadius: BorderRadius.circular(9999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.access_time,
                          size: 12,
                          color: NeuColors.primary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _formatTime(
                            goal.reminderHour ?? 9,
                            goal.reminderMinute ?? 0,
                          ),
                          style: AppTextStyles.labelCaps.copyWith(
                            color: NeuColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          NeuWell(
            borderRadius: 9999,
            padding: const EdgeInsets.all(4),
            child: Row(
              children: List.generate(3, (index) {
                final labels = ['Daily', 'Weekly', 'Monthly'];
                final values = ReminderCadence.values;
                final value = values[index];
                final isActive = goal.reminderCadence == value;
                return Expanded(
                  child: GestureDetector(
                    onTap: () => _onReminderTap(goal, value, isActive),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: isActive
                            ? NeuColors.surfaceContainerHighest
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(9999),
                      ),
                      child: Center(
                        child: Text(
                          labels[index],
                          style: AppTextStyles.bodyMd.copyWith(
                            color: isActive
                                ? NeuColors.primary
                                : NeuColors.onSurfaceVariant,
                            fontWeight: isActive
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMilestone(GoalTask task, GoalDetailNotifier notifier) {
    final done = task.done;
    return GestureDetector(
      onLongPress: () =>
          trySave(context, () => notifier.deleteTask(task.id)),
      child: NeuCard(
        padding: const EdgeInsets.all(16),
        onTap: () => trySave(context, () => notifier.toggleTask(task)),
        child: Opacity(
          opacity: done ? 0.7 : 1.0,
          child: Row(
            children: [
              GestureDetector(
                onTap: () => trySave(context, () => notifier.toggleTask(task)),
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: done
                      ? const BoxDecoration(
                          color: NeuColors.primaryContainer,
                          borderRadius: BorderRadius.all(Radius.circular(6)),
                        )
                      : neuInverted(radius: 6),
                  child: done
                      ? const Icon(Icons.check, color: Colors.white, size: 16)
                      : null,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  task.title,
                  style: AppTextStyles.bodyMd.copyWith(
                    color: NeuColors.onSurface,
                    decoration: done
                        ? TextDecoration.lineThrough
                        : TextDecoration.none,
                    decorationColor: NeuColors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _addTask(GoalDetailNotifier notifier) async {
    final title = _taskController.text.trim();
    if (title.isEmpty) return;
    if (await trySave(context, () => notifier.addTask(title))) {
      _taskController.clear();
    }
  }

  Widget _buildAddTaskRow(GoalDetailNotifier notifier) {
    return NeuCard(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _taskController,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _addTask(notifier),
              decoration: InputDecoration(
                hintText: 'Add a milestone...',
                border: InputBorder.none,
                hintStyle: AppTextStyles.bodyMd.copyWith(
                  color: NeuColors.onSurfaceVariant,
                ),
              ),
              style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurface),
            ),
          ),
          NeuButton(
            onTap: () => _addTask(notifier),
            size: 40,
            circle: true,
            color: NeuColors.primaryContainer,
            child: const Icon(
              Icons.add,
              color: NeuColors.onPrimaryContainer,
              size: 20,
            ),
          ),
        ],
      ),
    );
  }

  void _onReminderTap(Goal goal, ReminderCadence cadence, bool isActive) {
    final notifier = ref.read(goalDetailProvider(widget.goalId).notifier);

    trySave(
      context,
      () => notifier.setReminder(
        isActive ? null : cadence,
        goal.reminderHour ?? 9,
        goal.reminderMinute ?? 0,
      ),
    );
  }

  Future<void> _pickReminderTime(Goal goal) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: goal.reminderHour ?? 9,
        minute: goal.reminderMinute ?? 0,
      ),
    );
    if (picked == null || !mounted) return;
    await trySave(
      context,
      () => ref
          .read(goalDetailProvider(widget.goalId).notifier)
          .setReminder(goal.reminderCadence, picked.hour, picked.minute),
    );
  }

  void _showMoreMenu(GoalDetailNotifier notifier, Goal goal) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: NeuColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(
                  Icons.edit_outlined,
                  color: NeuColors.onSurface,
                ),
                title: Text(
                  'Edit goal',
                  style: AppTextStyles.bodyMd.copyWith(
                    color: NeuColors.onSurface,
                  ),
                ),
                onTap: () async {
                  Navigator.pop(sheetContext);
                  await context.push('/goals/edit', extra: goal);
                  if (mounted) notifier.load();
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.delete_outline,
                  color: Colors.redAccent,
                ),
                title: Text(
                  'Delete goal',
                  style: AppTextStyles.bodyMd.copyWith(color: Colors.redAccent),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _confirmDelete(notifier);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _confirmDelete(GoalDetailNotifier notifier) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: NeuColors.surfaceContainerHigh,
        title: Text(
          'Delete goal?',
          style: AppTextStyles.headlineSm.copyWith(color: NeuColors.onSurface),
        ),
        content: Text(
          'This will remove the goal and its milestones for both of you.',
          style: AppTextStyles.bodyMd.copyWith(
            color: NeuColors.onSurfaceVariant,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(
              'Cancel',
              style: TextStyle(color: NeuColors.onSurfaceVariant),
            ),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(dialogContext);
              final deleted = await trySave(context, notifier.deleteGoal);
              if (deleted && mounted && context.mounted) {
                Navigator.pop(context);
              }
            },
            child: const Text(
              'Delete',
              style: TextStyle(color: Colors.redAccent),
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime? date) {
    if (date == null) return 'No deadline';
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[date.month - 1]} ${date.day}, ${date.year}';
  }

  String _formatTime(int hour, int minute) {
    final period = hour >= 12 ? 'PM' : 'AM';
    final displayHour = hour % 12 == 0 ? 12 : hour % 12;
    return '$displayHour:${minute.toString().padLeft(2, '0')} $period';
  }
}

class _ProgressRingPainter extends CustomPainter {
  const _ProgressRingPainter({
    required this.progress,
    required this.trackColor,
    required this.fillColor,
    required this.strokeWidth,
  });

  final double progress;
  final Color trackColor;
  final Color fillColor;
  final int strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - strokeWidth) / 2;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth.toDouble()
      ..strokeCap = StrokeCap.round;

    canvas.drawCircle(center, radius, trackPaint);

    final fillPaint = Paint()
      ..color = fillColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth.toDouble()
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      fillPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _ProgressRingPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
