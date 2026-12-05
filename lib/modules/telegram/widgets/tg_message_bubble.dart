import 'package:flutter/material.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/telegram/widgets/tg_media.dart';
import 'package:watchtower/services/telegram/telegram_client.dart';

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

String tgClock(DateTime time) =>
    '${time.hour.toString().padLeft(2, '0')}:'
    '${time.minute.toString().padLeft(2, '0')}';

/// Time shown on the right of a chat row: clock today, "Yesterday" after,
/// weekday within the week, date beyond.
String tgChatTime(DateTime? time, {DateTime? now}) {
  if (time == null) return '';
  final today = now ?? DateTime.now();
  final day = DateTime(time.year, time.month, time.day);
  final current = DateTime(today.year, today.month, today.day);
  final delta = current.difference(day).inDays;
  if (delta <= 0) return tgClock(time);
  if (delta == 1) return 'Yesterday';
  if (delta < 7) {
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return weekdays[time.weekday - 1];
  }
  final year = time.year == today.year ? '' : ' ${time.year}';
  return '${time.day} ${_months[time.month - 1].substring(0, 3)}$year';
}

/// Separator between two days of a chat.
String tgDayLabel(DateTime time, {DateTime? now}) {
  final today = now ?? DateTime.now();
  final day = DateTime(time.year, time.month, time.day);
  final current = DateTime(today.year, today.month, today.day);
  final delta = current.difference(day).inDays;
  if (delta == 0) return 'Today';
  if (delta == 1) return 'Yesterday';
  final year = time.year == today.year ? '' : ', ${time.year}';
  return '${time.day} ${_months[time.month - 1]}$year';
}

String tgViews(int views) {
  if (views < 1000) return '$views';
  if (views < 1000000) return '${(views / 1000).toStringAsFixed(1)}K';
  return '${(views / 1000000).toStringAsFixed(1)}M';
}

/// The grey chip Telegram puts between two days.
class TgDateChip extends StatelessWidget {
  const TgDateChip({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 12),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.8),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

/// Centred notice: "Message pinned", "Group created"…
class TgServicePill extends StatelessWidget {
  const TgServicePill({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.9),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
      ),
    );
  }
}

/// One message bubble.
///
/// [showSender] is on for groups, where Telegram prints the author above the
/// first bubble of a run; [first] flattens the top corner of that run so
/// consecutive bubbles read as one block.
class TgMessageBubble extends StatelessWidget {
  const TgMessageBubble({
    super.key,
    required this.message,
    required this.client,
    required this.channel,
    this.showSender = false,
    this.first = true,
    this.last = true,
  });

  final TelegramMessage message;
  final TelegramClient client;
  final TelegramChannel channel;
  final bool showSender;
  final bool first;
  final bool last;

  @override
  Widget build(BuildContext context) {
    if (message.isService) return TgServicePill(text: message.service);

    final scheme = Theme.of(context).colorScheme;
    final out = message.out;
    final background = out
        ? Color.alphaBlend(
            scheme.primary.withValues(alpha: 0.22),
            scheme.surfaceContainerHigh,
          )
        : scheme.surfaceContainerHigh;
    final foreground = scheme.onSurface;
    final radius = BorderRadius.only(
      topLeft: Radius.circular(showSender && !out && !first ? 6 : 16),
      topRight: Radius.circular(out && !first ? 6 : 16),
      bottomLeft: const Radius.circular(16),
      bottomRight: const Radius.circular(16),
    );

    final children = <Widget>[
      if (message.forward.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(
            'Forwarded from ${message.forward}',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: scheme.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      if (showSender && !out && message.sender.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: Text(
            message.sender,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: _senderColor(message.sender),
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      if (message.media != null) _media(context),
      if (message.text.isNotEmpty)
        Padding(
          padding: EdgeInsets.only(top: message.media == null ? 0 : 6),
          child: Text(
            message.text,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: foreground, height: 1.3),
          ),
        ),
      const SizedBox(height: 2),
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (message.views > 0) ...[
            Icon(Broken.eye, size: 12, color: scheme.onSurfaceVariant),
            const SizedBox(width: 3),
            Text(
              tgViews(message.views),
              style: Theme.of(
                context,
              ).textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(width: 8),
          ],
          Text(
            '${tgClock(message.date)}${message.edited ? ' edited' : ''}',
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          if (out) ...[
            const SizedBox(width: 4),
            Icon(Broken.tick_circle, size: 13, color: scheme.primary),
          ],
        ],
      ),
    ];

    return Align(
      alignment: out ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.78,
        ),
        margin: EdgeInsets.only(
          left: out ? 48 : 12,
          right: out ? 12 : 48,
          top: first ? 8 : 2,
          bottom: last ? 4 : 0,
        ),
        padding: const EdgeInsets.fromLTRB(10, 7, 10, 5),
        decoration: BoxDecoration(color: background, borderRadius: radius),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: children,
        ),
      ),
    );
  }

