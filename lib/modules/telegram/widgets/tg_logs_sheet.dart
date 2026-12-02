import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/services/telegram/telegram_client.dart';

/// Shows what the Telegram bridge did, call by call.
///
/// On a TV there is no debugger and no logcat access, so this sheet is the only
/// way to see why a login failed: every HTTP call the app made, then the trace
/// the Go side kept (`/tg/logs`).
Future<void> showTgLogsSheet(BuildContext context, TelegramClient client) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _TgLogsSheet(client: client),
    );

class _TgLogsSheet extends StatefulWidget {
  const _TgLogsSheet({required this.client});

  final TelegramClient client;

  @override
  State<_TgLogsSheet> createState() => _TgLogsSheetState();
}

class _TgLogsSheetState extends State<_TgLogsSheet> {
  List<String> _bridge = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final lines = await widget.client.logs();
      if (!mounted) return;
      setState(() {
        _bridge = lines;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = describeTelegramError(e);
        _loading = false;
      });
    }
  }

  String get _all => [
    '── App ──',
    ...TelegramClient.recentLogs,
    '',
    '── Bridge ──',
    ..._bridge,
  ].join('\n');

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _all));
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Logs copied')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final height = MediaQuery.sizeOf(context).height * 0.8;
    return SizedBox(
      height: height,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text('Telegram logs', style: theme.textTheme.titleLarge),
                ),
                IconButton(
                  tooltip: 'Copy',
                  onPressed: _copy,
                  icon: const Icon(Broken.copy),
                ),
                IconButton(
                  tooltip: 'Refresh',
                  onPressed: _loading ? null : _load,
                  icon: const Icon(Broken.refresh),
                ),
              ],
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ),
          Expanded(
            child: _loading && _bridge.isEmpty
                ? const Center(child: Text('Reading the bridge log…'))
                : Scrollbar(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                      child: SelectableText(
                        _all,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontFamily: 'monospace',
                          height: 1.45,
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
