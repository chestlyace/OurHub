import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers/couple_provider.dart';
import '../../../shared/widgets/neu_button.dart';
import '../data/couple_repository.dart';
import '../domain/models.dart';
import 'widgets/auth_page.dart';
import 'widgets/code_card.dart';
import 'widgets/fields.dart';

class CreateCoupleScreen extends ConsumerStatefulWidget {
  const CreateCoupleScreen({super.key});

  @override
  ConsumerState<CreateCoupleScreen> createState() => _CreateCoupleScreenState();
}

class _CreateCoupleScreenState extends ConsumerState<CreateCoupleScreen>
    with FormSending {
  final _name = TextEditingController();
  final _pin = TextEditingController();

  /// The invite code is part of this screen and has no address of its own,
  /// which would show it to people who don't know the PIN.
  Couple? _created;

  @override
  void dispose() {
    _name.dispose();
    _pin.dispose();
    super.dispose();
  }

  Future<void> _create() => send(
        () async {
          final couple = await ref.read(coupleRepositoryProvider).create(
                name: _name.text.trim(),
                accentColor: '#adc6ff',
                pin: _pin.text,
              );
          if (!mounted) return;
          ref.invalidate(coupleWithUserProvider);
          setState(() => _created = couple);
        },
        problem: _name.text.trim().isEmpty
            ? 'Enter your name.'
            : PinField.problem(_pin.text),
      );

  @override
  Widget build(BuildContext context) {
    if (_created case final couple?) {
      return AuthPage(
        title: 'Invite your partner',
        text: 'Send this invite code to your partner, who creates an account '
            'and joins with it. They also need the PIN you just chose.',
        children: [
          InviteCode(couple.inviteCode),
          const SizedBox(height: 32),
          MainButton(
              label: 'Continue', onTap: () => context.go('/pin-lock')),
        ],
      );
    }
    return AuthPage(
      title: 'Create our couple',
      onBack: () => context.go('/pairing'),
      children: [
        NameField(controller: _name),
        const SizedBox(height: 16),
        PinField(
          controller: _pin,
          label: 'Choose a 4-digit PIN',
          help: 'It opens Twofold, and you both use the same one.',
          hidden: false,
          onDone: _create,
        ),
        FormError(error),
        MainButton(label: 'Create couple', busy: busy, onTap: _create),
      ],
    );
  }
}
