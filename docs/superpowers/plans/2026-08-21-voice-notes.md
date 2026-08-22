# Voice Notes Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add voice note recording (hold-to-mic) and inline playback with waveform to the Shared Journal.

**Architecture:** Client-side recording via `record` package, upload to Cloudinary as audio (resource type: video), `voice_url` already plumbed end-to-end. Playback via `just_audio` with waveform visualization in a new `VoiceNotePlayer` widget. No server or DB changes.

**Tech Stack:** `record ^5.1.0`, `just_audio ^0.9.42`, Cloudinary unsigned upload, Flutter Riverpod.

**Spec:** `docs/superpowers/specs/2026-08-21-voice-notes-design.md`

## Global Constraints

- Cloudinary unsigned upload preset (no API key on client)
- `voice_url` column already exists in `journal_entries` table
- Server endpoints unchanged — no new routes or models
- WhatsApp-style inline player: play/pause, waveform progress, duration
- One voice note per entry
- Accent color tint on waveform for partner entries

---

### Task 1: Add dependencies

**Files:**
- Modify: `pubspec.yaml`

- [x] **Step 1: Add `record` and `just_audio` to dependencies**

```yaml
  record: ^5.1.0
  just_audio: ^0.9.42
```

Add these after the `cloudinary_public` line in `pubspec.yaml`.

- [x] **Step 2: Run `flutter pub get`**

Run: `flutter pub get`
Expected: Success, no errors.

- [x] **Step 3: Commit**

```bash
git add pubspec.yaml pubspec.lock
git commit -m "deps: add record and just_audio for voice notes"
```

---

### Task 2: Add audio upload method to repository

**Files:**
- Modify: `lib/features/journal/data/journal_repository.dart`

**Interfaces:**
- Consumes: `getMediaSign()` (existing) returns `Map<String, dynamic>` with `cloud_name` and `upload_preset`
- Produces: `uploadAudio(String filePath)` → `Future<String>` returns the Cloudinary `secureUrl`

- [x] **Step 1: Add `uploadAudio` method to `JournalRepository`**

Add this method after `getMediaSign()` in `journal_repository.dart`:

```dart
Future<String> uploadAudio(String filePath) async {
  final signData = await getMediaSign();
  final cloudName = signData['cloud_name'] as String;
  final uploadPreset = signData['upload_preset'] as String;

  if (cloudName.isEmpty || uploadPreset.isEmpty) {
    throw Exception('Cloudinary not configured on server');
  }

  final cloudinary = CloudinaryPublic(cloudName, uploadPreset);
  final response = await cloudinary.uploadFile(
    CloudinaryFile.fromFile(
      filePath,
      resourceType: CloudinaryResourceType.Video,
    ),
  );
  return response.secureUrl;
}
```

- [x] **Step 2: Run flutter analyze**

Run: `flutter analyze`
Expected: Zero new errors.

- [x] **Step 3: Commit**

```bash
git add lib/features/journal/data/journal_repository.dart
git commit -m "feat: add uploadAudio method to JournalRepository"
```

---

### Task 3: Create VoiceNotePlayer widget

**Files:**
- Create: `lib/features/journal/presentation/widgets/voice_note_player.dart`

**Interfaces:**
- Consumes: `voiceUrl` (String) — Cloudinary URL of the audio file, `accentColor` (Color) — tint color for waveform
- Produces: An inline player widget with play/pause, waveform progress, duration

- [x] **Step 1: Create the VoiceNotePlayer widget**

Create `lib/features/journal/presentation/widgets/voice_note_player.dart` with the following:

