import 'dart:async';
import 'dart:io';

/// Result of exchanging the code received by the loopback server.
class LoopbackAuthResult {
  const LoopbackAuthResult.success() : success = true, message = null;
  const LoopbackAuthResult.failure(this.message) : success = false;

  final bool success;
  final String? message;
}

typedef LoopbackAuthHandler = Future<LoopbackAuthResult> Function(Uri uri);

/// Catches the OAuth callback when Supabase falls back to the project's
/// `http://localhost:3000` Site URL instead of the app deep link.
///
/// Native browsers resolve `localhost` on the device, so a short-lived HTTP
/// server started before opening the browser receives the `?code=` redirect
/// even when the Supabase redirect allow-list has not been configured yet.
class LoopbackAuthServer {
  LoopbackAuthServer._(this._servers, this.port, this._handler);

  final List<HttpServer> _servers;
  final int port;
  final LoopbackAuthHandler? _handler;
  final Completer<Uri> _callback = Completer<Uri>();
  final Completer<LoopbackAuthResult> _result =
      Completer<LoopbackAuthResult>();

  Future<Uri> get callback => _callback.future;

  /// Completes after the code exchange, so the browser page shows the real
  /// outcome instead of a premature success message.
  Future<LoopbackAuthResult> get result => _result.future;
  String get redirectUrl => 'http://localhost:$port/';

  static Future<LoopbackAuthServer?> start({
    int port = 3000,
    LoopbackAuthHandler? onCallback,
  }) async {
    final servers = <HttpServer>[];
    var actualPort = port;
    for (final address in <InternetAddress>[
      InternetAddress.loopbackIPv4,
      InternetAddress.loopbackIPv6,
    ]) {
      try {
        final server = await HttpServer.bind(
          address,
          actualPort,
          v6Only: address.type == InternetAddressType.IPv6,
          shared: false,
        );
        servers.add(server);
        actualPort = server.port;
      } on SocketException {
        // The other loopback family can still catch the redirect.
      }
    }
    if (servers.isEmpty) return null;
    final server = LoopbackAuthServer._(servers, actualPort, onCallback);
    server._listen();
    return server;
  }

  void _listen() {
    for (final server in _servers) {
      server.listen(
        _handle,
        onError: (_) {},
        cancelOnError: false,
      );
    }
  }

  Future<void> _handle(HttpRequest request) async {
    final uri = request.uri;
    final params = <String, String>{
      ...uri.queryParameters,
      if (uri.fragment.isNotEmpty) ...Uri.splitQueryString(uri.fragment),
    };
    final isCallback = params.containsKey('code') ||
        params.containsKey('error') ||
        params.containsKey('error_description');

    if (!isCallback) {
      await _reply(request, _waitingPage());
      return;
    }

    if (!_callback.isCompleted) _callback.complete(uri);

    final error = params['error_description'] ?? params['error'];
    LoopbackAuthResult result;
    if (error != null) {
      result = LoopbackAuthResult.failure(error);
    } else if (_handler != null) {
      try {
        result = await _handler(uri);
      } catch (error) {
        result = LoopbackAuthResult.failure(error.toString());
      }
    } else {
      result = const LoopbackAuthResult.success();
    }

    if (!_result.isCompleted) _result.complete(result);
    await _reply(request, _pageFor(result));
    await close();
  }

  Future<void> _reply(HttpRequest request, String body) async {
    try {
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.html
        ..headers.set(HttpHeaders.cacheControlHeader, 'no-store')
        ..write(body);
      await request.response.close();
    } catch (_) {
      // The browser may have closed the tab before we answered.
    }
  }

  Future<void> close() async {
    for (final server in _servers) {
      try {
        await server.close(force: true);
      } catch (_) {}
    }
  }

  static String _pageFor(LoopbackAuthResult result) {
    if (result.success) {
      return _renderPage(
        state: 'success',
        hero: 'La tour est<br><span class="gradient">ouverte.</span>',
        lead:
            'Ta session Watchtower est prête. Reviens dans l’app pour retrouver ta liste, ta progression et tes réglages.',
        kicker: 'CONNEXION VALIDÉE',
        statusTitle: 'Bienvenue dans la tour',
        statusText:
            'La connexion a réussi sur cet appareil. Tu peux fermer cet onglet.',
        actionLabel: 'Ouvrir Watchtower',
      );
    }
    final message = result.message?.trim();
    return _renderPage(
      state: 'error',
      hero: 'Petit bug<br><span class="gradient">dans la tour.</span>',
      lead:
          'L’autorisation est arrivée, mais Watchtower n’a pas pu créer la session. Reviens dans l’app et réessaie.',
      kicker: 'CONNEXION INTERROMPUE',
      statusTitle: 'On retente ensemble ?',
      statusText: (message == null || message.isEmpty)
          ? 'La session n’a pas pu être validée.'
          : message,
      actionLabel: 'Réessayer dans Watchtower',
    );
  }

