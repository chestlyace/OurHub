import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers/auth_provider.dart';
import '../../../core/providers/couple_provider.dart';
import '../../../routing/app_lock.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/neu_button.dart';
import '../data/auth_repository.dart';
import 'login_screen.dart';
import 'recovery_code_screen.dart';
import 'widgets/auth_page.dart';

class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authStateProvider);

    // First of all, because whatever comes next would hide it for good.
    if (ref.watch(newRecoveryCodeProvider) case final code?) {
      return RecoveryCodeScreen(
        code: code,
        onSaved: () => ref.read(newRecoveryCodeProvider.notifier).state = null,
      );
    }
    if (authState.isLoading) return const _Waiting();
    if (!authState.isAuthenticated) return const LoginScreen();

    return ref.watch(coupleWithUserProvider).when(
      data: (data) {
        ref.read(appLockProvider).passGate();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted) {
            context.go(data == null ? '/pairing' : '/pin-lock');
          }
        });
        return const _Waiting();
      },
      loading: () => const _Waiting(),
      error: (error, stackTrace) {
        debugPrint('$error');
        debugPrintStack(stackTrace: stackTrace);
        if (error is DioException && error.response?.statusCode == 401) {
          WidgetsBinding.instance
              .addPostFrameCallback((_) => _signOut(ref));
          return const _Waiting();
        }
        return AuthPage(
          title: "Can't reach Twofold",
          text: 'Check your connection and try again.',
          children: [
            MainButton(
              label: 'Try again',
              onTap: () => ref.invalidate(coupleWithUserProvider),
            ),
          ],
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

class _Waiting extends StatelessWidget {
  const _Waiting();

  @override
  Widget build(BuildContext context) => const Scaffold(
        backgroundColor: NeuColors.background,
        body: Center(
            child: CircularProgressIndicator(semanticsLabel: 'Loading')),
      );
}
