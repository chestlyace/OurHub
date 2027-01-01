import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/presentation/auth_gate.dart';
import '../features/auth/presentation/pairing_screen.dart';
import '../features/auth/presentation/onboarding_screen.dart';
import '../features/auth/presentation/create_couple_screen.dart';
import '../features/auth/presentation/join_couple_screen.dart';
import '../features/couples/presentation/pin_lock_screen.dart';
import '../features/journal/presentation/long_entry_screen.dart';
import '../features/goals/domain/goal.dart';
import '../features/goals/presentation/goal_details_screen.dart';
import '../features/goals/presentation/goal_form_screen.dart';
import '../features/prayer/presentation/reflections_plans_screen.dart';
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
        path: '/onboarding',
        builder: (context, state) => const OnboardingScreen(),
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
        path: '/goals/detail',
        builder: (context, state) {
          final id = int.tryParse(state.uri.queryParameters['id'] ?? '');
          return GoalDetailsScreen(goalId: id ?? 0);
        },
      ),
      GoRoute(
        path: '/goals/new',
        builder: (context, state) => const GoalFormScreen(),
      ),
      GoRoute(
        path: '/goals/edit',
        builder: (context, state) =>
            GoalFormScreen(goal: state.extra as Goal?),
      ),
      GoRoute(
        path: '/reflections',
        builder: (context, state) => const ReflectionsPlansScreen(),
      ),
    ],
  );
});
