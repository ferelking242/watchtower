import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/telegram/widgets/telegram_widgets.dart';
import 'package:watchtower/services/telegram/telegram_client.dart';

/// Step 1: the `api_id`/`api_hash` pair every Telegram client needs.
///
/// Telegram only hands these out on my.telegram.org, so the screen explains the
/// three clicks that produce them and opens the page: typing the address on a
/// TV remote is not an option.
class TelegramSetupView extends StatefulWidget {
  const TelegramSetupView({
    super.key,
    required this.client,
    required this.onSaved,
  });

  final TelegramClient client;
  final Future<void> Function() onSaved;

  @override
  State<TelegramSetupView> createState() => _TelegramSetupViewState();
}

class _TelegramSetupViewState extends State<TelegramSetupView> {
  final _apiId = TextEditingController();
  final _apiHash = TextEditingController();
  final _scroll = ScrollController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _apiId.addListener(_rebuild);
    _apiHash.addListener(_rebuild);
  }

  void _rebuild() => setState(() {});

  @override
  void dispose() {
    _apiId.dispose();
    _apiHash.dispose();
    _scroll.dispose();
    super.dispose();
  }

  bool get _canContinue =>
      (int.tryParse(_apiId.text.trim()) ?? 0) > 0 &&
      _apiHash.text.trim().length >= 16;

  Future<void> _openApiPage() async {
    final uri = Uri.parse('https://my.telegram.org/apps');
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      opened = false;
    }
    if (!opened && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Open $uri in a browser.')));
    }
  }

  Future<void> _pasteHash() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim();
    if (text == null || text.isEmpty || !mounted) return;
    _apiHash.text = text;
    setState(() => _error = null);
  }

  Future<void> _save() async {
    final apiId = int.tryParse(_apiId.text.trim());
    final hash = _apiHash.text.trim();
    if (apiId == null || apiId <= 0) {
      setState(() => _error = 'api_id is the number Telegram shows first.');
      return;
    }
    if (hash.length < 16) {
      setState(
        () => _error = 'api_hash is the 32-character string next to it.',
      );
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
        _error = describeTelegramError(e);
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return TgScrollBody(
      controller: _scroll,
      children: [
        const TgStepHeader(
          icon: Broken.send_2,
          title: 'Connect Telegram',
          subtitle:
              'Watchtower signs in as a real Telegram client, so it needs its '
              'own application on my.telegram.org. It takes a minute, once.',
          step: 1,
          steps: 2,
        ),
        const SizedBox(height: 20),
        TgCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Broken.info_circle, size: 18, color: scheme.primary),
                  const SizedBox(width: 8),
                  Text(
                    'Where the two values come from',
                    style: theme.textTheme.titleSmall,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const TgNumberedStep(
                number: 1,
                text:
                    'Open my.telegram.org and sign in with your phone number. '
                    'The code arrives inside the Telegram app.',
              ),
              const TgNumberedStep(
                number: 2,
                text:
                    'Choose “API development tools” and create an application. '
                    'Any name and platform will do.',
              ),
              const TgNumberedStep(
                number: 3,
                text:
                    'Copy “App api_id” and “App api_hash” here. They stay on '
                    'this device, next to the session.',
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _openApiPage,
                  icon: const Icon(Broken.global, size: 18),
                  label: const Text('Open my.telegram.org'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 28),
        Text('Application credentials', style: theme.textTheme.titleSmall),
        const SizedBox(height: 12),
        TextField(
          controller: _apiId,
          enabled: !_busy,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.next,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            labelText: 'api_id',
            hintText: '1234567',
            prefixIcon: const Icon(Broken.key_square, size: 20),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _apiHash,
          enabled: !_busy,
          autocorrect: false,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _canContinue ? _save() : null,
          decoration: InputDecoration(
            labelText: 'api_hash',
            hintText: '0123456789abcdef0123456789abcdef',
            prefixIcon: const Icon(Broken.shield_tick, size: 20),
            suffixIcon: IconButton(
              tooltip: 'Paste',
              onPressed: _busy ? null : _pasteHash,
              icon: const Icon(Broken.copy, size: 20),
            ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
        if (_error != null) TgErrorBanner(_error!),
        const SizedBox(height: 28),
        TgPrimaryButton(
          label: 'Continue',
          icon: Broken.arrow_right_3,
          busy: _busy,
          onPressed: _canContinue ? _save : null,
        ),
        const SizedBox(height: 14),
        Text(
          'These credentials identify the app, not you. Your phone number, '
          'code and two-step password never leave this device.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