```dart
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_well.dart';

class VoiceNotePlayer extends StatefulWidget {
  const VoiceNotePlayer({
    super.key,
    required this.voiceUrl,
    this.accentColor = NeuColors.primary,
  });

  final String voiceUrl;
  final Color accentColor;

  @override
  State<VoiceNotePlayer> createState() => _VoiceNotePlayerState();
}

class _VoiceNotePlayerState extends State<VoiceNotePlayer>
    with SingleTickerProviderStateMixin {
  late final AudioPlayer _player;
  bool _isPlaying = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _player = AudioPlayer();
    _initPlayer();
  }

  Future<void> _initPlayer() async {
    try {
      await _player.setUrl(widget.voiceUrl);
      _player.positionStream.listen((pos) {
        if (mounted) setState(() => _position = pos);
      });
      _player.durationStream.listen((dur) {
        if (dur != null && mounted) setState(() => _duration = dur);
      });
      _player.playerStateStream.listen((state) {
        if (mounted) {
          setState(() {
            _isPlaying = state.playing;
            if (state.processingState == ProcessingState.completed) {
              _isPlaying = false;
              _position = Duration.zero;
            }
          });
        }
      });
      if (mounted) setState(() => _isLoading = false);
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _isLoading = false; });
    }
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _togglePlay() async {
    if (_player.playing) {
      await _player.pause();
    } else {
      await _player.play();
    }
  }

  String _formatDuration(Duration d) {
    final min = d.inMinutes;
    final sec = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$min:$sec';
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return NeuWell(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline_rounded, size: 16, color: NeuColors.error),
            const SizedBox(width: 6),
            Text(
              'Failed to load voice note',
              style: AppTextStyles.labelCaps.copyWith(color: NeuColors.error),
            ),
          ],
        ),
      );
    }

    if (_isLoading) {
      return NeuWell(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: widget.accentColor,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              'Loading...',
              style: AppTextStyles.labelCaps.copyWith(
                color: NeuColors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }

    final progress = _duration.inMilliseconds > 0
        ? _position.inMilliseconds / _duration.inMilliseconds
        : 0.0;

    return NeuWell(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Row(
        children: [
          GestureDetector(
            onTap: _togglePlay,
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: widget.accentColor.withValues(alpha: 0.15),
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Icon(
                  _isPlaying
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  size: 20,
                  color: widget.accentColor,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: GestureDetector(
              onTapDown: _onSeekTap,
              onHorizontalDragUpdate: _onSeekDrag,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final barWidth = constraints.maxWidth;
                      final barHeight = 32.0;
                      final bars = 40;
                      final barWidthEach = barWidth / bars;

                      return SizedBox(
                        height: barHeight,
                        child: CustomPaint(
                          size: Size(barWidth, barHeight),
                          painter: _WaveformPainter(
                            progress: progress.clamp(0.0, 1.0),
                            playedColor: widget.accentColor,
                            unplayedColor: widget.accentColor.withValues(alpha: 0.2),
                            barCount: bars,
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            _formatDuration(_position),
            style: AppTextStyles.labelCaps.copyWith(
              color: NeuColors.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  void _onSeekTap(TapDownDetails details) {
    _seekToPosition(details.localPosition.dx);
  }

  void _onSeekDrag(DragUpdateDetails details) {
    _seekToPosition(details.localPosition.dx);
  }

  void _seekToPosition(double dx) {
    // We need the RenderBox to convert dx to a fraction
    // This is approximate — the Expanded widget fills available space
    // A more precise approach would use a GlobalKey, but this is good enough
    final fraction = (dx / 200).clamp(0.0, 1.0); // fallback
    final seekTo = _duration * fraction;
    _player.seek(seekTo);
  }
}

class _WaveformPainter extends CustomPainter {
  _WaveformPainter({
    required this.progress,
    required this.playedColor,
    required this.unplayedColor,
    required this.barCount,
  });

  final double progress;
  final Color playedColor;
  final Color unplayedColor;
  final int barCount;

  @override
  void paint(Canvas canvas, Size size) {
    final barWidth = size.width / barCount;
    final spacing = barWidth * 0.3;
    final effectiveBarWidth = barWidth - spacing;
    final maxHeight = size.height;
    final centerY = maxHeight / 2;

    final random = Random(42);
    final heights = List.generate(barCount, (i) {
      final h = (0.3 + random.nextDouble() * 0.7) * maxHeight;
      return h;
    });

    for (int i = 0; i < barCount; i++) {
      final x = i * barWidth;
      final h = heights[i];
      final isPlayed = (i / barCount) <= progress;
      final paint = Paint()
        ..color = isPlayed ? playedColor : unplayedColor
        ..strokeWidth = effectiveBarWidth
        ..strokeCap = StrokeCap.round;

      canvas.drawLine(
        Offset(x + effectiveBarWidth / 2, centerY - h / 2),
        Offset(x + effectiveBarWidth / 2, centerY + h / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
```

- [x] **Step 2: Fix the seek handling to use a proper GlobalKey**

