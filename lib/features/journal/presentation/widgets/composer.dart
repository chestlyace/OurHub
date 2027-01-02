import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/theme/app_theme.dart';
import '../../../../shared/theme/motion.dart';
import '../../../../shared/widgets/neu_button.dart';
import '../../../../shared/widgets/neu_well.dart';
import '../../data/chat_providers.dart';
import '../../data/photo_picker.dart';
import '../../data/voice_player.dart';
import '../../data/voice_recorder.dart';
import '../../domain/chat_message.dart';
import '../../domain/describe.dart';
import '../../domain/moods.dart';
import '../../../../shared/dates.dart';
import '../../../../shared/widgets/avatar.dart';
import 'emoji_panel.dart';
import 'emoji_text.dart';
import 'message_bubble.dart';
import 'mood_chips.dart';
import 'voice_note.dart';

const maxMessageLength = 20000;

/// Where messages are written, and voice notes recorded.
class Composer extends ConsumerStatefulWidget {
  const Composer({
    super.key,
    required this.onSend,
    required this.onEdit,
    required this.onLongEntry,
    required this.onPanelChanged,
    required this.onCancelContext,
    this.replyTo,
    this.editing,
  });

  /// The reply is added by the one who knows it, like [onEdit]'s message.
  /// Returns whether it was saved.
  final Future<bool> Function(Draft draft) onSend;
  final void Function(String text) onEdit;
  final VoidCallback onLongEntry;

  /// Called when the part under the message box opens or closes.
  final void Function(bool open) onPanelChanged;

  /// Stops replying or editing.
  final VoidCallback onCancelContext;
  final ChatMessage? replyTo;
  final ChatMessage? editing;

  @override
  ConsumerState<Composer> createState() => ComposerState();
}

enum _Panel { attach, emoji }

class ComposerState extends ConsumerState<Composer> {
  final _text = EmojiEditingController();
  late final _focus = FocusNode(onKeyEvent: _onKey);
  final _photos = <Attachment>[];
  String? _mood;
  _Panel? _panel;
  bool _preparing = false;

  /// What was being written before an edit started.
  String _unsent = '';

  bool get _hasContent =>
      _text.text.trim().isNotEmpty || _photos.isNotEmpty || _mood != null;

  /// On phones Enter is a key of the keyboard on screen, and adds a line.
  static bool get _enterSends =>
      defaultTargetPlatform != TargetPlatform.android &&
      defaultTargetPlatform != TargetPlatform.iOS;

  @override
  void initState() {
    super.initState();
    // The keyboard needs the place of the panel, whoever asked for it.
    _focus.addListener(() {
      if (_focus.hasFocus && !_enterSends) closePanel();
    });
  }

  @override
  void didUpdateWidget(Composer oldWidget) {
    super.didUpdateWidget(oldWidget);
    final editing = widget.editing;
    if (editing?.localId != oldWidget.editing?.localId) {
      if (oldWidget.editing == null) _unsent = _text.text;
      final text = editing?.text ?? _unsent;
      _text.value = TextEditingValue(
          text: text, selection: TextSelection.collapsed(offset: text.length));
    }
    if ((editing ?? widget.replyTo) != null &&
        (editing, widget.replyTo) != (oldWidget.editing, oldWidget.replyTo)) {
      _focus.requestFocus();
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      if (widget.replyTo == null && widget.editing == null) {
        return KeyEventResult.ignored;
      }
      widget.onCancelContext();
      return KeyEventResult.handled;
    }
    final isEnter = event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter;
    // While composing, as in Japanese, Enter picks a word.
    if (!isEnter ||
        !_enterSends ||
        HardwareKeyboard.instance.isShiftPressed ||
        !_text.value.composing.isCollapsed) {
      return KeyEventResult.ignored;
    }
    _send();
    return KeyEventResult.handled;
  }

  Future<void> _send() async {
    if (widget.editing case final editing?) {
      final text = _text.text.trim();
      if (text.isEmpty) return;
      if (text == editing.text) return widget.onCancelContext();
      return widget.onEdit(text);
    }
    if (!_hasContent || _preparing) return;
    final draft =
        Draft(text: _text.text, mood: _mood, images: List.of(_photos));
    setState(() {
      _text.clear();
      _photos.clear();
      _mood = null;
    });
    if (_panel == _Panel.attach) closePanel();
    if (await widget.onSend(draft) || !mounted || _hasContent) return;
    setState(() {
      _text.text = draft.text;
      _photos.addAll(draft.images);
      _mood = draft.mood;
    });
  }

