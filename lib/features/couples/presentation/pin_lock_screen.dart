import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_button.dart';
import 'package:ourhub/shared/widgets/neu_well.dart';
import 'package:ourhub/core/providers/couple_data.dart';
import 'package:ourhub/core/providers/couple_provider.dart';
import 'package:ourhub/features/auth/data/couple_repository.dart';
import 'package:ourhub/routing/app_lock.dart';

class PinLockScreen extends ConsumerStatefulWidget {
  const PinLockScreen({super.key});

  @override
  ConsumerState<PinLockScreen> createState() => _PinLockScreenState();
}

class _PinLockScreenState extends ConsumerState<PinLockScreen> {
  final List<int> _digits = [];
  String? _error;
  bool _isValidating = false;

  void _onKeyTap(int digit) {
    if (_digits.length >= 4 || _isValidating) return;
    setState(() {
      _digits.add(digit);
      _error = null;
    });
    if (_digits.length == 4) {
      _validatePin();
    }
  }

  Future<void> _validatePin() async {
    setState(() => _isValidating = true);
    try {
      await ref.read(coupleRepositoryProvider).verifyPin(_digits.join());
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = pinErrorMessage(e);
        _digits.clear();
        _isValidating = false;
      });
      return;
    }
    if (!mounted) return;

    final returnTo = ref.read(appLockProvider).unlock();
    final router = GoRouter.of(context);
    // Locked while in use: the screens below are still as they were left.
    if (router.canPop()) return router.pop();

    clearCoupleData(ref);
    router.go('/home');
    if (returnTo != null) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => router.push(returnTo));
    }
  }

  void _onBackspace() {
    if (_digits.isEmpty || _isValidating) return;
    setState(() {
      _digits.removeLast();
      _error = null;
    });
  }

  Widget _buildDot(int index) {
    final filled = index < _digits.length;
    return Container(
      width: 16,
      height: 16,
      decoration: filled
          ? BoxDecoration(
              color: NeuColors.primary,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: NeuColors.primary.withValues(alpha: 0.5),
                  blurRadius: 10,
                ),
              ],
            )
          : BoxDecoration(
              color: NeuColors.surfaceContainerHighest,
              shape: BoxShape.circle,
              border: Border.all(
                color: NeuColors.outlineVariant.withValues(alpha: 0.3),
              ),
            ),
    );
  }

  Widget _buildKey(int number) {
    return NeuButton(
      onTap: () => _onKeyTap(number),
      size: 80,
      child: Center(
        child: Text(
          '$number',
          style: AppTextStyles.headlineLgMobile.copyWith(
            color: NeuColors.onSurface,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final coupleAsync = ref.watch(coupleWithUserProvider);

    if (coupleAsync.isLoading && coupleAsync.valueOrNull == null) {
      return const Scaffold(
        backgroundColor: NeuColors.background,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (coupleAsync.valueOrNull?.couple == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          context.go('/pairing');
        }
      });
      return const Scaffold(
        backgroundColor: NeuColors.background,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return PopScope(
      canPop: !Navigator.of(context).canPop(),
      child: Scaffold(
      backgroundColor: NeuColors.background,
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock, color: NeuColors.primary, size: 36),
              const SizedBox(height: 16),
              Text(
                'Twofold',
                style: AppTextStyles.display.copyWith(
                  color: NeuColors.onSurface,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Enter your private code',
                style: AppTextStyles.bodyMd.copyWith(
                  color: NeuColors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 32),
              NeuWell(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                borderRadius: 9999,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(4, (i) {
                    return Padding(
                      padding: EdgeInsets.only(
                        left: i == 0 ? 0 : 16,
                      ),
                      child: _buildDot(i),
                    );
                  }),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                Text(
                  _error!,
                  style: const TextStyle(color: Colors.red, fontSize: 14),
                ),
              ],
              const SizedBox(height: 48),
              _buildKeypad(),
            ],
          ),
        ),
      ),
      ),
    );
  }

  Widget _buildKeypad() {
    return Column(
      children: [
        for (int row = 1; row <= 3; row++) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildKey((row - 1) * 3 + 1),
              const SizedBox(width: 24),
              _buildKey((row - 1) * 3 + 2),
              const SizedBox(width: 24),
              _buildKey((row - 1) * 3 + 3),
            ],
          ),
          if (row < 3) const SizedBox(height: 32),
        ],
        const SizedBox(height: 32),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(width: 80),
            const SizedBox(width: 24),
            _buildKey(0),
            const SizedBox(width: 24),
            NeuButton(
              onTap: _onBackspace,
              size: 80,
              child: const Center(
                child: Icon(
                  Icons.backspace,
                  color: NeuColors.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