Replace the `_onSeekTap`, `_onSeekDrag`, and `_onSeekToPosition` methods and add a GlobalKey for precise seeking:

At the top of `_VoiceNotePlayerState`, add:
```dart
final _waveformKey = GlobalKey();
```

Replace the three methods with:

```dart
void _onSeekTap(TapDownDetails details) {
    final box = _waveformKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final dx = details.localPosition.dx;
    final fraction = (dx / box.width).clamp(0.0, 1.0);
    _player.seek(_duration * fraction);
  }

  void _onSeekDrag(DragUpdateDetails details) {
    final box = _waveformKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final dx = details.localPosition.dx;
    final fraction = (dx / box.width).clamp(0.0, 1.0);
    _player.seek(_duration * fraction);
  }
```

In the `build` method, wrap the waveform `GestureDetector`'s child `Column` with the key:

```dart
GestureDetector(
  onTapDown: _onSeekTap,
  onHorizontalDragUpdate: _onSeekDrag,
  child: Column(
    key: _waveformKey,
    ...
  ),
),
```

Remove the unused `fraction` and `_seekToPosition` method.

- [x] **Step 3: Run flutter analyze**

Run: `flutter analyze`
Expected: Zero new errors related to voice_note_player.dart.

- [x] **Step 4: Commit**

```bash
git add lib/features/journal/presentation/widgets/voice_note_player.dart
git commit -m "feat: add VoiceNotePlayer widget with waveform"
```

---

### Task 4: Add hold-to-record to new entry screen

**Files:**
- Modify: `lib/features/journal/presentation/new_entry_screen.dart`

**Interfaces:**
- Consumes: `JournalRepository.uploadAudio(filePath)` → `Future<String>` (secureUrl)
- Produces: `_recordedAudioPath` (String?), `_isRecording` (bool), `_recordingDuration` (Duration)
- Calls: `repo.createEntry(voiceUrl: secureUrl, ...)` on post

- [x] **Step 1: Add imports and recording state**

Add at the top of `new_entry_screen.dart`:
```dart
import 'dart:async';
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';
```

Add these state fields to `_NewEntryScreenState`:
```dart
final _audioRecorder = AudioRecorder();
String? _recordedAudioPath;
bool _isRecording = false;
Timer? _recordingTimer;
Duration _recordingDuration = Duration.zero;
```

- [x] **Step 2: Add recording methods**

Add these methods to `_NewEntryScreenState`:

```dart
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
  _recordingTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
    if (mounted) {
      setState(() => _recordingDuration += const Duration(seconds: 1));
    }
  });

  setState(() {
    _isRecording = true;
    _recordedAudioPath = null;
  });
}

Future<void> _stopRecording() async {
  _recordingTimer?.cancel();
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
  _audioRecorder.stop();
  setState(() {
    _isRecording = false;
    _recordedAudioPath = null;
    _recordingDuration = Duration.zero;
  });
}

void _removeRecording() {
  setState(() {
    _recordedAudioPath = null;
    _recordingDuration = Duration.zero;
  });
}
```

- [x] **Step 3: Add `_uploadAudio` method**

Add after `_uploadImages`:
```dart
Future<String?> _uploadAudio() async {
  if (_recordedAudioPath == null) return null;
  final repo = ref.read(journalRepositoryProvider);
  return repo.uploadAudio(_recordedAudioPath!);
}
```

- [x] **Step 4: Update `_postEntry` to include voice URL**

In `_postEntry`, after image upload and before creating the entry, add audio upload:

```dart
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
```

Update the `repo.createEntry` call to pass `voiceUrl`:
```dart
final entry = await repo.createEntry(
  text: text,
  mood: _selectedMood,
  voiceUrl: voiceUrl,
  imageUrls: imageUrls,
);
```

- [x] **Step 5: Update `_buildBottomBar` to show recording UI**

Replace the `_buildBottomBar` method. When `_isRecording`, show a recording bar instead of the normal bottom bar. When `_recordedAudioPath != null` (but not recording), show a preview chip.

The new bottom bar should have three states:

**State A — Recording** (`_isRecording == true`):
- Left: cancel (X) button
- Center: waveform animation + timer text (e.g., "0:12")
- Right: "Release to send" hint (pulsing)

