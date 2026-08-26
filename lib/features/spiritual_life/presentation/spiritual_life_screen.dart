import 'package:flutter/material.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'prayer_tab.dart';
import 'reading_tab.dart';

class SpiritualLifeScreen extends StatelessWidget {
  const SpiritualLifeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: NeuColors.background,
        body: Stack(
          children: [
            Column(
              children: [
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                    child: Row(
                      children: [
                        Text('Spiritual', style: AppTextStyles.display),
                      ],
                    ),
                  ),
                ),
                TabBar(
                  tabs: const [
                    Tab(text: 'Prayer'),
                    Tab(text: 'Reading'),
                  ],
                  labelColor: NeuColors.onSurface,
                  unselectedLabelColor: NeuColors.onSurfaceVariant,
                  indicatorColor: NeuColors.primary,
                ),
                const Expanded(
                  child: TabBarView(
                    children: [PrayerTab(), ReadingTab()],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
