import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Raised when the local Telegram bridge refuses or fails a request.
///
/// The bridge answers `{"error": "..."}` with a 4xx/5xx status; the message is
/// the one written by the Go side, already readable ("api_id must be a positive
/// integer", "code invalid", …).
class TelegramException implements Exception {
  const TelegramException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// The bridge answers with a readable sentence; anything else is a transport
/// failure that must be shown verbatim.
String describeTelegramError(Object error) =>
    error is TelegramException ? error.message : error.toString();

/// What the bridge knows about the Telegram account.
class TelegramStatus {
  const TelegramStatus({
    this.configured = false,
    this.authorized = false,
    this.running = false,
    this.mode = '',
    this.name = '',
    this.username = '',
    this.userId = 0,
    this.bot = false,
    this.error = '',
  });

  /// `api_id`/`api_hash` are stored, so login can start.
  final bool configured;

  /// The MTProto session is signed in.
  final bool authorized;

  /// The client is currently connected.
  final bool running;

  /// `user` or `bot`.
  final String mode;
  final String name;
  final String username;
  final int userId;
  final bool bot;

  /// Last connection error, if any.
  final String error;

  factory TelegramStatus.fromJson(Map<String, dynamic> json) => TelegramStatus(
    configured: json['configured'] == true,
    authorized: json['authorized'] == true,
    running: json['running'] == true,
    mode: '${json['mode'] ?? ''}',
    name: '${json['name'] ?? ''}',
    username: '${json['username'] ?? ''}',
    userId: (json['userId'] as num?)?.toInt() ?? 0,
    bot: json['bot'] == true,
    error: '${json['error'] ?? ''}',
  );
}

/// A dialog the account can read: channel, supergroup or basic group.
class TelegramChannel {
  const TelegramChannel({
    required this.id,
    required this.accessHash,
    required this.title,
    this.username = '',
    this.kind = 'channel',
  });

  final int id;
  final int accessHash;
  final String title;
  final String username;

  /// `channel`, `group` or `chat` — used for the icon and the label only.
  final String kind;

  /// Peer parameters understood by the bridge, usable for `/tg/files`,
  /// `/tg/stream` and `/tg/thumb`. A public channel is addressed by its
  /// username; anything else needs its id and access hash (basic groups carry
  /// a negative id and no hash).
  Map<String, String> get peerParams => username.isNotEmpty
      ? {'username': username}
      : {'id': '$id', if (accessHash != 0) 'accessHash': '$accessHash'};

  factory TelegramChannel.fromJson(Map<String, dynamic> json) =>
      TelegramChannel(
        id: int.tryParse('${json['id'] ?? 0}') ?? 0,
        accessHash: int.tryParse('${json['accessHash'] ?? 0}') ?? 0,
        title: '${json['title'] ?? ''}',
        username: '${json['username'] ?? ''}',
        kind: '${json['kind'] ?? 'channel'}',
      );
}

enum TelegramMediaKind { video, audio, photo, document, other }

TelegramMediaKind _kindFrom(String raw) => switch (raw) {
  'video' => TelegramMediaKind.video,
  'audio' => TelegramMediaKind.audio,
  'photo' => TelegramMediaKind.photo,
  'document' => TelegramMediaKind.document,
  _ => TelegramMediaKind.other,
};

/// One message carrying a file (or a photo) in a channel.
class TelegramMedia {
  const TelegramMedia({
    required this.messageId,
    required this.name,
    required this.kind,
    this.mime = '',
    this.size = 0,
    this.duration = 0,
    this.width = 0,
    this.height = 0,
    this.hasThumb = false,
    this.grouped = false,
    this.caption = '',
    this.date,
  });

  final int messageId;
  final String name;
  final TelegramMediaKind kind;
  final String mime;
  final int size;

  /// Seconds; zero for photos and plain documents.
  final int duration;
  final int width;
  final int height;
  final bool hasThumb;

  /// Part of an album — the bridge reports it so the list can group items.
  final bool grouped;
  final String caption;
  final DateTime? date;

