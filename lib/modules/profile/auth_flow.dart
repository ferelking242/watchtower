import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:simple_icons/simple_icons.dart';

import 'package:watchtower/core/auth/auth_service.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/profile/account_store.dart';
import 'package:watchtower/modules/more/about/log_viewer_screen.dart';
import 'package:watchtower/modules/profile/profile_onboarding_screen.dart';

/// Opens the re:otaku-style sign-in sheet.
Future<void> showLoginSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _LoginSheet(),
  );
}

class _LoginSheet extends StatefulWidget {
  const _LoginSheet();

  @override
  State<_LoginSheet> createState() => _LoginSheetState();
}

class _LoginSheetState extends State<_LoginSheet> {
  late final Future<AuthProviderAvailability> _availability =
      AuthService.instance.availability();
  AuthProviderId? _activeProvider;

  @override
  void dispose() {
    if (_activeProvider != null) {
      AuthService.instance.cancelPendingOAuth();
    }
    super.dispose();
  }

  void _provider(AuthProviderId provider) {
    setState(() => _activeProvider = provider);
  }

  void _finishProvider() {
    if (!mounted) return;
    final rootContext = Navigator.of(context, rootNavigator: true).context;
    setState(() => _activeProvider = null);
    Navigator.of(context).pop();
    _finish(rootContext);
  }

  void _cancelProvider() {
    AuthService.instance.cancelPendingOAuth();
    setState(() => _activeProvider = null);
  }

  void _email({bool signUp = false}) {
    final rootContext = Navigator.of(context, rootNavigator: true).context;
    Navigator.of(context).pop();
    showEmailAuthSheet(rootContext, signUp: signUp);
  }

