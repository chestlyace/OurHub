import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/couple_provider.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/avatar.dart';
import '../../../shared/widgets/pressable.dart';
import '../../../shared/widgets/save_button.dart';
import '../../auth/data/couple_repository.dart';
import '../../auth/domain/models.dart';
import '../../auth/presentation/widgets/fields.dart';

const _colors = {
  '#adc6ff': 'Blue',
  '#ff8a80': 'Red',
  '#b9f6ca': 'Green',
  '#ffe57f': 'Yellow',
  '#ea80fc': 'Purple',
  '#80d8ff': 'Light blue',
};

/// What a screen reader calls [hex]. Null when none was chosen.
String? colorName(String? hex) => hex == null
    ? null
    : _colors[hex.toLowerCase()] ?? 'Another color';

class EditProfileSheet extends ConsumerStatefulWidget {
  const EditProfileSheet(this.data, {super.key});

  final CoupleWithUser data;

  static Future<void> show(BuildContext context, CoupleWithUser data) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: NeuColors.surfaceContainerLow,
        builder: (_) => EditProfileSheet(data),
      );

  @override
  ConsumerState<EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends ConsumerState<EditProfileSheet> {
  late final _name = TextEditingController(text: widget.data.user.name);
  late String? _color = widget.data.user.favoriteColor?.toLowerCase();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await ref
        .read(coupleRepositoryProvider)
        .updateProfile(name: _name.text.trim(), favoriteColor: _color);
    if (mounted) ref.invalidate(coupleWithUserProvider);
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          24, 24, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Your profile',
              style:
                  AppTextStyles.headlineMd.copyWith(color: NeuColors.onSurface),
            ),
          ),
          const SizedBox(height: 20),
          NameField(controller: _name),
          const SizedBox(height: 20),
          Text(
            'Your color',
            style: AppTextStyles.bodyMd
                .copyWith(color: NeuColors.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (final hex in _colors.keys) _swatch(hex)],
          ),
          const SizedBox(height: 24),
          ValueListenableBuilder(
            valueListenable: _name,
            builder: (_, name, _) => SaveButton(
              label: 'Save',
              onSave: name.text.trim().isEmpty ? null : _save,
            ),
          ),
        ],
      ),
    );
  }

  Widget _swatch(String hex) {
    final partner = widget.data.partner;
    final theirs = partner?.favoriteColor?.toLowerCase() == hex;
    final chosen = _color == hex;
    return Pressable(
      onTap: () => setState(() => _color = hex),
      selected: chosen,
      label: theirs ? "${_colors[hex]}, ${partner!.name}'s color" : _colors[hex],
      radius: 24,
      child: Container(
        width: 48,
        height: 48,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: chosen ? NeuColors.onSurface : Colors.transparent,
            width: 2,
          ),
        ),
        child: theirs
            ? Avatar(name: partner!.name, color: hex)
            : CircleAvatar(
                backgroundColor: favoriteColor(hex),
                child: chosen
                    ? const Icon(Icons.check, color: NeuColors.background)
                    : null,
              ),
      ),
    );
  }
}
