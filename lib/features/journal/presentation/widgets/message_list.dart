import 'dart:async';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../routing/app_lock.dart';
import '../../../../shared/theme/app_theme.dart';
import '../../../../shared/theme/motion.dart';
import '../../../../shared/widgets/loaded.dart';
import '../../../../shared/widgets/neu_button.dart';
import '../../../../shared/widgets/neu_card.dart';
import '../../data/chat_providers.dart';
import '../../data/chat_sync.dart';
import '../../domain/chat_message.dart';
import '../../../../shared/dates.dart';
import 'skeleton_bubbles.dart';

typedef MessageBuilder = Widget Function(ChatMessage message, bool highlighted);

/// The conversation, newest at the bottom.
///
/// The list is two slivers that meet at an anchor message: older ones grow
/// upwards from it and newer ones downwards. So whatever arrives, nothing that
/// is being read moves, and no heights need to be known.
class MessageList extends ConsumerStatefulWidget {
  const MessageList({super.key, required this.sync, required this.builder});

  final ChatSync sync;
  final MessageBuilder builder;

  @override
  ConsumerState<MessageList> createState() => MessageListState();
}

class MessageListState extends ConsumerState<MessageList> {
  static const _window = 100;

  /// How close to the end counts as being there.
  static const _endDistance = 48.0;

  final _center = GlobalKey();
  final _scroll = ScrollController();
  StreamSubscription<List<ChatMessage>>? _subscription;
  StreamSubscription<bool>? _loadedSubscription;
  List<ChatMessage>? _messages;
  bool _loaded = false;
  int _limit = _window;

  /// Everything after this message is in the lower sliver.
  String? _anchor;

  /// Keeps the newest message in view, until the user scrolls away from it.
  bool _following = true;
  bool _scrollingItself = false;
  double? _end;
  double? _height;
  bool _loadingOlder = false;
  bool _olderFailed = false;
  bool _complete = false;
  String? _highlighted;
  Timer? _highlightTimer;
  late AppLock _lock;

  @override
  void initState() {
    super.initState();
    _lock = ref.read(appLockProvider);
    _lock.inUse.addListener(_markRead);
    _start();
  }