  void _legal(String title) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: const Text(
          'Le texte complet sera disponible dans la prochaine mise à jour.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  void _finish(BuildContext rootContext) {
    if (!rootContext.mounted) return;
    if (!AccountStore.instance.profile.onboardingDone) {
      _openOnboarding(rootContext);
    } else {
      ScaffoldMessenger.of(rootContext).showSnackBar(
        const SnackBar(content: Text('Content de te revoir !')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.94;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      child: Container(
        constraints: BoxConstraints(maxHeight: maxHeight),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        ),
        child: SafeArea(
          top: false,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 420),
            curve: Curves.easeOutCubic,
            builder: (context, value, child) {
              return Opacity(
                opacity: value,
                child: Transform.translate(
                  offset: Offset(0, 18 * (1 - value)),
                  child: child,
                ),
              );
            },
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      _RoundIconButton(
                        icon: Icons.close_rounded,
                        onTap: () => Navigator.of(context).pop(),
                        tooltip: 'Fermer',
                      ),
                      const Spacer(),
                      Text(
                        'Compte Watchtower',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.4,
                          color: cs.onSurface.withValues(alpha: 0.45),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Center(
                    child: SvgPicture.asset(
                      'assets/app_icons/watchtower_wordmark.svg',
                      width: 128,
                      height: 80,
                      colorFilter: ColorFilter.mode(
                        cs.onSurface,
                        BlendMode.srcIn,
                      ),
                      semanticsLabel: 'Watchtower',
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Ton univers, synchronisé',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.7,
                      color: cs.onSurface,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Retrouve ta liste, ta progression et tes réglages sur tous tes écrans.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.45,
                      color: cs.onSurface.withValues(alpha: 0.55),
                    ),
                  ),
                  const SizedBox(height: 22),
                  if (_activeProvider != null)
                    _ProviderPanel(
                      provider: _activeProvider!,
                      onDone: _finishProvider,
                      onCancel: _cancelProvider,
                    )
                  else
                    FutureBuilder<AuthProviderAvailability>(
                      future: _availability,
                      builder: (context, snapshot) {
                        final availability = snapshot.data;
                        if (snapshot.connectionState == ConnectionState.waiting) {
                          return const _ProviderSkeleton();
                        }
                        if (availability == null) {
                          return const SizedBox.shrink();
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final provider in const [
                              AuthProviderId.google,
                              AuthProviderId.discord,
                              AuthProviderId.github,
                              AuthProviderId.apple,
                              AuthProviderId.microsoft,
                              AuthProviderId.facebook,
                            ])
                              if (availability.oauth.contains(provider))
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: _ProviderTile(
                                    provider: provider,
                                    onTap: () => _provider(provider),
                                  ),
                                ),
                            if (availability.email)
                              _EmailButton(onTap: () => _email()),
                          ],
                        );
                      },
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'Nouveau ici ? ',
                        style: TextStyle(
                          fontSize: 14,
                          color: cs.onSurface.withValues(alpha: 0.7),
                        ),
                      ),
                      TextButton(
                        onPressed: () => _email(signUp: true),
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          foregroundColor: cs.primary,
                        ),
                        child: const Text(
                          'Créer un compte',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text.rich(
                    TextSpan(
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.4,
                        color: cs.onSurface.withValues(alpha: 0.45),
                      ),
                      children: [
                        const TextSpan(text: 'En poursuivant, vous acceptez les '),
                        TextSpan(
                          text: 'conditions',
                          style: TextStyle(
                            decoration: TextDecoration.underline,
                            color: cs.onSurface.withValues(alpha: 0.65),
                          ),
                          recognizer: TapGestureRecognizer()
                            ..onTap = () => _legal('Conditions'),
                        ),
                        const TextSpan(text: " et la "),
                        TextSpan(
                          text: 'confidentialité',
                          style: TextStyle(
                            decoration: TextDecoration.underline,
                            color: cs.onSurface.withValues(alpha: 0.65),
                          ),
                          recognizer: TapGestureRecognizer()
                            ..onTap = () => _legal('Confidentialité'),
                        ),
                        const TextSpan(text: '.'),
                      ],
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProviderTile extends StatelessWidget {
  const _ProviderTile({required this.provider, required this.onTap});

  final AuthProviderId provider;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isGoogle = provider == AuthProviderId.google;
    final background = isGoogle ? Colors.white : cs.surfaceContainerHigh;
    final foreground = isGoogle ? Colors.black87 : cs.onSurface;

    return Material(
      color: background,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 11, 14, 11),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isGoogle
                      ? const Color(0xFFF4F5F7)
                      : cs.surface.withValues(alpha: 0.7),
                  border: Border.all(
                    color: isGoogle
                        ? Colors.black.withValues(alpha: 0.06)
                        : cs.outline.withValues(alpha: 0.16),
                  ),
                ),
                alignment: Alignment.center,
                child: _ProviderIcon(provider: provider, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Continuer avec ${provider.label}',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: foreground,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Ouvre la page sécurisée ${provider.label}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: foreground.withValues(alpha: 0.55),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.arrow_forward_ios_rounded,
                size: 14,
                color: foreground.withValues(alpha: 0.35),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmailButton extends StatelessWidget {
  const _EmailButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      height: 54,
      child: FilledButton.icon(
        onPressed: onTap,
        icon: const Icon(Icons.mail_outline_rounded, size: 21),
        label: const Text(
          'Continuer avec votre email',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        style: FilledButton.styleFrom(
          backgroundColor: cs.primary,
          foregroundColor: cs.onPrimary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(27),
          ),
        ),
      ),
    );
  }
}

class _ProviderSkeleton extends StatelessWidget {
  const _ProviderSkeleton();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      children: [
        for (var i = 0; i < 3; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Container(
              height: 66,
              decoration: BoxDecoration(
                color: cs.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(22),
              ),
            ),
          ),
      ],
    );
  }
}

enum _BubblePhase { waiting, success, error }

class _ProviderPanel extends StatefulWidget {
  const _ProviderPanel({
    required this.provider,
    required this.onDone,
    required this.onCancel,
  });

  final AuthProviderId provider;
  final VoidCallback onDone;
  final VoidCallback onCancel;

  @override
  State<_ProviderPanel> createState() => _ProviderPanelState();
}

class _ProviderPanelState extends State<_ProviderPanel>
    with TickerProviderStateMixin {
  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
  )..forward();
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1700),
  )..repeat();

  final _manual = TextEditingController();
  _BubblePhase _phase = _BubblePhase.waiting;
  String? _error;
  bool _running = false;
  bool _manualOpen = false;
  bool _manualBusy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  @override
  void dispose() {
    _entrance.dispose();
    _pulse.dispose();
    _manual.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (_running) return;
    setState(() {
      _running = true;
      _phase = _BubblePhase.waiting;
      _error = null;
    });
    final ok = await AccountStore.instance.signInProvider(widget.provider.label);
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _running = false;
        _phase = _BubblePhase.error;
        _error = AccountStore.instance.lastAuthError ??
            'La connexion n’a pas abouti. Réessaie.';
      });
      return;
    }
    setState(() {
      _running = false;
      _phase = _BubblePhase.success;
    });
    await Future<void>.delayed(const Duration(milliseconds: 650));
    if (mounted) widget.onDone();
  }

  Future<void> _submitManual() async {
    if (_manualBusy) return;
    final raw = _manual.text.trim();
    if (raw.isEmpty) {
      setState(() => _error = 'Colle le lien de retour ou le code reçu.');
      return;
    }
    setState(() {
      _manualBusy = true;
      _error = null;
    });
    final ok = await AccountStore.instance.completeOAuthCode(raw);
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _manualBusy = false;
        _error = AccountStore.instance.lastAuthError ??
            'Ce lien n’a pas pu être validé.';
      });
      return;
    }
    setState(() {
      _manualBusy = false;
      _phase = _BubblePhase.success;
    });
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (mounted) widget.onDone();
  }

  void _cancel() => widget.onCancel();

  void _openLogs() {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(builder: (_) => const LogViewerScreen()),
    );
  }

  Future<void> _copyDiagnostic() async {
    final diagnostic = AccountStore.instance.lastAuthDiagnostic;
    if (diagnostic == null || diagnostic.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: diagnostic));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Diagnostic copié.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _cancel();
      },
      child: AnimatedBuilder(
        animation: _entrance,
        builder: (context, child) {
          final value = Curves.easeOutBack.transform(_entrance.value);
          return Opacity(
            opacity: _entrance.value.clamp(0, 1),
            child: Transform.scale(scale: 0.92 + 0.08 * value, child: child),
          );
        },
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                cs.surfaceContainerHigh,
                cs.surface,
              ],
            ),
            border: Border.all(
              color: cs.primary.withValues(alpha: 0.28),
            ),
          ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: _RoundIconButton(
                    icon: Icons.close_rounded,
                    onTap: _cancel,
                    tooltip: 'Annuler',
                    size: 34,
                  ),
                ),
                _PulsingProviderIcon(
                  provider: widget.provider,
                  pulse: _pulse,
                  phase: _phase,
                ),
                const SizedBox(height: 16),
                Text(
                  _phase == _BubblePhase.success
                      ? 'Connecté !'
                      : 'Connexion avec ${widget.provider.label}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    color: cs.onSurface,
                  ),
                ),
                const SizedBox(height: 7),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: Text(
                    _statusText,
                    key: ValueKey('${_phase.name}:$_error'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.45,
                      color: _phase == _BubblePhase.error
                          ? cs.error
                          : cs.onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                ),
                if (_phase == _BubblePhase.waiting) ...[
                  const SizedBox(height: 16),
                  _WaitingDots(color: cs.primary),
                ],
                if (_phase == _BubblePhase.error) ...[
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _running ? null : _start,
                          child: const Text('Réessayer'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          onPressed: () =>
                              setState(() => _manualOpen = !_manualOpen),
                          child: Text(
                            _manualOpen ? 'Masquer' : 'Coller le lien',
                          ),
                        ),
                      ),
                    ],
                  ),
                  if ((AccountStore.instance.lastAuthDiagnostic ?? '')
                      .isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      AccountStore.instance.lastAuthDiagnostic!,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 10,
                        height: 1.35,
                        color: cs.onSurface.withValues(alpha: 0.4),
                        fontFamily: 'monospace',
                      ),
                    ),
                    Wrap(
                      alignment: WrapAlignment.center,
                      children: [
                        TextButton.icon(
                          onPressed: _openLogs,
                          icon: const Icon(Icons.receipt_long_rounded, size: 16),
                          label: const Text('Ouvrir les logs'),
                        ),
                        TextButton.icon(
                          onPressed: _copyDiagnostic,
                          icon: const Icon(Icons.copy_rounded, size: 16),
                          label: const Text('Copier le diagnostic'),
                        ),
                      ],
                    ),
                  ],
                  if (_manualOpen) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: _manual,
                      enabled: !_manualBusy,
                      keyboardType: TextInputType.url,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _submitManual(),
                      style: TextStyle(fontSize: 13, color: cs.onSurface),
                      decoration: InputDecoration(
                        hintText: 'http://localhost:3000/?code=…',
                        hintStyle: TextStyle(
                          fontSize: 12.5,
                          color: cs.onSurface.withValues(alpha: 0.35),
                        ),
                        filled: true,
                        fillColor: cs.surface.withValues(alpha: 0.7),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 44,
                      child: FilledButton(
                        onPressed: _manualBusy ? null : _submitManual,
                        child: _manualBusy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Text('Valider le lien'),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Sur la page localhost, copie l’adresse complète depuis la barre du navigateur.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 10.5,
                        height: 1.35,
                        color: cs.onSurface.withValues(alpha: 0.4),
                      ),
                    ),
                  ],
                ],
                if (_phase != _BubblePhase.success) ...[
                  const SizedBox(height: 10),
                  TextButton(
                    onPressed: _cancel,
                    style: TextButton.styleFrom(
                      foregroundColor: cs.onSurface.withValues(alpha: 0.55),
                    ),
                    child: const Text('Annuler'),
                  ),
                ],
              ],
          ),
        ),
      ),
    );
  }

  String get _statusText {
    if (_phase == _BubblePhase.success) {
      return 'Ta session est enregistrée sur cet appareil.';
    }
    if (_phase == _BubblePhase.error) {
      return _error ?? 'La connexion n’a pas abouti.';
    }
    return 'Confirme ton compte dans le navigateur, puis reviens ici.';
  }
}

