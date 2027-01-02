import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/dates.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/theme/motion.dart';
import '../../../shared/widgets/pressable.dart';
import '../../../shared/widgets/tick.dart';
import '../data/notes_providers.dart';
import '../domain/note_page.dart';
import 'note_format.dart';

/// An open task outside its page: it can be ticked, and opens the page.
class TaskRow extends ConsumerStatefulWidget {
  const TaskRow(
      {super.key, required this.page, required this.task, required this.onOpen});

  final NotePage page;
  final NoteTask task;
  final VoidCallback onOpen;

  @override
  ConsumerState<TaskRow> createState() => _TaskRowState();
}

class _TaskRowState extends ConsumerState<TaskRow> {
  /// Shows the check while the row leaves the list.
  bool _ticked = false;

  @override
  void didUpdateWidget(TaskRow old) {
    super.didUpdateWidget(old);
    // It is back, or was never saved.
    if (!identical(old.task, widget.task)) _ticked = false;
  }

  @override
  Widget build(BuildContext context) {
    final TaskRow(:page, :task, :onOpen) = widget;
    final name = task.text.isEmpty ? 'Task' : task.text;
    final small = AppTextStyles.bodyMd
        .copyWith(fontSize: 12, color: NeuColors.onSurfaceVariant);
    void tick() {
      if (_ticked) return;
      setState(() => _ticked = true);
      lightTap();
      final sync = ref.read(notesSyncProvider);
      sync?.tick(page, task, done: true);
      showUndo(context, 'Done: $name',
          () => sync?.tick(page, task, done: false));
    }

    return Row(
      children: [
        Semantics(
          container: true,
          checked: _ticked,
          label: name,
          onTap: tick,
          excludeSemantics: true,
          child: Pressable(onTap: tick, child: Tick(done: _ticked)),
        ),
        Expanded(
          child: Pressable(
            onTap: onOpen,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.bodyMd
                              .copyWith(color: NeuColors.onSurface)),
                      Text(page.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: small),
                    ],
                  ),
                ),
                if (task.due case final due?) ...[
                  const SizedBox(width: 8),
                  Text(
                    dueLabel(due, hasTime: task.hasTime),
                    style: small.copyWith(
                        color: daysUntil(due) < 0
                            ? NeuColors.error
                            : NeuColors.tertiary),
                  ),
                ],
                const SizedBox(width: 8),
                PersonAvatar(task.personId, size: 20),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
