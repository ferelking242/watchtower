import 'dart:async';

class LoopbackAuthResult {
  const LoopbackAuthResult.success() : success = true, message = null;
  const LoopbackAuthResult.failure(this.message) : success = false;

  final bool success;
  final String? message;
}

typedef LoopbackAuthHandler = Future<LoopbackAuthResult> Function(Uri uri);

/// Web builds cannot open a loopback socket, so this stub keeps the OAuth
/// service compiling and [start] always declines.
class LoopbackAuthServer {
  LoopbackAuthServer._(this.port);

  final int port;
  final Completer<Uri> _callback = Completer<Uri>();

  Future<Uri> get callback => _callback.future;
  Future<LoopbackAuthResult> get result =>
      Completer<LoopbackAuthResult>().future;
  String get redirectUrl => 'http://localhost:$port/';

  static Future<LoopbackAuthServer?> start({
    int port = 3000,
    LoopbackAuthHandler? onCallback,
  }) async => null;

  Future<void> close() async {}
}
