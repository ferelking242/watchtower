import 'dart:async';
import 'dart:io';

/// Catches the OAuth callback when Supabase falls back to the project's
/// `http://localhost:3000` Site URL instead of the app deep link.
///
/// Native browsers resolve `localhost` on the device, so a short-lived HTTP
/// server started before opening the browser receives the `?code=` redirect
/// even when the Supabase redirect allow-list has not been configured yet.
class LoopbackAuthServer {
  LoopbackAuthServer._(this._servers, this.port);

  final List<HttpServer> _servers;
  final int port;
  final Completer<Uri> _callback = Completer<Uri>();

  Future<Uri> get callback => _callback.future;
  String get redirectUrl => 'http://localhost:$port/';

  static Future<LoopbackAuthServer?> start({int port = 3000}) async {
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
    final server = LoopbackAuthServer._(servers, actualPort);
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
      if (uri.fragment.isNotEmpty)
        ...Uri.splitQueryString(uri.fragment),
    };
    final isCallback = params.containsKey('code') ||
        params.containsKey('error') ||
        params.containsKey('error_description');

    if (!isCallback) {
      await _reply(request, _waitingPage);
      return;
    }

    if (!_callback.isCompleted) _callback.complete(uri);
    final error = params['error_description'] ?? params['error'];
    await _reply(request, error == null ? _successPage : _errorPage(error));
    await close();
  }

  static String _errorPage(String message) => '''
<!doctype html><html lang="fr"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Watchtower</title>
<style>
  :root { color-scheme: dark; }
  body { margin:0; min-height:100vh; display:grid; place-items:center;
    background:#090b10; color:#f5f7fb;
    font-family:system-ui,-apple-system,"Segoe UI",Roboto,sans-serif; }
  .card { width:min(88vw,420px); padding:32px; border-radius:28px;
    background:#141821; border:1px solid #262c3a; text-align:center; }
  .mark { width:56px; height:56px; margin:0 auto 18px; border-radius:18px;
    background:#ff5a5f; }
  h1 { margin:0 0 8px; font-size:22px; }
  p { margin:0; color:#9aa4b8; line-height:1.5; word-break:break-word; }
</style></head><body><div class="card"><div class="mark"></div>
<h1>Connexion interrompue</h1><p>${_escapeHtml(message)}</p>
</div></body></html>
''';

  static String _escapeHtml(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');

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

  static const _waitingPage = '''
<!doctype html><html lang="fr"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Watchtower</title>
<style>
  :root { color-scheme: dark; }
  body { margin:0; min-height:100vh; display:grid; place-items:center;
    background:#090b10; color:#f5f7fb;
    font-family:system-ui,-apple-system,"Segoe UI",Roboto,sans-serif; }
  .card { width:min(88vw,420px); padding:32px; border-radius:28px;
    background:#141821; border:1px solid #262c3a; text-align:center; }
  .mark { width:56px; height:56px; margin:0 auto 18px; border-radius:18px;
    background:linear-gradient(135deg,#ff6b00,#9d4edd); }
  h1 { margin:0 0 8px; font-size:22px; }
  p { margin:0; color:#9aa4b8; line-height:1.5; }
</style></head><body><div class="card"><div class="mark"></div>
<h1>Watchtower</h1><p>En attente de la confirmation de connexion…</p>
</div></body></html>
''';

  static const _successPage = '''
<!doctype html><html lang="fr"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Watchtower</title>
<style>
  :root { color-scheme: dark; }
  body { margin:0; min-height:100vh; display:grid; place-items:center;
    background:#090b10; color:#f5f7fb;
    font-family:system-ui,-apple-system,"Segoe UI",Roboto,sans-serif; }
  .card { width:min(88vw,420px); padding:32px; border-radius:28px;
    background:#141821; border:1px solid #262c3a; text-align:center; }
  .mark { width:56px; height:56px; margin:0 auto 18px; border-radius:18px;
    background:linear-gradient(135deg,#ff6b00,#9d4edd); }
  h1 { margin:0 0 8px; font-size:22px; }
  p { margin:0; color:#9aa4b8; line-height:1.5; }
</style></head><body><div class="card"><div class="mark"></div>
<h1>Connexion réussie</h1><p>Tu peux fermer cette page et revenir à Watchtower.</p>
</div></body></html>
''';
}
