import 'dart:async';
import 'dart:io' if (dart.library.js_interop) 'package:watchtower/utils/io_stub.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:watchtower/modules/more/settings/appearance/providers/display_prefs_provider.dart';
import 'package:watchtower/modules/onboarding/onboarding_fallback_catalog.dart';
import 'package:watchtower/modules/onboarding/onboarding_media_service.dart';
import 'package:watchtower/modules/profile/account_store.dart';
import 'package:watchtower/modules/profile/auth_flow.dart';
import 'package:watchtower/modules/profile/profile_onboarding_screen.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:watchtower/providers/storage_provider.dart';
import 'package:watchtower/utils/cached_network.dart';
import 'package:watchtower/utils/tv.dart';

const String _onboardingMarkerFileName = '.onboarding_complete';

Future<File> _markerFile() async {
  final dir = await getApplicationSupportDirectory();
  return File('${dir.path}/$_onboardingMarkerFileName');
}

Future<bool> onboardingIsComplete() async {
  if (kIsWeb) return true;
  try {
    return (await _markerFile()).existsSync();
  } catch (_) {
    return false;
  }
}

Future<void> markOnboardingComplete() async {
  try {
    final f = await _markerFile();
    await f.create(recursive: true);
    await f.writeAsString('done');
  } catch (_) {}
}

