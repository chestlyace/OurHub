import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/app_page.dart';
import '../../../shared/widgets/loaded.dart';
import '../../../shared/widgets/pressable.dart';
import '../../../shared/widgets/try_save.dart';
import '../../journal/data/photo_picker.dart';
import '../../notes/presentation/note_format.dart' show pairProvider;
import '../../settings/presentation/widgets/choice_sheet.dart';
import '../../settings/presentation/widgets/settings_group.dart';
import '../data/wallpaper_providers.dart';
import '../domain/wallpapers.dart';
import 'wallpaper_picture.dart';

const _shape = 9 / 16;

/// The wallpapers of the two, which either can add to, arrange and choose from.
class WallpaperGalleryScreen extends ConsumerStatefulWidget {
  const WallpaperGalleryScreen({super.key});

  @override
  ConsumerState<WallpaperGalleryScreen> createState() =>
      _WallpaperGalleryScreenState();
}

class _WallpaperGalleryScreenState
    extends ConsumerState<WallpaperGalleryScreen> {
  bool _adding = false;

  WallpapersNotifier get _gallery => ref.read(wallpapersProvider.notifier);

  Future<void> _add(Wallpapers wallpapers) async {
    final room = Wallpapers.maxPictures - wallpapers.pictures.length;
    setState(() => _adding = true);
    await trySave(context, () async {
      final photos = await ref.read(photoPickerProvider).choose();
      await _gallery.addPhotos(photos.take(room).toList());
    });
    if (mounted) setState(() => _adding = false);
  }

  Future<void> _chooseEvery(Wallpapers wallpapers) async {
    final every = await chooseOne(
      context,
      title: 'Changes',
      about: 'The next picture of your gallery appears at midnight, '
          'or on Monday. After the last one it starts again.',
      choices: {
        for (final every in WallpaperEvery.values) every: every.label,
      },
      selected: wallpapers.every,
    );
    if (every == null || !mounted) return;
    await trySave(context, () => _gallery.setEvery(every));
  }

  Future<void> _reorder(List<int> ids) =>
      trySave(context, () => _gallery.reorder(ids));

  /// Puts the picture [id] in the place [to].
  void _move(Wallpapers wallpapers, int id, int to) {
    final ids = [for (final picture in wallpapers.pictures) picture.id];
    if (!ids.remove(id)) return;
    _reorder(ids..insert(to.clamp(0, ids.length), id));
  }

  @override
  Widget build(BuildContext context) => AppPage(
        isTab: false,
        title: 'Wallpaper',
        onBack: () => context.go('/settings/theme'),
        onRefresh: () => _gallery.refresh(),
        slivers: [
          SliverLoaded(
            value: ref.watch(wallpapersProvider),
            onRetry: () => _gallery.load(),
            failed: "Couldn't load your wallpapers",
            builder: (_, wallpapers) => SliverMainAxisGroup(slivers: [
              SliverToBoxAdapter(child: _top(wallpapers)),
              _grid(wallpapers),
            ]),
          ),
        ],
      );

  Widget _top(Wallpapers wallpapers) {
    final ids = [for (final picture in wallpapers.pictures) picture.id];
    final quiet =
        AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        SettingsGroup(rows: [
          SettingsRow(
            title: 'Changes',
            about: wallpapers.every.label,
            onTap: () => _chooseEvery(wallpapers),
          ),
        ]),
        const SectionTitle('Your pictures'),
        Text('You both see the same one. Hold a picture to move it.',
            style: quiet),
        Wrap(
          spacing: 16,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (ids.length >= Wallpapers.maxPictures)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                    'The gallery is full. Remove a picture to add another.',
                    style: quiet),
              )
            else if (_adding)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Semantics(
                    liveRegion: true, child: Text('Adding…', style: quiet)),
              )
            else
              AddButton(label: 'Add photos', onTap: () => _add(wallpapers)),
            if (ids.length > 2)
              TextButton(
                onPressed: () => _reorder(ids..shuffle()),
                child: const Text('Shuffle'),
              ),
          ],
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _grid(Wallpapers wallpapers) {
    final pictures = wallpapers.pictures;
    final today = ref.watch(currentWallpaperProvider)?.id;
    final next = wallpapers.next(ref.watch(wallpaperClockProvider)())?.id;
    final pair = ref.watch(pairProvider);
    return SliverGrid.builder(
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 140,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: _shape,
      ),
      itemCount: pictures.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Pressable(
            label: 'Plain background',
            selected: today == null,
            onTap: () => trySave(context, () => _gallery.use(null)),
            child: _Tile(
              mark: today == null ? 'Today' : null,
              isToday: today == null,
              child: Center(
                child: Text('Plain',
                    style: AppTextStyles.bodyMd
                        .copyWith(color: NeuColors.onSurfaceVariant)),
              ),
            ),
          );
        }
        final place = index - 1;
        final picture = pictures[place];
        final mark = switch (picture.id) {
          final id when id == today => 'Today',
          final id when id == next => 'Next',
          _ => null,
        };
        final by = switch (pair.nameOf(picture.addedBy)) {
          null => '',
          'You' => ' by you',
          final name => ' by $name',
        };
        return _MovableTile(
          key: ValueKey(picture.id),
          id: picture.id,
          label: [
            '${wallpaperName(picture)}$by',
            ?mark?.toLowerCase(),
          ].join(', '),
          selected: picture.id == today,
          onTap: () => context.push('/settings/theme/wallpaper/${picture.id}'),
          onDropped: (id) => _move(wallpapers, id, place),
          onEarlier: place == 0
              ? null
              : () => _move(wallpapers, picture.id, place - 1),
          onLater: place == pictures.length - 1
              ? null
              : () => _move(wallpapers, picture.id, place + 1),
          child: _Tile(
            mark: mark,
            isToday: picture.id == today,
            child: WallpaperPicture(picture, small: true),
          ),
        );
      },
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.mark, required this.isToday, required this.child});

  final String? mark;
  final bool isToday;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: NeuColors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(12),
        ),
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: isToday
              ? Border.all(color: NeuColors.primary, width: 3)
              : Border.all(color: NeuColors.cardEdge),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            child,
            if (mark case final mark?)
              Align(
                alignment: Alignment.bottomLeft,
                child: Container(
                  margin: const EdgeInsets.all(8),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: NeuColors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(9999),
                  ),
                  child: Text(
                    mark,
                    style: AppTextStyles.labelCaps.copyWith(
                        color: NeuColors.onSurface, letterSpacing: 0),
                  ),
                ),
              ),
          ],
        ),
      );
}

