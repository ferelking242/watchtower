import 'package:flutter/material.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/telegram/widgets/tg_avatar.dart';
import 'package:watchtower/modules/telegram/widgets/tg_message_bubble.dart';
import 'package:watchtower/services/telegram/telegram_client.dart';

/// One row of the chat list, laid out like Telegram's: avatar, name, the last
/// message with its author, the time, the pin, the mute icon and the unread
/// badge.
class TgChatRow extends StatelessWidget {
  const TgChatRow({
    super.key,
    required this.dialog,
    required this.client,
    required this.onTap,
  });

  final TelegramDialog dialog;
  final TelegramClient client;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final unread = dialog.unread > 0;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 14, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            TgAvatar(
              title: dialog.title,
              url: dialog.hasPhoto ? client.avatarUrl(dialog) : null,
              size: 54,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      if (dialog.pinned)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: Icon(
                            Broken.bookmark,
                            size: 13,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      Flexible(
                        child: Text(
                          dialog.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.titleSmall?.copyWith(
                            fontSize: 15.5,
                            fontWeight: unread
                                ? FontWeight.w700
                                : FontWeight.w600,
                          ),
                        ),
                      ),
                      if (dialog.verified)
                        const Padding(
                          padding: EdgeInsets.only(left: 4),
                          child: Icon(
                            Broken.verify,
                            size: 14,
                            color: Color(0xFF65AADD),
                          ),
                        ),
                      const SizedBox(width: 6),
                      Text(
                        tgChatTime(dialog.lastDate),
                        style: text.labelSmall?.copyWith(
                          fontSize: 11.5,
                          color: unread
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                          fontWeight: unread ? FontWeight.w600 : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      if (dialog.lastKind != 'text')
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: Icon(
                            previewIcon(dialog.lastKind),
                            size: 14,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      Expanded(
                        child: Text(
                          chatPreview(dialog),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodySmall?.copyWith(
                            fontSize: 13,
                            color: unread
                                ? scheme.onSurface
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      if (dialog.muted)
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: Icon(
                            Broken.notification_bing,
                            size: 14,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      if (unread) ...[
                        const SizedBox(width: 8),
                        TgUnreadBadge(
                          count: dialog.unread,
                          muted: dialog.muted,
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The preview line: "You: hello", "Ada: hi" or the media label.
String chatPreview(TelegramDialog dialog) {
  if (dialog.lastText.isEmpty) return 'No message';
  final sender = dialog.lastOut
      ? 'You'
      : (dialog.lastSender.isEmpty ? '' : dialog.lastSender);
  return sender.isEmpty ? dialog.lastText : '$sender: ${dialog.lastText}';
}

IconData previewIcon(String kind) => switch (kind) {
  'photo' => Broken.gallery,
  'video' => Broken.video,
  'audio' => Broken.musicnote,
  'voice' => Broken.microphone_2,
  'sticker' => Broken.emoji_happy,
  'gif' => Broken.gallery,
  'service' => Broken.info_circle,
  _ => Broken.document,
};

class TgUnreadBadge extends StatelessWidget {
  const TgUnreadBadge({super.key, required this.count, required this.muted});

  final int count;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      constraints: const BoxConstraints(minWidth: 20),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: muted ? scheme.surfaceContainerHighest : scheme.primary,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        count > 99 ? '99+' : '$count',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: muted ? scheme.onSurfaceVariant : scheme.onPrimary,
        ),
      ),
    );
  }
}
