import 'package:flutter/material.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/telegram/widgets/tg_avatar.dart';
import 'package:watchtower/modules/telegram/widgets/tg_logs_sheet.dart';
import 'package:watchtower/modules/telegram/widgets/tg_media.dart';
import 'package:watchtower/modules/telegram/widgets/tg_message_bubble.dart';
import 'package:watchtower/modules/telegram/widgets/tg_profile_sheet.dart';
import 'package:watchtower/modules/telegram/widgets/tg_shimmer.dart';
import 'package:watchtower/services/telegram/telegram_client.dart';

/// One Telegram chat, with real message bubbles.
///
/// The app reads the chat through the local bridge and plays any file through
/// it too, so nothing is downloaded before the user asks for it. The media tab
/// keeps the old "browse the files of this channel" behaviour one tap away.
class TelegramChatScreen extends StatefulWidget {
  const TelegramChatScreen({
    super.key,
    required this.client,
    required this.dialog,
  });

  final TelegramClient client;
  final TelegramDialog dialog;

  @override
  State<TelegramChatScreen> createState() => _TelegramChatScreenState();
}

class _TelegramChatScreenState extends State<TelegramChatScreen> {
  static const _pageSize = 40;

  final _messages = <TelegramMessage>[];
  final _scroll = ScrollController();
  bool _busy = true;
  bool _loadingMore = false;
  bool _endReached = false;
  bool _showMedia = false;
  String? _error;

  TelegramChannel get _channel => widget.dialog.toChannel();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_maybeLoadMore);
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final page = await widget.client.messages(_channel, limit: _pageSize);
      if (!mounted) return;
      setState(() {
        _messages
          ..clear()
          ..addAll(page);
        _endReached = page.length < _pageSize;
        _busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = describeTelegramError(e);
        _busy = false;
      });
    }
  }

  void _maybeLoadMore() {
    // The list is reversed: the top of the screen is the end of the scroll.
    if (_scroll.hasClients && _scroll.position.pixels > 240) {
      _loadMore();
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _endReached || _messages.isEmpty) return;
    setState(() => _loadingMore = true);
    try {
      final page = await widget.client.messages(
        _channel,
        limit: _pageSize,
        offsetId: _messages.last.id,
      );
      if (!mounted) return;
      setState(() {
        _messages.addAll(page);
        _endReached = page.length < _pageSize;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(describeTelegramError(e))));
    }
  }

  void _openProfile() {
    showTgProfileSheet(
      context,
      dialog: widget.dialog,
      client: widget.client,
      messageCount: _messages.length,
    );
  }

  @override
  Widget build(BuildContext context) {
    final dialog = widget.dialog;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: InkWell(
          onTap: _openProfile,
          child: Row(
            children: [
              TgAvatar(
                title: dialog.title,
                url: dialog.hasPhoto ? widget.client.avatarUrl(dialog) : null,
                size: 38,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            dialog.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (dialog.verified)
                          const Padding(
                            padding: EdgeInsets.only(left: 4),
                            child: Icon(
                              Broken.verify,
                              size: 15,
                              color: Color(0xFF65AADD),
                            ),
                          ),
                      ],
                    ),
                    Text(
                      tgChatSubtitle(dialog),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          IconButton(
            tooltip: _showMedia ? 'Messages' : 'Media',
            onPressed: () => setState(() => _showMedia = !_showMedia),
            icon: Icon(_showMedia ? Broken.message : Broken.gallery),
          ),
          PopupMenuButton<String>(
            onSelected: (value) {
              switch (value) {
                case 'profile':
                  _openProfile();
                case 'refresh':
                  _load();
                case 'logs':
                  showTgLogsSheet(context, widget.client);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'profile', child: Text('Profile')),
              PopupMenuItem(value: 'refresh', child: Text('Refresh')),
              PopupMenuItem(value: 'logs', child: Text('Bridge logs')),
            ],
          ),
        ],
      ),
      body: _showMedia
          ? _MediaGrid(client: widget.client, dialog: dialog)
          : _buildChat(),
    );
  }

  Widget _buildChat() {
    if (_busy) return const TgMediaSkeleton();
    final error = _error;
    if (error != null) {
      return _ChatMessage(
        icon: Broken.warning_2,
        title: 'Cannot read this chat',
        message: error,
        action: _load,
      );
    }
    if (_messages.isEmpty) {
      return const _ChatMessage(
        icon: Broken.sms,
        title: 'No message yet',
        message: 'This chat has no message the account can read.',
      );
    }

    final items = _timeline();
    final showSender = widget.dialog.isGroup;

    return ListView.builder(
      controller: _scroll,
      reverse: true,
      padding: const EdgeInsets.only(bottom: 12),
      itemCount: items.length + (_endReached ? 0 : 1),
      itemBuilder: (context, index) {
        if (!_endReached && index == items.length) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: _loadingMore
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : TextButton(
                      onPressed: _loadMore,
                      child: const Text('Load earlier messages'),
                    ),
            ),
          );
        }
        final item = items[items.length - 1 - index];
        if (item is String) return TgDateChip(label: item);
        final message = item as _BubbleItem;
        return TgMessageBubble(
          message: message.message,
          client: widget.client,
          channel: _channel,
          showSender: showSender,
          first: message.first,
          last: message.last,
        );
      },
    );
  }

  /// Flattens the page into bubbles plus day separators, oldest first.
  List<Object> _timeline() {
    final chronological = _messages.reversed.toList(growable: false);
    final items = <Object>[];
    DateTime? day;
    for (var i = 0; i < chronological.length; i++) {
      final message = chronological[i];
      final date = DateTime(
        message.date.year,
        message.date.month,
        message.date.day,
      );
      if (day == null || date != day) {
        items.add(tgDayLabel(message.date));
        day = date;
      }
      final previous = i > 0 ? chronological[i - 1] : null;
      final next = i + 1 < chronological.length ? chronological[i + 1] : null;
      final first =
          previous == null ||
          previous.senderId != message.senderId ||
          previous.date.difference(message.date).inMinutes.abs() > 5;
      final last =
          next == null ||
          next.senderId != message.senderId ||
          next.date.difference(message.date).inMinutes.abs() > 5;
      items.add(_BubbleItem(message: message, first: first, last: last));
    }
    return items;
  }
}

