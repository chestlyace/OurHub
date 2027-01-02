import 'dart:math';

import 'package:flutter/material.dart';

import '../../../../shared/theme/app_theme.dart';
import 'emoji_choices.dart';
import 'emoji_text.dart';

/// All emoji, by group or by searching.
class EmojiPanel extends StatefulWidget {
  const EmojiPanel({super.key, required this.onEmoji, this.onBackspace});

  final void Function(String emoji) onEmoji;

  /// Without it there is no delete key.
  final VoidCallback? onBackspace;

  @override
  State<EmojiPanel> createState() => _EmojiPanelState();
}

class _EmojiPanelState extends State<EmojiPanel> {
  static const _cell = 48.0;

  EmojiChoices? _choices;
  List<EmojiGroup> _groups = const [];
  int _group = 0;

  bool _searching = false;
  String _words = '';
  List<Emoji> _found = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final choices = await EmojiChoices.load();
    if (!mounted) return;
    setState(() {
      _choices = choices;
      _groups = [
        if (choices.recents.isNotEmpty)
          (name: 'Recent', icon: Icons.access_time, emojis: choices.recents),
        ...choices.groups,
      ];
    });
  }

  Future<void> _search(String words) async {
    _words = words;
    final found = await _choices!.search(words);
    if (mounted && words == _words) setState(() => _found = found);
  }

  void _setSearching(bool searching) => setState(() {
        _searching = searching;
        _words = '';
        _found = const [];
      });

  void _choose(Emoji emoji) {
    widget.onEmoji(_choices!.shown(emoji));
    _choices!.used(emoji);
  }

  Future<void> _chooseTone(BuildContext cell, Emoji emoji) async {
    final choices = _choices!;
    final tones = choices.tones(emoji);
    final box = cell.findRenderObject()! as RenderBox;
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final at = box.localToGlobal(Offset(0, -_cell - 8), ancestor: overlay);
    final chosen = await showMenu<int>(
      context: context,
      color: NeuColors.surfaceContainerHigh,
      constraints: const BoxConstraints(maxWidth: 6 * 44 + 16),
      position: RelativeRect.fromSize(at & box.size, overlay.size),
      items: [
        _Tones(tones),
      ],
    );
    if (chosen == null || !mounted) return;
    choices.chooseTone(chosen);
    setState(() {});
    _choose(emoji);
  }

  @override
  Widget build(BuildContext context) {
    final height = min(280.0, MediaQuery.sizeOf(context).height * 0.4);
    // Part of the message box, so that a click here leaves the cursor there.
    return TextFieldTapRegion(
      child: _searching
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [_buildSearchField(), _buildFound()],
            )
          : SizedBox(
              height: height,
              child: Column(
                children: [_buildTabs(), Expanded(child: _buildGrid())],
              ),
            ),
    );
  }

  Widget _buildTabs() => Row(
        children: [
          _button(Icons.search, 'Search emojis',
              _choices == null ? null : () => _setSearching(true)),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final (i, group) in _groups.indexed)
                    _button(group.icon, group.name,
                        () => setState(() => _group = i),
                        selected: i == _group),
                ],
              ),
            ),
          ),
          if (widget.onBackspace case final onBackspace?)
            _button(Icons.backspace_outlined, 'Delete', onBackspace),
        ],
      );

  Widget _button(IconData icon, String label, VoidCallback? onTap,
          {bool selected = false}) =>
      Semantics(
        button: true,
        selected: selected,
        child: Tooltip(
          message: label,
          child: InkResponse(
            onTap: onTap,
            canRequestFocus: false,
            radius: 22,
            child: SizedBox(
              width: 40,
              height: 44,
              child: Icon(icon,
                  size: 20,
                  color: selected
                      ? NeuColors.primary
                      : NeuColors.onSurfaceVariant),
            ),
          ),
        ),
      );

  Widget _buildGrid() {
    if (_groups.isEmpty) return const SizedBox();
    final group = _groups[_group];
    return GridView.builder(
      key: ValueKey(group.name),
      padding: EdgeInsets.zero,
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: _cell),
      itemCount: group.emojis.length,
      itemBuilder: (_, i) => _buildEmoji(group.emojis[i]),
    );
  }

  Widget _buildEmoji(Emoji emoji) => Builder(
        builder: (context) => InkResponse(
          onTap: () => _choose(emoji),
          onLongPress:
              emoji.hasSkinTone ? () => _chooseTone(context, emoji) : null,
          canRequestFocus: false,
          radius: _cell / 2,
          child: Center(child: EmojiImage(_choices!.shown(emoji), size: 28)),
        ),
      );

  Widget _buildSearchField() => Row(
        children: [
          _button(Icons.arrow_back, 'Close search', () => _setSearching(false)),
          Expanded(
            child: TextField(
              autofocus: true,
              onChanged: _search,
              style: AppTextStyles.bodyLg
                  .copyWith(fontSize: 16, color: NeuColors.onSurface),
              decoration: InputDecoration(
                hintText: 'Search emojis',
                hintStyle: AppTextStyles.bodyLg.copyWith(
                    fontSize: 16, color: NeuColors.onSurfaceVariant),
                border: InputBorder.none,
                isDense: true,
              ),
            ),
          ),
        ],
      );

  Widget _buildFound() => SizedBox(
        height: _cell,
        child: _found.isEmpty && _words.trim().isNotEmpty
            ? Center(
                child: Text('No emojis found',
                    style: AppTextStyles.bodyMd
                        .copyWith(color: NeuColors.onSurfaceVariant)))
            : ListView.builder(
                scrollDirection: Axis.horizontal,
                itemExtent: _cell,
                itemCount: _found.length,
                itemBuilder: (_, i) => _buildEmoji(_found[i]),
              ),
      );
}

/// One row of skin tones in a menu. A [PopupMenuItem] would be a single choice
/// to a screen reader.
class _Tones extends PopupMenuEntry<int> {
  const _Tones(this.tones);

  final List<String> tones;

  @override
  double get height => 44;

  @override
  bool represents(int? value) => false;

  @override
  State<_Tones> createState() => _TonesState();
}

class _TonesState extends State<_Tones> {
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            for (final (i, tone) in widget.tones.indexed)
              Expanded(
                child: MergeSemantics(
                  child: Semantics(
                    button: true,
                    child: InkResponse(
                      onTap: () => Navigator.pop(context, i),
                      child: SizedBox(
                        height: widget.height,
                        child: Center(child: EmojiImage(tone, size: 28)),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
}