  @override
  void didUpdateWidget(MessageList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sync != widget.sync) _start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Another tab was opened, or this one again.
    Visibility.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) => _markRead());
  }

  @override
  void dispose() {
    _lock.inUse.removeListener(_markRead);
    _subscription?.cancel();
    _loadedSubscription?.cancel();
    _highlightTimer?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _start() {
    _complete = false;
    _loadedSubscription?.cancel();
    _loadedSubscription = widget.sync.store
        .watchLoaded()
        .listen((loaded) => setState(() => _loaded = loaded));
    _watch(_window);
  }

  void _watch(int limit) {
    _limit = limit;
    _subscription?.cancel();
    _subscription = widget.sync.store.watchNewest(limit).listen(_show);
  }

  void _show(List<ChatMessage> messages) {
    final old = _messages;
    final arrived = messages.isNotEmpty &&
        messages.last.localId != old?.lastOrNull?.localId;
    setState(() {
      _messages = messages;
      _anchor = _keepAnchor(old, messages);
    });
    if (arrived && old != null && _following) _toEnd();
    _markRead();
  }

  /// The anchor itself, or the nearest older message if it was deleted.
  String? _keepAnchor(List<ChatMessage>? old, List<ChatMessage> messages) {
    final here = {for (final message in messages) message.localId};
    if (here.contains(_anchor)) return _anchor;
    final index = old?.indexWhere((m) => m.localId == _anchor) ?? -1;
    for (var i = index; i >= 0; i--) {
      if (here.contains(old![i].localId)) return old[i].localId;
    }
    return messages.lastOrNull?.localId;
  }

  void _toEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || !_scroll.hasClients) return;
      final position = _scroll.position;
      if (!Motion.isReduced(context)) {
        _scrollingItself = true;
        await position.animateTo(position.minScrollExtent,
            duration: Motion.open, curve: Motion.curve);
        _scrollingItself = false;
        // Scrolled away meanwhile, or closed.
        if (!mounted || !_following) return;
      }
      // The end may have moved on while going there.
      _jumpTo(position.minScrollExtent);
    });
  }

  /// Without taking it for the user scrolling.
  void _jumpTo(double offset) {
    _scrollingItself = true;
    _scroll.jumpTo(offset);
    _scrollingItself = false;
  }

  /// Shows the newest message.
  void toNewest() {
    final messages = _messages;
    if (messages == null || messages.isEmpty || !_scroll.hasClients) return;
    _following = true;
    final position = _scroll.position;
    if (position.pixels - position.minScrollExtent <
        position.viewportDimension) {
      setState(() {});
      _toEnd();
    } else {
      setState(() => _anchor = messages.last.localId);
      _jumpTo(0);
      if (_limit > _window) _watch(_window);
    }
    _markRead();
  }

  /// Shows message [id] with those around it, and marks it for a moment.
  /// False if it no longer exists.
  Future<bool> showMessage(int id) async {
    final sync = widget.sync;
    await sync.findMessage(id);
    final wanted = await sync.store.countFrom(id) + _window ~/ 2;
    if (!mounted) return false;
    final messages = await sync.store.newest(max(wanted, _limit));
    if (!mounted) return false;
    final index = messages.indexWhere((m) => m.id == id);
    if (index < 0) return false;

    final target = messages[index].localId;
    setState(() {
      _messages = messages;
      _anchor = target;
      _following = false;
      _highlighted = target;
    });
    _watch(max(wanted, _limit));
    _jumpTo(0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final position = _scroll.position;
      _jumpTo(max(
          position.minScrollExtent, -position.viewportDimension * 0.55));
      _updateFollowing();
    });
    _highlightTimer?.cancel();
    _highlightTimer = Timer(const Duration(milliseconds: 1600),
        () => setState(() => _highlighted = null));
    return true;
  }

  void _updateFollowing() {
    final position = _scroll.position;
    final following =
        position.pixels <= position.minScrollExtent + _endDistance;
    if (following == _following) return;
    setState(() => _following = following);
    _markRead();
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth != 0 || _scrollingItself) return false;
    if (notification is ScrollUpdateNotification ||
        notification is ScrollEndNotification) {
      _updateFollowing();
    }
    return false;
  }

  /// The newest message became higher, for example through a reaction, or the
  /// keyboard opened. Scrolling is reported here too, and must not be undone.
  bool _onMetrics(ScrollMetricsNotification notification) {
    if (notification.depth != 0) return false;
    final metrics = notification.metrics;
    final changed = metrics.minScrollExtent != _end ||
        metrics.viewportDimension != _height;
    _end = metrics.minScrollExtent;
    _height = metrics.viewportDimension;
    if (changed &&
        _following &&
        !_scrollingItself &&
        metrics.pixels > metrics.minScrollExtent) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_following || _scrollingItself) return;
        if (_scroll.position.isScrollingNotifier.value) return;
        _jumpTo(_scroll.position.minScrollExtent);
      });
    }
    return false;
  }

  void _markRead() {
    if (!mounted || !_following || !_lock.inUse.value) return;
    if (!Visibility.of(context)) return;
    final newest = _messages?.reversed.where((m) => m.id != null).firstOrNull;
    if (newest != null) widget.sync.markRead(newest.id!).ignore();
  }

  Future<void> _loadOlder() async {
    if (_loadingOlder) return;
    final shown = _messages?.length ?? 0;
    if (shown >= _limit) return _watch(_limit + _window);
    if (_complete) return;
    _loadingOlder = true;
    _olderFailed = false;
    try {
      // Room for the page that is about to be stored.
      _watch(shown + _window);
      if (!await widget.sync.loadOlder() && mounted) {
        setState(() => _complete = true);
      }
    } on DioException {
      if (mounted) setState(() => _olderFailed = true);
    } finally {
      _loadingOlder = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(chatConnectionProvider.select((c) => c.connected),
        (_, connected) {
      if (connected && _olderFailed) _loadOlder();
    });
    final messages = _messages;
    if (messages == null || (messages.isEmpty && !_loaded)) {
      return const SkeletonBubbles();
    }
    if (messages.isEmpty) return const _Empty();

    final anchor = messages.indexWhere((m) => m.localId == _anchor);
    return FadeIn(
      child: Stack(
        children: [
          NotificationListener<ScrollMetricsNotification>(
            onNotification: _onMetrics,
            child: NotificationListener<ScrollNotification>(
              onNotification: _onScroll,
              child: CustomScrollView(
                controller: _scroll,
                reverse: true,
                center: _center,
                physics: const ClampingScrollPhysics(),
                slivers: [
                  _sliver(
                    messages,
                    count: messages.length - 1 - anchor,
                    at: (i) => anchor + 1 + i,
                    indexOf: (position) => position - anchor - 1,
                  ),
                  _sliver(
                    messages,
                    key: _center,
                    count: anchor + 1,
                    at: (i) => anchor - i,
                    indexOf: (position) => anchor - position,
                  ),
                  SliverToBoxAdapter(child: _buildOldest()),
                ],
              ),
            ),
          ),
          if (!_following)
            Positioned(right: 12, bottom: 12, child: _ToNewest(onTap: toNewest)),
        ],
      ),
    );
  }

  Widget _sliver(
    List<ChatMessage> messages, {
    Key? key,
    required int count,
    required int Function(int index) at,
    required int Function(int position) indexOf,
  }) {
    return SliverList.builder(
      key: key,
      itemCount: count,
      findChildIndexCallback: (key) {
        final id = (key as ValueKey<String>).value;
        final index = indexOf(messages.indexWhere((m) => m.localId == id));
        return index >= 0 && index < count ? index : null;
      },
      itemBuilder: (context, i) {
        final position = at(i);
        if (position < 15) {
          WidgetsBinding.instance
              .addPostFrameCallback((_) {
            if (mounted && !_olderFailed) _loadOlder();
          });
        }
        final message = messages[position];
        final older = position == 0 ? null : messages[position - 1];
        return _Row(
          key: ValueKey(message.localId),
          message: message,
          // Only the message before matters, so a new one never changes the
          // height of those that are there.
          newDay: older == null ||
              !sameDay(older.createdAt.toLocal(), message.createdAt.toLocal()),
          newAuthor: older?.authorId != message.authorId,
          child: widget.builder(message, message.localId == _highlighted),
        );
      },
    );
  }

  Widget _buildOldest() {
    if (_olderFailed) {
      return Center(
        child: TextButton(
          onPressed: _loadOlder,
          style: TextButton.styleFrom(
              backgroundColor: NeuColors.surfaceContainerLow),
          child: const Text('Could not load older messages. Try again'),
        ),
      );
    }
    return const SizedBox(height: 16);
  }
}