class _BubbleItem {
  const _BubbleItem({
    required this.message,
    required this.first,
    required this.last,
  });

  final TelegramMessage message;
  final bool first;
  final bool last;
}

/// Subtitle under the chat name: @username, member count or chat type.
String tgChatSubtitle(TelegramDialog dialog) {
  final parts = <String>[
    switch (dialog.kind) {
      'channel' => 'Channel',
      'group' => 'Group',
      'chat' => 'Group',
      'bot' => 'Bot',
      'self' => 'Your cloud storage',
      _ => 'Chat',
    },
    if (dialog.members > 0) '${_compact(dialog.members)} members',
    if (dialog.username.isNotEmpty) '@${dialog.username}',
  ];
  return parts.join(' • ');
}

String _compact(int value) {
  if (value < 1000) return '$value';
  if (value < 1000000) return '${(value / 1000).toStringAsFixed(1)}K';
  return '${(value / 1000000).toStringAsFixed(1)}M';
}

/// The files of the chat, newest first: the old channel browser, kept as a tab.
class _MediaGrid extends StatefulWidget {
  const _MediaGrid({required this.client, required this.dialog});

  final TelegramClient client;
  final TelegramDialog dialog;

  @override
  State<_MediaGrid> createState() => _MediaGridState();
}

class _MediaGridState extends State<_MediaGrid> {
  static const _pageSize = 60;

  final _items = <TelegramMedia>[];
  bool _busy = true;
  bool _loadingMore = false;
  bool _endReached = false;
  String? _error;

  TelegramChannel get _channel => widget.dialog.toChannel();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final items = await widget.client.files(_channel, limit: _pageSize);
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(items);
        _endReached = items.length < _pageSize;
        _busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = describeTelegramError(e);
        _busy = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _endReached || _items.isEmpty) return;
    setState(() => _loadingMore = true);
    try {
      final items = await widget.client.files(
        _channel,
        limit: _pageSize,
        offsetId: _items.last.messageId,
      );
      if (!mounted) return;
      setState(() {
        _items.addAll(items);
        _endReached = items.length < _pageSize;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_busy) return const TgMediaSkeleton();
    final error = _error;
    if (error != null) {
      return _ChatMessage(
        icon: Broken.warning_2,
        title: 'Cannot list the media',
        message: error,
        action: _load,
      );
    }
    if (_items.isEmpty) {
      return const _ChatMessage(
        icon: Broken.gallery,
        title: 'No media',
        message: 'This chat has no photo, video or file.',
      );
    }

    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification.metrics.extentAfter < 400) _loadMore();
        return false;
      },
      child: GridView.builder(
        padding: const EdgeInsets.all(8),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          mainAxisSpacing: 4,
          crossAxisSpacing: 4,
        ),
        itemCount: _items.length,
        itemBuilder: (context, index) {
          final media = _items[index];
          return GestureDetector(
            onTap: () => tgOpenMedia(context, widget.client, _channel, media),
            onLongPress: () =>
                tgDownloadMedia(context, widget.client, _channel, media),
            child: Stack(
              fit: StackFit.expand,
              children: [
                TgThumb(
                  url: tgThumbUrl(widget.client, _channel, media),
                  size: 200,
                  icon: tgMediaIcon(media),
                  radius: 6,
                ),
                if (media.kind == TelegramMediaKind.video)
                  const Center(
                    child: Icon(Broken.play, color: Colors.white, size: 26),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ChatMessage extends StatelessWidget {
  const _ChatMessage({
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final VoidCallback? action;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 44, color: scheme.primary),
            const SizedBox(height: 14),
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (action != null) ...[
              const SizedBox(height: 18),
              FilledButton.tonal(onPressed: action, child: const Text('Retry')),
            ],
          ],
        ),
      ),
    );
  }
}
