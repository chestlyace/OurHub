import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/providers/auth_provider.dart';
import 'core/providers/couple_provider.dart';
import 'core/services/reminder_service.dart';
import 'routing/app_lock.dart';
import 'routing/app_router.dart';
import 'shared/theme/app_theme.dart';
import 'shared/widgets/glass_nav_bar.dart';
import 'features/journal/presentation/journal_feed_screen.dart';
import 'features/goals/presentation/goals_screen.dart';
import 'features/calendar/presentation/calendar_screen.dart';
import 'features/spiritual_life/presentation/spiritual_life_screen.dart';
import 'features/settings/presentation/settings_screen.dart';

class App extends ConsumerStatefulWidget {
  const App({super.key});

  @override
  ConsumerState<App> createState() => _AppState();
}

class _AppState extends ConsumerState<App> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: () => ref.read(appLockProvider).hidden(),
      onShow: () {
        if (ref.read(appLockProvider).shown()) {
          ref.read(appRouterProvider).push('/pin-lock');
        }
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    ref.listen(authStateProvider, (_, auth) {
      if (auth.isLoading || auth.isAuthenticated) return;
      ref.read(appLockProvider).signedOut();
      ref.read(reminderServiceProvider).cancelAll();
      ref.invalidate(coupleWithUserProvider);
      router.go('/');
    });
    return MaterialApp.router(
      title: 'Twofold',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      themeMode: ThemeMode.dark,
      routerConfig: router,
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _currentIndex = 0;

  final _screens = const <Widget>[
    JournalFeedScreen(),
    GoalsScreen(),
    CalendarScreen(),
    SpiritualLifeScreen(),
    SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: NeuColors.background,
      body: Stack(
        children: [
          IndexedStack(
            index: _currentIndex,
            children: _screens,
          ),
          GlassNavBar(
            selectedIndex: _currentIndex,
            onTap: (i) => setState(() => _currentIndex = i),
          ),
        ],
      ),
    );
  }
}
