import 'package:flutter/material.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/telegram/widgets/tg_avatar.dart';
import 'package:watchtower/services/telegram/telegram_client.dart';

/// Telegram's "chat info" sheet: the big avatar, the identity of the peer and
/// the facts the bridge knows about it.
Future<void> showTgProfileSheet(
  BuildContext context, {
  required TelegramDialog dialog,
  required TelegramClient client,
  required int messageCount,
  VoidCallback? onOpenMedia,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) {
      final scheme = Theme.of(sheet).colorScheme;
      final text = Theme.of(sheet).textTheme;
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: TgAvatar(
                  title: dialog.title,
                  url: dialog.hasPhoto ? client.avatarUrl(dialog) : null,
                  size: 96,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      dialog.title,
                      textAlign: TextAlign.center,
                      style: text.titleLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (dialog.verified)
                    const Padding(
                      padding: EdgeInsets.only(left: 6),
                      child: Icon(
                        Broken.verify,
                        size: 18,
                        color: Color(0xFF65AADD),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Center(
                child: Text(
                  dialog.username.isEmpty
                      ? _kindLabel(dialog.kind)
                      : '@${dialog.username}',
                  style: text.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  _Stat(
                    label: 'Type',
                    value: _kindLabel(dialog.kind),
                    icon: _kindIcon(dialog.kind),
                  ),
                  _Stat(
                    label: 'Members',
                    value: dialog.members > 0 ? _compact(dialog.members) : '—',
                    icon: Broken.people,
                  ),
                  _Stat(
                    label: 'Messages',
                    value: messageCount > 0 ? '$messageCount+' : '—',
                    icon: Broken.message,
                  ),
                ],
              ),
              const SizedBox(height: 20),
              if (dialog.lastDate != null)
                _InfoRow(
                  icon: Broken.clock,
                  label: 'Last activity',
                  value: _fullDate(dialog.lastDate!),
                ),
              if (dialog.unread > 0)
                _InfoRow(
                  icon: Broken.sms,
                  label: 'Unread',
                  value:
                      '${dialog.unread} message${dialog.unread == 1 ? '' : 's'}'
                      '${dialog.mentions > 0 ? ' • ${dialog.mentions} mention${dialog.mentions == 1 ? '' : 's'}' : ''}',
                ),
              _InfoRow(
                icon: dialog.muted
                    ? Broken.notification_bing
                    : Broken.notification,
                label: 'Notifications',
                value: dialog.muted ? 'Muted' : 'On',
              ),
              _InfoRow(
                icon: Broken.paperclip,
                label: 'Pinned',
                value: dialog.pinned ? 'Yes' : 'No',
              ),
              _InfoRow(
                icon: Broken.key,
                label: 'Peer id',
                value: '${dialog.id}',
              ),
              if (onOpenMedia != null) ...[
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(sheet);
                    onOpenMedia();
                  },
                  icon: const Icon(Broken.gallery),
                  label: const Text('Browse media'),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.icon});

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Column(
        children: [
          Icon(icon, size: 20, color: scheme.primary),
          const SizedBox(height: 6),
          Text(
            value,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
          Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 20, color: scheme.onSurfaceVariant),
          const SizedBox(width: 14),
          Expanded(
            child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
          ),
          Text(
            value,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

String _kindLabel(String kind) => switch (kind) {
  'group' => 'Group',
  'chat' => 'Group',
  'user' => 'Private chat',
  'bot' => 'Bot',
  'self' => 'Saved Messages',
  _ => 'Channel',
};

IconData _kindIcon(String kind) => switch (kind) {
  'group' || 'chat' => Broken.people,
  'user' => Broken.user,
  'bot' => Broken.cpu,
  'self' => Broken.bookmark,
  _ => Broken.send_2,
};

String _compact(int value) {
  if (value < 1000) return '$value';
  if (value < 1000000) return '${(value / 1000).toStringAsFixed(1)}K';
  return '${(value / 1000000).toStringAsFixed(1)}M';
}

String _fullDate(DateTime time) =>
    '${time.day}/${time.month}/${time.year} '
    '${time.hour.toString().padLeft(2, '0')}:'
    '${time.minute.toString().padLeft(2, '0')}';