  static String _waitingPage() => _renderPage(
        state: 'waiting',
        hero: 'La porte<br><span class="gradient">s’ouvre…</span>',
        lead:
            'Ton navigateur est revenu à Watchtower. On vérifie l’autorisation, tu n’as rien d’autre à faire.',
        kicker: 'CONNEXION SÉCURISÉE',
        statusTitle: 'Validation en cours',
        statusText:
            'Garde cet onglet ouvert quelques secondes, puis reviens dans l’app.',
        actionLabel: 'Ouvrir Watchtower',
        spinner: true,
      );

  static String _renderPage({
    required String state,
    required String hero,
    required String lead,
    required String kicker,
    required String statusTitle,
    required String statusText,
    required String actionLabel,
    bool spinner = false,
  }) {
    final statusIcon = spinner
        ? '<span class="spinner" aria-hidden="true"></span>'
        : state == 'success'
            ? '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="m5 12.5 4.2 4.3L19 7" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/></svg>'
            : '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 7v6m0 4h.01" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round"/></svg>';
    return _template
        .replaceAll('__STATE__', state)
        .replaceAll('__HERO__', hero)
        .replaceAll('__LEAD__', lead)
        .replaceAll('__KICKER__', kicker)
        .replaceAll('__STATUS_TITLE__', statusTitle)
        .replaceAll('__STATUS_TEXT__', _escapeHtml(statusText))
        .replaceAll('__STATUS_ICON__', statusIcon)
        .replaceAll('__ACTION_LABEL__', actionLabel);
  }

