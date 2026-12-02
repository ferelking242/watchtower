import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/telegram/telegram_countries.dart';
import 'package:watchtower/modules/telegram/widgets/tg_country_picker.dart';
import 'package:watchtower/modules/telegram/widgets/telegram_widgets.dart';
import 'package:watchtower/services/telegram/telegram_client.dart';

enum _Mode { account, bot }

enum _AccountStep { phone, code, password }

/// Step 2: sign in with the account's phone number or with a bot token.
///
/// The account flow mirrors the official app — number, code, two-step password
/// when the account has one — because that is the only path that can read every
/// channel the user already joined.
class TelegramLoginView extends StatefulWidget {
  const TelegramLoginView({
    super.key,
    required this.client,
    required this.onSignedIn,
  });

  final TelegramClient client;
  final Future<void> Function() onSignedIn;

  @override
  State<TelegramLoginView> createState() => _TelegramLoginViewState();
}

class _TelegramLoginViewState extends State<TelegramLoginView> {
  final _scroll = ScrollController();
  final _token = TextEditingController();
  final _phone = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();

  _Mode? _mode;
  _AccountStep _step = _AccountStep.phone;
  TgCountry? _country;
  TelegramCodeRequest? _codeRequest;
  bool _busy = false;
  bool _obscure = true;
  String? _error;
  Timer? _resend;
  int _resendLeft = 0;

  @override
  void initState() {
    super.initState();
    _country = tgCountryForLocale(
      PlatformDispatcher.instance.locale.countryCode,
    );
  }

