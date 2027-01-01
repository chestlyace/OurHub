import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:cloudinary_public/cloudinary_public.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:ourhub/core/network/error_message.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_button.dart';
import 'package:ourhub/shared/widgets/neu_card.dart';
import 'package:ourhub/shared/widgets/neu_well.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../data/journal_providers.dart';
import '../data/journal_repository.dart';
import '../domain/voice_recording.dart';

const _moodOptions = [
  ('happy', 'Happy', Icons.sentiment_very_satisfied),
  ('calm', 'Calm', Icons.sentiment_satisfied),
  ('grateful', 'Grateful', Icons.favorite),
  ('excited', 'Excited', Icons.celebration),
  ('reflective', 'Reflective', Icons.psychology),
];

const _lockThreshold = -80.0;

class NewEntryScreen extends ConsumerStatefulWidget {
  const NewEntryScreen({super.key});

  @override
  ConsumerState<NewEntryScreen> createState() => _NewEntryScreenState();
}

class _NewEntryScreenState extends ConsumerState<NewEntryScreen>
    with TickerProviderStateMixin {
  final _textController = TextEditingController();
  final _imagePicker = ImagePicker();
  AudioRecorder? _audioRecorder;
  String? _selectedMood;
  final List<XFile> _selectedImages = [];
  String? _recordedAudioPath;
  bool _isPosting = false;

  // Recording state
  bool _isRecording = false;
  bool _isLocked = false;
  bool _isHolding = false;
  Timer? _recordingTimer;
  Duration _recordingDuration = Duration.zero;
  final List<double> _amplitudes = [];
  StreamSubscription<Amplitude>? _amplitudeSub;

  // Pointer tracking for swipe-to-lock
  double _pointerStartY = 0;
  double _pointerCurrentY = 0;

  // Animations
  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnimation;
  late final AnimationController _lockIconController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.15).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    _lockIconController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _lockIconController.dispose();
    _recordingTimer?.cancel();
    _amplitudeSub?.cancel();
    _audioRecorder?.dispose();
    _textController.dispose();
    super.dispose();
  }

  // ── Recording logic ──────────────────────────────────────────

  Future<void> _startRecording() async {
    _audioRecorder?.dispose();
    _audioRecorder = AudioRecorder();

    try {
      if (!await _audioRecorder!.hasPermission()) {
        _showRecordingError('Allow microphone access to record a voice note.');
        return;
      }

      // Browsers record to memory and ignore the path.
      final path = kIsWeb
          ? ''
          : '${(await getTemporaryDirectory()).path}/voice_note_${DateTime.now().millisecondsSinceEpoch}.m4a';

      await _audioRecorder!.start(
        RecordConfig(
          encoder: await pickVoiceEncoder(_audioRecorder!.isEncoderSupported),
          bitRate: 128000,
          sampleRate: 44100,
        ),
        path: path,
      );
      // In browsers a failed start is swallowed instead of thrown.
      if (kIsWeb && !await _audioRecorder!.isRecording()) {
        _showRecordingError('Could not start recording.');
        return;
      }
    } catch (_) {
      _showRecordingError('Could not start recording.');
      return;
    }

    _recordingDuration = Duration.zero;
    _amplitudes.clear();
    _recordingTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) {
        setState(() => _recordingDuration += const Duration(seconds: 1));
      }
    });

    _amplitudeSub?.cancel();
    _amplitudeSub = _audioRecorder!
        .onAmplitudeChanged(const Duration(milliseconds: 50))
        .listen((amp) {
      if (mounted) {
        // amp.current is in dB: -160 (silence) to 0 (max). Map to 0.0–1.0.
        final db = amp.current;
        final normalized =
            db <= -160 ? 0.0 : ((db + 160) / 160).clamp(0.0, 1.0);
        setState(() {
          _amplitudes.add(normalized);
          if (_amplitudes.length > 100) _amplitudes.removeAt(0);
        });
      }
    });

    if (mounted) {
      setState(() {
        _isRecording = true;
        _recordedAudioPath = null;
      });
      _pulseController.repeat();
    }
  }

  void _showRecordingError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _stopRecording({bool discard = false}) async {
    _recordingTimer?.cancel();
    _amplitudeSub?.cancel();
    _pulseController.stop();
    _pulseController.reset();

    final path = await _audioRecorder?.stop();
    await _audioRecorder?.dispose();
    _audioRecorder = null;

    if (mounted) {
      setState(() {
        _isRecording = false;
        _isLocked = false;
        _isHolding = false;
        if (discard || path == null) {
          _recordedAudioPath = null;
          _recordingDuration = Duration.zero;
          _amplitudes.clear();
        } else {
          _recordedAudioPath = path;
        }
      });
    }
  }

  void _lockRecording() {
    setState(() {
      _isLocked = true;
      _isHolding = false;
    });
    _lockIconController.forward();
  }

  // ── Image helpers ────────────────────────────────────────────

  Future<void> _pickImages() async {
    final images = await _imagePicker.pickMultiImage(imageQuality: 80);
    if (images.isNotEmpty) {
      setState(() {
        _selectedImages.addAll(images);
      });
    }
  }

  void _removeImage(int index) {
    setState(() {
      _selectedImages.removeAt(index);
    });
  }

  // ── Upload & post ────────────────────────────────────────────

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
              SnackBar(content: Text('Could not upload the photos. ${errorMessage(e)}')),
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
              SnackBar(content: Text('Could not upload the voice note. ${errorMessage(e)}')),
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
          SnackBar(content: Text(errorMessage(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _isPosting = false);
    }
  }

  // ── Formatting ───────────────────────────────────────────────

  String _formatDuration(Duration d) {
    final min = d.inMinutes;
    final sec = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$min:$sec';
  }

  // ── Build ────────────────────────────────────────────────────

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
            if (_isRecording && !_isLocked)
              _buildHoldingBar()
            else if (_isLocked)
              _buildLockedBar()
            else if (_recordedAudioPath != null)
              _buildRecordedBar()
            else
              _buildNormalBar(),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  // ── Mood selector ────────────────────────────────────────────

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

  // ── Image preview ────────────────────────────────────────────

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
                  child: Image(
                    image: kIsWeb
                        ? NetworkImage(_selectedImages[index].path)
                        : FileImage(File(_selectedImages[index].path))
                            as ImageProvider,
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

  // ── Bottom bars ──────────────────────────────────────────────

  /// Normal state: image button + mic button + optional send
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
          _buildMicButton(),
          const Spacer(),
          if (_textController.text.isNotEmpty ||
              _selectedImages.isNotEmpty ||
              _recordedAudioPath != null)
            _buildSendButton(),
        ],
      ),
    );
  }

  /// Holding (press-and-hold) state: cancel X + floating timer/waveform + lock hint
  Widget _buildHoldingBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Slide-up hint
          AnimatedBuilder(
            animation: _lockIconController,
            builder: (context, child) {
              return Opacity(
                opacity: 1.0 - _lockIconController.value,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.keyboard_arrow_up,
                      size: 16,
                      color: NeuColors.onSurfaceVariant.withValues(alpha: 0.5),
                    ),
                    Text(
                      'Slide up to lock',
                      style: AppTextStyles.labelCaps.copyWith(
                        color: NeuColors.onSurfaceVariant
                            .withValues(alpha: 0.5),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 8),
          // Main row: cancel + waveform card + pulsed mic
          Listener(
            onPointerDown: (event) {
              _pointerStartY = event.position.dy;
              _pointerCurrentY = event.position.dy;
            },
            onPointerMove: (event) {
              _pointerCurrentY = event.position.dy;
              final delta = _pointerCurrentY - _pointerStartY;
              if (delta < _lockThreshold && !_isLocked) {
                _lockRecording();
              }
            },
            child: Row(
              children: [
                GestureDetector(
                  onTap: () => _stopRecording(discard: true),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: NeuColors.error.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.close,
                        size: 22, color: NeuColors.error),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: NeuWell(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    child: Row(
                      children: [
                        // Live red dot
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: NeuColors.error,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 10),
                        // Timer
                        Text(
                          _formatDuration(_recordingDuration),
                          style: AppTextStyles.bodyMd.copyWith(
                            color: NeuColors.onSurface,
                            fontFeatures: const [
                              ui.FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        // Live waveform
                        Expanded(
                          child: SizedBox(
                            height: 28,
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
                const SizedBox(width: 10),
                // Pulsed mic (holding indicator)
                ScaleTransition(
                  scale: _pulseAnimation,
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: const BoxDecoration(
                      color: NeuColors.error,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.mic,
                        size: 22, color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Locked state: trash + waveform + timer + send
  Widget _buildLockedBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => _stopRecording(discard: true),
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: NeuColors.error.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child:
                  const Icon(Icons.delete_outline, size: 22, color: NeuColors.error),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: NeuWell(
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
                  const SizedBox(width: 10),
                  Text(
                    _formatDuration(_recordingDuration),
                    style: AppTextStyles.bodyMd.copyWith(
                      color: NeuColors.onSurface,
                      fontFeatures: const [
                        ui.FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SizedBox(
                      height: 28,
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
          const SizedBox(width: 10),
          GestureDetector(
            onTap: _stopRecording,
            child: Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(
                color: NeuColors.primary,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.send, size: 20, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  /// Recorded state: discard + animated waveform + duration + send
  Widget _buildRecordedBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          GestureDetector(
            onTap: () {
              setState(() {
                _recordedAudioPath = null;
                _recordingDuration = Duration.zero;
                _amplitudes.clear();
              });
            },
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: NeuColors.error.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child:
                  const Icon(Icons.close, size: 22, color: NeuColors.error),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: NeuWell(
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  // Static red dot
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: NeuColors.error,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  // Duration
                  Text(
                    _formatDuration(_recordingDuration),
                    style: AppTextStyles.bodyMd.copyWith(
                      color: NeuColors.onSurface,
                      fontFeatures: const [
                        ui.FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  // Frozen waveform (post-recording snapshot)
                  Expanded(
                    child: SizedBox(
                      height: 28,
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
          const SizedBox(width: 10),
          _buildSendButton(),
        ],
      ),
    );
  }

  /// Reusable mic button (normal state)
  Widget _buildMicButton() {
    return Listener(
      onPointerDown: (event) async {
        _pointerStartY = event.position.dy;
        _pointerCurrentY = event.position.dy;
        _isHolding = true;
        await _startRecording();
        // Released while the permission prompt was open: keep recording
        // hands-free, since no release event is coming to stop it.
        if (mounted && _isRecording && !_isHolding) _lockRecording();
      },
      onPointerMove: (event) {
        _pointerCurrentY = event.position.dy;
        if (_isRecording && !_isLocked) {
          final delta = _pointerCurrentY - _pointerStartY;
          if (delta < _lockThreshold) {
            _lockRecording();
          }
        }
      },
      onPointerUp: (event) {
        if (_isHolding && _isRecording && !_isLocked) {
          _stopRecording();
        }
        _isHolding = false;
      },
      onPointerCancel: (event) {
        if (_isHolding && _isRecording && !_isLocked) {
          _stopRecording();
        }
        _isHolding = false;
      },
      child: Container(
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
    );
  }

  /// Reusable send button
  Widget _buildSendButton() {
    return GestureDetector(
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
    );
  }

  // ── Top bar ──────────────────────────────────────────────────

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

// ── Waveform painter ─────────────────────────────────────────

class _RecordingWaveformPainter extends CustomPainter {
  _RecordingWaveformPainter({
    required this.amplitudes,
    required this.color,
  });

  final List<double> amplitudes;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final barCount = 40;
    final barWidth = size.width / barCount;
    final spacing = barWidth * 0.3;
    final effectiveWidth = barWidth - spacing;
    final centerY = size.height / 2;

    if (amplitudes.isEmpty) {
      _drawBars(canvas, size, barCount, barWidth, effectiveWidth, centerY,
          List.filled(barCount, 0.08));
      return;
    }

    final displayAmps = amplitudes.length <= barCount
        ? List<double>.from(amplitudes)
        : amplitudes.sublist(amplitudes.length - barCount);

    final heights = <double>[];
    for (int i = 0; i < barCount; i++) {
      if (i < displayAmps.length) {
        heights.add(displayAmps[i].clamp(0.08, 1.0));
      } else {
        heights.add(0.08);
      }
    }
    _drawBars(canvas, size, barCount, barWidth, effectiveWidth, centerY,
        heights);
  }

  void _drawBars(Canvas canvas, Size size, int barCount, double barWidth,
      double effectiveWidth, double centerY, List<double> heights) {
    for (int i = 0; i < barCount; i++) {
      final amp = heights[i];
      final h = max(amp, 0.08) * size.height;
      final x = i * barWidth;

      final paint = Paint()
        ..color = color.withValues(alpha: 0.4 + amp * 0.6)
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
