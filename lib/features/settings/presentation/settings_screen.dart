import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_card.dart';
import 'package:ourhub/shared/widgets/neu_well.dart';
import 'package:ourhub/shared/widgets/neu_button.dart';
import 'package:ourhub/shared/widgets/neu_toggle.dart';

import '../../../core/providers/couple_provider.dart';
import '../../../core/services/push_reminders.dart';
import '../../auth/domain/models.dart';
import '../../auth/data/couple_repository.dart';
import '../../auth/presentation/pairing_actions_card.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  int _accentIndex = 0;
  int _partnerIndex = 0;
  bool _goalUpdates = true;
  bool _journalEntries = false;
  bool _dailyPrompts = true;

  static const _accentColors = [
    NeuColors.primary,
    NeuColors.tertiaryContainer,
    Color(0xFFB1E5CE),
    Color(0xFFE5B1D0),
  ];

  static const _partnerColors = [
    Color(0xFFE5B1D0),
    Color(0xFFB1D0E5),
    NeuColors.tertiary,
  ];

  @override
  Widget build(BuildContext context) {
    final coupleAsync = ref.watch(coupleWithUserProvider);

    return Scaffold(
      backgroundColor: NeuColors.background,
      body: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 96, 20, 120),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Settings',
                  style: AppTextStyles.headlineLgMobile.copyWith(color: NeuColors.primary),
                ),
                const SizedBox(height: 4),
                Text(
                  'Customize your shared experience.',
                  style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant),
                ),
                const SizedBox(height: 32),
                if (coupleAsync.isLoading) ...[
                  const SizedBox(height: 120),
                  const Center(child: CircularProgressIndicator()),
                ] else if (coupleAsync.valueOrNull == null) ...[
                  _buildPairingSection(),
                ] else ...[
                  _buildProfileSection(coupleAsync.valueOrNull!),
                  const SizedBox(height: 32),
                  _buildPartnerSection(coupleAsync.valueOrNull!),
                  const SizedBox(height: 32),
                  _buildCoupleSection(coupleAsync.valueOrNull!),
                  const SizedBox(height: 32),
                  _buildNotificationsSection(),
                  const SizedBox(height: 32),
                  _buildPinSection(),
                  const SizedBox(height: 32),
                  _buildDangerZone(),
                ],
              ],
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                child: Row(
                  children: [
                    NeuCard(
                      borderRadius: 9999,
                      padding: const EdgeInsets.all(8),
                      child: const SizedBox(
                        width: 24,
                        height: 24,
                        child: Icon(
                          Icons.settings,
                          color: NeuColors.onSurfaceVariant,
                          size: 20,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'OurSettings',
                      style: AppTextStyles.display.copyWith(color: NeuColors.onSurface),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPairingSection() {
    return PairingActionsCard(
      onCreatePartnerCode: () => context.go('/onboarding/create'),
      onEnterPairingCode: () => context.go('/onboarding/join'),
    );
  }

  Widget _buildProfileSection(CoupleWithUser data) {
    return NeuCard(
      borderRadius: 24,
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Profile',
                style: AppTextStyles.headlineSm.copyWith(color: NeuColors.onSurface),
              ),
              const Spacer(),
              NeuPillButton(
                onTap: () => _editProfile(data),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Text(
                  'Edit',
                  style: AppTextStyles.labelCaps.copyWith(color: NeuColors.primary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          _buildInfoRow('Name', data.user.name),
          _buildInfoRow('Role', data.user.role),
          _buildInfoRow('Favorite color', data.user.favoriteColor ?? 'Not set'),
        ],
      ),
    );
  }

  Widget _buildPartnerSection(CoupleWithUser data) {
    final partner = data.partner;

    return NeuCard(
      borderRadius: 24,
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            partner?.name ?? 'Partner',
            style: AppTextStyles.headlineSm.copyWith(color: NeuColors.onSurface),
          ),
          const SizedBox(height: 20),
          if (partner == null) ...[
            Text(
              'Your partner hasn\u2019t joined yet.',
              style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: NeuPillButton(
                    onTap: () async {
                      await Clipboard.setData(ClipboardData(text: data.couple.inviteCode));
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Invite code copied')),
                        );
                      }
                    },
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Center(
                      child: Text(
                        'Copy invite code',
                        style: AppTextStyles.bodyLg.copyWith(color: NeuColors.onSurface),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: NeuPillButton(
                    onTap: () => _enterPairingCode(),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Center(
                      child: Text(
                        'Enter pairing code',
                        style: AppTextStyles.bodyLg.copyWith(color: NeuColors.onSurface),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ] else
            Row(
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: _avatarColor(partner.name),
                  child: Text(
                    _initials(partner.name),
                    style: AppTextStyles.headlineSm.copyWith(
                      color: Colors.white,
                      fontSize: 18,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 4),
                      Text(
                        partner.role,
                        style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant),
                      ),
                      if (partner.favoriteColor != null) ...[
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Container(
                              width: 14,
                              height: 14,
                              decoration: BoxDecoration(
                                color: Color(int.parse(partner.favoriteColor!.substring(1), radix: 16) + 0xFF000000),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              partner.favoriteColor!,
                              style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  static String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts[0].isEmpty) return '?';
    final first = parts[0][0];
    if (parts.length < 2) return first.toUpperCase();
    return '${first.toUpperCase()}${parts[1][0].toUpperCase()}';
  }

  static Color _avatarColor(String name) {
    final hash = name.codeUnits.fold<int>(0, (v, e) => v + e);
    final hue = (hash % 360).toDouble();
    return HSLColor.fromAHSL(1, hue, 0.45, 0.42).toColor();
  }

  Future<void> _enterPairingCode() async {
    final controller = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: NeuColors.surfaceContainer,
          title: const Text('Enter pairing code'),
          content: TextField(
            controller: controller,
            decoration: const InputDecoration(
              hintText: 'e.g. A1B2C3',
            ),
            textCapitalization: TextCapitalization.characters,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final code = controller.text.trim();
                if (code.isEmpty) return;
                try {
                  await ref.read(coupleRepositoryProvider).join(
                        inviteCode: code,
                        name: ref.read(currentUserProvider)?.name ?? '',
                      );
                  ref.invalidate(coupleWithUserProvider);
                  if (dialogContext.mounted) Navigator.of(dialogContext).pop();
                } catch (e) {
                  if (dialogContext.mounted) Navigator.of(dialogContext).pop();
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Could not join that couple. Check the code and try again.')),
                    );
                  }
                }
              },
              child: const Text('Join'),
            ),
          ],
        );
      },
    );
  }

  Widget _buildCoupleSection(CoupleWithUser data) {
    return NeuCard(
      borderRadius: 24,
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Couple',
                style: AppTextStyles.headlineSm.copyWith(color: NeuColors.onSurface),
              ),
              const Spacer(),
              NeuPillButton(
                onTap: () => _editCouple(data),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Text(
                  'Edit',
                  style: AppTextStyles.labelCaps.copyWith(color: NeuColors.primary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          _buildInfoRow('Invite code', data.couple.inviteCode),
          _buildInfoRow('Accent color', data.couple.accentColor),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: NeuPillButton(
              onTap: () async {
                await Clipboard.setData(ClipboardData(text: data.couple.inviteCode));
              },
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Center(
                child: Text(
                  'Copy invite code',
                  style: AppTextStyles.bodyLg.copyWith(color: NeuColors.onSurface),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: AppTextStyles.bodyLg.copyWith(color: NeuColors.onSurface),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _editProfile(CoupleWithUser data) async {
    final nameController = TextEditingController(text: data.user.name);
    String? selectedColor = data.user.favoriteColor;
    final colors = [
      '#adc6ff',
      '#ff8a80',
      '#b9f6ca',
      '#ffe57f',
      '#ea80fc',
      '#80d8ff',
    ];

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              backgroundColor: NeuColors.surfaceContainer,
              title: const Text('Edit profile'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(labelText: 'Name'),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Favorite color',
                      style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        ChoiceChip(
                          label: const Text('None'),
                          selected: selectedColor == null,
                          onSelected: (_) => setDialogState(() => selectedColor = null),
                        ),
                        ...colors.map((color) {
                          return GestureDetector(
                            onTap: () => setDialogState(() => selectedColor = color),
                            child: Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: Color(int.parse(color.substring(1), radix: 16) + 0xFF000000),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: selectedColor == color ? Colors.white : Colors.transparent,
                                  width: 2,
                                ),
                              ),
                            ),
                          );
                        }),
                      ],
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () async {
                    await ref.read(coupleRepositoryProvider).updateProfile(
                          name: nameController.text,
                          favoriteColor: selectedColor,
                        );
                    ref.invalidate(coupleWithUserProvider);
                    if (dialogContext.mounted) {
                      Navigator.of(dialogContext).pop();
                    }
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _editCouple(CoupleWithUser data) async {
    String selectedColor = data.couple.accentColor;
    final colors = [
      '#adc6ff',
      '#ff8a80',
      '#b9f6ca',
      '#ffe57f',
      '#ea80fc',
      '#80d8ff',
    ];

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              backgroundColor: NeuColors.surfaceContainer,
              title: const Text('Edit couple'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Accent color',
                    style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: colors.map((color) {
                      final isSelected = selectedColor == color;
                      return GestureDetector(
                        onTap: () => setDialogState(() => selectedColor = color),
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: Color(int.parse(color.substring(1), radix: 16) + 0xFF000000),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: isSelected ? Colors.white : Colors.transparent,
                              width: 2,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () async {
                    await ref.read(coupleRepositoryProvider).updateCoupleAccentColor(
                          accentColor: selectedColor,
                        );
                    ref.invalidate(coupleWithUserProvider);
                    if (dialogContext.mounted) {
                      Navigator.of(dialogContext).pop();
                    }
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildAppearanceSection() {
    return NeuCard(
      borderRadius: 24,
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Appearance',
            style: AppTextStyles.headlineSm.copyWith(color: NeuColors.onSurface),
          ),
          const SizedBox(height: 20),
          Text(
            'App Accent Color',
            style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          Row(
            children: List.generate(_accentColors.length, (i) {
              final selected = _accentIndex == i;
              return Padding(
                padding: EdgeInsets.only(right: i < _accentColors.length - 1 ? 4.0 : 0),
                child: GestureDetector(
                  onTap: () => setState(() => _accentIndex = i),
                  child: Container(
                    decoration: selected
                        ? BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: NeuColors.primary.withValues(alpha: 0.5), width: 2),
                          )
                        : null,
                    padding: selected ? const EdgeInsets.all(4) : null,
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: _accentColors[i],
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 24),
          Text(
            'Partner Identifier',
            style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          Row(
            children: List.generate(_partnerColors.length, (i) {
              final selected = _partnerIndex == i;
              return Padding(
                padding: EdgeInsets.only(right: i < _partnerColors.length - 1 ? 4.0 : 0),
                child: GestureDetector(
                  onTap: () => setState(() => _partnerIndex = i),
                  child: Container(
                    decoration: selected
                        ? BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: NeuColors.primary.withValues(alpha: 0.5), width: 2),
                          )
                        : null,
                    padding: selected ? const EdgeInsets.all(4) : null,
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: _partnerColors[i],
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  Future<void> _setPushReminders(bool on) async {
    final notifier = ref.read(pushRemindersProvider.notifier);
    try {
      await (on ? notifier.enable() : notifier.disable());
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not change notifications. Try again.')),
      );
    }
  }

  Widget _buildNotificationsSection() {
    final push = ref.watch(pushRemindersProvider);
    return NeuCard(
      borderRadius: 24,
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Notifications',
            style: AppTextStyles.headlineSm.copyWith(color: NeuColors.onSurface),
          ),
          const SizedBox(height: 20),
          if (push != PushStatus.hidden) ...[
            _buildToggleItem(
              'Notifications on this device',
              switch (push) {
                PushStatus.unsupported =>
                  "This browser can't show them. On iPhone, add Twofold to your Home Screen first.",
                PushStatus.blocked => 'Blocked. Allow them in your browser settings.',
                _ => 'Reminders for goals, events, prayer and reading',
              },
              push == PushStatus.on,
              push == PushStatus.off || push == PushStatus.on ? _setPushReminders : null,
            ),
            Container(height: 1, color: NeuColors.surfaceVariant.withValues(alpha: 0.5)),
          ],
          _buildToggleItem('Goal Updates', 'When progress is made', _goalUpdates, (v) => setState(() => _goalUpdates = v)),
          Container(height: 1, color: NeuColors.surfaceVariant.withValues(alpha: 0.5)),
          _buildToggleItem('Journal Entries', 'New shared reflections', _journalEntries, (v) => setState(() => _journalEntries = v)),
          Container(height: 1, color: NeuColors.surfaceVariant.withValues(alpha: 0.5)),
          _buildToggleItem('Daily Prompts', 'Morning connection questions', _dailyPrompts, (v) => setState(() => _dailyPrompts = v)),
        ],
      ),
    );
  }

  Widget _buildToggleItem(String title, String subtitle, bool value, ValueChanged<bool>? onChanged) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTextStyles.bodyLg.copyWith(color: NeuColors.onSurface)),
                const SizedBox(height: 2),
                Text(subtitle, style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant)),
              ],
            ),
          ),
          if (onChanged != null) NeuToggle(value: value, onChanged: onChanged),
        ],
      ),
    );
  }

  Widget _buildPinSection() {
    final partnerName = ref.watch(currentPartnerProvider)?.name;
    return NeuCard(
      borderRadius: 24,
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Shared PIN',
                style: AppTextStyles.headlineSm.copyWith(color: NeuColors.onSurface),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.lock, color: NeuColors.primary, size: 20),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'A unified PIN ensures ${partnerName == null ? 'both of you' : 'you and $partnerName'} have access to sensitive shared settings.',
            style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          NeuWell(
            borderRadius: 12,
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                ...List.generate(4, (i) => Padding(
                  padding: EdgeInsets.only(right: i < 3 ? 8.0 : 0),
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: const BoxDecoration(
                      color: NeuColors.onSurface,
                      shape: BoxShape.circle,
                    ),
                  ),
                )),
                const Spacer(),
                GestureDetector(
                  onTap: () {},
                  child: Text(
                    'CHANGE',
                    style: AppTextStyles.labelCaps.copyWith(color: NeuColors.primary),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: NeuColors.surfaceVariant.withValues(alpha: 0.3),
              border: Border.all(color: NeuColors.tertiaryContainer.withValues(alpha: 0.3)),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                const Icon(Icons.pending, size: 14, color: NeuColors.tertiaryContainer),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Waiting for ${partnerName ?? 'partner'} approval on PIN change...',
                    style: AppTextStyles.bodyMd.copyWith(
                      color: NeuColors.tertiary,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDangerZone() {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: NeuColors.error.withValues(alpha: 0.2)),
      ),
      child: NeuCard(
        borderRadius: 24,
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Danger Zone',
              style: AppTextStyles.headlineSm.copyWith(color: NeuColors.error),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: NeuPillButton(
                onTap: () async {
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      backgroundColor: NeuColors.surfaceContainer,
                      title: const Text('Leave couple?'),
                      content: const Text('You will be removed from this couple. You can rejoin later with a pairing code.'),
                      actions: [
                        TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
                        FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Leave')),
                      ],
                    ),
                  );
                  if (confirmed == true && mounted) {
                    await ref.read(coupleRepositoryProvider).leaveCouple();
                    ref.invalidate(coupleWithUserProvider);
                  }
                },
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Center(
                  child: Text(
                    'Disconnect Account',
                    style: AppTextStyles.bodyLg.copyWith(color: NeuColors.error),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
