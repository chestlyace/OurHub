import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers/auth_provider.dart';
import '../../../core/providers/couple_provider.dart';
import '../../../shared/theme/app_theme.dart';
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
        if (data == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            context.go('/onboarding');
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
        WidgetsBinding.instance.addPostFrameCallback((_) {
          context.go('/onboarding');
        });
        return const Scaffold(
          backgroundColor: NeuColors.background,
          body: Center(child: CircularProgressIndicator()),
        );
      },
    );
  }
}