  static const _template = r'''<!doctype html>
<html lang="fr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
<meta name="theme-color" content="#080711">
<title>Watchtower · Connexion</title>
<style>
  :root {
    color-scheme: dark;
    --ink: #f8f4ff;
    --muted: #b3abc9;
    --faint: #7d7596;
    --accent: #ff7a45;
    --violet: #8b5cf6;
    --pink: #ff5fa2;
    --bg: #080711;
    --card: rgba(22, 18, 38, .72);
    --line: rgba(255, 255, 255, .12);
  }
  * { box-sizing: border-box; }
  html, body { min-height: 100%; }
  body {
    margin: 0;
    color: var(--ink);
    font-family: ui-rounded, "SF Pro Rounded", "Nunito", system-ui, -apple-system, "Segoe UI", sans-serif;
    background:
      radial-gradient(circle at 15% 8%, rgba(139, 92, 246, .38), transparent 33%),
      radial-gradient(circle at 88% 18%, rgba(255, 95, 162, .22), transparent 29%),
      radial-gradient(circle at 50% 112%, rgba(255, 122, 69, .2), transparent 40%),
      var(--bg);
    overflow-x: hidden;
  }
  body::before {
    content: "";
    position: fixed;
    inset: 0;
    pointer-events: none;
    opacity: .6;
    background-image:
      radial-gradient(1.4px 1.4px at 12% 18%, #fff 50%, transparent 52%),
      radial-gradient(1.2px 1.2px at 32% 8%, #ffd9c2 50%, transparent 52%),
      radial-gradient(1.6px 1.6px at 74% 14%, #e6dcff 50%, transparent 52%),
      radial-gradient(1.1px 1.1px at 88% 36%, #fff 50%, transparent 52%),
      radial-gradient(1.4px 1.4px at 62% 72%, #ffd9c2 50%, transparent 52%),
      radial-gradient(1.2px 1.2px at 20% 82%, #e6dcff 50%, transparent 52%);
    background-size: 520px 500px;
    animation: drift 18s linear infinite alternate;
  }
  .shell {
    position: relative;
    z-index: 1;
    width: min(1180px, 100%);
    min-height: 100svh;
    margin: 0 auto;
    padding: clamp(18px, 4vw, 42px);
    display: flex;
    flex-direction: column;
    gap: clamp(18px, 4vw, 34px);
  }
  .topbar { display: flex; align-items: center; justify-content: space-between; gap: 16px; }
  .brand { display: flex; align-items: center; gap: 11px; font-weight: 800; letter-spacing: .16em; font-size: 12px; }
  .brand-mark {
    width: 42px; height: 42px; border-radius: 14px;
    display: grid; place-items: center;
    background: conic-gradient(from 210deg, var(--accent), var(--pink), var(--violet), var(--accent));
    box-shadow: 0 10px 32px rgba(139, 92, 246, .36);
  }
  .brand-mark span {
    display: grid; place-items: center; width: 32px; height: 32px;
    border-radius: 10px; background: #100d1d; font-size: 16px; letter-spacing: 0;
  }
  .secure {
    display: inline-flex; align-items: center; gap: 7px;
    padding: 8px 12px; border-radius: 999px;
    border: 1px solid var(--line); background: rgba(255,255,255,.04);
    color: var(--muted); font-size: 10px; font-weight: 800; letter-spacing: .14em;
  }
  .secure i { width: 7px; height: 7px; border-radius: 50%; background: #67e8a5; box-shadow: 0 0 12px #67e8a5; }
  .hero {
    flex: 1;
    display: grid;
    grid-template-columns: minmax(0, 1.06fr) minmax(300px, .94fr);
    align-items: center;
    gap: clamp(14px, 4vw, 52px);
  }
  .copy { max-width: 620px; }
  .eyebrow {
    display: inline-flex; align-items: center; gap: 9px;
    color: var(--muted); font-size: 10.5px; font-weight: 800; letter-spacing: .18em;
  }
  .eyebrow b { width: 22px; height: 2px; border-radius: 2px; background: linear-gradient(90deg, var(--accent), var(--pink)); }
  h1 {
    margin: 16px 0 14px;
    font-size: clamp(46px, 7.2vw, 84px);
    line-height: .93;
    letter-spacing: -.055em;
    font-weight: 900;
  }
  .gradient {
    background: linear-gradient(100deg, #ffc078 4%, #ff6b9d 48%, #a78bfa 100%);
    -webkit-background-clip: text;
    background-clip: text;
    color: transparent;
  }
  .lead {
    max-width: 490px; margin: 0;
    color: var(--muted); font-size: clamp(14px, 1.6vw, 16px); line-height: 1.65;
  }
  .status-card {
    display: flex; align-items: flex-start; gap: 14px;
    max-width: 520px; margin-top: 26px; padding: 17px 18px;
    border-radius: 22px;
    background: linear-gradient(135deg, rgba(33, 26, 56, .82), rgba(16, 13, 29, .66));
    border: 1px solid var(--line);
    box-shadow: 0 24px 60px rgba(4, 2, 14, .42);
    backdrop-filter: blur(18px);
  }
  .status-icon {
    flex: 0 0 auto; width: 40px; height: 40px; border-radius: 13px;
    display: grid; place-items: center;
    color: #171024;
    background: linear-gradient(135deg, #ffc078, #ff7a9d 52%, #b79cff);
    box-shadow: 0 8px 24px rgba(255, 95, 162, .28);
  }
  .status-icon svg { width: 20px; height: 20px; }
  .state-error .status-icon { color: #fff; background: linear-gradient(135deg, #ff6b6b, #c2417b); }
  .state-waiting .status-icon { color: #f8f4ff; background: rgba(255,255,255,.08); }
  .spinner {
    width: 16px; height: 16px; border-radius: 50%;
    border: 2px solid rgba(255,255,255,.2); border-top-color: #fff;
    animation: spin .85s linear infinite;
  }
  .status-kicker { color: var(--faint); font-size: 9.5px; font-weight: 800; letter-spacing: .17em; }
  .status-title { margin-top: 3px; font-size: 16px; font-weight: 800; letter-spacing: -.02em; }
  .status-text { margin: 5px 0 0; color: var(--muted); font-size: 12.5px; line-height: 1.5; overflow-wrap: anywhere; }
  .actions { display: flex; flex-wrap: wrap; gap: 10px; margin-top: 16px; }
  .action {
    display: inline-flex; align-items: center; gap: 8px;
    padding: 13px 18px; border-radius: 15px;
    color: #1b1226; text-decoration: none; font-size: 12.5px; font-weight: 900;
    background: linear-gradient(135deg, #ffd09b, #ff8bb1 55%, #b9a1ff);
    box-shadow: 0 12px 30px rgba(255, 122, 69, .2);
  }
  .action svg { width: 15px; height: 15px; }
  .chips { display: flex; flex-wrap: wrap; gap: 7px; margin-top: 18px; }
  .chip {
    padding: 6px 9px; border-radius: 8px; border: 1px solid var(--line);
    color: var(--faint); font-size: 9px; font-weight: 800; letter-spacing: .12em;
  }
  .art { position: relative; min-height: clamp(330px, 50vw, 520px); display: grid; place-items: center; }
  .aura {
    position: absolute; width: min(92%, 480px); aspect-ratio: 1; border-radius: 50%;
    background: radial-gradient(circle, rgba(139, 92, 246, .3), transparent 66%);
    filter: blur(8px); animation: breathe 5.5s ease-in-out infinite;
  }
  .ring {
    position: absolute; width: min(80%, 420px); aspect-ratio: 1; border-radius: 50%;
    border: 1px solid rgba(255,255,255,.1);
    box-shadow: 0 0 0 28px rgba(255,255,255,.018), 0 0 0 58px rgba(255,255,255,.012);
  }
  .chibi { position: relative; width: min(100%, 440px); height: auto; filter: drop-shadow(0 28px 34px rgba(4, 2, 14, .52)); animation: float 5.5s ease-in-out infinite; }
  .orbit { position: absolute; display: grid; place-items: center; padding: 8px 12px; border-radius: 12px; background: rgba(20, 16, 35, .82); border: 1px solid var(--line); box-shadow: 0 12px 30px rgba(0,0,0,.32); font-size: 9px; font-weight: 900; letter-spacing: .14em; backdrop-filter: blur(12px); }
  .orbit-a { top: 11%; left: 1%; color: #ffb58a; animation: bob 4.8s ease-in-out infinite; }
  .orbit-b { top: 23%; right: 0; color: #c4b5fd; animation: bob 5.6s ease-in-out infinite reverse; }
  .orbit-c { bottom: 12%; right: 6%; color: #fda4c8; animation: bob 5.2s ease-in-out infinite .8s; }
  .spark { position: absolute; width: 8px; height: 8px; border-radius: 50%; background: #ffd09b; box-shadow: 0 0 14px #ffb36b; animation: twinkle 3.2s ease-in-out infinite; }
  .spark-a { top: 18%; left: 22%; }
  .spark-b { top: 42%; right: 14%; animation-delay: .9s; background: #c4b5fd; box-shadow: 0 0 14px #a78bfa; }
  .spark-c { bottom: 22%; left: 17%; animation-delay: 1.7s; background: #fda4c8; box-shadow: 0 0 14px #ff5fa2; }
  .footnote { display: flex; justify-content: space-between; gap: 12px; color: var(--faint); font-size: 9px; letter-spacing: .1em; text-transform: uppercase; }
  @keyframes float { 0%,100% { transform: translateY(0) rotate(-.4deg); } 50% { transform: translateY(-13px) rotate(.6deg); } }
  @keyframes bob { 0%,100% { transform: translateY(0); } 50% { transform: translateY(-8px); } }
  @keyframes breathe { 0%,100% { transform: scale(.94); opacity: .7; } 50% { transform: scale(1.06); opacity: 1; } }
  @keyframes twinkle { 0%,100% { opacity: .25; transform: scale(.7); } 50% { opacity: 1; transform: scale(1.2); } }
  @keyframes spin { to { transform: rotate(360deg); } }
  @keyframes drift { from { transform: translate3d(-8px, 0, 0); } to { transform: translate3d(10px, -8px, 0); } }
  @media (max-width: 780px) {
    .shell { padding: 18px 18px 24px; }
    .secure { display: none; }
    .hero { grid-template-columns: 1fr; gap: 4px; }
    .art { min-height: 290px; order: -1; margin-top: 4px; }
    .chibi { width: min(78vw, 330px); }
    .orbit-a { left: 4%; top: 8%; }
    .orbit-b { right: 3%; top: 19%; }
    .orbit-c { bottom: 6%; right: 10%; }
    h1 { margin-top: 10px; font-size: clamp(42px, 13vw, 64px); }
    .lead { font-size: 13.5px; }
    .status-card { margin-top: 18px; padding: 14px; border-radius: 18px; }
    .footnote { font-size: 8px; }
  }
  @media (prefers-reduced-motion: reduce) {
    *, *::before, *::after { animation-duration: .001ms !important; animation-iteration-count: 1 !important; }
  }
</style>
</head>
<body class="state-__STATE__">
  <main class="shell">
    <header class="topbar">
      <div class="brand"><span class="brand-mark"><span>塔</span></span> WATCHTOWER</div>
      <div class="secure"><i></i> LIEN SÉCURISÉ</div>
    </header>
    <section class="hero">
      <div class="copy">
        <div class="eyebrow"><b></b> CONNEXION · WATCHTOWER</div>
        <h1>__HERO__</h1>
        <p class="lead">__LEAD__</p>
        <div class="status-card">
          <div class="status-icon">__STATUS_ICON__</div>
          <div>
            <div class="status-kicker">__KICKER__</div>
            <div class="status-title">__STATUS_TITLE__</div>
            <p class="status-text">__STATUS_TEXT__</p>
          </div>
        </div>
        <div class="actions">
          <a class="action" href="watchtower://login-callback">
            __ACTION_LABEL__
            <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12h13m-5-5 5 5-5 5" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></svg>
          </a>
        </div>
        <div class="chips"><span class="chip">ANIME</span><span class="chip">MANGA</span><span class="chip">NOVEL</span><span class="chip">MUSIC</span><span class="chip">GAMES</span><span class="chip">SHORTS</span></div>
      </div>
      <div class="art" aria-hidden="true">
        <div class="aura"></div><div class="ring"></div>
        <div class="orbit orbit-a">ANIME</div>
        <div class="orbit orbit-b">WATCHTOWER</div>
        <div class="orbit orbit-c">CHIBI MODE</div>
        <span class="spark spark-a"></span><span class="spark spark-b"></span><span class="spark spark-c"></span>
        <svg class="chibi" viewBox="0 0 520 540" role="img" aria-label="Chibi Watchtower">
          <defs>
            <linearGradient id="hair" x1="0" y1="0" x2="1" y2="1"><stop stop-color="#a78bfa"/><stop offset=".48" stop-color="#7c5ce7"/><stop offset="1" stop-color="#4c2ea6"/></linearGradient>
            <linearGradient id="hairBack" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#5b3bc4"/><stop offset="1" stop-color="#2a1b62"/></linearGradient>
            <linearGradient id="hoodie" x1="0" y1="0" x2="1" y2="1"><stop stop-color="#31264f"/><stop offset=".55" stop-color="#1d1735"/><stop offset="1" stop-color="#141022"/></linearGradient>
            <linearGradient id="trim" x1="0" y1="0" x2="1" y2="0"><stop stop-color="#ffb36b"/><stop offset=".5" stop-color="#ff6b9d"/><stop offset="1" stop-color="#a78bfa"/></linearGradient>
            <radialGradient id="skin" cx=".35" cy=".25" r=".85"><stop stop-color="#ffe9dc"/><stop offset="1" stop-color="#f2b99e"/></radialGradient>
            <filter id="soft"><feGaussianBlur stdDeviation="5"/></filter>
          </defs>
          <ellipse cx="260" cy="493" rx="142" ry="24" fill="#05040a" opacity=".52" filter="url(#soft)"/>
          <g>
            <path d="M133 270c-18 90 8 158 57 190h140c49-32 75-100 57-190z" fill="url(#hairBack)"/>
            <path d="M197 398c-10 27-14 50-13 67 0 9 8 15 20 15h40l3-67z" fill="#241d3d"/>
            <path d="M323 398c10 27 14 50 13 67 0 9-8 15-20 15h-40l-3-67z" fill="#241d3d"/>
            <path d="M185 470h66c5 0 8 6 8 12s-4 11-9 11h-74c-9 0-12-8-6-14z" fill="url(#trim)"/>
            <path d="M335 470h-66c-5 0-8 6-8 12s4 11 9 11h74c9 0 12-8 6-14z" fill="url(#trim)"/>
            <path d="M171 338c-8 47-5 85 7 104 22 15 51 24 82 24s60-9 82-24c12-19 15-57 7-104-25-19-55-29-89-29s-64 10-89 29z" fill="url(#hoodie)"/>
            <path d="M214 339c10 16 27 25 46 25s36-9 46-25" fill="none" stroke="#443468" stroke-width="5" stroke-linecap="round"/>
            <path d="M174 352c-20 15-33 45-31 73 2 19 10 30 22 30 11 0 18-9 18-23l-1-25c0-13 5-31 14-47z" fill="url(#hoodie)"/>
            <path d="M346 352c20 15 33 45 31 73-2 19-10 30-22 30-11 0-18-9-18-23l1-25c0-13-5-31-14-47z" fill="url(#hoodie)"/>
            <circle cx="170" cy="451" r="17" fill="#f2b99e"/>
            <circle cx="350" cy="451" r="17" fill="#f2b99e"/>
            <path d="M240 309h40v38c0 12-9 21-20 21s-20-9-20-21z" fill="#e2a486"/>
            <ellipse cx="260" cy="241" rx="146" ry="139" fill="url(#skin)"/>
            <circle cx="119" cy="255" r="25" fill="#ffd0bb"/>
            <circle cx="401" cy="255" r="25" fill="#ffd0bb"/>
            <path d="M114 226c-11-101 54-168 146-168s157 67 146 168c-14-16-28-28-44-38-23 21-55 32-87 29-29-2-53-12-72-27-25 17-50 28-89 36z" fill="url(#hair)"/>
            <path d="M244 68c-9-31 4-56 33-67 1 18 4 33 16 45-14 4-27 10-37 22z" fill="url(#hair)"/>
            <path d="M144 192c12-62 54-102 116-102 63 0 105 40 117 102-19-15-37-25-55-31-19 14-39 21-62 21-24 0-44-7-63-21-17 6-35 16-53 31z" fill="#8b6df0" opacity=".52"/>
            <ellipse cx="204" cy="247" rx="31" ry="39" fill="#2a2048"/>
            <ellipse cx="316" cy="247" rx="31" ry="39" fill="#2a2048"/>
            <ellipse cx="204" cy="241" rx="19" ry="26" fill="url(#trim)"/>
            <ellipse cx="316" cy="241" rx="19" ry="26" fill="url(#trim)"/>
            <ellipse cx="198" cy="233" rx="8" ry="12" fill="#fff" opacity=".92"/>
            <ellipse cx="310" cy="233" rx="8" ry="12" fill="#fff" opacity=".92"/>
            <circle cx="211" cy="259" r="4" fill="#fff" opacity=".72"/>
            <circle cx="323" cy="259" r="4" fill="#fff" opacity=".72"/>
            <ellipse cx="166" cy="292" rx="22" ry="11" fill="#ff9fb7" opacity=".34"/>
            <ellipse cx="354" cy="292" rx="22" ry="11" fill="#ff9fb7" opacity=".34"/>
            <path d="M248 299c8 9 16 9 24 0" fill="none" stroke="#ad5b69" stroke-width="4" stroke-linecap="round"/>
            <path d="M111 242c0-87 67-149 149-149s149 62 149 149" fill="none" stroke="#8b5cf6" stroke-width="14" stroke-linecap="round"/>
            <rect x="93" y="225" width="35" height="64" rx="17" fill="#241b44" stroke="#a78bfa" stroke-width="3"/>
            <rect x="392" y="225" width="35" height="64" rx="17" fill="#241b44" stroke="#a78bfa" stroke-width="3"/>
            <path d="M128 282c12 38 41 67 77 80" fill="none" stroke="#a78bfa" stroke-width="5" stroke-linecap="round"/>
            <circle cx="209" cy="363" r="8" fill="#ff8ab1"/>
            <circle cx="260" cy="386" r="25" fill="#100d1d" stroke="url(#trim)" stroke-width="3"/>
            <path d="m247 392 6-15 7 9 7-9 6 15h-7l-3-6-3 6z" fill="url(#trim)"/>
            <path d="M203 122c-15 48-6 79 18 103" fill="none" stroke="#c4b5fd" stroke-width="4" stroke-linecap="round" opacity=".55"/>
            <path d="M339 126c11 35 5 65-12 91" fill="none" stroke="#c4b5fd" stroke-width="4" stroke-linecap="round" opacity=".42"/>
          </g>
        </svg>
      </div>
    </section>
    <footer class="footnote"><span>WATCHTOWER · TON UNIVERS, SYNCHRONISÉ</span><span>ANIME · MANGA · NOVEL · MUSIC · GAMES · SHORTS</span></footer>
  </main>
</body>
</html>
''';

  static String _escapeHtml(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');
}
