import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/providers/auth_provider.dart';
import 'core/providers/couple_provider.dart';
import 'core/services/push_browser.dart';
import 'core/services/reminder_service.dart';
import 'routing/app_lock.dart';
import 'routing/app_router.dart';
import 'shared/theme/app_theme.dart';
import 'shared/widgets/glass_nav_bar.dart';
import 'features/journal/data/chat_background.dart';
import 'features/journal/data/chat_providers.dart';
import 'features/journal/presentation/chat_screen.dart';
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
      onHide: () {
        ref.read(appLockProvider).hidden();
        ref.read(chatBackgroundProvider).setAppInFront(false);
      },
      onShow: () {
        ref.read(chatBackgroundProvider).setAppInFront(true);
        ref.read(authStateProvider.notifier).recheck();
        if (ref.read(appLockProvider).shown()) {
          ref.read(appRouterProvider).push('/pin-lock');
        }
      },
    );
    ref.read(reminderServiceProvider).onTap = (payload) {
      if (payload == chatPayload) _openChat();
    };
    ref.read(pushBrowserProvider).onChatTap(_openChat);
  }

  void _openChat() {
    ref.read(homeTabProvider.notifier).state = 0;
    final router = ref.read(appRouterProvider);
    // A long entry belongs to the chat, and would be lost.
    if (ref.read(appLockProvider).isUnlocked &&
        router.state.matchedLocation != '/journal/new') {
      router.go('/home');
    }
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
      ref.invalidate(homeTabProvider);
      router.go('/');
    });
    // Opens the stored conversation while the PIN is being entered.
    ref.listen(chatNotificationsProvider, (_, _) {});
    return MaterialApp.router(
      title: 'Twofold',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      themeMode: ThemeMode.dark,
      routerConfig: router,
    );
  }
}

/// The tab that is open. The Journal is the first.
final homeTabProvider = StateProvider<int>((ref) => 0);

class HomeShell extends ConsumerWidget {
  const HomeShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final media = MediaQuery.of(context);
    final wide = media.size.width >= wideWindow;
    final tab = ref.watch(homeTabProvider);
    final covered = media.viewInsets.bottom > 0 ||
        (tab == 0 && ref.watch(composerPanelOpenProvider));
    final bar = GlassNavBar(
      axis: wide ? Axis.vertical : Axis.horizontal,
      selectedIndex: tab,
      unread: ref.watch(chatUnreadProvider).valueOrNull ?? 0,
      onTap: (i) => ref.read(homeTabProvider.notifier).state = i,
    );
    return Scaffold(
      backgroundColor: NeuColors.background,
      body: Stack(
        children: [
          Row(
            children: [
              SizedBox(
                width: wide ? 88 : 0,
                child: wide
                    ? SafeArea(
                        right: false,
                        child: Center(
                          child: SingleChildScrollView(child: bar),
                        ),
                      )
                    : null,
              ),
              Expanded(child: IndexedStack(
                  index: tab,
                  children: [
                    ChatScreen(keyboardHeight: media.viewInsets.bottom),
                    const GoalsScreen(),
                    const CalendarScreen(),
                    const SpiritualLifeScreen(),
                    const SettingsScreen(),
                  ],
                ),
              ),
            ],
          ),
          if (!wide && !covered)
            Positioned(
              left: 20,
              right: 20,
              bottom: media.padding.bottom + 16,
              child: Center(child: bar),
            ),
        ],
      ),
    );
  }
}
