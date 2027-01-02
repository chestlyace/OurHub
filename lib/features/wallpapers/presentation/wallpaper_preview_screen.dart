import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers/couple_provider.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/avatar.dart';
import '../../../shared/widgets/confirm.dart';
import '../../../shared/widgets/loaded.dart';
import '../../../shared/widgets/neu_button.dart';
import '../../../shared/widgets/try_save.dart';
import '../data/wallpaper_providers.dart';
import '../domain/wallpapers.dart';
import 'wallpaper_picture.dart';

/// One picture behind a few sample messages, to adjust before the two get it.
class WallpaperPreviewScreen extends ConsumerStatefulWidget {
  const WallpaperPreviewScreen({super.key, required this.id});

  final int? id;

  @override
  ConsumerState<WallpaperPreviewScreen> createState() =>
      _WallpaperPreviewScreenState();
}

class _WallpaperPreviewScreenState
    extends ConsumerState<WallpaperPreviewScreen> {
  /// Stays while it is being removed.
  Wallpaper? _picture;
  Wallpaper? _adjusted;
  bool _busy = false;

  ImageProvider? _measured;
  ImageStream? _stream;
  Size? _photo;
  late final _listener = ImageStreamListener((info, _) {
    _photo = Size(info.image.width.toDouble(), info.image.height.toDouble());
    info.dispose();
  }, onError: (_, _) {});

  void _measure(Wallpaper picture) {
    if (picture.isBuiltIn) return;
    final image = wallpaperPhoto(context, ref, picture);
    if (image == _measured) return;
    _measured = image;
    _stream?.removeListener(_listener);
    _stream = image.resolve(createLocalImageConfiguration(context))
      ..addListener(_listener);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }

  /// Moves the photo with the finger, as far as some of it is out of view.
  void _drag(Offset by, Size window) {
    final photo = _photo;
    final picture = _adjusted ?? _picture;
    if (photo == null || picture == null) return;
    final shown = applyBoxFit(BoxFit.cover, photo, window).source;
    final scale = window.width / shown.width;
    double moved(double focus, double by, double outside) => outside < 1
        ? focus
        : (focus - by / (outside / 2)).clamp(-1.0, 1.0);
    setState(() => _adjusted = picture.copyWith(
          focusX: moved(
              picture.focusX, by.dx, photo.width * scale - window.width),
          focusY: moved(
              picture.focusY, by.dy, photo.height * scale - window.height),
        ));
  }

  void _leave() => context.canPop()
      ? context.pop()
      : context.go('/settings/theme/wallpaper');

  Future<void> _save(
      Future<void> Function(WallpapersNotifier gallery) save) async {
    setState(() => _busy = true);
    final saved = await trySave(
        context, () => save(ref.read(wallpapersProvider.notifier)));
    if (!mounted) return;
    setState(() => _busy = false);
    if (saved) _leave();
  }

  Future<void> _remove(Wallpaper picture) async {
    final agreed = await confirm(
      context,
      title: 'Remove this picture?',
      text: 'It goes away for both of you.',
      action: 'Remove',
      dangerous: true,
    );
    if (agreed && mounted) {
      await _save((gallery) => gallery.remove(picture.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final wallpapers = ref.watch(wallpapersProvider);
    _picture = wallpapers.valueOrNull?.byId(widget.id) ?? _picture;
    final picture = _adjusted ?? _picture;
    if (picture == null) {
      return Scaffold(
        backgroundColor: NeuColors.background,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _back(),
                const SizedBox(height: 20),
                if (wallpapers.isLoading)
                  const Center(child: CircularProgressIndicator())
                else
                  EmptyState(
                    icon: Icons.wallpaper,
                    text: wallpapers.hasValue
                        ? 'This picture was removed.'
                        : "Couldn't load this picture.",
                    action: 'See all pictures',
                    onAction: _leave,
                  ),
              ],
            ),
          ),
        ),
      );
    }
    _measure(picture);
    final isToday = ref.watch(currentWallpaperProvider)?.id == picture.id;
    return Scaffold(
      backgroundColor: NeuColors.background,
      body: LayoutBuilder(
        builder: (context, box) => Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              excludeFromSemantics: true,
              onPanUpdate: (details) => _drag(details.delta, box.biggest),
              child: DimmedWallpaper(picture, journal: true),
            ),
            Column(
              children: [
                SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child:
                        Align(alignment: Alignment.centerLeft, child: _back()),
                  ),
                ),
                const Expanded(child: IgnorePointer(child: _SampleChat())),
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: box.maxHeight * 0.65),
                  child: _controls(picture, isToday: isToday),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _back() => NeuButton(
        onTap: _leave,
        label: 'Back',
        child: Icon(Icons.arrow_back, color: NeuColors.onSurface),
      );

  Widget _controls(Wallpaper picture, {required bool isToday}) {
    final text = AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurface);
    return Material(
      color: NeuColors.surfaceContainerLow,
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ExcludeSemantics(
                    child: Row(children: [
                      Expanded(child: Text('Dimming', style: text)),
                      Text('${picture.dim}%', style: text),
                    ]),
                  ),
                  Semantics(
                    label: 'Dimming',
                    child: Slider(
                      value: picture.dim.toDouble(),
                      max: 90,
                      divisions: 18,
                      semanticFormatterCallback: (dim) => '${dim.round()}%',
                      onChanged: (dim) => setState(() => _adjusted =
                          picture.copyWith(dim: dim.round())),
                    ),
                  ),
                  Text(
                    [
                      if (!picture.isBuiltIn)
                        'Drag the picture to choose which part shows.',
                      'Other screens are dimmed more, '
                          'so their text stays readable.',
                    ].join(' '),
                    style: AppTextStyles.bodyMd
                        .copyWith(color: NeuColors.onSurfaceVariant),
                  ),
                  const SizedBox(height: 16),
                  MainButton(
                    label: isToday ? 'Save' : 'Use today',
                    busy: _busy,
                    onTap: isToday && _adjusted == null
                        ? null
                        : () => _save((gallery) async {
                              if (_adjusted case final adjusted?) {
                                await gallery.adjust(adjusted);
                              }
                              if (!isToday) await gallery.use(picture.id);
                            }),
                  ),
                  TextButton(
                    style:
                        TextButton.styleFrom(foregroundColor: NeuColors.error),
                    onPressed: _busy ? null : () => _remove(picture),
                    child: const Text('Remove'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SampleChat extends ConsumerWidget {
  const _SampleChat();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mine = Color.alphaBlend(
        favoriteColor(ref.watch(currentUserProvider)?.favoriteColor)
            .withValues(alpha: 0.2),
        NeuColors.background);
    Widget bubble(String text, {required bool isMine}) => Align(
          alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            margin: const EdgeInsets.only(top: 6),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: isMine ? mine : NeuColors.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(text,
                style: AppTextStyles.bodyMd
                    .copyWith(color: NeuColors.onSurface)),
          ),
        );
    return ExcludeSemantics(
      child: SingleChildScrollView(
        reverse: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(children: [
              bubble('Good morning', isMine: false),
              bubble('Look at this view', isMine: true),
              bubble('I love it', isMine: false),
            ]),
          ),
        ),
      ),
    );
  }
}
