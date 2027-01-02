import 'dart:typed_data';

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
import '../../journal/data/chat_providers.dart';
import '../../journal/data/chat_store.dart';
import '../../journal/data/media_store.dart';
import '../../journal/data/photo_picker.dart';
import '../../profile/presentation/crop_photo_screen.dart';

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
  late final _about = TextEditingController(text: widget.data.user.about);
  late String? _color = widget.data.user.favoriteColor?.toLowerCase();

  late String? _photo = widget.data.user.photo;
  Uint8List? _newPhoto;

  /// The new photo, once it is uploaded. Saving again doesn't repeat that.
  String? _uploaded;
  bool _photoChanged = false;

  /// A photo is being chosen, or everything is being saved.
  bool _busy = false;
  bool _photoFailed = false;

  @override
  void dispose() {
    _name.dispose();
    _about.dispose();
    super.dispose();
  }

  Future<void> _pick({required bool camera}) async {
    setState(() {
      _busy = true;
      _photoFailed = false;
    });
    try {
      final picked = await ref.read(photoPickerProvider).one(camera: camera);
      if (picked == null || !mounted) return;
      final cropped = await CropPhotoScreen.show(
          context, Uint8List.fromList(picked.bytes));
      if (cropped == null || !mounted) return;
      setState(() {
        _newPhoto = cropped;
        _photoChanged = true;
        _uploaded = null;
      });
    } catch (e) {
      debugPrint('Could not open a photo: $e');
      if (mounted) setState(() => _photoFailed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String> _upload(Uint8List photo) async {
    final store = ref.read(chatStoreProvider);
    final uploaded = await ref
        .read(chatApiProvider)
        .upload(photo, name: 'profile.png', isImage: true);
    await store.saveFile(
        ChatStore.fileKey(uploaded, MediaVariant.original.name), photo);
    return uploaded;
  }

  Future<void> _save() async {
    final repository = ref.read(coupleRepositoryProvider);
    final about = _about.text.trim();
    setState(() => _busy = true);
    try {
      if (_newPhoto case final photo?) {
        _photo = _uploaded ??= await _upload(photo);
      }
      await repository.updateProfile(
        name: _name.text.trim(),
        favoriteColor: _color,
        about: about == (widget.data.user.about ?? '') ? null : about,
        photo: _photoChanged ? (ref: _photo) : null,
      );
      if (mounted) ref.invalidate(coupleWithUserProvider);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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
          _buildPhoto(),
          const SizedBox(height: 20),
          NameField(controller: _name),
          const SizedBox(height: 12),
          TextField(
            controller: _about,
            maxLength: 150,
            minLines: 1,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            decoration:
                fieldDecoration('About you', help: 'Up to 150 characters'),
          ),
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
              onSave: name.text.trim().isEmpty || _busy ? null : _save,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPhoto() {
    final user = widget.data.user;
    final has = _newPhoto != null || _photo != null;
    return Column(
      children: [
        if (_newPhoto case final photo?)
          ClipOval(
            child: Image.memory(photo,
                width: 96, height: 96, semanticLabel: 'Your new photo'),
          )
        else
          Avatar(name: user.name, color: _color, photo: _photo, radius: 48),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            TextButton(
              onPressed: _busy ? null : () => _pick(camera: false),
              child: const Text('Choose photo'),
            ),
            TextButton(
              onPressed: _busy ? null : () => _pick(camera: true),
              child: const Text('Take photo'),
            ),
            if (has)
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                          _newPhoto = null;
                          _photo = null;
                          _photoChanged = true;
                        }),
                style:
                    TextButton.styleFrom(foregroundColor: NeuColors.error),
                child: const Text('Remove photo'),
              ),
          ],
        ),
        if (_photoFailed)
          Semantics(
            liveRegion: true,
            child: Text('Could not open that photo.',
                style: AppTextStyles.bodyMd.copyWith(color: NeuColors.error)),
          ),
      ],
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
                    ? Icon(Icons.check, color: inkOn(favoriteColor(hex)))
                    : null,
              ),
      ),
    );
  }
}