  void _setPanel(_Panel? panel) {
    final before = _panel;
    if (panel == before) return;
    setState(() => _panel = panel);
    if ((panel == null) != (before == null)) {
      widget.onPanelChanged(panel != null);
    }
  }

  void _toggleAttach() {
    if (_panel == _Panel.attach) return closePanel();
    FocusManager.instance.primaryFocus?.unfocus();
    _setPanel(_Panel.attach);
  }

  void _toggleEmoji() {
    final open = _panel != _Panel.emoji;
    _setPanel(open ? _Panel.emoji : null);
    // On phones the panel takes the place of the keyboard.
    if (open && !_enterSends) {
      FocusManager.instance.primaryFocus?.unfocus();
    } else {
      _focus.requestFocus();
    }
  }

  void closePanel() => _setPanel(null);

  void _insertEmoji(String emoji) {
    if (!_text.insert(emoji, maxLength: maxMessageLength)) return;
    _onWritten();
  }

  void _backspace() {
    _text.backspace();
    _onWritten();
  }

  void _onWritten() {
    setState(() {});
    if (_text.text.isNotEmpty) {
      ref.read(chatConnectionProvider.notifier).typing();
    }
  }

  Future<void> _addPhotos(
      Future<List<Attachment>> Function(PhotoPicker picker) pick) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _preparing = true);
    try {
      final photos = await pick(ref.read(photoPickerProvider));
      if (!mounted) return;
      setState(() => _photos.addAll(photos.take(maxPhotos - _photos.length)));
      if (photos.isNotEmpty) {
        closePanel();
        _focus.requestFocus();
      }
    } catch (e) {
      debugPrint('Could not add photos: $e');
      messenger.showSnackBar(
          const SnackBar(content: Text('Could not open that photo.')));
    } finally {
      if (mounted) setState(() => _preparing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.editing;
    final context_ = editing ?? widget.replyTo;
    ref.listen(voiceRecorderProvider.select((r) => r.isRecording),
        (_, recording) {
      if (recording) closePanel();
    });
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (context_ != null)
          _ContextBar(
            title: editing != null ? 'Edit message' : 'Reply',
            message: context_,
            onClose: widget.onCancelContext,
          ),
        if (_photos.isNotEmpty && editing == null)
          PhotoStrip(
            photos: _photos,
            onRemove: (i) => setState(() => _photos.removeAt(i)),
          ),
        RecordingBar(
          onRecorded: (voice) =>
              widget.onSend(Draft(voice: voice, mood: _takeMood())),
          showMic: !_hasContent && editing == null,
          action: SendButton(onTap: _preparing ? null : _send),
          child: _buildBox(editing == null),
        ),
        if (_panel == _Panel.attach && editing == null) _buildAttachPanel(),
        if (_panel == _Panel.emoji)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child:
                EmojiPanel(onEmoji: _insertEmoji, onBackspace: _backspace),
          ),
      ],
    );
  }

  String? _takeMood() {
    final mood = _mood;
    setState(() => _mood = null);
    return mood;
  }

  Widget _buildBox(bool canAttach) {
    final mood = moods[_mood];
    return NeuWell(
      borderRadius: 24,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (canAttach)
            IconButton(
              onPressed: _toggleAttach,
              tooltip: _panel == _Panel.attach ? 'Close' : 'Photos, moods and more',
              icon: AnimatedRotation(
                turns: _panel == _Panel.attach ? 0.125 : 0,
                duration: Motion.of(context, Motion.fade),
                child: const Icon(Icons.add),
              ),
            )
          else
            const SizedBox(width: 16),
          if (mood != null && canAttach)
            Tooltip(
              message: 'Remove ${mood.label}',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _mood = null),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(0, 14, 8, 14),
                  child: Icon(mood.icon, size: 20, color: NeuColors.primary),
                ),
              ),
            ),
          Expanded(
            child: TextField(
              controller: _text,
              focusNode: _focus,
              minLines: 1,
              maxLines: 6,
              keyboardType: TextInputType.multiline,
              textCapitalization: TextCapitalization.sentences,
              inputFormatters: [
                LengthLimitingTextInputFormatter(maxMessageLength),
              ],
              style: AppTextStyles.bodyLg
                  .copyWith(fontSize: 16, color: NeuColors.onSurface),
              decoration: InputDecoration(
                hintText: _photos.isEmpty ? 'Message' : 'Add a caption',
                hintStyle: AppTextStyles.bodyLg.copyWith(
                    fontSize: 16, color: NeuColors.onSurfaceVariant),
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onTap: closePanel,
              onChanged: (_) => _onWritten(),
            ),
          ),
          IconButton(
            onPressed: _toggleEmoji,
            tooltip: _panel == _Panel.emoji ? 'Keyboard' : 'Emojis',
            icon: Icon(_panel == _Panel.emoji
                ? Icons.keyboard_outlined
                : Icons.emoji_emotions_outlined),
          ),
        ],
      ),
    );
  }

  Widget _buildAttachPanel() {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _panelButton(Icons.image_outlined, 'Photos',
                  () => _addPhotos((picker) => picker.choose())),
              _panelButton(Icons.photo_camera_outlined, 'Camera',
                  () => _addPhotos((picker) => picker.take())),
              _panelButton(Icons.notes, 'Long entry', () {
                closePanel();
                widget.onLongEntry();
              }),
            ],
          ),
          const SizedBox(height: 16),
          Text('Add a mood',
              style: AppTextStyles.bodyMd.copyWith(
                  fontWeight: FontWeight.w600, color: NeuColors.onSurface)),
          const SizedBox(height: 8),
          MoodChips(
            selected: _mood,
            onChanged: (mood) => setState(() => _mood = mood),
          ),
        ],
      ),
    );
  }

  Widget _panelButton(IconData icon, String label, VoidCallback onTap) =>
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          NeuButton(
            onTap: onTap,
            label: label,
            size: 52,
            color: NeuColors.surfaceContainer,
            child: Icon(icon, color: NeuColors.primary),
          ),
          const SizedBox(height: 8),
          ExcludeSemantics(
            child: Text(label,
                style: AppTextStyles.labelCaps.copyWith(
                    color: NeuColors.onSurfaceVariant, letterSpacing: 0)),
          ),
        ],
      );
}

