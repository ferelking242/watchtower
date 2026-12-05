import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/telegram/telegram_chat_screen.dart';
import 'package:watchtower/modules/telegram/telegram_login_view.dart';
import 'package:watchtower/modules/telegram/telegram_setup_view.dart';
import 'package:watchtower/modules/telegram/widgets/tg_avatar.dart';
import 'package:watchtower/modules/telegram/widgets/tg_chat_row.dart';
import 'package:watchtower/modules/telegram/widgets/tg_logs_sheet.dart';
import 'package:watchtower/modules/telegram/widgets/tg_shimmer.dart';
import 'package:watchtower/modules/telegram/widgets/telegram_widgets.dart';
import 'package:watchtower/services/telegram/telegram_client.dart';
import 'package:watchtower/services/torrent_server.dart';

/// Telegram as a content source, painted like the real app.
///
/// The screen drives the MTProto session owned by the bundled Go server: first
/// the API credentials, then a bot token or a phone login, then the chat list
/// of the account. Everything is streamed by that local server, so this screen
/// never touches a file itself.
class TelegramScreen extends StatefulWidget {
  const TelegramScreen({super.key});

  @override
  State<TelegramScreen> createState() => _TelegramScreenState();
}

class _TelegramScreenState extends State<TelegramScreen> {
  TelegramClient? _client;
  TelegramStatus? _status;
  List<TelegramDialog> _dialogs = const [];
  bool _busy = true;
  String? _error;
  final _search = TextEditingController();
  bool _searching = false;
  String _query = '';
  String _folder = 'all';

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  @override
  void dispose() {
    _search.dispose();
    _client?.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final base = await MTorrentServer().ensureRunning();
      final previous = _client;
      final client = TelegramClient(baseUrl: base);
      _client = client;
      previous?.dispose();

      final status = await client.status();
      final dialogs = status.authorized
          ? await client.dialogs()
          : const <TelegramDialog>[];
      if (!mounted) return;
      setState(() {
        _status = status;
        _dialogs = dialogs;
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

  Future<void> _signOut() async {
    final client = _client;
    if (client == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out of Telegram?'),
        content: const Text(
          'The session is deleted from this device. Your API credentials are '
          'kept, so you can sign in again without creating a new application.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await client.logout();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(describeTelegramError(e))));
      }
    }
    await _bootstrap();
  }

  Future<void> _showLogs() async {
    final client = _client;
    if (client == null) return;
    await showTgLogsSheet(context, client);
  }

  void _openChat(TelegramDialog dialog) {
    final client = _client;
    if (client == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TelegramChatScreen(client: client, dialog: dialog),
      ),
    );
  }

  void _toggleSearch() {
    setState(() {
      _searching = !_searching;
      if (!_searching) {
        _search.clear();
        _query = '';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    return Scaffold(
      appBar: _searching ? _searchBar() : _header(status),
      body: _buildBody(status),
    );
  }

  AppBar _searchBar() {
    return AppBar(
      leading: IconButton(
        tooltip: 'Close search',
        onPressed: _toggleSearch,
        icon: const Icon(Broken.arrow_left),
      ),
      titleSpacing: 0,
      title: TextField(
        controller: _search,
        autofocus: true,
        onChanged: (value) => setState(() => _query = value),
        textInputAction: TextInputAction.search,
        decoration: const InputDecoration(
          hintText: 'Search chats',
          border: InputBorder.none,
        ),
      ),
      actions: [
        if (_query.isNotEmpty)
          IconButton(
            tooltip: 'Clear',
            onPressed: () {
              _search.clear();
              setState(() => _query = '');
            },
            icon: const Icon(Broken.close_circle),
          ),
      ],
    );
  }

  AppBar _header(TelegramStatus? status) {
    final canGoBack = context.canPop();
    final authorized = status?.authorized ?? false;
    final name = status == null
        ? ''
        : (status.name.isNotEmpty
              ? status.name
              : (status.username.isNotEmpty ? '@${status.username}' : ''));
    return AppBar(
      leading: canGoBack
          ? IconButton(
              tooltip: 'Back',
              onPressed: () => context.pop(),
              icon: const Icon(Broken.arrow_left),
            )
          : null,
      titleSpacing: canGoBack ? 0 : 16,
      title: Row(
        children: [
          TgAvatar(title: name.isEmpty ? 'Telegram' : name, size: 36),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Telegram',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                Text(
                  authorized
                      ? '${_dialogs.length} chat${_dialogs.length == 1 ? '' : 's'}'
                            '${name.isEmpty ? '' : ' • $name'}'
                      : (status?.bot == true ? 'Bot account' : 'Not signed in'),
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
      actions: [
        if (authorized)
          IconButton(
            tooltip: 'Search',
            onPressed: _toggleSearch,
            icon: const Icon(Broken.search_normal),
          ),
        PopupMenuButton<String>(
          onSelected: (value) {
            switch (value) {
              case 'refresh':
                _bootstrap();
              case 'logs':
                _showLogs();
              case 'signout':
                _signOut();
            }
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'refresh', child: Text('Refresh')),
            const PopupMenuItem(value: 'logs', child: Text('Bridge logs')),
            if (authorized)
              const PopupMenuItem(value: 'signout', child: Text('Sign out')),
          ],
        ),
      ],
    );
  }

  Widget _buildBody(TelegramStatus? status) {
    if (_busy) return const TgChannelSkeleton();
    final error = _error;
    if (error != null) {
      return _MessageView(
        icon: Broken.warning_2,
        title: 'Telegram is unavailable',
        message: error,
        actionLabel: 'Retry',
        onAction: _bootstrap,
      );
    }
    if (status == null) {
      return _MessageView(
        icon: Broken.warning_2,
        title: 'Telegram is unavailable',
        message: 'The local server did not answer.',
        actionLabel: 'Retry',
        onAction: _bootstrap,
      );
    }
    if (!status.configured) {
      return TelegramSetupView(client: _client!, onSaved: _bootstrap);
    }
    if (!status.authorized) {
      return TelegramLoginView(client: _client!, onSignedIn: _bootstrap);
    }
    return _buildChatList();
  }

  List<TelegramDialog> get _visible {
    final query = _query.trim().toLowerCase();
    final filtered = _dialogs
        .where((d) {
          final inFolder = switch (_folder) {
            'channels' => d.kind == 'channel',
            'groups' => d.isGroup,
            'chats' => d.isPerson,
            'bots' => d.kind == 'bot',
            _ => true,
          };
          if (!inFolder) return false;
          if (query.isEmpty) return true;
          return d.title.toLowerCase().contains(query) ||
              d.username.toLowerCase().contains(query) ||
              d.lastText.toLowerCase().contains(query);
        })
        .toList(growable: false);

    final sorted = [...filtered];
    sorted.sort((a, b) {
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      final ad = a.lastDate ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bd = b.lastDate ?? DateTime.fromMillisecondsSinceEpoch(0);
      return bd.compareTo(ad);
    });
    return sorted;
  }

  Widget _buildChatList() {
    final visible = _visible;
    return RefreshIndicator(
      onRefresh: _bootstrap,
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: _buildFolders()),
          if (visible.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _MessageView(
                icon: Broken.sms,
                title: _dialogs.isEmpty ? 'No chat yet' : 'No match',
                message: _dialogs.isEmpty
                    ? 'Join channels or start a chat in Telegram, then pull '
                          'down to refresh. Only what this account can read is '
                          'listed.'
                    : 'Nothing matches "$_query" in this folder.',
              ),
            )
          else
            SliverList.builder(
              itemCount: visible.length,
              itemBuilder: (context, index) {
                final dialog = visible[index];
                return TgChatRow(
                  dialog: dialog,
                  client: _client!,
                  onTap: () => _openChat(dialog),
                );
              },
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }

  Widget _buildFolders() {
    final folders = <(String, String, int)>[
      ('all', 'All', _dialogs.length),
      (
        'channels',
        'Channels',
        _dialogs.where((d) => d.kind == 'channel').length,
      ),
      ('groups', 'Groups', _dialogs.where((d) => d.isGroup).length),
      ('chats', 'Chats', _dialogs.where((d) => d.isPerson).length),
      ('bots', 'Bots', _dialogs.where((d) => d.kind == 'bot').length),
    ].where((f) => f.$1 == 'all' || f.$3 > 0).toList(growable: false);

    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 52,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        itemCount: folders.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final (key, label, count) = folders[index];
          final selected = _folder == key;
          return GestureDetector(
            onTap: () => setState(() => _folder = key),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected
                    ? scheme.primary.withValues(alpha: 0.16)
                    : scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                count > 0 ? '$label $count' : label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected ? scheme.primary : scheme.onSurfaceVariant,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _MessageView extends StatelessWidget {
  const _MessageView({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: scheme.primary),
            const SizedBox(height: 16),
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 20),
              TgPrimaryButton(label: actionLabel!, onPressed: onAction),
            ],
          ],
        ),
      ),
    );
  }
}