class _PulsingProviderIcon extends StatelessWidget {
  const _PulsingProviderIcon({
    required this.provider,
    required this.pulse,
    required this.phase,
  });

  final AuthProviderId provider;
  final Animation<double> pulse;
  final _BubblePhase phase;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final success = phase == _BubblePhase.success;
    return AnimatedBuilder(
      animation: pulse,
      builder: (context, _) {
        final wave = (math.sin(pulse.value * math.pi * 2) + 1) / 2;
        return SizedBox(
          width: 104,
          height: 104,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (!success)
                Container(
                  width: 78 + wave * 18,
                  height: 78 + wave * 18,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: cs.primary.withValues(alpha: 0.08 + wave * 0.16),
                      width: 1.4,
                    ),
                  ),
                ),
              if (!success)
                Container(
                  width: 64 + wave * 8,
                  height: 64 + wave * 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: cs.primary.withValues(alpha: 0.05 + wave * 0.04),
                  ),
                ),
              Container(
                width: 66,
                height: 66,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: success ? cs.primary : cs.surface,
                  border: Border.all(
                    color: success
                        ? cs.primary
                        : cs.outline.withValues(alpha: 0.22),
                    width: 1.5,
                  ),
                ),
                alignment: Alignment.center,
                child: success
                    ? Icon(Icons.check_rounded, color: cs.onPrimary, size: 34)
                    : _ProviderIcon(provider: provider, size: 30),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _WaitingDots extends StatefulWidget {
  const _WaitingDots({required this.color});

  final Color color;

  @override
  State<_WaitingDots> createState() => _WaitingDotsState();
}

class _WaitingDotsState extends State<_WaitingDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 3; i++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Opacity(
                  opacity: 0.25 +
                      0.75 *
                          ((math.sin(
                                        (_controller.value * 2 * math.pi) -
                                            i * 0.7,
                                      ) +
                                      1) /
                                  2),
                  child: Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: widget.color,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  const _RoundIconButton({
    required this.icon,
    required this.onTap,
    required this.tooltip,
    this.size = 38,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;
  final double size;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: cs.surfaceContainerHigh,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(
              icon,
              size: size * 0.52,
              color: cs.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}

class _ProviderIcon extends StatelessWidget {
  const _ProviderIcon({required this.provider, this.size = 22});

  final AuthProviderId provider;
  final double size;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return switch (provider) {
      AuthProviderId.google => _GoogleG(size: size),
      AuthProviderId.discord => Icon(
        SimpleIcons.discord,
        color: const Color(0xFF5865F2),
        size: size,
      ),
      AuthProviderId.github => Icon(
        SimpleIcons.github,
        color: cs.onSurface,
        size: size,
      ),
      AuthProviderId.apple => Icon(
        SimpleIcons.apple,
        color: cs.onSurface,
        size: size + 1,
      ),
      AuthProviderId.microsoft => Icon(
        Icons.window_rounded,
        color: cs.onSurface,
        size: size - 1,
      ),
      AuthProviderId.facebook => Icon(
        SimpleIcons.facebook,
        color: const Color(0xFF1877F2),
        size: size,
      ),
    };
  }
}

class _GoogleG extends StatelessWidget {
  const _GoogleG({this.size = 22});

  final double size;

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      shaderCallback: (bounds) => const LinearGradient(
        colors: [
          Color(0xFF4285F4),
          Color(0xFFEA4335),
          Color(0xFFFBBC05),
          Color(0xFF34A853),
        ],
      ).createShader(bounds),
      blendMode: BlendMode.srcIn,
      child: Icon(
        SimpleIcons.google,
        size: size,
        color: Colors.white,
      ),
    );
  }
}

/// Email sign-in / sign-up sheet. New accounts go straight to the 4-step
/// profile onboarding, exactly like the re:otaku flow.
Future<void> showEmailAuthSheet(
  BuildContext context, {
  bool signUp = false,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _EmailAuthSheet(signUp: signUp),
  );
}

class _EmailAuthSheet extends StatefulWidget {
  const _EmailAuthSheet({required this.signUp});

