import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers/auth_provider.dart';
import '../../../core/providers/couple_provider.dart';
import '../../../routing/app_lock.dart';
import '../../../shared/theme/app_theme.dart';
import '../data/auth_repository.dart';
import 'login_screen.dart';

class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authStateProvider);

    if (authState.isLoading) {
      return const Scaffold(
        backgroundColor: NeuColors.background,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (!authState.isAuthenticated) {
      return const LoginScreen();
    }

    final coupleWithUser = ref.watch(coupleWithUserProvider);

    return coupleWithUser.when(
      data: (data) {
        ref.read(appLockProvider).passGate();
        if (data == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            context.go('/pairing');
          });
          return const Scaffold(
            backgroundColor: NeuColors.background,
            body: Center(child: CircularProgressIndicator()),
          );
        }
        WidgetsBinding.instance.addPostFrameCallback((_) {
          context.go('/pin-lock');
        });
        return const Scaffold(
          backgroundColor: NeuColors.background,
          body: Center(child: CircularProgressIndicator()),
        );
      },
      loading: () => const Scaffold(
        backgroundColor: NeuColors.background,
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (error, stackTrace) {
        debugPrint('$error');
        debugPrintStack(stackTrace: stackTrace);
        if (error is DioException && error.response?.statusCode == 401) {
          WidgetsBinding.instance
              .addPostFrameCallback((_) => _signOut(ref));
          return const Scaffold(
            backgroundColor: NeuColors.background,
            body: Center(child: CircularProgressIndicator()),
          );
        }
        return Scaffold(
          backgroundColor: NeuColors.background,
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  "Can't reach Twofold",
                  style: AppTextStyles.headlineSm
                      .copyWith(color: NeuColors.onSurface),
                ),
                const SizedBox(height: 8),
                Text(
                  'Check your connection and try again.',
                  style: AppTextStyles.bodyMd
                      .copyWith(color: NeuColors.onSurfaceVariant),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: () => ref.invalidate(coupleWithUserProvider),
                  child: const Text('Try again'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _signOut(WidgetRef ref) async {
    final auth = ref.read(authStateProvider.notifier);
    await ref.read(authRepositoryProvider).logout();
    ref.invalidate(coupleWithUserProvider);
    await auth.refresh();
  }
}
