import 'package:flutter/material.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_card.dart';
import 'package:ourhub/shared/widgets/neu_well.dart';
import 'prayer_tab.dart';
import 'reading_tab.dart';

class SpiritualLifeScreen extends StatefulWidget {
  const SpiritualLifeScreen({super.key});

  @override
  State<SpiritualLifeScreen> createState() => _SpiritualLifeScreenState();
}

class _SpiritualLifeScreenState extends State<SpiritualLifeScreen> {
  int _tabIndex = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: NeuColors.background,
      body: Stack(
        children: [
          Column(
            children: [
              SizedBox(height: MediaQuery.of(context).padding.top + 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    NeuCard(
                      padding: const EdgeInsets.all(8),
                      borderRadius: 9999,
                      child: const SizedBox(
                        width: 24,
                        height: 24,
                        child: Icon(
                          Icons.volunteer_activism,
                          color: NeuColors.onSurfaceVariant,
                          size: 20,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'OurSpiritual',
                      style: AppTextStyles.display.copyWith(
                        color: NeuColors.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: NeuWell(
                  borderRadius: 9999,
                  padding: const EdgeInsets.all(4),
                  child: Row(
                    children: List.generate(2, (index) {
                      final labels = ['Prayer', 'Reading'];
                      final isActive = _tabIndex == index;
                      return Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => _tabIndex = index),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: isActive
                                  ? NeuColors.surfaceContainerHigh
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(9999),
                              boxShadow: isActive
                                  ? NeuShadows.extrudedSmall()
                                  : [],
                            ),
                            child: Center(
                              child: Text(
                                labels[index],
                                style: AppTextStyles.bodyMd.copyWith(
                                  color: isActive
                                      ? NeuColors.onSurface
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
              ),
              const SizedBox(height: 16),
              Expanded(
                child: IndexedStack(
                  index: _tabIndex,
                  children: const [PrayerTab(), ReadingTab()],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
