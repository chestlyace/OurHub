import 'dart:io';

import 'package:cloudinary_public/cloudinary_public.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_button.dart';
import 'package:ourhub/shared/widgets/neu_card.dart';
import 'package:ourhub/shared/widgets/neu_well.dart';

import '../data/journal_providers.dart';
import '../data/journal_repository.dart';

const _moodOptions = [
  ('happy', 'Happy', Icons.sentiment_very_satisfied),
  ('calm', 'Calm', Icons.sentiment_satisfied),
  ('grateful', 'Grateful', Icons.favorite),
  ('excited', 'Excited', Icons.celebration),
  ('reflective', 'Reflective', Icons.psychology),
];

class NewEntryScreen extends ConsumerStatefulWidget {
  const NewEntryScreen({super.key});

  @override
  ConsumerState<NewEntryScreen> createState() => _NewEntryScreenState();
}

class _NewEntryScreenState extends ConsumerState<NewEntryScreen> {
  final _textController = TextEditingController();
  final _imagePicker = ImagePicker();
  String? _selectedMood;
  final List<File> _selectedImages = [];
  bool _isPosting = false;

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Future<void> _pickImages() async {
    final images = await _imagePicker.pickMultiImage(imageQuality: 80);
    if (images.isNotEmpty) {
      setState(() {
        _selectedImages.addAll(images.map((x) => File(x.path)));
      });
    }
  }

  void _removeImage(int index) {
    setState(() {
      _selectedImages.removeAt(index);
    });
  }

  Future<List<String>> _uploadImages() async {
    if (_selectedImages.isEmpty) return [];

    final repo = ref.read(journalRepositoryProvider);
    final signData = await repo.getMediaSign();

    final cloudinary = CloudinaryPublic(
      signData['cloud_name'] as String,
      signData['upload_preset'] as String,
    );

    final urls = <String>[];
    for (final image in _selectedImages) {
      final response = await cloudinary.uploadFile(
        CloudinaryFile.fromFile(
          image.path,
          resourceType: CloudinaryResourceType.Image,
        ),
      );
      urls.add(response.secureUrl);
    }
    return urls;
  }

  Future<void> _postEntry() async {
    final text = _textController.text.trim();
    if (text.isEmpty) return;

    setState(() => _isPosting = true);

    try {
      final imageUrls = await _uploadImages();

      final repo = ref.read(journalRepositoryProvider);
      final entry = await repo.createEntry(
        text: text,
        mood: _selectedMood,
        imageUrls: imageUrls.isNotEmpty ? imageUrls : null,
      );

      ref.read(journalFeedProvider.notifier).prependEntry(entry);

      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to post: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isPosting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: NeuColors.background,
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Today',
                    style: AppTextStyles.bodyMd.copyWith(
                      color: NeuColors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'New Entry',
                    style: AppTextStyles.headlineLgMobile.copyWith(
                      color: NeuColors.onSurface,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: NeuWell(
                  borderRadius: 24,
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildMoodSelector(),
                      const SizedBox(height: 12),
                      Expanded(
                        child: TextField(
                          controller: _textController,
                          maxLines: null,
                          expands: true,
                          textAlignVertical: TextAlignVertical.top,
                          style: AppTextStyles.bodyLg.copyWith(
                            color: NeuColors.onSurface,
                          ),
                          decoration: InputDecoration(
                            hintText: "What's on your mind?",
                            hintStyle: AppTextStyles.bodyLg.copyWith(
                              color: NeuColors.onSurfaceVariant
                                  .withValues(alpha: 0.5),
                            ),
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                      if (_selectedImages.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _buildImagePreview(),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            _buildBottomBar(),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildMoodSelector() {
    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _moodOptions.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final (value, label, icon) = _moodOptions[index];
          final selected = _selectedMood == value;
          return GestureDetector(
            onTap: () {
              setState(() {
                _selectedMood = selected ? null : value;
              });
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: selected
                    ? NeuColors.primaryContainer
                    : NeuColors.surfaceContainer.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(9999),
                border: Border.all(
                  color: selected
                      ? NeuColors.primary
                      : NeuColors.outlineVariant.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    size: 14,
                    color: selected
                        ? NeuColors.onPrimaryContainer
                        : NeuColors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    label,
                    style: AppTextStyles.labelCaps.copyWith(
                      color: selected
                          ? NeuColors.onPrimaryContainer
                          : NeuColors.onSurfaceVariant,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildImagePreview() {
    return SizedBox(
      height: 80,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _selectedImages.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          return Stack(
            children: [
              NeuCard(
                borderRadius: 12,
                padding: EdgeInsets.zero,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.file(
                    _selectedImages[index],
                    width: 80,
                    height: 80,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              Positioned(
                top: 2,
                right: 2,
                child: GestureDetector(
                  onTap: () => _removeImage(index),
                  child: Container(
                    decoration: const BoxDecoration(
                      color: Colors.black54,
                      shape: BoxShape.circle,
                    ),
                    padding: const EdgeInsets.all(2),
                    child: const Icon(
                      Icons.close,
                      size: 12,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildBottomBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          NeuButton(
            onTap: _pickImages,
            size: 44,
            child: const Center(
              child: Icon(
                Icons.image,
                color: NeuColors.onSurfaceVariant,
                size: 20,
              ),
            ),
          ),
          const Spacer(),
          Text(
            '${_selectedImages.length} image${_selectedImages.length == 1 ? '' : 's'}',
            style: AppTextStyles.bodyMd.copyWith(
              color: NeuColors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: [
          NeuButton(
            onTap: () => Navigator.of(context).pop(),
            size: 40,
            child: const Center(
              child: Icon(Icons.close, color: NeuColors.onSurface),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            'Twofold',
            style: AppTextStyles.headlineSm.copyWith(
              color: NeuColors.primary,
            ),
          ),
          const Spacer(),
          NeuPillButton(
            onTap: _isPosting ? () {} : _postEntry,
            active: !_isPosting,
            padding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 10,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_isPosting)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: NeuColors.onPrimaryContainer,
                    ),
                  )
                else ...[
                  Text(
                    'Post',
                    style: AppTextStyles.bodyMd.copyWith(
                      color: NeuColors.onPrimaryContainer,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.send,
                    size: 16,
                    color: NeuColors.onPrimaryContainer,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