  bool get playable =>
      kind == TelegramMediaKind.video ||
      kind == TelegramMediaKind.audio ||
      kind == TelegramMediaKind.photo;

  factory TelegramMedia.fromJson(Map<String, dynamic> json) {
    final seconds = (json['date'] as num?)?.toInt() ?? 0;
    return TelegramMedia(
      messageId: (json['messageId'] as num?)?.toInt() ?? 0,
      name: '${json['name'] ?? ''}',
      kind: _kindFrom('${json['kind'] ?? ''}'),
      mime: '${json['mime'] ?? ''}',
      size: (json['size'] as num?)?.toInt() ?? 0,
      duration: (json['duration'] as num?)?.toInt() ?? 0,
      width: (json['width'] as num?)?.toInt() ?? 0,
      height: (json['height'] as num?)?.toInt() ?? 0,
      hasThumb: json['hasThumb'] == true,
      grouped: json['grouped'] == true,
      caption: '${json['caption'] ?? ''}',
      date: seconds > 0
          ? DateTime.fromMillisecondsSinceEpoch(seconds * 1000)
          : null,
    );
  }
}

/// One row of the Telegram chat list.
///
/// It carries both what the list paints (avatar, unread badge, last message)
/// and the peer identity the bridge needs to open the chat.
class TelegramDialog {
  const TelegramDialog({
    required this.id,
    required this.accessHash,
    required this.title,
    this.username = '',
    this.kind = 'channel',
    this.hasPhoto = false,
    this.verified = false,
    this.members = 0,
    this.unread = 0,
    this.mentions = 0,
    this.pinned = false,
    this.muted = false,
    this.lastId = 0,
    this.lastDate,
    this.lastText = '',
    this.lastSender = '',
    this.lastKind = 'text',
    this.lastOut = false,
    this.hasMedia = false,
  });

  final int id;
  final int accessHash;
  final String title;
  final String username;

  /// `channel`, `group`, `chat`, `user`, `bot` or `self`.
  final String kind;
  final bool hasPhoto;
  final bool verified;
  final int members;
  final int unread;
  final int mentions;
  final bool pinned;
  final bool muted;
  final int lastId;
  final DateTime? lastDate;
  final String lastText;
  final String lastSender;
  final String lastKind;
  final bool lastOut;
  final bool hasMedia;

  bool get isChannel => kind == 'channel';
  bool get isGroup => kind == 'group' || kind == 'chat';
  bool get isPerson => kind == 'user' || kind == 'bot' || kind == 'self';

  /// Peer parameters understood by `/tg/messages`, `/tg/files`, `/tg/stream`
  /// and `/tg/thumb`.
  Map<String, String> get peerParams => username.isNotEmpty
      ? {'username': username}
      : {'id': '$id', if (accessHash != 0) 'accessHash': '$accessHash'};

  TelegramChannel toChannel() => TelegramChannel(
    id: id,
    accessHash: accessHash,
    title: title,
    username: username,
    kind: kind,
  );

  factory TelegramDialog.fromJson(Map<String, dynamic> json) {
    final seconds = (json['lastDate'] as num?)?.toInt() ?? 0;
    return TelegramDialog(
      id: (json['id'] as num?)?.toInt() ?? 0,
      accessHash: (json['accessHash'] as num?)?.toInt() ?? 0,
      title: '${json['title'] ?? ''}',
      username: '${json['username'] ?? ''}',
      kind: '${json['kind'] ?? 'channel'}',
      hasPhoto: json['photo'] == true,
      verified: json['verified'] == true,
      members: (json['members'] as num?)?.toInt() ?? 0,
      unread: (json['unread'] as num?)?.toInt() ?? 0,
      mentions: (json['mentions'] as num?)?.toInt() ?? 0,
      pinned: json['pinned'] == true,
      muted: json['muted'] == true,
      lastId: (json['lastId'] as num?)?.toInt() ?? 0,
      lastDate: seconds > 0
          ? DateTime.fromMillisecondsSinceEpoch(seconds * 1000)
          : null,
      lastText: '${json['lastText'] ?? ''}',
      lastSender: '${json['lastSender'] ?? ''}',
      lastKind: '${json['lastKind'] ?? 'text'}',
      lastOut: json['lastOut'] == true,
      hasMedia: json['hasMedia'] == true,
    );
  }
}

/// One bubble of a chat: text, a file, or a service notice.
class TelegramMessage {
  const TelegramMessage({
    required this.id,
    required this.date,
    this.text = '',
    this.out = false,
    this.sender = '',
    this.senderId = 0,
    this.service = '',
    this.views = 0,
    this.grouped = 0,
    this.edited = false,
    this.forward = '',
    this.replyTo = 0,
    this.media,
  });

