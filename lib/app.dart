import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_quill/flutter_quill.dart'
    show FlutterQuillLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/providers/auth_provider.dart';
import 'core/providers/couple_provider.dart';
import 'core/providers/live_notifier.dart';
import 'core/providers/navigation.dart';
import 'core/services/push_browser.dart';
import 'core/services/reminder_service.dart';
import 'routing/app_lock.dart';
import 'routing/app_router.dart';
import 'shared/dates.dart';
import 'shared/theme/app_theme.dart';
import 'shared/theme/motion.dart';
import 'shared/theme/theme_choice.dart';
import 'shared/widgets/glass_nav_bar.dart';
import 'features/auth/presentation/sign_out.dart';
import 'features/journal/data/chat_background.dart';
import 'features/journal/data/chat_providers.dart';
import 'features/journal/presentation/chat_screen.dart';
import 'features/journal/presentation/widgets/emoji_choices.dart';
import 'features/news/data/news_providers.dart';
import 'features/news/domain/news.dart';
import 'features/notes/data/notes_providers.dart';
import 'features/notes/domain/note_reminders.dart';
import 'features/notes/presentation/notes_screen.dart';
import 'features/calendar/presentation/calendar_screen.dart';
import 'features/spiritual_life/presentation/spiritual_life_screen.dart';
import 'features/today/presentation/today_screen.dart';
import 'features/wallpapers/presentation/wallpaper_backdrop.dart';

class App extends ConsumerStatefulWidget {
  const App({super.key});

  @override
  ConsumerState<App> createState() => _AppState();
}

class _AppState extends ConsumerState<App> with WidgetsBindingObserver {
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    NeuColors.isLight = _wantsLight;
    _lifecycle = AppLifecycleListener(
      onHide: () {
        ref.read(appLockProvider).hidden();
        ref.read(notesSyncProvider)?.rememberSeen();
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
    final reminders = ref.read(reminderServiceProvider)..onTap = _openTapped;
    if (reminders.launchedBy case final notification?) {
      reminders.launchedBy = null;
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _openTapped(notification));
    }
    ref.read(pushBrowserProvider).onTap(_openTapped);
  }

  bool get _wantsLight => ref
      .read(themeChoiceProvider)
      .isLight(WidgetsBinding.instance.platformDispatcher.platformBrightness);

  @override
  void didChangePlatformBrightness() => _updateTheme();

  /// Widgets and painters read [NeuColors] without being told when it changes,
  /// so all of them are built and painted again. They keep their state.
  void _updateTheme() {
    if (NeuColors.isLight == _wantsLight) return;
    NeuColors.isLight = _wantsLight;
    void rebuild(Element element) {
      element.markNeedsBuild();
      if (element is RenderObjectElement) {
        element.renderObject.markNeedsPaint();
      }
      element.visitChildren(rebuild);
    }

    rebuild(context as Element);
  }

  void _openTapped(String? notification) {
    if (notification == chatPayload) return _openChat();
    final page = pageOfNotification(notification);
    if (page != null) return _openNote(page);
    if (notification != null && tabOfItem(notification) != null) {
      openItem(ref, notification);
      _goHome();
    }
  }

  /// Once the PIN is entered, the chosen tab opens by itself.
  void _goHome() {
    final router = ref.read(appRouterProvider);
    // A long entry would be lost. The tab is there once it is done.
    final writing = router.state.matchedLocation == '/journal/new';
    if (ref.read(appLockProvider).isUnlocked && !writing) router.go('/home');
  }

  void _openNote(String pageId) {
    ref.read(homeTabProvider.notifier).state = HomeTab.notes;
    final router = ref.read(appRouterProvider);
    final location = '/notes/page?id=$pageId';
    if (!ref.read(appLockProvider).isUnlocked) {
      router.go(location); // Opens once the PIN is entered.
    } else if (router.state.uri.toString() != location) {
      router.push(location);
    }
  }

  void _showAlert(NoteAlert alert) {
    if (!ref.read(chatNotificationsProvider).notes ||
        !ref.read(appLockProvider).inUse.value) {
      return;
    }
    final text = alert.wording(showText: true);
    _say([text.title, text.body].where((part) => part.isNotEmpty).join(': '),
        () => _openNote(alert.pageId));
  }

  void _showNews(News news) {
    if (!ref.read(chatNotificationsProvider).news ||
        !ref.read(appLockProvider).inUse.value) {
      return;
    }
    if (news.kind == 'thinking') doubleTap();
    _say(news.text, () => _openTapped(news.tag));
  }