/// RE:OTAKU-style first run:
/// welcome → language → preparation → profile studio → permissions.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen>
    with WidgetsBindingObserver {
  final _page = PageController();
  int _currentPage = 0;
  bool _openingProfile = false;

  bool _storageGranted = false;
  bool _notifGranted = false;
  bool _installGranted = false;
  bool _overlayGranted = false;
  bool _batteryGranted = false;
  bool _busyStorage = false;
  bool _busyNotif = false;
  bool _busyInstall = false;
  bool _busyOverlay = false;
  bool _busyBattery = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    if (kIsWeb) return;
    if (!Platform.isAndroid && !Platform.isIOS) {
      if (!mounted) return;
      setState(() {
        _storageGranted = true;
        _notifGranted = true;
        _installGranted = true;
        _overlayGranted = true;
      });
      return;
    }
    if (Platform.isIOS) {
      final n = await Permission.notification.status;
      if (!mounted) return;
      setState(() {
        _storageGranted = true;
        _notifGranted = n.isGranted;
        _installGranted = true;
        _overlayGranted = true;
      });
      return;
    }
    final s = await Permission.manageExternalStorage.status;
    final legacyStorage = await Permission.storage.status;
    final n = await Permission.notification.status;
    final i = await Permission.requestInstallPackages.status;
    final o = await Permission.systemAlertWindow.status;
    final b = await Permission.ignoreBatteryOptimizations.status;
    if (!mounted) return;
    setState(() {
      _storageGranted = s.isGranted || legacyStorage.isGranted;
      _notifGranted = n.isGranted;
      _installGranted = i.isGranted;
      _overlayGranted = o.isGranted;
      _batteryGranted = b.isGranted;
    });
  }

  Future<void> _reqStorage() async {
    if (_busyStorage) return;
    setState(() => _busyStorage = true);
    bool granted = false;
    try {
      granted = await StorageProvider().requestPermission();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _storageGranted = granted;
      _busyStorage = false;
    });
  }

  Future<void> _reqNotif() async {
    if (_busyNotif) return;
    setState(() => _busyNotif = true);
    bool granted = false;
    try {
      final status = await Permission.notification.status;
      if (status.isPermanentlyDenied) {
        await openAppSettings();
        granted = (await Permission.notification.status).isGranted;
      } else {
        granted = (await Permission.notification.request()).isGranted;
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _notifGranted = granted;
      _busyNotif = false;
    });
  }

  Future<void> _reqInstall() async {
    if (_busyInstall) return;
    setState(() => _busyInstall = true);
    bool granted = false;
    try {
      if (!kIsWeb && Platform.isAndroid) {
        final status = await Permission.requestInstallPackages.status;
        if (status.isPermanentlyDenied) {
          await openAppSettings();
          granted =
              (await Permission.requestInstallPackages.status).isGranted;
        } else {
          granted =
              (await Permission.requestInstallPackages.request()).isGranted;
        }
      } else {
        granted = true;
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _installGranted = granted;
      _busyInstall = false;
    });
  }

  Future<void> _reqOverlay() async {
    if (_busyOverlay) return;
    setState(() => _busyOverlay = true);
    bool granted = false;
    try {
      if (!kIsWeb && Platform.isAndroid) {
        final status = await Permission.systemAlertWindow.status;
        if (status.isPermanentlyDenied) {
          await openAppSettings();
          granted = (await Permission.systemAlertWindow.status).isGranted;
        } else {
          granted = (await Permission.systemAlertWindow.request()).isGranted;
        }
      } else {
        granted = true;
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _overlayGranted = granted;
      _busyOverlay = false;
    });
  }

  Future<void> _reqBattery() async {
    if (_busyBattery) return;
    setState(() => _busyBattery = true);
    bool granted = false;
    try {
      if (!kIsWeb && Platform.isAndroid) {
        final status = await Permission.ignoreBatteryOptimizations.status;
        if (status.isPermanentlyDenied) {
          await openAppSettings();
          granted =
              (await Permission.ignoreBatteryOptimizations.status).isGranted;
        } else {
          granted =
              (await Permission.ignoreBatteryOptimizations.request()).isGranted;
        }
      } else {
        granted = true;
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _batteryGranted = granted;
      _busyBattery = false;
    });
  }

  void _goTo(int index) {
    _page.animateToPage(
      index,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeInOut,
    );
  }

  Future<void> _openProfile() async {
    if (_openingProfile) return;
    _openingProfile = true;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ProfileOnboardingScreen()),
    );
    _openingProfile = false;
    if (mounted) _goTo(3);
  }

  Future<void> _login() async {
    await showLoginSheet(context);
    if (!mounted) return;
    if (AccountStore.instance.profile.signedIn) await _finish();
  }

  Future<void> _finish() async {
    await markOnboardingComplete();
    if (mounted) context.go('/MangaLibrary');
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: PageView(
          controller: _page,
          physics: const NeverScrollableScrollPhysics(),
          onPageChanged: (i) => setState(() => _currentPage = i),
          children: [
            TickerMode(
              enabled: _currentPage == 0,
              child: _WelcomePage(
                onStart: () => _goTo(1),
                onLogin: _login,
              ),
            ),
            TickerMode(
              enabled: _currentPage == 1,
              child: _LanguagePage(
                onBack: () => _goTo(0),
                onContinue: () => _goTo(2),
              ),
            ),
            TickerMode(
              enabled: _currentPage == 2,
              child: _PreparationPage(onDone: _openProfile),
            ),
            _PermissionsPage(
              storageGranted: _storageGranted,
              notifGranted: _notifGranted,
              installGranted: _installGranted,
              overlayGranted: _overlayGranted,
              batteryGranted: _batteryGranted,
              busyStorage: _busyStorage,
              busyNotif: _busyNotif,
              busyInstall: _busyInstall,
              busyOverlay: _busyOverlay,
              busyBattery: _busyBattery,
              onStorage: _reqStorage,
              onNotif: _reqNotif,
              onInstall: _reqInstall,
              onOverlay: _reqOverlay,
              onBattery: _reqBattery,
              onFinish: _finish,
            ),
          ],
        ),
      ),
    );
  }
}

class _OnboardingCopy {
  const _OnboardingCopy({
    required this.start,
    required this.haveAccount,
    required this.tagline,
    required this.languageTitle,
    required this.languageSubtitle,
    required this.searchLanguage,
    required this.continueLabel,
    required this.preparationTitle,
    required this.preparationSubtitle,
    required this.preparing,
  });

  final String start;
  final String haveAccount;
  final String tagline;
  final String languageTitle;
  final String languageSubtitle;
  final String searchLanguage;
  final String continueLabel;
  final String preparationTitle;
  final String preparationSubtitle;
  final String preparing;