  final int id;
  final DateTime date;
  final String text;
  final bool out;
  final String sender;
  final int senderId;

  /// Non-empty for "X joined", "Message pinned"… rendered as a centred pill.
  final String service;
  final int views;

  /// Album id; consecutive messages sharing it belong to one grid.
  final int grouped;
  final bool edited;
  final String forward;
  final int replyTo;
  final TelegramMedia? media;

  bool get isService => service.isNotEmpty;

  factory TelegramMessage.fromJson(Map<String, dynamic> json) {
    final seconds = (json['date'] as num?)?.toInt() ?? 0;
    final media = json['media'];
    return TelegramMessage(
      id: (json['id'] as num?)?.toInt() ?? 0,
      date: DateTime.fromMillisecondsSinceEpoch(seconds * 1000),
      text: '${json['text'] ?? ''}',
      out: json['out'] == true,
      sender: '${json['sender'] ?? ''}',
      senderId: (json['senderId'] as num?)?.toInt() ?? 0,
      service: '${json['service'] ?? ''}',
      views: (json['views'] as num?)?.toInt() ?? 0,
      grouped: (json['grouped'] as num?)?.toInt() ?? 0,
      edited: json['edited'] == true,
      forward: '${json['forward'] ?? ''}',
      replyTo: (json['replyTo'] as num?)?.toInt() ?? 0,
      media: media is Map<String, dynamic>
          ? TelegramMedia.fromJson(media)
          : null,
    );
  }
}

/// A login code was sent; the user must type it back.
class TelegramCodeRequest {
  const TelegramCodeRequest({
    required this.codeHash,
    required this.delivery,
    required this.length,
  });

  /// Opaque state the bridge needs when the code is submitted.
  final String codeHash;

  /// `app` (in-app message), `sms`, `call` or `flash`.
  final String delivery;
  final int length;

  factory TelegramCodeRequest.fromJson(Map<String, dynamic> json) =>
      TelegramCodeRequest(
        codeHash: '${json['codeHash'] ?? ''}',
        delivery: '${json['delivery'] ?? 'app'}',
        length: (json['length'] as num?)?.toInt() ?? 5,
      );
}

/// HTTP client for the Telegram bridge exposed by the bundled Go server.
///
/// The bridge owns the MTProto session — a real Telegram client, so the phone
/// number, the bot token and the two-step password never leave the device — and
/// turns channels into plain HTTP endpoints. The rest of the app (player,
/// downloader) therefore only ever sees URLs.
class TelegramClient {
  TelegramClient({required this.baseUrl, http.Client? httpClient})
    : _http = httpClient ?? http.Client();

  final String baseUrl;
  final http.Client _http;

  /// Control calls may wait on an MTProto handshake and on FLOOD_WAIT.
  static const _controlTimeout = Duration(seconds: 90);

  Uri _uri(String path, [Map<String, String>? query]) {
    final uri = Uri.parse('$baseUrl$path');
    if (query == null || query.isEmpty) return uri;
    return uri.replace(queryParameters: query);
  }

  /// Every bridge call is traced: on a TV there is no debugger, so the log
  /// sheet in the Telegram screen is the only way to see what happened.
  static final List<String> _recent = <String>[];

  /// The last app-side lines, oldest first, shown next to the bridge log.
  static List<String> get recentLogs => List<String>.unmodifiable(_recent);