  void _say(String text, VoidCallback open) {
    _messenger.currentState?.showSnackBar(SnackBar(
      content: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis),
      persist: false,
      action: SnackBarAction(label: 'Open', onPressed: open),
    ));
  }

  void _openChat() {
    ref.read(homeTabProvider.notifier).state = HomeTab.journal;
    _goHome();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    ref.listen(themeChoiceProvider, (_, _) => _updateTheme());
    ref.listen(authStateProvider, (_, auth) {
      if (auth.isLoading || auth.isAuthenticated) return;
      ref.read(appLockProvider).signedOut();
      ref.read(reminderServiceProvider).cancelAll();
      ref.invalidate(coupleWithUserProvider);
      ref.invalidate(homeTabProvider);
      ref.invalidate(itemToOpenProvider);
      forgetSaved();
      EmojiChoices.forget();
      router.go('/');
    });
    ref.listen(coupleWithUserProvider, (before, now) {
      // They left on another device. Here, Settings does this itself.
      final left = before?.valueOrNull != null &&
          now is AsyncData &&
          now.value == null;
      if (!left || !ref.read(authStateProvider).isAuthenticated) return;
      forgetCouple(ref);
      const starts = {'/', '/pairing'};
      if (!starts.contains(router.state.matchedLocation)) router.go('/');
    });
    // Opens the stored conversation while the PIN is being entered.
    ref.listen(chatNotificationsProvider, (_, _) {});
    ref.listen(noteRemindersProvider, (before, now) {
      if (now != null && !listEquals(before, now)) {
        ref.read(reminderServiceProvider).syncNotes(now);
      }
    });
    ref.listen(noteProblemsProvider, (_, problem) {
      if (problem.valueOrNull case final text? when !problem.isLoading) {
        _messenger.currentState?.showSnackBar(SnackBar(content: Text(text)));
      }
    });
    ref.listen(noteAlertProvider, (_, alert) {
      if (alert != null) _showAlert(alert);
    });
    ref.listen(latestNewsProvider, (_, news) {
      if (news != null) _showNews(news);
    });
    return MaterialApp.router(
      scaffoldMessengerKey: _messenger,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...FlutterQuillLocalizations.localizationsDelegates,
      ],
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: systemBars(NeuColors.background),
          child: MediaQuery(
            // Flutter can't tell in a browser.
            data: media.copyWith(alwaysUse24HourFormat: uses24Hours),
            child: media.size.width < wideWindow
                ? child!
                : _snackBars(context, (theme) => theme.copyWith(width: 440),
                    child: child!),
          ),
        );
      },
      title: 'Twofold',
      debugShowCheckedModeBanner: false,
      color: NeuColors.background,
      theme: AppTheme.current,
      themeAnimationDuration: Duration.zero,
      routerConfig: router,
    );
  }
}

/// Changes where the short messages at the bottom are shown.
Widget _snackBars(BuildContext context,
    SnackBarThemeData Function(SnackBarThemeData theme) change,
    {required Widget child}) {
  final theme = Theme.of(context);
  return Theme(
    data: theme.copyWith(snackBarTheme: change(theme.snackBarTheme)),
    child: child,
  );
}

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  /// A screen is built when it is first opened, and then stays.
  final _opened = <HomeTab>{};

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final wide = media.size.width >= wideWindow;
    final tab = ref.watch(homeTabProvider);
    _opened.add(tab);
    // The live connection serves every screen, not only the Journal.
    ref.listen(chatConnectionProvider, (_, _) {});
    final covered = media.viewInsets.bottom > 0 ||
        (tab == HomeTab.journal && ref.watch(composerPanelOpenProvider));
    final tabsBelow = !wide && !covered;
    final bar = GlassNavBar(
      axis: wide ? Axis.vertical : Axis.horizontal,
      selected: tab,
      unread: ref.watch(chatUnreadProvider).valueOrNull ?? 0,
      onTap: (tab) => ref.read(homeTabProvider.notifier).state = tab,
    );
    final shell = Scaffold(
      body: WallpaperBackdrop(
        journal: tab == HomeTab.journal,
        child: Stack(
          children: [
            Row(
              children: [
                SizedBox(
                  width: wide ? 112 : 0,
                  child: wide
                      ? SafeArea(
                          right: false,
                          child: Center(
                            child: SingleChildScrollView(child: bar),
                          ),
                        )
                      : null,
                ),
                Expanded(
                  child: IndexedStack(
                    index: tab.index,
                    children: [
                      for (final tab in HomeTab.values)
                        _opened.contains(tab)
                            ? _screen(tab, media.viewInsets.bottom)
                            : const SizedBox.shrink(),
                    ],
                  ),
                ),
              ],
            ),
            if (tabsBelow)
              Positioned(
                left: 12,
                right: 12,
                bottom: media.padding.bottom + 16,
                child: Center(child: bar),
              ),
          ],
        ),
      ),
    );
    return _snackBars(
      context,
      (theme) => theme.copyWith(
        insetPadding: EdgeInsets.fromLTRB(
            16, 0, 16, tabsBelow ? GlassNavBar.height + 8 : 8),
      ),
      child: shell,
    );
  }

  Widget _screen(HomeTab tab, double keyboardHeight) => switch (tab) {
        HomeTab.today => const TodayScreen(),
        HomeTab.journal => ChatScreen(keyboardHeight: keyboardHeight),
        HomeTab.notes => const NotesScreen(),
        HomeTab.calendar => const CalendarScreen(),
        HomeTab.spiritual => const SpiritualLifeScreen(),
      };
}
