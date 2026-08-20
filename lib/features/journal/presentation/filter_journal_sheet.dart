import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_card.dart';
import 'package:ourhub/shared/widgets/neu_well.dart';

import '../data/journal_providers.dart';
import '../domain/journal_entry.dart';

class FilterJournalSheet extends ConsumerStatefulWidget {
  const FilterJournalSheet({super.key});

  @override
  ConsumerState<FilterJournalSheet> createState() => _FilterJournalSheetState();
}

class _FilterJournalSheetState extends ConsumerState<FilterJournalSheet> {
  int _selectedSegment = 0;
  DateTime? _selectedDay;
  int _selectedTimeSlot = -1;
  int _selectedMonth = -1;

  static const _segments = ['Day', 'Time', 'Month'];

  static const _months = [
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

  @override
  void initState() {
    super.initState();
    final current = ref.read(journalFilterProvider);
    if (current.from != null && current.to != null) {
      final from = current.from!;
      final to = current.to!;
      final sameDay = from.year == to.year &&
          from.month == to.month &&
          from.day == to.day;
      if (sameDay) {
        _selectedDay = DateTime(from.year, from.month, from.day);
        _selectedSegment = 0;
      } else if (from.day == 1 &&
          to.day == DateTime(to.year, to.month + 1, 0).day) {
        _selectedMonth = from.month - 1;
        _selectedSegment = 2;
      } else {
        final fromHour = from.hour;
        final toHour = to.hour;
        if (fromHour == 6 && toHour == 12) {
          _selectedTimeSlot = 0;
        } else if (fromHour == 12 && toHour == 18) {
          _selectedTimeSlot = 1;
        } else if (fromHour == 18 && toHour == 23) {
          _selectedTimeSlot = 2;
        }
        _selectedSegment = 1;
      }
    }
  }

  void _applyFilter() {
    final now = DateTime.now();
    DateTime? from;
    DateTime? to;

    switch (_selectedSegment) {
      case 0:
        if (_selectedDay != null) {
          from = DateTime(_selectedDay!.year, _selectedDay!.month, _selectedDay!.day);
          to = from.add(const Duration(days: 1));
        }
        break;
      case 1:
        if (_selectedTimeSlot >= 0) {
          final today = DateTime(now.year, now.month, now.day);
          switch (_selectedTimeSlot) {
            case 0:
              from = today.add(const Duration(hours: 6));
              to = today.add(const Duration(hours: 12));
              break;
            case 1:
              from = today.add(const Duration(hours: 12));
              to = today.add(const Duration(hours: 18));
              break;
            case 2:
              from = today.add(const Duration(hours: 18));
              to = DateTime(now.year, now.month, now.day + 1, 23);
              break;
          }
        }
        break;
      case 2:
        if (_selectedMonth >= 0) {
          final year = now.year;
          final month = _selectedMonth + 1;
          from = DateTime(year, month, 1);
          to = DateTime(year, month + 1, 1);
        }
        break;
    }

    ref.read(journalFilterProvider.notifier).state = JournalFilter(from: from, to: to);
    Navigator.of(context).pop();
  }

  void _clearFilter() {
    ref.read(journalFilterProvider.notifier).state = const JournalFilter();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      child: BackdropFilter(
        filter: ColorFilter.mode(
          NeuColors.surfaceDim.withValues(alpha: 0.05),
          BlendMode.srcOver,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: NeuColors.surfaceDim.withValues(alpha: 0.95),
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(32),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 12),
                Container(
                  width: 48,
                  height: 6,
                  decoration: BoxDecoration(
                    color: NeuColors.outlineVariant.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(9999),
                  ),
                ),
                const SizedBox(height: 16),
                _buildHeader(),
                const SizedBox(height: 20),
                _buildSegmentedControl(),
                const SizedBox(height: 24),
                if (_selectedSegment == 0) _buildDaySection(),
                if (_selectedSegment == 1) _buildTimeSection(),
                if (_selectedSegment == 2) _buildMonthSection(),
                _buildActionButtons(),
                SizedBox(
                  height: MediaQuery.of(context).padding.bottom + 24,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        GestureDetector(
          onTap: _clearFilter,
          child: Text(
            'Clear',
            style: AppTextStyles.bodyMd.copyWith(
              color: NeuColors.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(
          child: Center(
            child: Text(
              'Filter Journal',
              style: AppTextStyles.headlineSm.copyWith(
                color: NeuColors.onSurface,
              ),
            ),
          ),
        ),
        GestureDetector(
          onTap: _applyFilter,
          child: Text(
            'Apply',
            style: AppTextStyles.bodyMd.copyWith(
              color: NeuColors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSegmentedControl() {
    return NeuWell(
      borderRadius: 9999,
      padding: const EdgeInsets.all(4),
      child: Row(
        children: List.generate(3, (i) {
          final active = _selectedSegment == i;
          return Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _selectedSegment = i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: active
                      ? NeuColors.primaryContainer.withValues(alpha: 0.2)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: Center(
                  child: Text(
                    _segments[i],
                    style: AppTextStyles.bodyMd.copyWith(
                      color: active
                          ? NeuColors.primary
                          : NeuColors.onSurfaceVariant,
                      fontWeight:
                          active ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildDaySection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Select Date',
          style: AppTextStyles.headlineSm.copyWith(
            color: NeuColors.onSurface,
          ),
        ),
        const SizedBox(height: 16),
        CalendarDatePicker(
          initialDate: _selectedDay ?? DateTime.now(),
          firstDate: DateTime(2020),
          lastDate: DateTime.now(),
          onDateChanged: (date) {
            setState(() => _selectedDay = date);
          },
        ),
      ],
    );
  }

  Widget _buildTimeSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Time Range',
          style: AppTextStyles.headlineSm.copyWith(
            color: NeuColors.onSurface,
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: NeuCard(
                borderRadius: 16,
                padding: const EdgeInsets.all(16),
                onTap: () => setState(() => _selectedTimeSlot = 0),
                child: Column(
                  children: [
                    Icon(
                      Icons.wb_sunny,
                      color: _selectedTimeSlot == 0
                          ? NeuColors.primary
                          : NeuColors.onSurfaceVariant,
                      size: 24,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Morning',
                      style: AppTextStyles.bodyMd.copyWith(
                        color: _selectedTimeSlot == 0
                            ? NeuColors.primary
                            : NeuColors.onSurface,
                      ),
                    ),
                    Text(
                      '6 AM - 12 PM',
                      style: AppTextStyles.labelCaps.copyWith(
                        color: NeuColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: NeuCard(
                borderRadius: 16,
                padding: const EdgeInsets.all(16),
                onTap: () => setState(() => _selectedTimeSlot = 1),
                child: Column(
                  children: [
                    Icon(
                      Icons.wb_cloudy,
                      color: _selectedTimeSlot == 1
                          ? NeuColors.primary
                          : NeuColors.onSurfaceVariant,
                      size: 24,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Afternoon',
                      style: AppTextStyles.bodyMd.copyWith(
                        color: _selectedTimeSlot == 1
                            ? NeuColors.primary
                            : NeuColors.onSurface,
                      ),
                    ),
                    Text(
                      '12 PM - 6 PM',
                      style: AppTextStyles.labelCaps.copyWith(
                        color: NeuColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: NeuCard(
                borderRadius: 16,
                padding: const EdgeInsets.all(16),
                onTap: () => setState(() => _selectedTimeSlot = 2),
                child: Column(
                  children: [
                    Icon(
                      Icons.nightlight,
                      color: _selectedTimeSlot == 2
                          ? NeuColors.primary
                          : NeuColors.onSurfaceVariant,
                      size: 24,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Evening',
                      style: AppTextStyles.bodyMd.copyWith(
                        color: _selectedTimeSlot == 2
                            ? NeuColors.primary
                            : NeuColors.onSurface,
                      ),
                    ),
                    Text(
                      '6 PM - 11 PM',
                      style: AppTextStyles.labelCaps.copyWith(
                        color: NeuColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildMonthSection() {
    final now = DateTime.now();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Select Month',
          style: AppTextStyles.headlineSm.copyWith(
            color: NeuColors.onSurface,
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: List.generate(_months.length, (i) {
            final active = _selectedMonth == i;
            final isFuture = i > now.month - 1;
            return GestureDetector(
              onTap: isFuture ? null : () => setState(() => _selectedMonth = i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: (MediaQuery.of(context).size.width - 68) / 3,
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: active
                      ? NeuColors.primary.withValues(alpha: 0.1)
                      : NeuColors.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(12),
                  border: active
                      ? Border.all(color: NeuColors.primary)
                      : null,
                ),
                child: Center(
                  child: Text(
                    _months[i],
                    style: AppTextStyles.bodyMd.copyWith(
                      color: isFuture
                          ? NeuColors.onSurfaceVariant.withValues(alpha: 0.4)
                          : active
                              ? NeuColors.primary
                              : NeuColors.onSurface,
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
      ],
    );
  }

  Widget _buildActionButtons() {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: _clearFilter,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  color: NeuColors.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Center(
                  child: Text(
                    'Clear Filter',
                    style: AppTextStyles.bodyMd.copyWith(
                      color: NeuColors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: GestureDetector(
              onTap: _applyFilter,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  color: NeuColors.primary,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Center(
                  child: Text(
                    'Apply Filter',
                    style: AppTextStyles.bodyMd.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