class _Row extends StatelessWidget {
  const _Row({
    super.key,
    required this.message,
    required this.newDay,
    required this.newAuthor,
    required this.child,
  });

  final ChatMessage message;
  final bool newDay;
  final bool newAuthor;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          if (newDay)
            Container(
              margin: const EdgeInsets.only(top: 16, bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: NeuColors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(9999),
              ),
              child: Text(
                formatDay(message.createdAt),
                style: AppTextStyles.labelCaps.copyWith(
                    color: NeuColors.onSurfaceVariant, letterSpacing: 0),
              ),
            ),
          Padding(
            padding: EdgeInsets.only(top: newAuthor && !newDay ? 10 : 3),
            child: child,
          ),
        ],
      );
}

class _ToNewest extends ConsumerWidget {
  const _ToNewest({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(chatUnreadProvider).valueOrNull ?? 0;
    return Badge(
      isLabelVisible: unread > 0,
      label: ExcludeSemantics(child: Text('$unread')),
      backgroundColor: NeuColors.primary,
      textColor: NeuColors.onPrimary,
      child: NeuButton(
        onTap: onTap,
        label:
            unread == 0 ? 'Go to the newest message' : '$unread new messages',
        color: NeuColors.surfaceContainerHigh,
        child: Icon(Icons.keyboard_arrow_down,
            color: NeuColors.onSurface),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: NeuCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.auto_stories_outlined,
                    size: 56,
                    color: NeuColors.onSurfaceVariant.withValues(alpha: 0.4)),
                const SizedBox(height: 16),
                Text(
                  'This is the start of your journal',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.headlineSm
                      .copyWith(color: NeuColors.onSurfaceVariant),
                ),
                const SizedBox(height: 8),
                Text(
                  'Say good morning. When you both write on a day, your streak grows.',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.bodyMd
                      .copyWith(color: NeuColors.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ),
      );
}
