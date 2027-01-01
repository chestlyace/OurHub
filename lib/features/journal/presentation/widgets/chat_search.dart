import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/theme/app_theme.dart';
import '../../../../shared/widgets/neu_well.dart';
import '../../data/chat_providers.dart';
import '../../domain/chat_message.dart';
import '../../domain/describe.dart';
import '../../../../shared/dates.dart';
import 'chat_panel.dart';
import 'emoji_text.dart';

/// Finds messages by their text or date. Searches this device first, then the
/// server for what was never loaded here.
class ChatSearch extends ConsumerStatefulWidget {
  const ChatSearch({super.key, required this.onMessage, required this.onDay});

  final void Function(int messageId) onMessage;
  final void Function(DateTime day) onDay;

  @override
  ConsumerState<ChatSearch> createState() => _ChatSearchState();
}

class _ChatSearchState extends ConsumerState<ChatSearch> {
  final _text = TextEditingController();
  Timer? _wait;
  List<ChatMessage>? _results;
  bool _onlyHere = false;

  @override
  void dispose() {
    _wait?.cancel();
    _text.dispose();
    super.dispose();
  }

  void _changed(String text) {
    _wait?.cancel();
    if (text.trim().isEmpty) return setState(() => _results = null);
    _wait = Timer(const Duration(milliseconds: 250), _search);
  }

  Future<void> _search() async {
    final text = _text.text.trim();
    bool outdated() => !mounted || text != _text.text.trim();

    final here = [
      for (final message
          in await ref.read(chatStoreProvider).search(text))
        if (message.id != null) message,
    ];
    if (outdated()) return;
    setState(() {
      _results = here;
      _onlyHere = false;
    });
    try {
      final found = await ref.read(chatApiProvider).search(text);
      if (outdated()) return;
      final all = {
        for (final message in found.map(ChatMessage.fromJson))
          message.id!: message,
        // May have changes that are still on their way.
        for (final message in here) message.id!: message,
      };
      setState(() => _results =
          all.values.toList()..sort((a, b) => b.id!.compareTo(a.id!)));
    } on DioException {
      if (!outdated()) setState(() => _onlyHere = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final results = _results;
    final partner = AppTextStyles.labelCaps
        .copyWith(color: NeuColors.onSurfaceVariant, letterSpacing: 0);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: NeuWell(
            borderRadius: 24,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _text,
              autofocus: true,
              onChanged: _changed,
              textInputAction: TextInputAction.search,
              style:
                  AppTextStyles.bodyLg.copyWith(color: NeuColors.onSurface),
              decoration: const InputDecoration(
                hintText: 'Search messages',
                border: InputBorder.none,
                icon: Icon(Icons.search, size: 20),
              ),
            ),
          ),
        ),
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 24),
          leading: const Icon(Icons.calendar_today, size: 20),
          title: const Text('Jump to a date'),
          onTap: () async {
            final day = await pickDay(context);
            if (day != null) widget.onDay(day);
          },
        ),
        if (_onlyHere)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
            child: Text(
              "You're offline, so only messages on this device are searched.",
              style: partner,
            ),
          ),
        Expanded(
          child: results == null
              ? const SizedBox.shrink()
              : results.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text('No messages found',
                          style: AppTextStyles.bodyMd
                              .copyWith(color: NeuColors.onSurfaceVariant)),
                    )
                  : ListView.builder(
                      itemCount: results.length,
                      itemBuilder: (_, i) {
                        final message = results[i];
                        return ListTile(
                          contentPadding:
                              const EdgeInsets.symmetric(horizontal: 24),
                          title: EmojiText(
                            describe(message),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.bodyMd
                                .copyWith(color: NeuColors.onSurface),
                          ),
                          subtitle: Text(
                            '${message.authorName ?? ''} · '
                            '${formatDay(message.createdAt)}, '
                            '${formatTime(message.createdAt)}',
                            style: partner,
                          ),
                          onTap: () => widget.onMessage(message.id!),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}