  static void log(String message) {
    final now = DateTime.now();
    final stamp =
        '${now.hour.toString().padLeft(2, '0')}:'
        '${now.minute.toString().padLeft(2, '0')}:'
        '${now.second.toString().padLeft(2, '0')}';
    _recent.add('$stamp $message');
    if (_recent.length > 200) _recent.removeAt(0);
    debugPrint('[telegram] $message');
  }

  /// Secrets must never reach the log: the password is replaced, the login code
  /// is kept because a rejected code is exactly what needs diagnosing.
  static String _describeBody(Map<String, dynamic> body) {
    final parts = <String>[];
    body.forEach((key, value) {
      if (key == 'password') {
        parts.add('password=*** (${value.toString().length} chars)');
      } else if (key == 'token') {
        parts.add('token=***');
      } else {
        parts.add('$key=$value');
      }
    });
    return parts.join(' ');
  }

  Future<dynamic> _get(String path, [Map<String, String>? query]) async {
    final uri = _uri(path, query);
    final watch = Stopwatch()..start();
    log('GET $path${query == null || query.isEmpty ? '' : ' $query'}');
    final http.Response response;
    try {
      response = await _http.get(uri).timeout(_controlTimeout);
    } on TimeoutException {
      log('GET $path -> timeout after ${watch.elapsedMilliseconds} ms');
      throw const TelegramException(
        'Telegram is not answering (timeout). Check the connection.',
      );
    } catch (e) {
      log('GET $path -> failed after ${watch.elapsedMilliseconds} ms: $e');
      throw TelegramException('$e');
    }
    log(
      'GET $path -> ${response.statusCode} in ${watch.elapsedMilliseconds} ms',
    );
    return _decode(response);
  }

