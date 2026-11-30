import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/telegram/telegram_channel_screen.dart';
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
        _error = _describe(e);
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
        ).showSnackBar(SnackBar(content: Text(_describe(e))));
      }
    }
    await _bootstrap();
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('Telegram'),
        actions: [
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
      return const Center(child: CircularProgressIndicator());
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
      return _SetupView(client: _client!, onSaved: _bootstrap);
    }
    if (!status.authorized) {
      return _LoginView(
        client: _client!,
        status: status,
        onSignedIn: _bootstrap,
      );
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
                title: _channels.isEmpty
                    ? 'No channel found'
                    : 'No match',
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

/// Step 1: the `api_id`/`api_hash` pair every Telegram client needs.
class _SetupView extends StatefulWidget {
  const _SetupView({required this.client, required this.onSaved});

  final TelegramClient client;
  final Future<void> Function() onSaved;

  @override
  State<_SetupView> createState() => _SetupViewState();
}

class _SetupViewState extends State<_SetupView> {
  final _apiId = TextEditingController();
  final _apiHash = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _apiId.dispose();
    _apiHash.dispose();
    super.dispose();
  }

  /// my.telegram.org/apps is the only place an api_id/api_hash can be created;
  /// opening it here saves the user from typing the address on a TV remote.
  Future<void> _openApiPage() async {
    final uri = Uri.parse('https://my.telegram.org/apps');
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      opened = false;
    }
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Open $uri in a browser.')),
      );
    }
  }

  Future<void> _save() async {
    final apiId = int.tryParse(_apiId.text.trim());
    final hash = _apiHash.text.trim();
    if (apiId == null || apiId <= 0) {
      setState(() => _error = 'api_id must be a number.');
      return;
    }
    if (hash.length < 8) {
      setState(() => _error = 'api_hash looks too short.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.client.configure(apiId: apiId, apiHash: hash);
      if (!mounted) return;
      await widget.onSaved();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _describe(e);
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: scheme.secondaryContainer.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Broken.info_circle, color: scheme.primary),
                  const SizedBox(width: 8),
                  Text(
                    'Telegram API credentials',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Text(
                'Watchtower connects as a real Telegram client, so it needs an '
                'application of its own, exactly like the desktop app.\n\n'
                '1. Open my.telegram.org and sign in with your phone number.\n'
                '2. API development tools → create an application (any name).\n'
                '3. Copy the api_id and api_hash below.\n\n'
                'They are stored on this device only, next to the session, and '
                'never leave it.',
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: _openApiPage,
                  icon: const Icon(Broken.global),
                  label: const Text('Open my.telegram.org'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _apiId,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'api_id',
            hintText: '1234567',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _apiHash,
          autocorrect: false,
          decoration: const InputDecoration(
            labelText: 'api_hash',
            hintText: '0123456789abcdef0123456789abcdef',
            border: OutlineInputBorder(),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: TextStyle(color: scheme.error)),
        ],
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: _busy ? null : _save,
          icon: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Broken.tick_circle),
          label: const Text('Save'),
        ),
      ],
    );
  }
}

/// Step 2: sign in with a bot token or with the account's phone number.
class _LoginView extends StatefulWidget {
  const _LoginView({
    required this.client,
    required this.status,
    required this.onSignedIn,
  });

  final TelegramClient client;
  final TelegramStatus status;
  final Future<void> Function() onSignedIn;

