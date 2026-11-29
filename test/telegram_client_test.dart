import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:watchtower/services/telegram/telegram_client.dart';

/// Only the transport is faked: URL building, JSON mapping and error handling
/// under test are the production paths.
TelegramClient _client(
  Object? Function(http.Request request) respond, {
  int status = 200,
}) {
  return TelegramClient(
    baseUrl: 'http://127.0.0.1:9999',
    httpClient: MockClient((request) async {
      return http.Response(jsonEncode(respond(request)), status);
    }),
  );
}

void main() {
  test('status maps the bridge payload', () async {
    final client = _client(
      (_) => {
        'configured': true,
        'authorized': true,
        'running': true,
        'mode': 'bot',
        'name': 'Watchtower',
        'username': 'watchtower_bot',
        'userId': 4242,
        'bot': true,
      },
    );

    final status = await client.status();
    expect(status.configured, isTrue);
    expect(status.authorized, isTrue);
    expect(status.running, isTrue);
    expect(status.bot, isTrue);
    expect(status.name, 'Watchtower');
    expect(status.username, 'watchtower_bot');
    expect(status.userId, 4242);
  });

  test('configure posts api_id and api_hash to /tg/config', () async {
    late http.Request seen;
    final client = _client((request) {
      seen = request;
      return {'ok': true};
    });

    await client.configure(apiId: 1234, apiHash: '0123456789abcdef');
    expect(seen.method, 'POST');
    expect(seen.url.path, '/tg/config');
    expect(jsonDecode(seen.body), {
      'apiId': 1234,
      'apiHash': '0123456789abcdef',
    });
  });

  test('a refused request surfaces the bridge message', () async {
    final client = _client(
      (_) => {'error': 'api_id must be a positive integer'},
      status: 400,
    );

    expect(
      () => client.configure(apiId: 0, apiHash: 'x'),
      throwsA(
        isA<TelegramException>()
            .having((e) => e.message, 'message', 'api_id must be a positive integer')
            .having((e) => e.statusCode, 'statusCode', 400),
      ),
    );
  });

  test('requestCode hits /tg/login/phone and keeps the code hash', () async {
    late http.Request seen;
    final client = _client((request) {
      seen = request;
      return {'codeHash': 'abc123', 'delivery': 'app', 'length': 5};
    });

    final request = await client.requestCode('+33612345678');
    expect(seen.url.path, '/tg/login/phone');
    expect(jsonDecode(seen.body), {'phone': '+33612345678'});
    expect(request.codeHash, 'abc123');
    expect(request.delivery, 'app');
    expect(request.length, 5);
  });

  test('submitCode reports a two-step password instead of signing in', () async {
    late http.Request seen;
    final client = _client((request) {
      seen = request;
      return {'ok': true, 'passwordNeeded': true};
    });

    final done = await client.submitCode(
      phone: '+33612345678',
      code: '12345',
      codeHash: 'abc123',
    );
    expect(done, isFalse);
    expect(seen.url.path, '/tg/login/code');
    expect(jsonDecode(seen.body), {
      'phone': '+33612345678',
      'code': '12345',
      'codeHash': 'abc123',
    });

    final plain = _client((_) => {'ok': true, 'passwordNeeded': false});
    expect(
      await plain.submitCode(phone: '+33612345678', code: '12345'),
      isTrue,
    );
  });

  test('channels parses the bare list and keeps basic group ids', () async {
    final client = _client(
      (_) => [
        {
          'id': 777,
          'accessHash': 1234567890123,
          'title': 'Series FR',
          'username': 'series_fr',
          'kind': 'channel',
        },
        {'id': -42, 'title': 'Old group', 'kind': 'chat'},
      ],
    );

    final channels = await client.channels();
    expect(channels, hasLength(2));
    expect(channels.first.title, 'Series FR');
    expect(channels.first.peerParams, {'username': 'series_fr'});
    // A basic group has no access hash and must stay addressable by its
    // negative id, which is the only thing the bridge can turn into a peer.
    expect(channels.last.peerParams, {'id': '-42'});
    expect(channels.last.kind, 'chat');
  });

  test('files paginates with offset and maps every field', () async {
    late http.Request seen;
    final client = _client((request) {
      seen = request;
      return [
        {
          'messageId': 900,
          'date': 1700000000,
          'name': 'Show - 03.mkv',
          'mime': 'video/x-matroska',
          'kind': 'video',
          'size': 734003200,
          'duration': 1420,
          'width': 1920,
          'height': 1080,
          'hasThumb': true,
          'caption': 'Episode 3',
        },
      ];
    });

    final channel = TelegramChannel(
      id: 777,
      accessHash: 1234567890123,
      title: 'Series FR',
      kind: 'channel',
    );
    final files = await client.files(channel, limit: 60, offsetId: 901);

    expect(seen.url.path, '/tg/files');
    expect(seen.url.queryParameters['id'], '777');
    expect(seen.url.queryParameters['accessHash'], '1234567890123');
    expect(seen.url.queryParameters['limit'], '60');
    expect(seen.url.queryParameters['offset'], '901');

    final media = files.single;
    expect(media.messageId, 900);
    expect(media.name, 'Show - 03.mkv');
    expect(media.kind, TelegramMediaKind.video);
    expect(media.size, 734003200);
    expect(media.duration, 1420);
    expect(media.hasThumb, isTrue);
    expect(media.caption, 'Episode 3');
    expect(media.playable, isTrue);
    expect(
      media.date?.millisecondsSinceEpoch,
      DateTime.fromMillisecondsSinceEpoch(1700000000 * 1000)
          .millisecondsSinceEpoch,
    );
  });

  test('streamUrl carries the peer, the message and a readable name', () {
    final client = TelegramClient(baseUrl: 'http://127.0.0.1:9999');
    final channel = TelegramChannel(
      id: 777,
      accessHash: 1234567890123,
      title: 'Series FR',
      kind: 'channel',
    );
    final media = TelegramMedia(
      messageId: 900,
      name: 'Show - 03 [1080p].mkv',
      kind: TelegramMediaKind.video,
    );

    final url = client.streamUrl(channel, media);
    expect(url.pathSegments.last, 'Show - 03 [1080p].mkv');
    expect(url.queryParameters, {
      'id': '777',
      'accessHash': '1234567890123',
      'msg': '900',
    });
    // The player sees the real extension, so mpv picks the right demuxer.
    expect(url.toString(), contains('.mkv'));

    final public = client.streamUrl(
      TelegramChannel(id: 1, accessHash: 0, title: 'x', username: 'chan'),
      media,
    );
    expect(public.queryParameters['username'], 'chan');
    expect(public.queryParameters.containsKey('id'), isFalse);
  });
}
