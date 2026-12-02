import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/telegram/telegram_channel_screen.dart';
import 'package:watchtower/modules/telegram/telegram_login_view.dart';
import 'package:watchtower/modules/telegram/telegram_setup_view.dart';
import 'package:watchtower/modules/telegram/widgets/tg_logs_sheet.dart';
import 'package:watchtower/modules/telegram/widgets/tg_shimmer.dart';
import 'package:watchtower/modules/telegram/widgets/telegram_widgets.dart';
import 'package:watchtower/services/telegram/telegram_client.dart';
import 'package:watchtower/services/torrent_server.dart';

/// Telegram as a content source.
///
/// The screen drives the MTProto session owned by the bundled Go server: first
/// the API credentials, then a bot token or a phone login, then the list of
/// channels the account can read. Everything the account sees is streamed by
/// that same local server, so this screen never handles a file itself.
class TelegramScreen extends StatefulWidget {
  const TelegramScreen({super.key});

  @override
  State<TelegramScreen> createState() => _TelegramScreenState();
}

class _TelegramScreenState extends State<TelegramScreen> {
  TelegramClient? _client;
  TelegramStatus? _status;
  List<TelegramChannel> _channels = const [];
  bool _busy = true;
  String? _error;
  final _search = TextEditingController();
  String _query = '';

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
      final channels = status.authorized
          ? await client.channels()
          : const <TelegramChannel>[];
      if (!mounted) return;
      setState(() {
        _status = status;
        _channels = channels;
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

  void _openChannel(TelegramChannel channel) {
    final client = _client;
    if (client == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TelegramChannelScreen(client: client, channel: channel),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    final canGoBack = context.canPop();
    return Scaffold(
      appBar: AppBar(
        leading: canGoBack
            ? IconButton(
                tooltip: 'Back',
                onPressed: () => context.pop(),
                icon: const Icon(Broken.arrow_left),
              )
            : null,
        title: const Text('Telegram'),
        actions: [
          IconButton(
            tooltip: 'Logs',
            onPressed: _client == null ? null : _showLogs,
            icon: const Icon(Broken.note_text),
          ),
          if (status?.authorized ?? false)
            IconButton(
              tooltip: 'Refresh',
              onPressed: _busy ? null : _bootstrap,
              icon: const Icon(Broken.refresh),
            ),
          if (status?.authorized ?? false)
            IconButton(
              tooltip: 'Sign out',
              onPressed: _busy ? null : _signOut,
              icon: const Icon(Broken.logout),
            ),
        ],
      ),
      body: _buildBody(status),
    );
  }

  Widget _buildBody(TelegramStatus? status) {
    if (_busy) {
      return const TgChannelSkeleton();
    }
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
    return _buildChannels(status);
  }

  Widget _buildChannels(TelegramStatus status) {
    final query = _query.trim().toLowerCase();
    final visible = query.isEmpty
        ? _channels
        : _channels
              .where(
                (c) =>
                    c.title.toLowerCase().contains(query) ||
                    c.username.toLowerCase().contains(query),
              )
              .toList(growable: false);

    return RefreshIndicator(
      onRefresh: _bootstrap,
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: _AccountCard(status: status, channelCount: _channels.length),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: TextField(
                controller: _search,
                onChanged: (value) => setState(() => _query = value),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Broken.search_normal),
                  hintText: 'Search a channel',
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ),
          if (visible.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _MessageView(
                icon: Broken.sms,
                title: _channels.isEmpty ? 'No channel found' : 'No match',
                message: _channels.isEmpty
                    ? 'Join channels in Telegram, then pull down to refresh. '
                          'Only the channels this account can read are listed.'
                    : 'No channel matches "$_query".',
              ),
            )
          else
            SliverList.separated(
              itemCount: visible.length,
              separatorBuilder: (_, _) => const Divider(height: 1, indent: 72),
              itemBuilder: (context, index) {
                final channel = visible[index];
                return ListTile(
                  leading: CircleAvatar(
                    child: Icon(_channelIcon(channel.kind)),
                  ),
                  title: Text(
                    channel.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    channel.username.isEmpty
                        ? _kindLabel(channel.kind)
                        : '@${channel.username}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Broken.arrow_right_3),
                  onTap: () => _openChannel(channel),
                );
              },
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.status, required this.channelCount});

  final TelegramStatus status;
  final int channelCount;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final name = status.name.isNotEmpty
        ? status.name
        : (status.username.isNotEmpty ? '@${status.username}' : 'Telegram');
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: scheme.primary,
            child: Icon(
              status.bot ? Broken.cpu : Broken.user,
              color: scheme.onPrimary,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: Theme.of(context).textTheme.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '${status.bot ? 'Bot' : 'Account'} • '
                  '$channelCount channel${channelCount == 1 ? '' : 's'}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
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

IconData _channelIcon(String kind) => switch (kind) {
  'group' => Broken.people,
  'user' => Broken.user,
  _ => Broken.send_2,
};

String _kindLabel(String kind) => switch (kind) {
  'group' => 'Group',
  'user' => 'Chat',
  _ => 'Channel',
};