  @override
  void dispose() {
    _resend?.cancel();
    _scroll.dispose();
    _token.dispose();
    _phone.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  /// `+` followed by the dial code and the digits typed by the user. A number
  /// pasted in full (starting with `+`) is kept as is.
  String get _fullPhone {
    final raw = _phone.text.replaceAll(RegExp(r'[^0-9+]'), '');
    if (raw.startsWith('+')) return raw;
    return '+${_country?.dial ?? ''}$raw';
  }

  String get _displayPhone => _fullPhone;

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = describeTelegramError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _startResendTimer() {
    _resend?.cancel();
    setState(() => _resendLeft = 45);
    _resend = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _resendLeft -= 1;
        if (_resendLeft <= 0) timer.cancel();
      });
    });
  }

  Future<void> _sendCode() => _run(() async {
    final digits = _phone.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 5) {
      throw const TelegramException(
        'Enter the number without the country code, or paste it with +.',
      );
    }
    if (_country == null && !_phone.text.trim().startsWith('+')) {
      throw const TelegramException(
        'Pick a country, or type the number with its +code.',
      );
    }
    final request = await widget.client.requestCode(_fullPhone);
    if (!mounted) return;
    setState(() {
      _codeRequest = request;
      _step = _AccountStep.code;
      _code.clear();
    });
    _startResendTimer();
  });

  Future<void> _verifyCode() => _run(() async {
    final code = _code.text.trim();
    if (code.length < 4) {
      throw const TelegramException(
        'Enter the code Telegram sent (4 to 6 digits).',
      );
    }
    final done = await widget.client.submitCode(
      phone: _fullPhone,
      code: code,
      codeHash: _codeRequest?.codeHash ?? '',
    );
    if (!mounted) return;
    if (!done) {
      setState(() => _step = _AccountStep.password);
      return;
    }
    _resend?.cancel();
    await widget.onSignedIn();
  });

  Future<void> _submitPassword() => _run(() async {
    final password = _password.text;
    if (password.isEmpty) {
      throw const TelegramException('Enter your two-step password.');
    }
    await widget.client.submitPassword(password);
    _resend?.cancel();
    if (mounted) await widget.onSignedIn();
  });

  Future<void> _loginBot() => _run(() async {
    final token = _token.text.trim();
    if (token.isEmpty) throw const TelegramException('Paste the bot token.');
    await widget.client.loginBot(token);
    if (mounted) await widget.onSignedIn();
  });

  void _changeNumber() {
    _resend?.cancel();
    setState(() {
      _step = _AccountStep.phone;
      _codeRequest = null;
      _code.clear();
      _password.clear();
      _error = null;
      _resendLeft = 0;
    });
  }

  void _reset() {
    _resend?.cancel();
    setState(() {
      _mode = null;
      _step = _AccountStep.phone;
      _codeRequest = null;
      _code.clear();
      _password.clear();
      _token.clear();
      _error = null;
      _resendLeft = 0;
    });
  }

  Future<void> _pickCountry() async {
    final picked = await showTgCountryPicker(context, selected: _country);
    if (picked != null && mounted) {
      setState(() => _country = picked);
    }
  }

  Future<void> _paste(TextEditingController target) async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim();
    if (text == null || text.isEmpty || !mounted) return;
    target.text = text;
    setState(() => _error = null);
  }

  @override
  Widget build(BuildContext context) {
    final mode = _mode;
    return TgScrollBody(
      controller: _scroll,
      children: mode == null
          ? _choiceBody(context)
          : mode == _Mode.bot
          ? _botBody(context)
          : _accountBody(context),
    );
  }

  // ── Choice ────────────────────────────────────────────────────────────────

  List<Widget> _choiceBody(BuildContext context) => [
    const TgStepHeader(
      icon: Broken.send_2,
      title: 'Sign in to Telegram',
      subtitle:
          'Your account reads every channel you already joined. A bot only '
          'sees the channels it was added to.',
      step: 2,
      steps: 2,
    ),
    const SizedBox(height: 24),
    _ModeCard(
      icon: Broken.user,
      title: 'My account',
      subtitle:
          'Sign in with your phone number, exactly like the Telegram app. '
          'Recommended.',
      highlighted: true,
      onTap: _busy ? null : () => setState(() => _mode = _Mode.account),
    ),
    const SizedBox(height: 12),
    _ModeCard(
      icon: Broken.cpu,
      title: 'Bot token',
      subtitle:
          'No phone number needed. The bot must be added to each channel '
          'you want to watch.',
      onTap: _busy ? null : () => setState(() => _mode = _Mode.bot),
    ),
    if (_error != null) TgErrorBanner(_error!),
  ];

  // ── Account ───────────────────────────────────────────────────────────────

  List<Widget> _accountBody(BuildContext context) {
    switch (_step) {
      case _AccountStep.phone:
        return _phoneBody(context);
      case _AccountStep.code:
        return _codeBody(context);
      case _AccountStep.password:
        return _passwordBody(context);
    }
  }

  List<Widget> _phoneBody(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final country = _country;

    return [
      const TgStepHeader(
        icon: Broken.user,
        title: 'Your phone number',
        subtitle:
            'Telegram sends the login code to your other devices, in the app '
            'itself. Watchtower never sees your contacts.',
        step: 1,
        steps: 2,
      ),
      const SizedBox(height: 24),
      Material(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: _busy ? null : _pickCountry,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(
              children: [
                Text(
                  country?.flag ?? '🌍',
                  style: const TextStyle(fontSize: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    country == null ? 'Choose a country' : country.name,
                    style: theme.textTheme.bodyLarge,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (country != null)
                  Text(
                    '+${country.dial}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                const SizedBox(width: 6),
                Icon(
                  Broken.arrow_down_2,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _phone,
        enabled: !_busy,
        autofocus: true,
        keyboardType: TextInputType.phone,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _sendCode(),
        decoration: InputDecoration(
          labelText: 'Phone number',
          hintText: '06 549 10 40',
          prefixText: country == null ? '+ ' : '+${country.dial} ',
          prefixStyle: theme.textTheme.bodyLarge?.copyWith(
            color: scheme.onSurface,
          ),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      if (_error != null) TgErrorBanner(_error!),
      const SizedBox(height: 28),
      TgPrimaryButton(
        label: 'Send the code',
        icon: Broken.sms,
        busy: _busy,
        onPressed: _sendCode,
      ),
      const SizedBox(height: 12),
      TextButton(
        onPressed: _busy ? null : _reset,
        child: const Text('Use a bot instead'),
      ),
    ];
  }

  List<Widget> _codeBody(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final request = _codeRequest;
    // Telegram announces a length, but accounts are served 4 or 5 digit codes
    // (the announced value is not always the real one), so the field accepts
    // 4 to 6 digits and only the hint follows the announcement.
    final hint = ((request?.length ?? 5)).clamp(4, 6);
    final delivery = switch (request?.delivery) {
      'sms' => 'Sent by SMS to $_displayPhone.',
      'call' => 'Telegram is calling $_displayPhone.',
      'flashcall' => 'Telegram is calling $_displayPhone.',
      'email' => 'Sent to the login email of this account.',
      _ => 'Sent in the Telegram app, in your chats with Telegram.',
    };

    return [
      TgStepHeader(
        icon: Broken.message_text,
        title: 'Enter the code',
        subtitle: delivery,
        step: 2,
        steps: 2,
      ),
      const SizedBox(height: 24),
      TextField(
        controller: _code,
        enabled: !_busy,
        autofocus: true,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        style: theme.textTheme.headlineSmall?.copyWith(
          letterSpacing: 10,
          fontWeight: FontWeight.w600,
        ),
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(6),
        ],
        onSubmitted: (_) => _verifyCode(),
        decoration: InputDecoration(
          counterText: '',
          hintText: '•' * hint,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          suffixIcon: IconButton(
            tooltip: 'Paste',
            onPressed: _busy ? null : () => _paste(_code),
            icon: const Icon(Broken.copy, size: 20),
          ),
        ),
      ),
      if (_error != null) TgErrorBanner(_error!),
      const SizedBox(height: 28),
      TgPrimaryButton(
        label: 'Verify',
        icon: Broken.tick_circle,
        busy: _busy,
        onPressed: _verifyCode,
      ),
      const SizedBox(height: 4),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          TextButton(
            onPressed: _busy || _resendLeft > 0 ? null : _sendCode,
            child: Text(
              _resendLeft > 0 ? 'Resend in ${_resendLeft}s' : 'Resend the code',
            ),
          ),
          Text('·', style: TextStyle(color: scheme.onSurfaceVariant)),
          TextButton(
            onPressed: _busy ? null : _changeNumber,
            child: const Text('Change number'),
          ),
        ],
      ),
    ];
  }

  List<Widget> _passwordBody(BuildContext context) {
    return [
      const TgStepHeader(
        icon: Broken.lock,
        title: 'Two-step verification',
        subtitle:
            'This account is protected by an extra password, set in Telegram. '
            'It is checked here and never stored.',
      ),
      const SizedBox(height: 24),
      TextField(
        controller: _password,
        enabled: !_busy,
        autofocus: true,
        obscureText: _obscure,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submitPassword(),
        decoration: InputDecoration(
          labelText: 'Password',
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          suffixIcon: IconButton(
            tooltip: _obscure ? 'Show' : 'Hide',
            onPressed: () => setState(() => _obscure = !_obscure),
            icon: Icon(_obscure ? Broken.eye : Broken.eye_slash, size: 20),
          ),
        ),
      ),
      if (_error != null) TgErrorBanner(_error!),
      const SizedBox(height: 28),
      TgPrimaryButton(
        label: 'Sign in',
        icon: Broken.login,
        busy: _busy,
        onPressed: _submitPassword,
      ),
      const SizedBox(height: 4),
      Center(
        child: TextButton(
          onPressed: _busy ? null : _changeNumber,
          child: const Text('Use another number'),
        ),
      ),
    ];
  }

  // ── Bot ───────────────────────────────────────────────────────────────────

  List<Widget> _botBody(BuildContext context) {
    final theme = Theme.of(context);
    return [
      const TgStepHeader(
        icon: Broken.cpu,
        title: 'Bot token',
        subtitle:
            'Create the bot with @BotFather, copy its token, then add the bot '
            'to the channels you want to watch.',
      ),
      const SizedBox(height: 24),
      TextField(
        controller: _token,
        enabled: !_busy,
        autofocus: true,
        autocorrect: false,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _loginBot(),
        decoration: InputDecoration(
          labelText: 'Bot token',
          hintText: '123456789:AA…',
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          suffixIcon: IconButton(
            tooltip: 'Paste',
            onPressed: _busy ? null : () => _paste(_token),
            icon: const Icon(Broken.copy, size: 20),
          ),
        ),
      ),
      if (_error != null) TgErrorBanner(_error!),
      const SizedBox(height: 28),
      TgPrimaryButton(
        label: 'Sign in',
        icon: Broken.login,
        busy: _busy,
        onPressed: _loginBot,
      ),
      const SizedBox(height: 4),
      Center(
        child: TextButton(
          onPressed: _busy ? null : _reset,
          child: Text(
            'Use my account instead',
            style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
      ),
    ];
  }
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.highlighted = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final background = highlighted
        ? scheme.primaryContainer.withValues(alpha: 0.55)
        : scheme.surfaceContainerHigh;

    return Material(
      color: background,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 22, color: scheme.primary),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Broken.arrow_right_3, size: 18, color: scheme.primary),
            ],
          ),
        ),
      ),
    );
  }
}
