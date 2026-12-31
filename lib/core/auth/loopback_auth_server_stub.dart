import 'dart:async';

/// Web builds cannot open a loopback socket, so this stub keeps the OAuth
/// service compiling and [start] always declines.
class LoopbackAuthServer {
  LoopbackAuthServer._(this.port);

  final int port;
  final Completer<Uri> _callback = Completer<Uri>();

  Future<Uri> get callback => _callback.future;
  String get redirectUrl => 'http://localhost:$port/';

  static Future<LoopbackAuthServer?> start({int port = 3000}) async => null;

  Future<void> close() async {}
}
