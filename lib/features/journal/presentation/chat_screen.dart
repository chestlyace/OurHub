import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/error_message.dart';
import '../../../core/providers/couple_provider.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/theme/motion.dart';
import '../../../shared/widgets/confirm.dart';
import '../../../shared/widgets/glass_nav_bar.dart';
import '../../../shared/widgets/neu_button.dart';
import '../../../shared/widgets/neu_card.dart';
import '../../../shared/widgets/pressable.dart';
import '../data/chat_background.dart';
import '../data/chat_providers.dart';
import '../data/chat_sync.dart';
import '../domain/chat_message.dart';
import '../../../shared/dates.dart';
import '../../../shared/widgets/avatar.dart';
import 'widgets/chat_panel.dart';
import 'widgets/chat_search.dart';
import 'widgets/composer.dart';
import 'widgets/message_actions.dart';
import 'widgets/message_list.dart';
import 'widgets/skeleton_bubbles.dart';

/// Whether the part under the message box covers the place of the tab bar.
final composerPanelOpenProvider =
    StateProvider.autoDispose<bool>((ref) => false);

/// The Journal: one conversation between two people.
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, this.keyboardHeight = 0});

  /// Passed in, because the scaffold around it hides this from its content.
  final double keyboardHeight;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  static const _panelWidth = 320.0;
  static const _panelFrom = 1100.0;

  final _list = GlobalKey<MessageListState>();
  final _composer = GlobalKey<ComposerState>();
  ChatMessage? _replyTo;
  ChatMessage? _editing;

  @override
  void initState() {
    super.initState();
    // Right-clicking a message opens our own menu.
    if (kIsWeb) BrowserContextMenu.disableContextMenu();
    _askAboutBattery();
  }

  Future<void> _askAboutBattery() async {
    final notifications = ref.read(chatNotificationsProvider.notifier);
    if (!await notifications.shouldAskAboutBattery() || !mounted) return;
    final allowed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: NeuColors.surfaceContainerHigh,
        title: const Text('Get messages right away'),
        content: const Text(
            'Android saves battery by cutting off apps that are not open. '
            'Allow Twofold to stay connected, so messages are not hours late. '
            'You can change this in Settings.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not now'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (allowed == true) await notifications.askForExemption();
  }

  ChatSync? get _sync => ref.read(chatSyncProvider).valueOrNull;

  void _clearContext() => setState(() => _replyTo = _editing = null);

  Future<bool> _send(Draft draft) async {
    final replyTo = _replyTo;
    _clearContext();
    _list.currentState?.toNewest();
    try {
      // Waits if the journal is still being opened.
      final sync = await ref.read(chatSyncProvider.future);
      await sync!.send(Draft(
        text: draft.text,
        mood: draft.mood,
        images: draft.images,
        voice: draft.voice,
        replyTo: replyTo,
      ));
      return true;
    } catch (e, stack) {
      FlutterError.reportError(
          FlutterErrorDetails(exception: e, stack: stack));
      _say('Could not save this message on your device.');
      if (mounted) setState(() => _replyTo ??= replyTo);
      return false;
    }
  }

  Future<void> _act(ChatMessage message, MessageAction action) async {
    final sync = _sync;
    if (sync == null) return;
    switch (action) {
      case ReactAction(:final emoji):
        await sync.react(message, emoji);
      case ReplyAction():
        _composer.currentState?.closePanel();
        setState(() {
          _replyTo = message;
          _editing = null;
        });
      case EditAction():
        _composer.currentState?.closePanel();
        setState(() {
          _editing = message;
          _replyTo = null;
        });
      case CopyAction():
        await Clipboard.setData(ClipboardData(text: message.text));
        _say('Copied');
      case RetryAction():
        await sync.retry(message);
      case DeleteAction():
        final sent = message.sendError == null;
        final confirmed = await confirmDelete(
          context,
          title: 'Delete message?',
          message: sent
              ? 'It disappears for both of you. This cannot be undone.'
              : 'It was never sent. This cannot be undone.',
        );
        if (!confirmed) return;
        if (_replyTo?.localId == message.localId ||
            _editing?.localId == message.localId) {
          _clearContext();
        }
        await sync.delete(message);
    }
  }

  void _say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(text), duration: const Duration(seconds: 2)));
  }

  Future<void> _showMessage(int id) async {
    try {
      final found = await _list.currentState?.showMessage(id) ?? true;
      if (!found) _say('That message was deleted.');
    } on DioException catch (e) {
      _say(errorMessage(e));
    }
  }

  Future<void> _showDay(DateTime day) async {
    try {
      final id = await _sync?.findDay(day);
      if (id == null) return _say('There is nothing on or after that day.');
      await _showMessage(id);
    } on DioException catch (e) {
      _say(errorMessage(e));
    }
  }

  /// From the bottom on a phone, from the right in a wider window.
  Future<void> _openSide(Widget Function(BuildContext context) build) {
    if (MediaQuery.sizeOf(context).width < wideWindow) {
      return showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        backgroundColor: NeuColors.background,
        builder: (context) => FractionallySizedBox(
          heightFactor: 0.9,
          child: Padding(
            padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom),
            child: build(context),
          ),
        ),
      );
    }
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close',
      barrierColor: Colors.black45,
      transitionDuration: Motion.of(context, Motion.open),
      transitionBuilder: (_, animation, _, child) => SlideTransition(
        position: Tween(begin: const Offset(1, 0), end: Offset.zero).animate(
            CurvedAnimation(parent: animation, curve: Motion.curve)),
        child: child,
      ),
      pageBuilder: (context, _, _) => Align(
        alignment: Alignment.centerRight,
        child: Material(
          color: NeuColors.background,
          child: SizedBox(
            width: 360,
            height: double.infinity,
            child: SafeArea(child: build(context)),
          ),
        ),
      ),
    );
  }

  void _openStreak() => _openSide((context) => ChatPanel(
        onDay: (day) {
          Navigator.pop(context);
          _showDay(day);
        },
        onPhoto: (id) {
          Navigator.pop(context);
          _showMessage(id);
        },
      ));

  void _openSearch() => _openSide((context) => ChatSearch(
        onDay: (day) {
          Navigator.pop(context);
          _showDay(day);
        },
        onMessage: (id) {
          Navigator.pop(context);
          _showMessage(id);
        },
      ));

  @override
  Widget build(BuildContext context) {
    final sync = ref.watch(chatSyncProvider);
    final width = MediaQuery.sizeOf(context).width;
    final panelBeside = width >= _panelFrom;
    final conversation = Column(
      children: [
        _Header(
          onSearch: _openSearch,
          onStreak: panelBeside ? null : _openStreak,
        ),
        Expanded(
          child: _Column(
            child: SizedBox.expand(
              child: switch (sync) {
                AsyncData(:final value?) => MessageList(
                    key: _list,
                    sync: value,
                    builder: (message, highlighted) => MessageTile(
                      message: message,
                      myId: value.myId,
                      highlighted: highlighted,
                      onAction: (action) => _act(message, action),
                      onQuoteTap: () => _showMessage(message.replyToId!),
                    ),
                  ),
                AsyncError(:final error) => _StoreError(
                    error: error,
                    onRetry: () => ref.invalidate(chatSyncProvider),
                  ),
                _ => const SkeletonBubbles(),
              },
            ),
          ),
        ),
        _buildComposer(width < wideWindow),
      ],
    );

    return PopScope(
      canPop: !ref.watch(composerPanelOpenProvider),
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _composer.currentState?.closePanel();
      },
      // Only the messages are on the wallpaper.
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            ColoredBox(
              color: NeuColors.background,
              child: SizedBox(
                width: double.infinity,
                height: MediaQuery.paddingOf(context).top,
              ),
            ),
            Expanded(
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                child: SafeArea(
                  bottom: false,
                  child: Row(
                    children: [
                      Expanded(child: conversation),
                      if (panelBeside)
                        SizedBox(
                          width: _panelWidth,
                          child: Material(
                            color: NeuColors.background,
                            shape: Border(
                                left: BorderSide(
                                    color: NeuColors.surfaceContainer)),
                            child: ChatPanel(
                                onDay: _showDay, onPhoto: _showMessage),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildComposer(bool phone) {
    final media = MediaQuery.of(context);
    // The tab bar is hidden while the keyboard is open. Taking its place as the
    // keyboard rises makes one movement of the two.
    final bar = phone && !ref.watch(composerPanelOpenProvider)
        ? GlassNavBar.height + 12 - widget.keyboardHeight
        : 12.0;
    return Material(
      color: NeuColors.background,
      child: _Column(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
              14, 8, 14, media.padding.bottom + bar.clamp(12, double.infinity)),
          child: Composer(
            key: _composer,
            replyTo: _replyTo,
            editing: _editing,
            onSend: _send,
            onEdit: (text) {
              final message = _editing!;
              _clearContext();
              _sync?.edit(message, text);
            },
            onLongEntry: () => context.push('/journal/new'),
            onPanelChanged: (open) =>
                ref.read(composerPanelOpenProvider.notifier).state = open,
            onCancelContext: _clearContext,
          ),
        ),
      ),
    );
  }
}

/// As wide as reads well, in the middle of what there is.
class _Column extends StatelessWidget {
  const _Column({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: child,
        ),
      );
}

class _Header extends ConsumerWidget {
  const _Header({required this.onSearch, required this.onStreak});

  final VoidCallback onSearch;

  /// Null while the streak is beside the conversation anyway.
  final VoidCallback? onStreak;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final partner = ref.watch(currentPartnerProvider);
    final streak = ref.watch(journalStreakProvider).valueOrNull;
    return Material(
      color: NeuColors.background,
      shape: Border(
          bottom: BorderSide(color: NeuColors.surfaceContainer)),
      child: _Column(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: Pressable(
                  onTap: partner == null
                      ? null
                      : () => context.push('/people/${partner.id}'),
                  child: Row(
                    children: [
                      Avatar(
                          name: partner?.name,
                          color: partner?.favoriteColor,
                          photo: partner?.photo),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              partner?.name ?? 'Your journal',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.headlineSm
                                  .copyWith(color: NeuColors.onSurface),
                            ),
                            _Status(hasPartner: partner != null),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (onStreak case final open?) ...[
                const SizedBox(width: 8),
                Semantics(
                  button: true,
                  label: 'Streak, photos and dates',
                  child: NeuPillButton(
                    onTap: open,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.local_fire_department,
                            size: 18, color: NeuColors.tertiary),
                        if (streak != null) ...[
                          const SizedBox(width: 4),
                          Text(
                            '${streak.currentStreak}',
                            style: AppTextStyles.bodyMd.copyWith(
                              color: NeuColors.onSurface,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 4),
              IconButton(
                onPressed: onSearch,
                tooltip: 'Search',
                icon: const Icon(Icons.search),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Status extends ConsumerWidget {
  const _Status({required this.hasPartner});

  final bool hasPartner;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final presence = ref.watch(chatConnectionProvider);
    final (text, active) = switch (presence) {
      ChatPresence(waiting: true) => ('waiting for connection', false),
      _ when !hasPartner => ('waiting for your partner to join', false),
      ChatPresence(typing: true) => ('typing…', true),
      ChatPresence(online: true) => ('online', false),
      ChatPresence(:final lastSeen?) => (
          'last seen ${_lastSeen(lastSeen)}',
          false
        ),
      _ => ('', false),
    };
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppTextStyles.bodyMd.copyWith(
        fontSize: 13,
        color: active ? NeuColors.primary : NeuColors.onSurfaceVariant,
      ),
    );
  }

  static String _lastSeen(DateTime time) {
    final day = formatDay(time);
    final shown = day == 'Today' || day == 'Yesterday' ? day.toLowerCase() : day;
    return '$shown at ${formatTime(time)}';
  }
}

/// The browser refused to store anything, for example in a private window.
class _StoreError extends StatelessWidget {
  const _StoreError({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    debugPrint('Could not open the chat store: $error');
    return Center(
      child: NeuCard(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Could not open the journal on this device.'),
            const SizedBox(height: 12),
            TextButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}
