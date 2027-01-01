import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers/couple_data.dart';
import '../../../core/providers/couple_provider.dart';
import '../../../routing/app_lock.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/theme/motion.dart';
import '../../auth/data/biometrics.dart';
import '../../auth/data/couple_repository.dart';
import '../../auth/data/offline_pin.dart';
import '../../auth/domain/models.dart';
import '../../auth/presentation/sign_out.dart';
import '../../auth/presentation/widgets/fields.dart';
import 'change_pin_dialog.dart';
import 'pin_pad.dart';

/// Whether this person has entered the PIN on this device before.
final _pinKnownProvider = FutureProvider.autoDispose<bool>(
    (ref) => ref.watch(offlinePinProvider).isKnown);

class PinLockScreen extends ConsumerStatefulWidget {
  const PinLockScreen({super.key});

  @override
  ConsumerState<PinLockScreen> createState() => _PinLockScreenState();
}

class _PinLockScreenState extends ConsumerState<PinLockScreen> {
  String _pin = '';
  String? _error;
  bool _checking = false;
  int _wrong = 0;
  bool _offered = false;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Android shows nothing when it is asked before the app is in front.
    _lifecycle = AppLifecycleListener(onResume: _offerBiometrics);
    final state = WidgetsBinding.instance.lifecycleState;
    if (state == null || state == AppLifecycleState.resumed) {
      _offerBiometrics();
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// By itself only once: the question of the system also hides the app.
  Future<void> _offerBiometrics() async {
    if (_offered) return;
    _offered = true;
    final on = await ref
        .read(biometricUnlockProvider.future)
        .catchError((_) => false);
    if (on && mounted) await _useBiometrics();
  }

  Future<void> _useBiometrics() async {
    final result = await ref
        .read(appLockProvider)
        .errand(ref.read(biometricsProvider).check);
    if (!mounted || _checking) return;
    switch (result) {
      case BiometricResult.passed:
        _open(byPin: false);
      case BiometricResult.unavailable:
        setState(() => _error = "That didn't work. Enter your PIN.");
      case BiometricResult.dismissed:
    }
  }

  void _add(String digit) {
    if (_pin.length >= 4 || _checking) return;
    setState(() {
      _pin += digit;
      _error = null;
    });
    if (_pin.length == 4) _check();
  }

  void _delete() {
    if (_pin.isEmpty || _checking) return;
    setState(() {
      _pin = _pin.substring(0, _pin.length - 1);
      _error = null;
    });
  }

  Future<void> _check() async {
    setState(() => _checking = true);
    try {
      await ref.read(coupleRepositoryProvider).verifyPin(_pin);
    } catch (e) {
      if (!mounted) return;
      if (isWrongPin(e)) {
        _wrong++;
        warningTap();
      }
      return setState(() {
        _error = pinErrorMessage(e);
        _pin = '';
        _checking = false;
      });
    }
    if (mounted) _open();
  }

  void _open({bool byPin = true}) {
    final returnTo = ref.read(appLockProvider).unlock(byPin: byPin);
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

  Future<void> _forgot() async {
    if (await changePin(context, ref, forgotten: true) && mounted) _open();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.backspace) {
      _delete();
      return KeyEventResult.handled;
    }
    final typed = event.character;
    if (event is KeyDownEvent &&
        typed != null &&
        RegExp(r'^[0-9]$').hasMatch(typed)) {
      _add(typed);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final couple = ref.watch(coupleWithUserProvider);

    if (couple.valueOrNull == null) {
      if (!couple.isLoading) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) context.go('/pairing');
        });
      }
      return const Scaffold(
        backgroundColor: NeuColors.background,
        body: Center(
            child: CircularProgressIndicator(semanticsLabel: 'Loading')),
      );
    }

    return PopScope(
      canPop: !Navigator.of(context).canPop(),
      child: Focus(
        autofocus: true,
        skipTraversal: true,
        onKeyEvent: _onKey,
        child: Scaffold(
          backgroundColor: NeuColors.background,
          body: SafeArea(
            child: LayoutBuilder(
                builder: (context, box) => _layout(couple.requireValue!, box)),
          ),
        ),
      ),
    );
  }

  Widget _layout(CoupleWithUser couple, BoxConstraints box) {
    final beside = box.maxHeight < 480 && box.maxWidth > box.maxHeight;
    final room = (box.maxHeight - (beside ? 60 : 340)) / 4;
    final pad = PinPad(
      keySize: max(64, min(80, room)),
      onDigit: _add,
      onDelete: _delete,
      onBiometrics: ref.watch(biometricUnlockProvider).valueOrNull == true
          ? _useBiometrics
          : null,
    );
    final top = _top(couple);
    return SingleChildScrollView(
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: box.maxHeight),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: beside
              ? Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 24,
                  children: [
                    Flexible(
                        child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [...top, _links()])),
                    pad,
                  ],
                )
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [...top, pad, const SizedBox(height: 8), _links()],
                ),
        ),
      ),
    );
  }

  List<Widget> _top(CoupleWithUser couple) {
    final partner = couple.partner;
    // Whoever joined has never chosen or heard the PIN.
    final asks = partner != null &&
        couple.user.role == 'partner' &&
        ref.watch(_pinKnownProvider).valueOrNull == false;
    return [
      const ExcludeSemantics(
          child: Icon(Icons.lock, color: NeuColors.primary, size: 28)),
      const SizedBox(height: 8),
      Semantics(
        header: true,
        child: Text(
          'Enter your shared PIN',
          textAlign: TextAlign.center,
          style: AppTextStyles.headlineLgMobile
              .copyWith(color: NeuColors.onSurface),
        ),
      ),
      if (asks) ...[
        const SizedBox(height: 4),
        Text(
          'Ask ${partner.name} for the PIN you share.',
          textAlign: TextAlign.center,
          style: AppTextStyles.bodyMd
              .copyWith(color: NeuColors.onSurfaceVariant),
        ),
      ],
      const SizedBox(height: 16),
      Shake(
        times: _wrong,
        child: PinDots(count: _pin.length, checking: _checking),
      ),
      FormError(_error, centered: true),
    ];
  }

  Widget _links() => Wrap(
        alignment: WrapAlignment.center,
        children: [
          TextButton(
            onPressed: _checking ? null : _forgot,
            child: const Text('Forgot the PIN?'),
          ),
          TextButton(
            onPressed: _checking ? null : () => logOut(context, ref),
            child: const Text('Log out'),
          ),
        ],
      );
}
