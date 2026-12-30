import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:simple_icons/simple_icons.dart';

import 'package:watchtower/core/auth/auth_service.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/profile/account_store.dart';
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
  bool _busy = false;
  String? _error;

  Future<void> _provider(AuthProviderId provider) async {
    if (_busy) return;
    final navigator = Navigator.of(context, rootNavigator: true);
    final rootContext = navigator.context;
    setState(() {
      _busy = true;
      _error = null;
    });
    showDialog<void>(
      context: rootContext,
      barrierDismissible: false,
      builder: (_) => _ProviderLoading(provider: provider.label),
    );

    final ok = await AccountStore.instance.signInProvider(provider.label);
    navigator.pop();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = ok ? null : AccountStore.instance.lastAuthError;
    });
    if (ok && rootContext.mounted) {
      _openOnboarding(rootContext);
    }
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

  Widget _providerIcon(AuthProviderId provider, ColorScheme cs) {
    return switch (provider) {
      AuthProviderId.google => const _GoogleG(),
      AuthProviderId.discord => const Icon(
        SimpleIcons.discord,
        color: Colors.white,
        size: 22,
      ),
      AuthProviderId.github => Icon(
        SimpleIcons.github,
        color: cs.onSurface,
        size: 22,
      ),
      AuthProviderId.apple => Icon(
        SimpleIcons.apple,
        color: cs.onSurface,
        size: 23,
      ),
      AuthProviderId.microsoft => Icon(
        Icons.window_rounded,
        color: cs.onSurface,
        size: 21,
      ),
      AuthProviderId.facebook => const Icon(
        SimpleIcons.facebook,
        color: Color(0xFF1877F2),
        size: 22,
      ),
    };
  }

  Widget _providerButton(
    BuildContext context,
    AuthProviderId provider,
    ColorScheme cs,
  ) {
    final isGoogle = provider == AuthProviderId.google;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: _AuthButton(
        background: isGoogle ? Colors.white : cs.surfaceContainerHigh,
        foreground: isGoogle ? Colors.black87 : cs.onSurface,
        icon: _providerIcon(provider, cs),
        label: 'Continuer avec ${provider.label}',
        onTap: _busy ? () {} : () => _provider(provider),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.92;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: Container(
        constraints: BoxConstraints(maxHeight: maxHeight),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: GestureDetector(
                    onTap: () => Navigator.of(context).pop(),
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: cs.surfaceContainerHigh,
                      ),
                      child: Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: cs.onSurface,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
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
                const SizedBox(height: 14),
                Text(
                  'Se connecter',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                    color: cs.onSurface,
                  ),
                ),
                const SizedBox(height: 22),
                FutureBuilder<AuthProviderAvailability>(
                  future: _availability,
                  builder: (context, snapshot) {
                    final availability = snapshot.data;
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 18),
                        child: Center(child: CircularProgressIndicator()),
                      );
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
                            _providerButton(context, provider, cs),
                        if (availability.email)
                          _AuthButton(
                            background: cs.surfaceContainerHigh,
                            foreground: cs.onSurface,
                            icon: Icon(
                              Icons.mail_outline_rounded,
                              color: cs.onSurface,
                              size: 23,
                            ),
                            label: 'Continuer avec votre email',
                            onTap: _busy ? () {} : () => _email(),
                          ),
                      ],
                    );
                  },
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.4,
                      color: cs.error,
                    ),
                  ),
                ],
                const SizedBox(height: 18),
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
                      onPressed: _busy ? null : () => _email(signUp: true),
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
                const SizedBox(height: 6),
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
    );
  }
}

class _AuthButton extends StatelessWidget {
  const _AuthButton({
    required this.background,
    required this.foreground,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final Color background;
  final Color foreground;
  final Widget icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(28),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(28),
        child: SizedBox(
          height: 52,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              icon,
              const SizedBox(width: 10),
              Text(
                label,
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                  color: foreground,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GoogleG extends StatelessWidget {
  const _GoogleG();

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
      child: const Icon(
        SimpleIcons.google,
        size: 22,
        color: Colors.white,
      ),
    );
  }
}

class _ProviderLoading extends StatelessWidget {
  const _ProviderLoading({required this.provider});

  final String provider;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return PopScope(
      canPop: false,
      child: Dialog(
        backgroundColor: cs.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 26, 24, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: cs.primary, strokeWidth: 3),
              const SizedBox(height: 18),
              Text(
                'Connexion à $provider…',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: cs.onSurface,
                ),
              ),
            ],
          ),
        ),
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
    });
    final ok = await AccountStore.instance.signInLocal(
      email: email,
      password: password,
      create: _signUp,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = ok ? null : AccountStore.instance.lastAuthError;
    });
    if (!ok) return;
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
    });
    final outcome = await AuthService.instance.sendMagicLink(email);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = outcome.success ? null : outcome.message;
    });
    if (outcome.success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(outcome.message ?? 'Lien envoyé.')),
      );
    }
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
    });
    final outcome = await AuthService.instance.resetPassword(email);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = outcome.success ? null : outcome.message;
    });
    if (outcome.success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(outcome.message ?? 'Email envoyé.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.92;
    final title = _signUp ? 'Créer un compte' : 'Se connecter';

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: Container(
        constraints: BoxConstraints(maxHeight: maxHeight),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    GestureDetector(
                      onTap: () {
                        final rootContext = Navigator.of(
                          context,
                          rootNavigator: true,
                        ).context;
                        Navigator.of(context).pop();
                        showLoginSheet(rootContext);
                      },
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: cs.surfaceContainerHigh,
                        ),
                        child: Icon(
                          Broken.arrow_left_2,
                          size: 20,
                          color: cs.onSurface,
                        ),
                      ),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: () => Navigator.of(context).pop(),
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: cs.surfaceContainerHigh,
                        ),
                        child: Icon(
                          Icons.close_rounded,
                          size: 20,
                          color: cs.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.7,
                    color: cs.onSurface,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _signUp
                      ? 'Quelques secondes pour rejoindre Watchtower.'
                      : 'Retrouve ta liste et ta progression.',
                  style: TextStyle(
                    fontSize: 14,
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
                    style: TextStyle(
                      fontSize: 12.5,
                      color: cs.error,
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
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 7),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: cs.onSurface.withValues(alpha: 0.6),
            ),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: cs.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(18),
          ),
          child: TextField(
            controller: controller,
            keyboardType: keyboardType,
            textInputAction: textInputAction,
            obscureText: obscureText,
            onSubmitted: onSubmitted,
            style: TextStyle(fontSize: 15.5, color: cs.onSurface),
            cursorColor: cs.primary,
            decoration: InputDecoration(
              isCollapsed: true,
              border: InputBorder.none,
              hintText: hint,
              hintStyle: TextStyle(
                fontSize: 15.5,
                color: cs.onSurface.withValues(alpha: 0.35),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 16,
              ),
              suffixIcon: suffix,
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