  final bool signUp;

  @override
  State<_EmailAuthSheet> createState() => _EmailAuthSheetState();
}

class _EmailAuthSheetState extends State<_EmailAuthSheet> {
  late bool _signUp = widget.signUp;
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _obscure = true;
  bool _busy = false;
  String? _error;
  String? _notice;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _email.text.trim();
    final password = _password.text;
    if (!email.contains('@') || !email.contains('.')) {
      setState(() => _error = 'Entre une adresse email valide.');
      return;
    }
    if (password.length < 6) {
      setState(() => _error = 'Le mot de passe doit faire 6 caractères minimum.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    final ok = await AccountStore.instance.signInLocal(
      email: email,
      password: password,
      create: _signUp,
    );
    if (!mounted) return;
    if (!ok) {
      final needsConfirmation = AccountStore.instance.lastAuthNeedsConfirmation;
      setState(() {
        _busy = false;
        _notice = needsConfirmation
            ? AccountStore.instance.lastAuthError
            : null;
        _error = needsConfirmation
            ? null
            : AccountStore.instance.lastAuthError;
      });
      return;
    }
    setState(() => _busy = false);
    final navigator = Navigator.of(context, rootNavigator: true);
    Navigator.of(context).pop();
    if (!AccountStore.instance.profile.onboardingDone) {
      _openOnboarding(navigator.context);
    } else {
      ScaffoldMessenger.of(navigator.context).showSnackBar(
        const SnackBar(content: Text('Content de te revoir !')),
      );
    }
  }