  static _OnboardingCopy of(BuildContext context) {
    return switch (Localizations.localeOf(context).languageCode) {
      'en' => const _OnboardingCopy(
          start: 'Get started',
          haveAccount: 'I have an account',
          tagline: 'All your anime, manga and music, in one place.',
          languageTitle: 'Choose your language',
          languageSubtitle:
              'It will be used in the app and for subtitles. You can change it later in Settings.',
          searchLanguage: 'Search a language',
          continueLabel: 'Continue',
          preparationTitle: 'Setting things up',
          preparationSubtitle: 'Hold still, it won’t take long.',
          preparing: 'Almost ready',
        ),
      'es' => const _OnboardingCopy(
          start: 'Empezar',
          haveAccount: 'Ya tengo cuenta',
          tagline: 'Todo tu anime, manga y música, en un solo lugar.',
          languageTitle: 'Elige tu idioma',
          languageSubtitle:
              'Se usará en la app y en los subtítulos. Puedes cambiarlo en Ajustes.',
          searchLanguage: 'Buscar un idioma',
          continueLabel: 'Continuar',
          preparationTitle: 'Preparándolo todo',
          preparationSubtitle: 'Espera un momento, no tardará mucho.',
          preparing: 'Casi listo',
        ),
      _ => const _OnboardingCopy(
          start: 'Commencer',
          haveAccount: 'J’ai déjà un compte',
          tagline: 'Tout ton anime, manga et musique, au même endroit.',
          languageTitle: 'Choisissez votre langue',
          languageSubtitle:
              'Elle servira dans l’app et pour les sous-titres. Modifiable plus tard dans les réglages.',
          searchLanguage: 'Rechercher une langue',
          continueLabel: 'Continuer',
          preparationTitle: 'On prépare tout',
          preparationSubtitle: 'Un instant, ça ne va pas tarder.',
          preparing: 'Presque prêt',
        ),
    };
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Page 1 — Welcome
// ─────────────────────────────────────────────────────────────────────────────

class _WelcomePage extends StatefulWidget {
  const _WelcomePage({required this.onStart, required this.onLogin});

  final VoidCallback onStart;
  final VoidCallback onLogin;

  @override
  State<_WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<_WelcomePage> {
  static const _greetings = [
    'Bonjour',
    'Hello',
    'Hola',
    'Olá',
    'Ciao',
    'Hallo',
    'こんにちは',
    'Привет',
  ];

  Timer? _timer;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 2400), (_) {
      if (!mounted) return;
      setState(() => _index = (_index + 1) % _greetings.length);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final copy = _OnboardingCopy.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxHeight < 700;
        final logoWidth = compact ? 142.0 : 196.0;
        final greetingSize = compact ? 38.0 : 52.0;
        return Stack(
          fit: StackFit.expand,
          children: [
            const _PosterWall(),
            const _WelcomeScrim(),
            SafeArea(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(24, 24, 24, compact ? 20 : 32),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SvgPicture.asset(
                          'assets/app_icons/watchtower_wordmark.svg',
                          width: logoWidth,
                          colorFilter: const ColorFilter.mode(
                            Colors.white,
                            BlendMode.srcIn,
                          ),
                          semanticsLabel: 'Watchtower',
                        ),
                        SizedBox(height: compact ? 8 : 14),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 500),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          transitionBuilder: (child, animation) =>
                              FadeTransition(
                            opacity: animation,
                            child: SlideTransition(
                              position: Tween<Offset>(
                                begin: const Offset(0, 0.18),
                                end: Offset.zero,
                              ).animate(animation),
                              child: child,
                            ),
                          ),
                          child: Text(
                            _greetings[_index],
                            key: ValueKey(_index),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: greetingSize,
                              height: 1.05,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -1.4,
                            ),
                          ),
                        ),
                        SizedBox(height: compact ? 8 : 10),
                        Text(
                          copy.tagline,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.72),
                            fontSize: compact ? 15 : 17,
                            height: 1.35,
                          ),
                        ),
                        SizedBox(height: compact ? 18 : 28),
                        _PrimaryPill(
                          label: copy.start,
                          accent: cs.primary,
                          onTap: widget.onStart,
                          autofocus: true,
                        ),
                        const SizedBox(height: 6),
                        TextButton(
                          onPressed: widget.onLogin,
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.white,
                            minimumSize: const Size(0, 48),
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            textStyle: TextStyle(
                              fontSize: compact ? 15 : 17,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          child: Text(copy.haveAccount),
                        ),
                      ],
                    ),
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

class _WelcomeScrim extends StatelessWidget {
  const _WelcomeScrim();