class SendButton extends StatelessWidget {
  const SendButton({super.key, required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => NeuButton(
        onTap: onTap,
        label: 'Send',
        color: NeuColors.primary,
        child: const Icon(Icons.send, size: 20, color: NeuColors.onPrimary),
      );
}

class _ContextBar extends StatelessWidget {
  const _ContextBar({
    required this.title,
    required this.message,
    required this.onClose,
  });

  final String title;
  final ChatMessage message;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Text(title,
                        style: AppTextStyles.labelCaps.copyWith(
                            color: NeuColors.primary, letterSpacing: 0)),
                  ),
                  QuotedMessage(
                    text: describe(message),
                    color: favoriteColor(message.authorColor),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: onClose,
              tooltip: 'Cancel',
              icon: const Icon(Icons.close, size: 20),
            ),
          ],
        ),
      );
}

class PhotoStrip extends StatelessWidget {
  const PhotoStrip({super.key, required this.photos, required this.onRemove});

  final List<Attachment> photos;
  final void Function(int index) onRemove;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: SizedBox(
          height: 76,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: photos.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, i) => Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.memory(
                    photos[i].bytes as Uint8List,
                    width: 76,
                    height: 76,
                    cacheWidth: 228,
                    fit: BoxFit.cover,
                    semanticLabel: 'Photo ${i + 1}',
                  ),
                ),
                Positioned(
                  top: 0,
                  right: 0,
                  child: IconButton(
                    onPressed: () => onRemove(i),
                    tooltip: 'Remove photo',
                    alignment: Alignment.topRight,
                    icon: const CircleAvatar(
                      radius: 10,
                      backgroundColor: Colors.black54,
                      child: Icon(Icons.close, size: 13, color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

/// A row with [child] and a microphone: hold to record, slide left to cancel,
/// slide up or just tap to keep recording hands-free.
class RecordingBar extends ConsumerStatefulWidget {
  const RecordingBar({
    super.key,
    required this.child,
    required this.onRecorded,
    required this.showMic,
    required this.action,
  });

  final Widget child;
  final void Function(Attachment voice) onRecorded;
  final bool showMic;

  /// Shown instead of the microphone.
  final Widget action;

  @override
  ConsumerState<RecordingBar> createState() => _RecordingBarState();
}

class _RecordingBarState extends ConsumerState<RecordingBar> {
  static const _cancelDistance = 110.0;
  static const _lockDistance = 70.0;
  static const _tap = Duration(milliseconds: 350);

  Offset? _pressedAt;
  DateTime _pressedTime = DateTime(0);
  double _slide = 0;
  bool _locked = false;
  bool _starting = false;

  VoiceRecorder get _recorder => ref.read(voiceRecorderProvider);

  Future<void> _press(PointerDownEvent event) async {
    if (_starting || _recorder.isRecording) return;
    _pressedAt = event.position;
    _pressedTime = DateTime.now();
    _slide = 0;
    _locked = false;
    _starting = true;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final player = ref.read(voicePlayerProvider);
      if (player.playing) await player.pause();
      await _recorder.start();
      lightTap();
      // Released while the permission prompt was open: no release is coming
      // to stop it, so keep recording hands-free.
      if (mounted && _pressedAt == null) setState(() => _locked = true);
    } on RecordingException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      _starting = false;
    }
  }

  void _move(PointerMoveEvent event) {
    final start = _pressedAt;
    if (start == null || _locked || !_recorder.isRecording) return;
    final moved = event.position - start;
    if (moved.dx < -_cancelDistance) {
      _pressedAt = null;
      HapticFeedback.mediumImpact();
      _cancel();
    } else if (moved.dy < -_lockDistance) {
      lightTap();
      setState(() => _locked = true);
    } else {
      setState(() => _slide = moved.dx.clamp(-_cancelDistance, 0));
    }
  }

  void _release() {
    if (_pressedAt == null) return;
    _pressedAt = null;
    if (_locked || !_recorder.isRecording) return;
    if (DateTime.now().difference(_pressedTime) < _tap) {
      setState(() => _locked = true);
    } else {
      _finish();
    }
  }

  void _cancel() {
    _recorder.cancel();
    setState(() => _locked = false);
  }

  Future<void> _finish() async {
    setState(() => _locked = false);
    final voice = await _recorder.stop();
    if (voice != null && mounted) widget.onRecorded(voice);
  }

  @override
  Widget build(BuildContext context) {
    final recorder = ref.watch(voiceRecorderProvider);
    final recording = recorder.isRecording;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (recording && _locked) ...[
          IconButton(
            onPressed: _cancel,
            tooltip: 'Delete recording',
            icon: const Icon(Icons.delete_outline, color: NeuColors.error),
          ),
          const SizedBox(width: 4),
        ],
        Expanded(
          child: Stack(
            children: [
              // Kept, so that it holds on to what was written.
              Offstage(offstage: recording, child: widget.child),
              if (recording) _buildRecording(recorder),
            ],
          ),
        ),
        const SizedBox(width: 10),
        if (recording && _locked)
          SendButton(onTap: _finish)
        else if (widget.showMic || recording)
          Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              if (recording)
                const Positioned(bottom: 64, child: _LockHint()),
              Semantics(
                button: true,
                label: 'Record a voice note',
                // For screen readers, which can't hold: released at once.
                onTap: () {
                  _press(const PointerDownEvent());
                  _pressedAt = null;
                },
                child: Listener(
                  onPointerDown: _press,
                  onPointerMove: _move,
                  onPointerUp: (_) => _release(),
                  onPointerCancel: (_) => _release(),
                  child: AnimatedScale(
                    scale: recording ? 1.2 : 1,
                    duration: Motion.of(context, Motion.press),
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: neuExtrudedCircle(
                          color: NeuColors.primary, spread: 3, blur: 6),
                      child: const Icon(Icons.mic, color: NeuColors.onPrimary),
                    ),
                  ),
                ),
              ),
            ],
          )
        else
          widget.action,
      ],
    );
  }

  Widget _buildRecording(VoiceRecorder recorder) {
    return NeuWell(
      borderRadius: 24,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: SizedBox(
        height: 46,
        child: Row(
          children: [
            const Icon(Icons.circle, size: 10, color: NeuColors.error),
            const SizedBox(width: 10),
            Text(
              formatLength(recorder.elapsed),
              style: AppTextStyles.bodyMd.copyWith(
                color: NeuColors.onSurface,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _locked
                  ? CustomPaint(
                      size: const Size.fromHeight(28),
                      painter: WaveformPainter(
                        levels: waveform(recorder.levels, count: 40),
                        color: NeuColors.primary,
                        progress: 1,
                      ),
                    )
                  : Transform.translate(
                      offset: Offset(_slide / 2, 0),
                      child: Opacity(
                        opacity: 1 + _slide / _cancelDistance,
                        child: Text(
                          '‹ slide to cancel',
                          textAlign: TextAlign.end,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.bodyMd
                              .copyWith(color: NeuColors.onSurfaceVariant),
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

class _LockHint extends StatelessWidget {
  const _LockHint();

  @override
  Widget build(BuildContext context) => Container(
        width: 40,
        height: 68,
        decoration: neuExtruded(radius: 20, spread: 3, blur: 6),
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.lock_outline, size: 18),
            SizedBox(height: 4),
            Icon(Icons.keyboard_arrow_up,
                size: 18, semanticLabel: 'Slide up to keep recording'),
          ],
        ),
      );
}
