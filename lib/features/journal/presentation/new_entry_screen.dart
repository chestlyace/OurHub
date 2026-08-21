import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cloudinary_public/cloudinary_public.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_button.dart';
import 'package:ourhub/shared/widgets/neu_card.dart';
import 'package:ourhub/shared/widgets/neu_well.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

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
  final _audioRecorder = AudioRecorder();
  String? _selectedMood;
  final List<File> _selectedImages = [];
  String? _recordedAudioPath;
  bool _isRecording = false;
  bool _isPosting = false;
  Timer? _recordingTimer;
  Duration _recordingDuration = Duration.zero;
  final List<double> _amplitudes = [];
  StreamSubscription<Amplitude>? _amplitudeSub;
  bool _isLongPressing = false;

  @override
  void dispose() {
    _recordingTimer?.cancel();
    _amplitudeSub?.cancel();
    _audioRecorder.dispose();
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

  Future<void> _startRecording() async {
    if (!await _audioRecorder.hasPermission()) return;

    final dir = await getTemporaryDirectory();
    final path = '${dir.path}/voice_note_${DateTime.now().millisecondsSinceEpoch}.m4a';

    await _audioRecorder.start(
      RecordConfig(
        encoder: AudioEncoder.aacLc,
        bitRate: 128000,
        sampleRate: 44100,
      ),
      path: path,
    );

    _recordingDuration = Duration.zero;
    _amplitudes.clear();
    _recordingTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) {
        setState(() => _recordingDuration += const Duration(seconds: 1));
      }
    });

    _amplitudeSub?.cancel();
    _amplitudeSub = _audioRecorder.onAmplitudeChanged(
      const Duration(milliseconds: 50),
    ).listen((amp) {
      if (mounted) {
        final normalized = amp.current < 0
            ? 0.0
            : (amp.current / 100.0).clamp(0.0, 1.0);
        setState(() {
          _amplitudes.add(normalized);
          if (_amplitudes.length > 100) _amplitudes.removeAt(0);
        });
      }
    });

    setState(() {
      _isRecording = true;
      _recordedAudioPath = null;
    });
  }

  Future<void> _stopRecording() async {
    _recordingTimer?.cancel();
    _amplitudeSub?.cancel();
    final path = await _audioRecorder.stop();
    if (path != null && mounted) {
      setState(() {
        _isRecording = false;
        _recordedAudioPath = path;
      });
    } else if (mounted) {
      setState(() {
        _isRecording = false;
      });
    }
  }

  void _cancelRecording() {
    _recordingTimer?.cancel();
    _amplitudeSub?.cancel();
    _audioRecorder.stop();
    setState(() {
      _isRecording = false;
      _recordedAudioPath = null;
      _recordingDuration = Duration.zero;
      _amplitudes.clear();
    });
  }

  void _removeRecording() {
    setState(() {
      _recordedAudioPath = null;
      _recordingDuration = Duration.zero;
      _amplitudes.clear();
    });
  }

  Future<String?> _uploadAudio() async {
    if (_recordedAudioPath == null) return null;
    final repo = ref.read(journalRepositoryProvider);
    return repo.uploadAudio(_recordedAudioPath!);
  }

  Future<List<String>> _uploadImages() async {
    if (_selectedImages.isEmpty) return [];

    final repo = ref.read(journalRepositoryProvider);
    final signData = await repo.getMediaSign();

    final cloudName = signData['cloud_name'] as String;
    final uploadPreset = signData['upload_preset'] as String;

    if (cloudName.isEmpty || uploadPreset.isEmpty) {
      throw Exception('Cloudinary not configured on server');
    }

    final cloudinary = CloudinaryPublic(cloudName, uploadPreset);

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
    if (text.isEmpty && _selectedImages.isEmpty && _recordedAudioPath == null) {
      return;
    }

    setState(() => _isPosting = true);

    try {
      List<String>? imageUrls;
      if (_selectedImages.isNotEmpty) {
        try {
          imageUrls = await _uploadImages();
        } catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Image upload failed: $e')),
            );
          }
          return;
        }
      }

      String? voiceUrl;
      if (_recordedAudioPath != null) {
        try {
          voiceUrl = await _uploadAudio();
        } catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Voice note upload failed: $e')),
            );
          }
          return;
        }
      }

      final repo = ref.read(journalRepositoryProvider);
      final entry = await repo.createEntry(
        text: text,
        mood: _selectedMood,
        imageUrls: imageUrls,
        voiceUrl: voiceUrl,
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
    if (_isRecording) return _buildRecordingBar();
    if (_recordedAudioPath != null) return _buildRecordedBar();
    return _buildNormalBar();
  }

  Widget _buildRecordingBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          GestureDetector(
            onTap: _cancelRecording,
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: NeuColors.error.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.close, size: 20, color: NeuColors.error),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: NeuWell(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: NeuColors.error,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _formatRecordingDuration(_recordingDuration),
                    style: AppTextStyles.bodyMd.copyWith(
                      color: NeuColors.onSurface,
                      fontFeatures: const [ui.FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SizedBox(
                      height: 24,
                      child: CustomPaint(
                        painter: _RecordingWaveformPainter(
                          amplitudes: _amplitudes,
                          color: NeuColors.primary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecordedBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          GestureDetector(
            onTap: _removeRecording,
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: NeuColors.error.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.close, size: 20, color: NeuColors.error),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: NeuWell(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  Icon(Icons.mic_rounded, size: 16, color: NeuColors.primary),
                  const SizedBox(width: 6),
                  Text(
                    'Voice note · ${_formatRecordingDuration(_recordingDuration)}',
                    style: AppTextStyles.labelCaps.copyWith(
                      color: NeuColors.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          GestureDetector(
            onTap: _isPosting ? null : _postEntry,
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: _isPosting
                    ? NeuColors.primary.withValues(alpha: 0.4)
                    : NeuColors.primary,
                shape: BoxShape.circle,
              ),
              child: Center(
                child: _isPosting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: NeuColors.onPrimary,
                        ),
                      )
                    : const Icon(
                        Icons.send,
                        size: 18,
                        color: NeuColors.onPrimary,
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNormalBar() {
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
          const SizedBox(width: 8),
          Listener(
            onPointerDown: (event) async {
              _isLongPressing = true;
              await _startRecording();
            },
            onPointerUp: (event) {
              if (_isLongPressing) {
                _isLongPressing = false;
                _stopRecording();
              }
            },
            onPointerCancel: (event) {
              if (_isLongPressing) {
                _isLongPressing = false;
                _stopRecording();
              }
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: NeuColors.surfaceContainerHigh,
                shape: BoxShape.circle,
                border: Border.all(
                  color: NeuColors.outlineVariant.withValues(alpha: 0.3),
                ),
              ),
              child: const Center(
                child: Icon(
                  Icons.mic,
                  color: NeuColors.onSurfaceVariant,
                  size: 20,
                ),
              ),
            ),
          ),
          const Spacer(),
          if (_textController.text.isNotEmpty || _selectedImages.isNotEmpty || _recordedAudioPath != null)
            GestureDetector(
              onTap: _isPosting ? null : _postEntry,
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: _isPosting
                      ? NeuColors.primary.withValues(alpha: 0.4)
                      : NeuColors.primary,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: _isPosting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: NeuColors.onPrimary,
                          ),
                        )
                      : const Icon(
                          Icons.send,
                          size: 20,
                          color: NeuColors.onPrimary,
                        ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _formatRecordingDuration(Duration d) {
    final min = d.inMinutes;
    final sec = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$min:$sec';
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
        ],
      ),
    );
  }
}

class _RecordingWaveformPainter extends CustomPainter {
  _RecordingWaveformPainter({
    required this.amplitudes,
    required this.color,
  });

  final List<double> amplitudes;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (amplitudes.isEmpty) {
      _drawIdle(canvas, size);
      return;
    }

    final barCount = 40;
    final barWidth = size.width / barCount;
    final spacing = barWidth * 0.3;
    final effectiveWidth = barWidth - spacing;
    final centerY = size.height / 2;

    final displayAmps = amplitudes.length <= barCount
        ? List<double>.from(amplitudes)
        : amplitudes.sublist(amplitudes.length - barCount);

    for (int i = 0; i < barCount; i++) {
      double amp;
      if (i < displayAmps.length) {
        amp = displayAmps[i].clamp(0.08, 1.0);
      } else {
        amp = 0.08;
      }

      final h = amp * size.height;
      final x = i * barWidth;

      final paint = Paint()
        ..color = color.withValues(alpha: 0.5 + amp * 0.5)
        ..strokeWidth = effectiveWidth
        ..strokeCap = StrokeCap.round;

      canvas.drawLine(
        Offset(x + effectiveWidth / 2, centerY - h / 2),
        Offset(x + effectiveWidth / 2, centerY + h / 2),
        paint,
      );
    }
  }

  void _drawIdle(Canvas canvas, Size size) {
    final barCount = 40;
    final barWidth = size.width / barCount;
    final spacing = barWidth * 0.3;
    final effectiveWidth = barWidth - spacing;
    final centerY = size.height / 2;

    for (int i = 0; i < barCount; i++) {
      final h = 0.08 * size.height;
      final x = i * barWidth;
      final paint = Paint()
        ..color = color.withValues(alpha: 0.3)
        ..strokeWidth = effectiveWidth
        ..strokeCap = StrokeCap.round;

      canvas.drawLine(
        Offset(x + effectiveWidth / 2, centerY - h / 2),
        Offset(x + effectiveWidth / 2, centerY + h / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RecordingWaveformPainter oldDelegate) => true;
}