**State B — Recorded** (`_recordedAudioPath != null && !_isRecording`):
- Left: remove (X) button to clear recording
- Center: small voice note chip showing duration + play preview
- Right: send button

**State C — Normal** (default):
- Left: image picker button
- Center: mic button (hold to record)
- Right: send button (only if text is non-empty or media attached)

```dart
Widget _buildBottomBar() {
    if (_isRecording) {
      return _buildRecordingBar();
    }
    if (_recordedAudioPath != null) {
      return _buildRecordedBar();
    }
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
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SizedBox(
                      height: 24,
                      child: CustomPaint(
                        painter: _RecordingWaveformPainter(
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
          GestureDetector(
            onLongPressStart: (_) => _startRecording(),
            onLongPressEnd: (_) => _stopRecording(),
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
```

- [x] **Step 6: Add RecordingWaveformPainter**

Add this class at the bottom of `new_entry_screen.dart`:

```dart
class _RecordingWaveformPainter extends CustomPainter {
  _RecordingWaveformPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final barCount = 50;
    final barWidth = size.width / barCount;
    final spacing = barWidth * 0.3;
    final centerY = size.height / 2;

    final now = DateTime.now().millisecondsSinceEpoch / 100.0;
    final random = Random(42);

    for (int i = 0; i < barCount; i++) {
      final phase = now + i * 0.3;
      final amplitude = 0.3 + sin(phase * 0.1) * 0.3 + random.nextDouble() * 0.15;
      final h = amplitude * size.height;
      final x = i * barWidth;

      final paint = Paint()
        ..color = color.withValues(alpha: 0.6 + amplitude * 0.4)
        ..strokeWidth = barWidth - spacing
        ..strokeCap = StrokeCap.round;

      canvas.drawLine(
        Offset(x + (barWidth - spacing) / 2, centerY - h / 2),
        Offset(x + (barWidth - spacing) / 2, centerY + h / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RecordingWaveformPainter oldDelegate) => true;
}
```

- [x] **Step 7: Add `path_provider` dependency**

Add to `pubspec.yaml` under dependencies:
```yaml
  path_provider: ^2.1.5
```

Run `flutter pub get`.

- [x] **Step 8: Run flutter analyze**

Run: `flutter analyze`
Expected: Zero new errors.

- [x] **Step 9: Commit**

```bash
git add lib/features/journal/presentation/new_entry_screen.dart pubspec.yaml pubspec.lock
git commit -m "feat: add hold-to-record voice note in new entry screen"
```

---

### Task 5: Wire VoiceNotePlayer into journal entry card

**Files:**
- Modify: `lib/features/journal/presentation/widgets/journal_entry_card.dart`

**Interfaces:**
- Consumes: `VoiceNotePlayer` widget from Task 3
- Produces: Replaces the static "Voice note" placeholder with the actual player

- [x] **Step 1: Add import for VoiceNotePlayer**

Add at the top of `journal_entry_card.dart`:
```dart
import 'package:ourhub/features/journal/presentation/widgets/voice_note_player.dart';
```

- [x] **Step 2: Replace the static voice note placeholder**

Replace the static voice note section (lines 207-225 in the current file) with:

```dart
if (entry.voiceUrl != null) ...[
  const SizedBox(height: 8),
  VoiceNotePlayer(
    voiceUrl: entry.voiceUrl!,
    accentColor: _accentColor,
  ),
],
```

- [x] **Step 3: Run flutter analyze**

Run: `flutter analyze`
Expected: Zero new errors.

- [x] **Step 4: Commit**

```bash
git add lib/features/journal/presentation/widgets/journal_entry_card.dart
git commit -m "feat: wire VoiceNotePlayer into journal entry card"
```

---

### Task 6: Run all checks

- [x] **Step 1: Run flutter analyze**

Run: `flutter analyze`
Expected: Zero errors (infos from other files are acceptable).

- [x] **Step 2: Run server tests**

Run: `cd server && python -m pytest tests/test_journal.py -v`
Expected: 19 tests pass (no server changes made).

- [x] **Step 3: Verify all files compile**

Run: `flutter build apk --debug 2>&1 | tail -5`
Expected: Build succeeds or at least compiles without errors.

- [ ] **Step 4: Final commit**

```bash
git add -A
git commit -m "chore: voice notes feature complete"
```
