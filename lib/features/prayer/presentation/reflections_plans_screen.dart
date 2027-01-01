import 'package:flutter/material.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_card.dart';
import 'package:ourhub/shared/widgets/neu_toggle.dart';
import 'package:ourhub/shared/widgets/streak_badge.dart';

class ReflectionsPlansScreen extends StatefulWidget {
  const ReflectionsPlansScreen({super.key});

  @override
  State<ReflectionsPlansScreen> createState() => _ReflectionsPlansScreenState();
}

class _ReflectionsPlansScreenState extends State<ReflectionsPlansScreen> {
  bool _prayer1 = false;
  bool _prayer2 = false;
  bool _prayer3 = true;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: NeuColors.background,
      body: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 96, 20, 120),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Daily Rhythm',
                  style: AppTextStyles.headlineLgMobile.copyWith(color: NeuColors.onSurface),
                ),
                const SizedBox(height: 4),
                Text(
                  'Wednesday, October 25th',
                  style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant),
                ),
                const SizedBox(height: 32),
                _buildPrayerIntentions(),
                const SizedBox(height: 32),
                _buildTodaysReading(),
              ],
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: Row(
                  children: [
                    NeuCard(
                      borderRadius: 12,
                      padding: const EdgeInsets.all(8),
                      child: const Icon(Icons.person, color: NeuColors.onSurfaceVariant, size: 24),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'Twofold',
                      style: AppTextStyles.display.copyWith(color: NeuColors.onSurface),
                    ),
                    const Spacer(),
                    const StreakBadge(count: 7),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPrayerIntentions() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'Prayer Intentions',
              style: AppTextStyles.headlineMd.copyWith(color: NeuColors.onSurface),
            ),
            const SizedBox(width: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(9999),
                border: Border.all(color: NeuColors.primary.withValues(alpha: 0.3)),
              ),
              child: Text(
                'Shared',
                style: AppTextStyles.labelCaps.copyWith(color: NeuColors.primary),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Column(
          children: [
            NeuCard(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Clarity for upcoming move',
                          style: AppTextStyles.headlineSm.copyWith(color: NeuColors.onSurface),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Added by Sarah, 2 days ago',
                          style: AppTextStyles.bodyMd.copyWith(
                            color: NeuColors.onSurfaceVariant,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  NeuToggle(
                    label: 'Reminder',
                    value: _prayer1,
                    onChanged: (v) => setState(() => _prayer1 = v),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    width: 4,
                    decoration: BoxDecoration(
                      color: NeuColors.tertiaryContainer,
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(4),
                        bottomLeft: Radius.circular(4),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: NeuCard(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      'Patience with family',
                                      style: AppTextStyles.headlineSm.copyWith(color: NeuColors.onSurface),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: NeuColors.tertiaryContainer.withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(9999),
                                        border: Border.all(color: NeuColors.tertiary.withValues(alpha: 0.2)),
                                      ),
                                      child: Text(
                                        'Missed Yesterday',
                                        style: AppTextStyles.labelCaps.copyWith(
                                          color: NeuColors.tertiary,
                                          fontSize: 10,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Recurring Daily',
                                  style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          NeuToggle(
                            label: 'Reminder',
                            value: _prayer2,
                            onChanged: (v) => setState(() => _prayer2 = v),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Opacity(
              opacity: 0.6,
              child: NeuCard(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Financial peace',
                        style: AppTextStyles.headlineSm.copyWith(
                          color: NeuColors.onSurface,
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    NeuToggle(
                      label: 'Reminder',
                      value: _prayer3,
                      onChanged: (v) => setState(() => _prayer3 = v),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        GestureDetector(
          onTap: () {},
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.add, size: 14, color: NeuColors.onSurfaceVariant),
              const SizedBox(width: 4),
              Text(
                'Add Intention',
                style: AppTextStyles.labelCaps.copyWith(color: NeuColors.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTodaysReading() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'Today\'s Reading',
              style: AppTextStyles.headlineMd.copyWith(color: NeuColors.onSurface),
            ),
            const SizedBox(width: 12),
            Text(
              'Day 42 of 90',
              style: AppTextStyles.labelCaps.copyWith(color: NeuColors.onSurfaceVariant),
            ),
          ],
        ),
        const SizedBox(height: 16),
        NeuCard(
          padding: const EdgeInsets.all(24),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Philippians 4:4-9',
                      style: AppTextStyles.headlineLgMobile.copyWith(color: NeuColors.primary),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Rejoice in the Lord always. I will say it again: Rejoice! Let your gentleness be evident to all. The Lord is near. Do not be anxious about anything...',
                      style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