  @override
  Widget build(BuildContext context) {
    return const IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0x8C000000),
              Color(0x0D000000),
              Color(0x33000000),
              Color(0xDB000000),
              Colors.black,
            ],
            stops: [0, 0.18, 0.38, 0.62, 0.76],
          ),
        ),
      ),
    );
  }
}

class _PrimaryPill extends StatelessWidget {
  const _PrimaryPill({
    required this.label,
    required this.accent,
    required this.onTap,
    this.autofocus = false,
  });

  final String label;
  final Color accent;
  final VoidCallback onTap;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: onTap,
        autofocus: autofocus,
        style: FilledButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          minimumSize: const Size.fromHeight(54),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
          side: BorderSide(color: accent.withValues(alpha: 0.0), width: 2),
        ),
        child: Text(label),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Poster wall — full-bleed, slowly drifting real covers.
// ─────────────────────────────────────────────────────────────────────────────

class _PosterWall extends StatefulWidget {
  const _PosterWall();

  @override
  State<_PosterWall> createState() => _PosterWallState();
}

class _PosterWallState extends State<_PosterWall>
    with SingleTickerProviderStateMixin {
  late final AnimationController _drift = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 64),
  )..repeat();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _drift.stop();
    } else if (!_drift.isAnimating) {
      _drift.repeat();
    }
  }

  @override
  void dispose() {
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pool = _posterPool();
    return LayoutBuilder(
      builder: (context, constraints) {
        final count = constraints.maxWidth >= 1000
            ? 8
            : constraints.maxWidth >= 700
                ? 6
                : 4;
        return ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(0, -0.9),
                    radius: 1.15,
                    colors: [Color(0xFF1A2C4D), Color(0xFF05070C), Colors.black],
                  ),
                ),
              ),
              Positioned.fill(
                child: Transform.rotate(
                  angle: -0.12,
                  child: Transform.scale(
                    scale: 1.08,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var i = 0; i < count; i++)
                          Expanded(
                            child: _PosterColumn(
                              images: [
                                for (var j = 0; j < 6; j++)
                                  pool[(i + j * count) % pool.length],
                              ],
                              controller: _drift,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _PosterColumn extends StatelessWidget {
  const _PosterColumn({required this.images, required this.controller});

  final List<ShowcaseItem> images;
  final AnimationController controller;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final itemHeight = constraints.maxWidth * 1.5;
        final groupHeight = images.length * (itemHeight + 10);
        final doubled = [...images, ...images];
        return ClipRect(
          child: AnimatedBuilder(
            animation: controller,
            builder: (context, child) => Transform.translate(
              offset: Offset(0, -controller.value * groupHeight),
              child: child,
            ),
            child: OverflowBox(
              minHeight: 0,
              maxHeight: double.infinity,
              alignment: Alignment.topCenter,
              child: SizedBox(
                height: groupHeight * 2,
                child: Column(
                  children: [
                    for (final item in doubled)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: AspectRatio(
                          aspectRatio: 2 / 3,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: cachedNetworkImage(
                              imageUrl: item.imageUrl,
                              width: constraints.maxWidth,
                              height: itemHeight,
                              fit: BoxFit.cover,
                              loadingWidget: const ColoredBox(
                                color: Color(0xFF14161B),
                              ),
                              errorWidget: const ColoredBox(
                                color: Color(0xFF14161B),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

List<ShowcaseItem> _posterPool() {
  final pool = <ShowcaseItem>[];
  for (final spec in [
    OnboardingFallbackCatalog.anime,
    OnboardingFallbackCatalog.manga,
    OnboardingFallbackCatalog.novels,
    OnboardingFallbackCatalog.series,
    OnboardingFallbackCatalog.films,
  ]) {
    pool.addAll(spec);
  }
  return pool.isEmpty ? OnboardingFallbackCatalog.anime : pool;
}

// ─────────────────────────────────────────────────────────────────────────────
// Page 2 — Language
// ─────────────────────────────────────────────────────────────────────────────

class _LanguageOption {
  const _LanguageOption({
    required this.locale,
    required this.native,
    required this.english,
    required this.flag,
  });

  final Locale locale;
  final String native;
  final String english;
  final String flag;

  String get key => locale.countryCode == null
      ? locale.languageCode
      : '${locale.languageCode}_${locale.countryCode}';
}

const _languages = <_LanguageOption>[
  _LanguageOption(
    locale: Locale('fr'),
    native: 'Français',
    english: 'French',
    flag: '🇫🇷',
  ),
  _LanguageOption(
    locale: Locale('en'),
    native: 'English',
    english: 'English',
    flag: '🇬🇧',
  ),
  _LanguageOption(
    locale: Locale('es'),
    native: 'Español',
    english: 'Spanish',
    flag: '🇪🇸',
  ),
  _LanguageOption(
    locale: Locale('es', '419'),
    native: 'Español (Latinoamérica)',
    english: 'Spanish (Latin America)',
    flag: '🇲🇽',
  ),
  _LanguageOption(
    locale: Locale('pt'),
    native: 'Português',
    english: 'Portuguese',
    flag: '🇵🇹',
  ),
  _LanguageOption(
    locale: Locale('pt', 'BR'),
    native: 'Português (Brasil)',
    english: 'Portuguese (Brazil)',
    flag: '🇧🇷',
  ),
  _LanguageOption(
    locale: Locale('de'),
    native: 'Deutsch',
    english: 'German',
    flag: '🇩🇪',
  ),
  _LanguageOption(
    locale: Locale('it'),
    native: 'Italiano',
    english: 'Italian',
    flag: '🇮🇹',
  ),
  _LanguageOption(
    locale: Locale('ja'),
    native: '日本語',
    english: 'Japanese',
    flag: '🇯🇵',
  ),
  _LanguageOption(
    locale: Locale('ru'),
    native: 'Русский',
    english: 'Russian',
    flag: '🇷🇺',
  ),
  _LanguageOption(
    locale: Locale('tr'),
    native: 'Türkçe',
    english: 'Turkish',
    flag: '🇹🇷',
  ),
  _LanguageOption(
    locale: Locale('ar'),
    native: 'العربية',
    english: 'Arabic',
    flag: '🇸🇦',
  ),
  _LanguageOption(
    locale: Locale('hi'),
    native: 'हिन्दी',
    english: 'Hindi',
    flag: '🇮🇳',
  ),
  _LanguageOption(
    locale: Locale('id'),
    native: 'Bahasa Indonesia',
    english: 'Indonesian',
    flag: '🇮🇩',
  ),
  _LanguageOption(
    locale: Locale('th'),
    native: 'ไทย',
    english: 'Thai',
    flag: '🇹🇭',
  ),
  _LanguageOption(
    locale: Locale('zh'),
    native: '中文',
    english: 'Chinese',
    flag: '🇨🇳',
  ),
  _LanguageOption(
    locale: Locale('as'),
    native: 'অসমীয়া',
    english: 'Assamese',
    flag: '🇮🇳',
  ),
];

class _LanguagePage extends ConsumerStatefulWidget {
  const _LanguagePage({required this.onBack, required this.onContinue});

  final VoidCallback onBack;
  final VoidCallback onContinue;

  @override
  ConsumerState<_LanguagePage> createState() => _LanguagePageState();
}

class _LanguagePageState extends ConsumerState<_LanguagePage> {
  final _search = TextEditingController();
  String _query = '';
  String _selectedKey = 'fr';
  bool _selectedInitialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_selectedInitialized) {
      _selectedKey = _keyFor(Localizations.localeOf(context));
      _selectedInitialized = true;
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  static String _keyFor(Locale locale) {
    for (final option in _languages) {
      if (option.locale.languageCode == locale.languageCode &&
          (option.locale.countryCode == null ||
              option.locale.countryCode == locale.countryCode)) {
        return option.key;
      }
    }
    for (final option in _languages) {
      if (option.locale.languageCode == locale.languageCode) {
        return option.key;
      }
    }
    return 'fr';
  }

  List<_LanguageOption> get _visible {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _languages;
    return _languages
        .where(
          (l) =>
              l.native.toLowerCase().contains(q) ||
              l.english.toLowerCase().contains(q) ||
              l.key.toLowerCase().contains(q),
        )
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final copy = _OnboardingCopy.of(context);
    final cs = Theme.of(context).colorScheme;
    final visible = _visible;
    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: Row(
              children: [
                _RoundBackButton(onTap: widget.onBack),
                Expanded(
                  child: Text(
                    copy.languageTitle,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 44),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        copy.languageSubtitle,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.62),
                          fontSize: 14.5,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 18),
                      _LanguageSearchField(
                        controller: _search,
                        hint: copy.searchLanguage,
                        onChanged: (value) => setState(() => _query = value),
                      ),
                      const SizedBox(height: 18),
                      if (visible.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 36),
                          child: Text(
                            '—',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.3),
                              fontSize: 22,
                            ),
                          ),
                        )
                      else
                        Container(
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                            color: const Color(0xFF1C1C1E),
                            borderRadius: BorderRadius.circular(22),
                          ),
                          child: Column(
                            children: [
                              for (var i = 0; i < visible.length; i++) ...[
                                _LanguageRow(
                                  option: visible[i],
                                  selected: visible[i].key == _selectedKey,
                                  accent: cs.primary,
                                  autofocus: false,
                                  onTap: () {
                                    setState(
                                      () => _selectedKey = visible[i].key,
                                    );
                                    ref
                                        .read(
                                          appLanguageOverrideProvider.notifier,
                                        )
                                        .set(visible[i].locale);
                                  },
                                ),
                                if (i != visible.length - 1)
                                  Divider(
                                    height: 0.5,
                                    thickness: 0.5,
                                    indent: 18,
                                    color: Colors.white.withValues(alpha: 0.14),
                                  ),
                              ],
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 22),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: _PrimaryPill(
                  label: copy.continueLabel,
                  accent: cs.primary,
                  onTap: widget.onContinue,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LanguageSearchField extends StatelessWidget {
  const _LanguageSearchField({
    required this.controller,
    required this.hint,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: const Color(0xFF1C1C1E),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(
            Icons.search_rounded,
            size: 20,
            color: Colors.white.withValues(alpha: 0.45),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              style: const TextStyle(color: Colors.white, fontSize: 15.5),
              cursorColor: Theme.of(context).colorScheme.primary,
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                hintText: hint,
                hintStyle: TextStyle(
                  color: Colors.white.withValues(alpha: 0.32),
                  fontSize: 15,
                ),
              ),
            ),
          ),
          if (controller.text.isNotEmpty)
            IconButton(
              onPressed: () {
                controller.clear();
                onChanged('');
              },
              icon: Icon(
                Icons.close_rounded,
                size: 18,
                color: Colors.white.withValues(alpha: 0.45),
              ),
            ),
        ],
      ),
    );
  }
}

class _LanguageRow extends StatelessWidget {
  const _LanguageRow({
    required this.option,
    required this.selected,
    required this.accent,
    required this.autofocus,
    required this.onTap,
  });

  final _LanguageOption option;
  final bool selected;
  final Color accent;
  final bool autofocus;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: ListTile(
        onTap: onTap,
        autofocus: autofocus,
      selected: selected,
      selectedTileColor: accent.withValues(alpha: 0.10),
      focusColor: tvFocusWash(
        context,
        Colors.white.withValues(alpha: 0.08),
      ),
      minVerticalPadding: 12,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 2),
      leading: Text(
        option.flag,
        style: const TextStyle(fontSize: 24, height: 1),
      ),
      title: Text(
        option.native,
        style: TextStyle(
          color: selected ? accent : Colors.white,
          fontSize: 16.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(
        option.english,
        style: TextStyle(
          color: Colors.white.withValues(alpha: 0.48),
          fontSize: 13,
        ),
      ),
        trailing: selected
            ? Icon(Icons.check_rounded, color: accent, size: 22)
            : null,
      ),
    );
  }
}

class _RoundBackButton extends StatelessWidget {
  const _RoundBackButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 44,
      height: 44,
      child: Material(
        color: Colors.white.withValues(alpha: 0.10),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: const Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 18,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}



// ─────────────────────────────────────────────────────────────────────────────
// Page 3 — Preparation
// ─────────────────────────────────────────────────────────────────────────────

class _PreparationPage extends StatefulWidget {
  const _PreparationPage({required this.onDone});

  final VoidCallback onDone;

  @override
  State<_PreparationPage> createState() => _PreparationPageState();
}

class _PreparationPageState extends State<_PreparationPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fill = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );

  @override
  void initState() {
    super.initState();
    _fill.forward();
    _fill.addStatusListener(_onStatus);
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) widget.onDone();
  }

  @override
  void dispose() {
    _fill.removeStatusListener(_onStatus);
    _fill.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final copy = _OnboardingCopy.of(context);
    final cs = Theme.of(context).colorScheme;
    final hero = OnboardingFallbackCatalog.anime[3];
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxHeight < 700;
        return Stack(
          fit: StackFit.expand,
          children: [
            cachedNetworkImage(
              imageUrl: hero.imageUrl,
              width: constraints.maxWidth,
              height: constraints.maxHeight,
              fit: BoxFit.cover,
              loadingWidget: const ColoredBox(color: Colors.black),
              errorWidget: const ColoredBox(color: Colors.black),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x57000000),
                    Color(0x00000000),
                    Color(0x80000000),
                    Color(0xEB000000),
                    Colors.black,
                  ],
                  stops: [0, 0.16, 0.54, 0.78, 0.9],
                ),
              ),
            ),
            SafeArea(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(24, 24, 24, compact ? 28 : 56),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedBuilder(
                          animation: _fill,
                          builder: (context, child) {
                            final p = _fill.value.clamp(0.0, 1.0);
                            return ShaderMask(
                              blendMode: BlendMode.srcIn,
                              shaderCallback: (rect) => LinearGradient(
                                begin: Alignment.centerLeft,
                                end: Alignment.centerRight,
                                colors: [
                                  cs.primary,
                                  cs.primary,
                                  Colors.white.withValues(alpha: 0.24),
                                  Colors.white.withValues(alpha: 0.24),
                                ],
                                stops: [0, p, p, 1],
                              ).createShader(rect),
                              child: child,
                            );
                          },
                          child: SvgPicture.asset(
                            'assets/app_icons/watchtower_wordmark.svg',
                            width: compact ? 178 : 232,
                            colorFilter: const ColorFilter.mode(
                              Colors.white,
                              BlendMode.srcIn,
                            ),
                            semanticsLabel: 'Watchtower',
                          ),
                        ),
                        SizedBox(height: compact ? 18 : 26),
                        Text(
                          copy.preparationTitle,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: compact ? 26 : 34,
                            height: 1.1,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -1,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          copy.preparationSubtitle,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.72),
                            fontSize: compact ? 14 : 17,
                          ),
                        ),
                        SizedBox(height: compact ? 14 : 22),
                        AnimatedBuilder(
                          animation: _fill,
                          builder: (context, _) => Text(
                            _fill.isCompleted ? copy.preparing : '…',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.5),
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                        SizedBox(height: compact ? 14 : 22),
                        AnimatedBuilder(
                          animation: _fill,
                          builder: (context, _) {
                            if (!_fill.isCompleted) {
                              return const SizedBox(height: 54);
                            }
                            return _PrimaryPill(
                              label: copy.continueLabel,
                              accent: cs.primary,
                              onTap: widget.onDone,
                            );
                          },
                        ),
                      ],
                    ),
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

// ─────────────────────────────────────────────────────────────────────────────
// Page 4 — Permissions
// ─────────────────────────────────────────────────────────────────────────────

class _PermissionsPage extends StatelessWidget {
  const _PermissionsPage({
    required this.storageGranted,
    required this.notifGranted,
    required this.installGranted,
    required this.overlayGranted,
    required this.batteryGranted,
    required this.busyStorage,
    required this.busyNotif,
    required this.busyInstall,
    required this.busyOverlay,
    required this.busyBattery,
    required this.onStorage,
    required this.onNotif,
    required this.onInstall,
    required this.onOverlay,
    required this.onBattery,
    required this.onFinish,
  });

  final bool storageGranted;
  final bool notifGranted;
  final bool installGranted;
  final bool overlayGranted;
  final bool batteryGranted;
  final bool busyStorage;
  final bool busyNotif;
  final bool busyInstall;
  final bool busyOverlay;
  final bool busyBattery;
  final VoidCallback onStorage;
  final VoidCallback onNotif;
  final VoidCallback onInstall;
  final VoidCallback onOverlay;
  final VoidCallback onBattery;
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final isIOS = !kIsWeb && Platform.isIOS;
    final all = storageGranted && notifGranted;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 44, 24, 72),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.onboarding_permissions_title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.2,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.onboarding_permissions_body,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.52),
                    fontSize: 15,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 38),
                _PermRow(
                  icon: Icons.folder_open_rounded,
                  title: l10n.onboarding_storage,
                  subtitle: isIOS
                      ? l10n.onboarding_storage_ios
                      : l10n.onboarding_storage_android,
                  granted: storageGranted,
                  busy: busyStorage,
                  onTap: onStorage,
                ),
                const SizedBox(height: 18),
                _PermRow(
                  icon: Icons.notifications_outlined,
                  title: l10n.onboarding_notifications,
                  subtitle: l10n.onboarding_notifications_sub,
                  granted: notifGranted,
                  busy: busyNotif,
                  onTap: onNotif,
                ),
                if (!isIOS) ...[
                  const SizedBox(height: 34),
                  Row(
                    children: [
                      Expanded(
                        child: Divider(
                          color: Colors.white.withValues(alpha: 0.12),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          l10n.onboarding_optional,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.28),
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.5,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Divider(
                          color: Colors.white.withValues(alpha: 0.12),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  _PermRow(
                    icon: Icons.system_update_alt_rounded,
                    title: l10n.onboarding_install_apps,
                    subtitle: l10n.onboarding_install_apps_sub,
                    granted: installGranted,
                    busy: busyInstall,
                    onTap: onInstall,
                    optional: true,
                  ),
                  const SizedBox(height: 16),
                  _PermRow(
                    icon: Icons.picture_in_picture_rounded,
                    title: l10n.onboarding_overlay,
                    subtitle: l10n.onboarding_overlay_sub,
                    granted: overlayGranted,
                    busy: busyOverlay,
                    onTap: onOverlay,
                    optional: true,
                  ),
                  const SizedBox(height: 16),
                  _PermRow(
                    icon: Icons.battery_saver_rounded,
                    title: l10n.onboarding_battery,
                    subtitle: l10n.onboarding_battery_sub,
                    granted: batteryGranted,
                    busy: busyBattery,
                    onTap: onBattery,
                    optional: true,
                  ),
                ],
                const SizedBox(height: 42),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: onFinish,
                    style: FilledButton.styleFrom(
                      backgroundColor: all ? cs.primary : Colors.white,
                      foregroundColor: all ? cs.onPrimary : Colors.black,
                      minimumSize: const Size.fromHeight(54),
                      shape: const StadiumBorder(),
                      textStyle: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: Text(
                      all ? 'Accéder à Watchtower' : 'Passer pour l’instant',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PermRow extends StatelessWidget {
  const _PermRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.granted,
    required this.busy,
    required this.onTap,
    this.optional = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool granted;
  final bool busy;
  final VoidCallback onTap;
  final bool optional;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            icon,
            color: Colors.white.withValues(alpha: 0.7),
            size: 22,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.42),
                  fontSize: 12,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        if (granted)
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: const Color(0xFF06D6A0).withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.check_rounded,
              color: Color(0xFF06D6A0),
              size: 18,
            ),
          )
        else
          InkWell(
            onTap: busy ? null : onTap,
            borderRadius: BorderRadius.circular(10),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: busy ? 0.04 : 0.10),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.15),
                ),
              ),
              child: busy
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      context.l10n.onboarding_allow,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
          ),
      ],
    );
  }
}


