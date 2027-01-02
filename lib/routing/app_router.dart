import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/presentation/auth_gate.dart';
import '../features/auth/presentation/pairing_screen.dart';
import '../features/auth/presentation/create_couple_screen.dart';
import '../features/auth/presentation/join_couple_screen.dart';
import '../features/couples/presentation/pin_lock_screen.dart';
import '../features/journal/presentation/long_entry_screen.dart';
import '../features/notes/presentation/notes_screen.dart';
import '../features/prayer/presentation/reflections_plans_screen.dart';
import '../features/profile/presentation/profile_screen.dart';
import '../features/settings/presentation/settings_category.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/today/presentation/memories_screen.dart';
import '../features/today/presentation/questions_screen.dart';
import '../features/wallpapers/presentation/wallpaper_gallery_screen.dart';
import '../features/wallpapers/presentation/wallpaper_preview_screen.dart';
import '../app.dart';
import 'app_lock.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  // Lets the browser's address bar and back button follow pushed screens.
  GoRouter.optionURLReflectsImperativeAPIs = true;
  final lock = ref.watch(appLockProvider);
  return GoRouter(
    initialLocation: '/',
    redirect: (context, state) => lock.redirect(state.uri),
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const AuthGate(),
      ),
      GoRoute(
        path: '/pairing',
        builder: (context, state) => const PairingScreen(),
      ),
      GoRoute(
        path: '/onboarding/create',
        builder: (context, state) => const CreateCoupleScreen(),
      ),
      GoRoute(
        path: '/onboarding/join',
        builder: (context, state) => const JoinCoupleScreen(),
      ),
      GoRoute(
        path: '/pin-lock',
        builder: (context, state) => const PinLockScreen(),
      ),
      GoRoute(
        path: '/home',
        builder: (context, state) => const HomeShell(),
      ),
      GoRoute(
        path: '/journal/new',
        builder: (context, state) => const LongEntryScreen(),
      ),
      GoRoute(
        path: '/notes/page',
        builder: (context, state) =>
            NotePageScreen(pageId: state.uri.queryParameters['id'] ?? ''),
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/settings/theme/wallpaper',
        builder: (context, state) => const WallpaperGalleryScreen(),
      ),
      GoRoute(
        path: '/settings/theme/wallpaper/:id',
        builder: (context, state) => WallpaperPreviewScreen(
            id: int.tryParse(state.pathParameters['id']!)),
      ),
      GoRoute(
        path: '/settings/:category',
        builder: (context, state) => SettingsScreen(
            category: SettingsCategory.named(state.pathParameters['category'])),
      ),
      GoRoute(
        path: '/people/:id',
        builder: (context, state) =>
            ProfileScreen(id: int.tryParse(state.pathParameters['id']!)),
      ),
      GoRoute(
        path: '/questions',
        builder: (context, state) => const QuestionsScreen(),
      ),
      GoRoute(
        path: '/memories',
        builder: (context, state) => const MemoriesScreen(),
      ),
      GoRoute(
        path: '/reflections',
        builder: (context, state) => const ReflectionsPlansScreen(),
      ),
    ],
  );
});