  Future<dynamic> _post(String path, Map<String, dynamic> body) async {
    final watch = Stopwatch()..start();
    log('POST $path ${_describeBody(body)}');
    final http.Response response;
    try {
      response = await _http
          .post(
            _uri(path),
            headers: const {'content-type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(_controlTimeout);
    } on TimeoutException {
      log('POST $path -> timeout after ${watch.elapsedMilliseconds} ms');
      throw const TelegramException(
        'Telegram is not answering (timeout). Check the connection.',
      );
    } catch (e) {
      log('POST $path -> failed after ${watch.elapsedMilliseconds} ms: $e');
      throw TelegramException('$e');
    }
    log(
      'POST $path -> ${response.statusCode} in ${watch.elapsedMilliseconds} ms',
    );
    return _decode(response);
  }

  dynamic _decode(http.Response response) {
    Object? body;
    if (response.body.isNotEmpty) {
      try {
        body = jsonDecode(response.body);
      } catch (_) {
        // Non-JSON answers only happen on a crash; the status code says it.
      }
    }
    if (response.statusCode >= 400) {
      final message = body is Map ? body['error']?.toString() : null;
      log('  error: ${message ?? 'HTTP ${response.statusCode}'}');
      throw TelegramException(
        message ?? 'HTTP ${response.statusCode}',
        statusCode: response.statusCode,
      );
    }
    return body;
  }

  /// Current state: credentials stored, session signed in, connection error.
  Future<TelegramStatus> status() async {
    final json = await _get('/tg/status');
    return TelegramStatus.fromJson(
      json is Map<String, dynamic> ? json : const {},
    );
  }

  /// Stores the `api_id`/`api_hash` pair created on my.telegram.org.
  Future<void> configure({required int apiId, required String apiHash}) =>
      _post('/tg/config', {'apiId': apiId, 'apiHash': apiHash});

  /// Signs in as a bot. Returns the new status.
  Future<TelegramStatus> loginBot(String token) async {
    final json = await _post('/tg/login/bot', {'token': token});
    return TelegramStatus.fromJson(
      json is Map<String, dynamic> ? json : const {},
    );
  }

  /// Asks Telegram to send a login code to [phone].
  Future<TelegramCodeRequest> requestCode(String phone) async {
    final json = await _post('/tg/login/phone', {'phone': phone});
    return TelegramCodeRequest.fromJson(
      json is Map<String, dynamic> ? json : const {},
    );
  }

  /// Submits the code. Returns true when the session is signed in, false when
  /// the account has a two-step password that [submitPassword] must complete.
  Future<bool> submitCode({
    required String phone,
    required String code,
    String codeHash = '',
  }) async {
    final json = await _post('/tg/login/code', {
      'phone': phone,
      'code': code,
      'codeHash': codeHash,
    });
    return !(json is Map<String, dynamic> && json['passwordNeeded'] == true);
  }

  /// Completes a two-step verification login.
  Future<void> submitPassword(String password) =>
      _post('/tg/login/password', {'password': password});

  /// Forgets the session (the credentials stay stored).
  Future<void> logout() => _post('/tg/logout', const {});

  /// Every dialog of the account, most recent activity first: channels,
  /// groups, private chats and bots. This is what the Telegram home paints.
  Future<List<TelegramDialog>> dialogs({int limit = 200}) async {
    final json = await _get('/tg/dialogs', {'limit': '$limit'});
    if (json is! List) return const [];
    return json
        .whereType<Map<String, dynamic>>()
        .map(TelegramDialog.fromJson)
        .toList(growable: false);
  }

  /// One page of a chat, newest first. [offsetId] is the oldest id on screen;
  /// pass it to fetch what came before.
  Future<List<TelegramMessage>> messages(
    TelegramChannel channel, {
    int limit = 40,
    int offsetId = 0,
  }) async {
    final json = await _get('/tg/messages', {
      ...channel.peerParams,
      'limit': '$limit',
      if (offsetId > 0) 'offset': '$offsetId',
    });
    if (json is! List) return const [];
    return json
        .whereType<Map<String, dynamic>>()
        .map(TelegramMessage.fromJson)
        .toList(growable: false);
  }

  /// Profile photo of a dialog, served by the bridge (404 when there is none,
  /// and the UI falls back to coloured initials).
  Uri avatarUrl(TelegramDialog dialog) => _uri('/tg/avatar', dialog.peerParams);

  /// Every dialog that carries files, most recent activity first.
  Future<List<TelegramChannel>> channels({int limit = 200}) async {
    final json = await _get('/tg/channels', {'limit': '$limit'});
    if (json is! List) {
      log('  channels: unexpected payload ${json.runtimeType}');
      return const [];
    }
    final channels = json
        .whereType<Map<String, dynamic>>()
        .map(TelegramChannel.fromJson)
        .toList(growable: false);
    log('  channels: ${channels.length} dialogs');
    return channels;
  }

  /// The bridge's own trace (`/tg/logs`), newest last.
  Future<List<String>> logs() async {
    final json = await _get('/tg/logs');
    if (json is! Map) return const [];
    final lines = json['lines'];
    if (lines is! List) return const [];
    return lines.map((e) => '$e').toList(growable: false);
  }

  /// Files of [channel], newest first. [offsetId] paginates (0 = start).
  Future<List<TelegramMedia>> files(
    TelegramChannel channel, {
    int limit = 60,
    int offsetId = 0,
  }) async {
    final json = await _get('/tg/files', {
      ...channel.peerParams,
      'limit': '$limit',
      if (offsetId > 0) 'offset': '$offsetId',
    });
    if (json is! List) return const [];
    return json
        .whereType<Map<String, dynamic>>()
        .map(TelegramMedia.fromJson)
        .toList(growable: false);
  }

  /// Progressive HTTP URL for the player and the downloader.
  Uri streamUrl(TelegramChannel channel, TelegramMedia media) => _uri(
    '/tg/stream/${Uri.encodeComponent(media.name)}',
    {...channel.peerParams, 'msg': '${media.messageId}'},
  );

  /// Small JPEG preview, served by the bridge so no Telegram credential ever
  /// reaches an image widget.
  Uri thumbUrl(TelegramChannel channel, TelegramMedia media) =>
      _uri('/tg/thumb', {...channel.peerParams, 'msg': '${media.messageId}'});

  void dispose() => _http.close();
}