  Future<void> _sendMagicLink() async {
    final email = _email.text.trim();
    if (!email.contains('@') || !email.contains('.')) {
      setState(() => _error = 'Entre une adresse email valide.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    final outcome = await AuthService.instance.sendMagicLink(email);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = outcome.success ? null : outcome.message;
      _notice = outcome.success ? outcome.message : null;
    });
  }

  Future<void> _forgotPassword() async {
    final email = _email.text.trim();
    if (!email.contains('@') || !email.contains('.')) {
      setState(() => _error = 'Entre une adresse email valide.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    final outcome = await AuthService.instance.resetPassword(email);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = outcome.success ? null : outcome.message;
      _notice = outcome.success ? outcome.message : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.94;
    final title = _signUp ? 'Créer un compte' : 'Se connecter';

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
      child: Container(
        constraints: BoxConstraints(maxHeight: maxHeight),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        ),
        child: SafeArea(
          top: false,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 380),
            curve: Curves.easeOutCubic,
            builder: (context, value, child) {
              return Opacity(
                opacity: value,
                child: Transform.translate(
                  offset: Offset(0, 16 * (1 - value)),
                  child: child,
                ),
              );
            },
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      _RoundIconButton(
                        icon: Broken.arrow_left_2,
                        onTap: () {
                          final rootContext = Navigator.of(
                            context,
                            rootNavigator: true,
                          ).context;
                          Navigator.of(context).pop();
                          showLoginSheet(rootContext);
                        },
                        tooltip: 'Retour',
                      ),
                      const Spacer(),
                      _RoundIconButton(
                        icon: Icons.close_rounded,
                        onTap: () => Navigator.of(context).pop(),
                        tooltip: 'Fermer',
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Center(
                    child: Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: cs.primary.withValues(alpha: 0.14),
                      ),
                      child: Icon(
                        _signUp
                            ? Icons.person_add_alt_1_rounded
                            : Icons.mail_outline_rounded,
                        color: cs.primary,
                        size: 27,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 27,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.7,
                      color: cs.onSurface,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    _signUp
                        ? 'Quelques secondes pour rejoindre Watchtower.'
                        : 'Retrouve ta liste et ta progression.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.4,
                      color: cs.onSurface.withValues(alpha: 0.55),
                    ),
                  ),
                  const SizedBox(height: 22),
                  _AuthField(
                    label: 'Email',
                    hint: 'toi@exemple.com',
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 12),
                  _AuthField(
                    label: 'Mot de passe',
                    hint: '••••••••',
                    controller: _password,
                    obscureText: _obscure,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _busy ? null : _submit(),
                    suffix: IconButton(
                      onPressed: () => setState(() => _obscure = !_obscure),
                      icon: Icon(
                        _obscure ? Broken.eye_slash : Broken.eye,
                        size: 19,
                        color: cs.onSurface.withValues(alpha: 0.55),
                      ),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _error!,
                      style: TextStyle(fontSize: 12.5, color: cs.error),
                    ),
                  ],
                  if (_notice != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: cs.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _notice!,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.4,
                          color: cs.primary,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    height: 52,
                    child: FilledButton(
                      onPressed: _busy ? null : _submit,
                      style: FilledButton.styleFrom(
                        backgroundColor: cs.primary,
                        foregroundColor: cs.onPrimary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(26),
                        ),
                      ),
                      child: _busy
                          ? SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: cs.onPrimary,
                              ),
                            )
                          : Text(
                              _signUp ? 'Créer mon compte' : 'Se connecter',
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                  ),
                  if (!_signUp)
                    Center(
                      child: TextButton(
                        onPressed: _busy ? null : _forgotPassword,
                        child: Text(
                          'Mot de passe oublié ?',
                          style: TextStyle(
                            fontSize: 13,
                            color: cs.onSurface.withValues(alpha: 0.55),
                          ),
                        ),
                      ),
                    ),
                  if (!_signUp)
                    Center(
                      child: TextButton.icon(
                        onPressed: _busy ? null : _sendMagicLink,
                        icon: Icon(
                          Icons.auto_awesome_rounded,
                          size: 16,
                          color: cs.primary,
                        ),
                        label: const Text('Recevoir un lien magique'),
                        style: TextButton.styleFrom(
                          foregroundColor: cs.primary,
                          textStyle: const TextStyle(fontSize: 13),
                        ),
                      ),
                    ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        _signUp ? 'Déjà un compte ? ' : 'Pas encore de compte ? ',
                        style: TextStyle(
                          fontSize: 13.5,
                          color: cs.onSurface.withValues(alpha: 0.65),
                        ),
                      ),
                      TextButton(
                        onPressed: () => setState(() {
                          _signUp = !_signUp;
                          _error = null;
                          _notice = null;
                        }),
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          foregroundColor: cs.primary,
                        ),
                        child: Text(
                          _signUp ? 'Se connecter' : 'Créer un compte',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AuthField extends StatelessWidget {
  const _AuthField({
    required this.label,
    required this.hint,
    required this.controller,
    this.keyboardType,
    this.textInputAction,
    this.obscureText = false,
    this.suffix,
    this.onSubmitted,
  });

  final String label;
  final String hint;
  final TextEditingController controller;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final bool obscureText;
  final Widget? suffix;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.2,
            color: cs.onSurface.withValues(alpha: 0.55),
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          textInputAction: textInputAction,
          obscureText: obscureText,
          onSubmitted: onSubmitted,
          style: TextStyle(fontSize: 15, color: cs.onSurface),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(
              fontSize: 14,
              color: cs.onSurface.withValues(alpha: 0.3),
            ),
            suffixIcon: suffix,
            filled: true,
            fillColor: cs.surfaceContainerHigh,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 15,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(
                color: cs.outline.withValues(alpha: 0.12),
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: cs.primary, width: 1.6),
            ),
          ),
        ),
      ],
    );
  }
}

void _openOnboarding(BuildContext context) {
  Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(
      builder: (_) => const ProfileOnboardingScreen(),
    ),
  );
}
