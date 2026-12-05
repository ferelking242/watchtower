import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/telegram/telegram_chat_screen.dart';
import 'package:watchtower/modules/telegram/widgets/tg_chat_row.dart';
import 'package:watchtower/modules/telegram/widgets/tg_media.dart';
import 'package:watchtower/modules/telegram/widgets/tg_message_bubble.dart';
import 'package:watchtower/services/telegram/telegram_client.dart';

Widget _host(Widget child) => MaterialApp(home: Scaffold(body: child));

TelegramDialog _dialog({
  String title = 'Anime FR',
  String kind = 'channel',
  int unread = 0,
  bool pinned = false,
  bool muted = false,
  String lastText = '',
  String lastSender = '',
  bool lastOut = false,
  String lastKind = 'text',
  DateTime? lastDate,
}) => TelegramDialog(
  id: 42,
  accessHash: 7,
  title: title,
  username: 'anime_fr',
  kind: kind,
  unread: unread,
  pinned: pinned,
  muted: muted,
  lastText: lastText,
  lastSender: lastSender,
  lastOut: lastOut,
  lastKind: lastKind,
  lastDate: lastDate,
);

int _epoch(DateTime time) => time.millisecondsSinceEpoch ~/ 1000;

void main() {
  group('time helpers', () {
    final now = DateTime(2026, 3, 12, 18, 30);

    test('chat rows show a clock today, a word for the last days', () {
      expect(tgChatTime(DateTime(2026, 3, 12, 9, 5), now: now), '09:05');
      expect(tgChatTime(DateTime(2026, 3, 11, 23, 0), now: now), 'Yesterday');
      expect(tgChatTime(DateTime(2026, 3, 9, 12, 0), now: now), 'Mon');
      expect(tgChatTime(DateTime(2026, 1, 4, 12, 0), now: now), '4 Jan');
      expect(tgChatTime(null), '');
    });

    test('day separators follow the same rule', () {
      expect(tgDayLabel(DateTime(2026, 3, 12, 8), now: now), 'Today');
      expect(tgDayLabel(DateTime(2026, 3, 11, 8), now: now), 'Yesterday');
      expect(tgDayLabel(DateTime(2026, 3, 1, 8), now: now), '1 March');
      expect(
        tgDayLabel(DateTime(2025, 12, 1, 8), now: now),
        '1 December, 2025',
      );
    });

    test('view counts are compacted', () {
      expect(tgViews(12), '12');
      expect(tgViews(1500), '1.5K');
      expect(tgViews(2400000), '2.4M');
    });

    test('media subtitles carry duration and size', () {
      const media = TelegramMedia(
        messageId: 1,
        name: 'clip.mp4',
        kind: TelegramMediaKind.video,
        duration: 65,
        size: 2048,
      );
      expect(tgMediaSubtitle(media), 'Video • 1:05 • 2.0 KB');
    });
  });

  testWidgets('a chat row shows its preview, time and unread badge', (
    tester,
  ) async {
    final dialog = _dialog(
      title: 'Anime FR',
      unread: 3,
      pinned: true,
      lastText: 'episode 12 is out',
      lastSender: 'Ada',
      lastDate: DateTime.now().subtract(const Duration(minutes: 4)),
    );
    await tester.pumpWidget(
      _host(
        TgChatRow(
          dialog: dialog,
          client: TelegramClient(baseUrl: 'http://127.0.0.1:9'),
          onTap: () {},
        ),
      ),
    );

    expect(find.text('Anime FR'), findsOneWidget);
    expect(find.text('Ada: episode 12 is out'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.byIcon(Broken.bookmark), findsOneWidget);
  });

  testWidgets('own last message is prefixed with You', (tester) async {
    final dialog = _dialog(lastText: 'sent from the app', lastOut: true);
    await tester.pumpWidget(
      _host(
        TgChatRow(
          dialog: dialog,
          client: TelegramClient(baseUrl: 'http://127.0.0.1:9'),
          onTap: () {},
        ),
      ),
    );
    expect(find.text('You: sent from the app'), findsOneWidget);
  });

  testWidgets('a muted chat dims its badge', (tester) async {
    final dialog = _dialog(unread: 120, muted: true);
    await tester.pumpWidget(
      _host(
        TgChatRow(
          dialog: dialog,
          client: TelegramClient(baseUrl: 'http://127.0.0.1:9'),
          onTap: () {},
        ),
      ),
    );
    expect(find.text('99+'), findsOneWidget);
  });

  testWidgets('a bubble renders text, service notices and a file row', (
    tester,
  ) async {
    final client = TelegramClient(baseUrl: 'http://127.0.0.1:9');
    final channel = _dialog().toChannel();
    final now = DateTime(2026, 3, 12, 18, 30);

    await tester.pumpWidget(
      _host(
        Column(
          children: [
            TgMessageBubble(
              message: TelegramMessage(id: 1, date: now, text: 'hello there'),
              client: client,
              channel: channel,
            ),
            TgMessageBubble(
              message: TelegramMessage(
                id: 2,
                date: now,
                service: 'Message pinned',
              ),
              client: client,
              channel: channel,
            ),
            TgMessageBubble(
              message: TelegramMessage(
                id: 3,
                date: now,
                media: const TelegramMedia(
                  messageId: 3,
                  name: 'notes.pdf',
                  kind: TelegramMediaKind.document,
                  size: 4096,
                ),
              ),
              client: client,
              channel: channel,
            ),
          ],
        ),
      ),
    );

    expect(find.text('hello there'), findsOneWidget);
    expect(find.text('Message pinned'), findsOneWidget);
    expect(find.text('notes.pdf'), findsOneWidget);
    expect(find.text('4.0 KB'), findsOneWidget);
  });

  testWidgets('the chat screen reads messages and switches to the media tab', (
    tester,
  ) async {
    final now = DateTime.now();
    final client = TelegramClient(
      baseUrl: 'http://bridge.test',
      httpClient: MockClient((request) async {
        if (request.url.path == '/tg/messages') {
          return http.Response(
            jsonEncode([
              {
                'id': 3,
                'date': _epoch(now),
                'text': 'hello there',
                'sender': 'Ada',
                'senderId': 5,
              },
              {
                'id': 2,
                'date': _epoch(now.subtract(const Duration(minutes: 2))),
                'service': 'Message pinned',
              },
              {
                'id': 1,
                'date': _epoch(now.subtract(const Duration(minutes: 3))),
                'media': {
                  'messageId': 1,
                  'name': 'episode.mp4',
                  'kind': 'video',
                  'size': 2048,
                  'duration': 90,
                },
              },
            ]),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/tg/files') {
          return http.Response(
            jsonEncode([
              {
                'messageId': 1,
                'name': 'episode.mp4',
                'kind': 'video',
                'size': 2048,
              },
            ]),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 200);
      }),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: TelegramChatScreen(
          client: client,
          dialog: _dialog(kind: 'group'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('hello there'), findsOneWidget);
    expect(find.text('Message pinned'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    // Groups print the author above the first bubble of a run.
    expect(find.text('Ada'), findsOneWidget);
    expect(find.text('1:30'), findsOneWidget);

    await tester.tap(find.byIcon(Broken.gallery));
    await tester.pumpAndSettle();
    expect(find.byType(GridView), findsOneWidget);
  });
}