  @override
  State<_LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends State<_LoginView> {
  bool _botMode = true;
  final _token = TextEditingController();
  final _phone = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  TelegramCodeRequest? _codeRequest;
  bool _passwordNeeded = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _token.dispose();
    _phone.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  String get _normalisedPhone =>
      _phone.text.trim().replaceAll(RegExp(r'[^0-9+]'), '');

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = _describe(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loginBot() => _run(() async {
    final token = _token.text.trim();
    if (token.isEmpty) throw const TelegramException('Paste the bot token.');
    await widget.client.loginBot(token);
    if (mounted) await widget.onSignedIn();
  });

  Future<void> _sendCode() => _run(() async {
    final phone = _normalisedPhone;
    if (phone.length < 5) {
      throw const TelegramException('Enter the number with its country code.');
    }
    final request = await widget.client.requestCode(phone);
    if (!mounted) return;
    setState(() => _codeRequest = request);
  });

  Future<void> _verifyCode() => _run(() async {
    final code = _code.text.trim();
    if (code.isEmpty) throw const TelegramException('Enter the code.');
    final done = await widget.client.submitCode(
      phone: _normalisedPhone,
      code: code,
      codeHash: _codeRequest?.codeHash ?? '',
    );
    if (!mounted) return;
    if (!done) {
      setState(() => _passwordNeeded = true);
      return;
    }
    await widget.onSignedIn();
  });

  Future<void> _submitPassword() => _run(() async {
    final password = _password.text;
    if (password.isEmpty) {
      throw const TelegramException('Enter your two-step password.');
    }
    await widget.client.submitPassword(password);
    if (mounted) await widget.onSignedIn();
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            ChoiceChip(
              label: const Text('Bot'),
              selected: _botMode,
              onSelected: _busy ? null : (_) => setState(() => _botMode = true),
            ),
            const SizedBox(width: 8),
            ChoiceChip(
              label: const Text('My account'),
              selected: !_botMode,
              onSelected: _busy
                  ? null
                  : (_) => setState(() => _botMode = false),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_botMode) ..._botFields(scheme) else ..._accountFields(scheme),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: TextStyle(color: scheme.error)),
        ],
      ],
    );
  }

  List<Widget> _botFields(ColorScheme scheme) => [
    Text(
      'A bot reads the channels it was added to. Create one with @BotFather, '
      'copy its token, then add the bot to the channels you want to watch.',
      style: Theme.of(context).textTheme.bodySmall,
    ),
    const SizedBox(height: 16),
    TextField(
      controller: _token,
      autocorrect: false,
      decoration: const InputDecoration(
        labelText: 'Bot token',
        hintText: '123456789:AA…',
        border: OutlineInputBorder(),
      ),
    ),
    const SizedBox(height: 20),
    FilledButton.icon(
      onPressed: _busy ? null : _loginBot,
      icon: const Icon(Broken.login),
      label: const Text('Sign in'),
    ),
  ];

  List<Widget> _accountFields(ColorScheme scheme) => [
    Text(
      'Sign in with your own account, like in the Telegram app. The code is '
      'sent by Telegram to your other devices.',
      style: Theme.of(context).textTheme.bodySmall,
    ),
    const SizedBox(height: 16),
    TextField(
      controller: _phone,
      keyboardType: TextInputType.phone,
      enabled: _codeRequest == null,
      decoration: const InputDecoration(
        labelText: 'Phone number',
        hintText: '+33 6 12 34 56 78',
        border: OutlineInputBorder(),
      ),
    ),
    const SizedBox(height: 12),
    if (_codeRequest == null)
      FilledButton.icon(
        onPressed: _busy ? null : _sendCode,
        icon: const Icon(Broken.sms),
        label: const Text('Send the code'),
      )
    else ...[
      TextField(
        controller: _code,
        keyboardType: TextInputType.number,
        enabled: !_passwordNeeded,
        decoration: InputDecoration(
          labelText: 'Code',
          helperText: _codeRequest!.delivery == 'app'
              ? 'Sent in the Telegram app'
              : 'Sent by ${_codeRequest!.delivery}',
          border: const OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 12),
      if (!_passwordNeeded)
        FilledButton.icon(
          onPressed: _busy ? null : _verifyCode,
          icon: const Icon(Broken.tick_circle),
          label: const Text('Verify'),
        ),
      if (_passwordNeeded) ...[
        TextField(
          controller: _password,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'Two-step password',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _busy ? null : _submitPassword,
          icon: const Icon(Broken.lock),
          label: const Text('Sign in'),
        ),
      ],
    ],
  ];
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
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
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

String _describe(Object error) =>
    error is TelegramException ? error.message : error.toString();