  Widget _media(BuildContext context) {
    final media = message.media!;
    final thumb = tgThumbUrl(client, channel, media);

    if (media.kind == TelegramMediaKind.audio) {
      return _AudioRow(
        message: message,
        media: media,
        client: client,
        channel: channel,
      );
    }
    if (media.kind == TelegramMediaKind.document ||
        media.kind == TelegramMediaKind.other) {
      return _FileRow(
        message: message,
        media: media,
        client: client,
        channel: channel,
      );
    }

    // Photos and videos: a real thumbnail, sized from the source aspect ratio.
    final width = MediaQuery.sizeOf(context).width * 0.62;
    var height = width * 0.62;
    if (media.width > 0 && media.height > 0) {
      height = (width * media.height / media.width).clamp(120.0, width * 1.35);
    }
    final isVideo = media.kind == TelegramMediaKind.video;
    return GestureDetector(
      onTap: () => tgOpenMedia(context, client, channel, media),
      onLongPress: () => _showActions(context, media),
      child: TgThumb(
        url: thumb,
        size: width,
        height: height,
        icon: tgMediaIcon(media),
        radius: 10,
        overlay: isVideo
            ? Stack(
                children: [
                  const Center(child: _PlayBadge()),
                  if (media.duration > 0)
                    Positioned(
                      left: 6,
                      bottom: 6,
                      child: _DurationBadge(seconds: media.duration),
                    ),
                ],
              )
            : null,
      ),
    );
  }

  void _showActions(BuildContext context, TelegramMedia media) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Broken.play),
              title: const Text('Open'),
              onTap: () {
                Navigator.pop(sheet);
                tgOpenMedia(context, client, channel, media);
              },
            ),
            ListTile(
              leading: const Icon(Broken.document_download),
              title: const Text('Download'),
              onTap: () {
                Navigator.pop(sheet);
                tgDownloadMedia(context, client, channel, media);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _PlayBadge extends StatelessWidget {
  const _PlayBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.45),
        shape: BoxShape.circle,
      ),
      child: const Icon(Broken.play, color: Colors.white, size: 26),
    );
  }
}

class _DurationBadge extends StatelessWidget {
  const _DurationBadge({required this.seconds});

  final int seconds;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        tgFormatDuration(seconds),
        style: const TextStyle(color: Colors.white, fontSize: 11),
      ),
    );
  }
}

class _AudioRow extends StatelessWidget {
  const _AudioRow({
    required this.message,
    required this.media,
    required this.client,
    required this.channel,
  });

  final TelegramMessage message;
  final TelegramMedia media;
  final TelegramClient client;
  final TelegramChannel channel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: () => tgOpenMedia(context, client, channel, media),
      onLongPress: () => tgDownloadMedia(context, client, channel, media),
      borderRadius: BorderRadius.circular(10),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: scheme.primary,
              shape: BoxShape.circle,
            ),
            child: Icon(Broken.play, color: scheme.onPrimary, size: 22),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  media.caption.isNotEmpty ? media.caption : media.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                Text(
                  tgMediaSubtitle(media),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FileRow extends StatelessWidget {
  const _FileRow({
    required this.message,
    required this.media,
    required this.client,
    required this.channel,
  });

  final TelegramMessage message;
  final TelegramMedia media;
  final TelegramClient client;
  final TelegramChannel channel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: () => tgDownloadMedia(context, client, channel, media),
      borderRadius: BorderRadius.circular(10),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Broken.document,
              color: scheme.onPrimaryContainer,
              size: 22,
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  media.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                Text(
                  tgFormatBytes(media.size),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Download',
            onPressed: () => tgDownloadMedia(context, client, channel, media),
            icon: const Icon(Broken.document_download, size: 20),
          ),
        ],
      ),
    );
  }
}

Color _senderColor(String name) {
  const palette = [
    Color(0xFFE17076),
    Color(0xFFFAA774),
    Color(0xFFA695E7),
    Color(0xFF7BC862),
    Color(0xFF6EC9CB),
    Color(0xFF65AADD),
    Color(0xFFEE7AAE),
  ];
  var hash = 0;
  for (final unit in name.codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  return palette[hash % palette.length];
}
