import 'package:flutter/material.dart';

import '../../../shared/theme/app_theme.dart';

/// Something that can be added to a page.
class NoteCommand {
  const NoteCommand(this.name, this.icon, this.run, {this.words = ''});

  final String name;
  final IconData icon;
  final VoidCallback run;

  /// Other words to find it by.
  final String words;

  bool matches(String query) =>
      '$name $words'.toLowerCase().contains(query.toLowerCase());
}

/// What `/` on an empty line offers.
class NoteCommandMenu extends StatelessWidget {
  const NoteCommandMenu(
      {super.key,
      required this.commands,
      required this.selected,
      required this.onChosen});

  static const width = 240.0;
  static const _itemHeight = 44.0;
  static const maxHeight = _itemHeight * 6 + 8;

  final List<NoteCommand> commands;
  final int selected;
  final ValueChanged<NoteCommand> onChosen;

  @override
  Widget build(BuildContext context) => TextFieldTapRegion(
        child: Material(
          elevation: 8,
          color: NeuColors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints:
                const BoxConstraints(maxWidth: width, maxHeight: maxHeight),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(vertical: 4),
              children: [
                for (final (i, command) in commands.indexed)
                  _Item(
                    command: command,
                    selected: i == selected,
                    onTap: () => onChosen(command),
                  ),
              ],
            ),
          ),
        ),
      );
}

class _Item extends StatefulWidget {
  const _Item(
      {required this.command, required this.selected, required this.onTap});

  final NoteCommand command;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_Item> createState() => _ItemState();
}

class _ItemState extends State<_Item> {
  @override
  void didUpdateWidget(_Item old) {
    super.didUpdateWidget(old);
    if (widget.selected && !old.selected) {
      Scrollable.ensureVisible(context,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
    }
  }

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: widget.selected,
        child: InkWell(
          canRequestFocus: false,
          onTap: widget.onTap,
          child: Container(
            height: NoteCommandMenu._itemHeight,
            color: widget.selected
                ? NeuColors.primary.withValues(alpha: 0.16)
                : null,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                Icon(widget.command.icon,
                    size: 20, color: NeuColors.onSurfaceVariant),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(widget.command.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodyMd
                          .copyWith(color: NeuColors.onSurface)),
                ),
              ],
            ),
          ),
        ),
      );
}