/// A picture that can be held and dropped on another to take its place. Screen
/// readers offer two actions instead.
class _MovableTile extends StatefulWidget {
  const _MovableTile({
    super.key,
    required this.id,
    required this.label,
    required this.selected,
    required this.onTap,
    required this.onDropped,
    required this.onEarlier,
    required this.onLater,
    required this.child,
  });

  final int id;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final ValueChanged<int> onDropped;
  final VoidCallback? onEarlier;
  final VoidCallback? onLater;
  final Widget child;

  @override
  State<_MovableTile> createState() => _MovableTileState();
}

class _MovableTileState extends State<_MovableTile> {
  EdgeDraggingAutoScroller? _scroller;

  void _scrollNear(Offset finger) {
    (_scroller ??= EdgeDraggingAutoScroller(Scrollable.of(context),
            velocityScalar: 30))
        .startAutoScrollIfNecessary(
            Rect.fromCenter(center: finger, width: 1, height: 120));
  }

  void _stop() {
    _scroller?.stopAutoScroll();
    _scroller = null;
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DragTarget<int>(
        onWillAcceptWithDetails: (dragged) => dragged.data != widget.id,
        onAcceptWithDetails: (dragged) => widget.onDropped(dragged.data),
        builder: (context, over, _) => LayoutBuilder(
          builder: (context, box) => LongPressDraggable<int>(
            data: widget.id,
            onDragUpdate: (details) => _scrollNear(details.globalPosition),
            onDragEnd: (_) => _stop(),
            feedback: Material(
              type: MaterialType.transparency,
              child:
                  SizedBox.fromSize(size: box.biggest, child: widget.child),
            ),
            childWhenDragging: Opacity(opacity: 0.3, child: widget.child),
            child: MergeSemantics(
              child: Semantics(
                customSemanticsActions: {
                  const CustomSemanticsAction(label: 'Move earlier'):
                      ?widget.onEarlier,
                  const CustomSemanticsAction(label: 'Move later'):
                      ?widget.onLater,
                },
                child: Pressable(
                  label: widget.label,
                  selected: widget.selected,
                  onTap: widget.onTap,
                  child: Opacity(
                      opacity: over.isEmpty ? 1 : 0.6, child: widget.child),
                ),
              ),
            ),
          ),
        ),
      );
}
