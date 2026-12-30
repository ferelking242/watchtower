import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'package:watchtower/modules/profile/account_store.dart';

/// Avatar used by the account sheet, settings card and profile screens.
///
/// Custom photos are stored as a base64 string in [AccountStore], so the same
/// widget works on Android, desktop and web without a file-path dependency.
class AccountAvatar extends StatelessWidget {
  const AccountAvatar({
    super.key,
    this.size = 56,
    this.profile,
    this.borderColor,
    this.borderWidth = 0,
  });

  final double size;
  final AccountProfile? profile;
  final Color? borderColor;
  final double borderWidth;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final account = profile ?? AccountStore.instance.profile;
    Uint8List? bytes;
    final encoded = account.avatarBase64;
    if (encoded != null && encoded.isNotEmpty) {
      try {
        bytes = base64Decode(encoded);
      } catch (_) {
        bytes = null;
      }
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: cs.primaryContainer,
        border: borderWidth > 0
            ? Border.all(
                color: borderColor ?? cs.primary,
                width: borderWidth,
              )
            : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: bytes != null
          ? Image.memory(bytes, fit: BoxFit.cover)
          : (account.avatarUrl?.isNotEmpty ?? false)
          ? Image.network(
              account.avatarUrl!,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => _EmojiAvatar(
                emoji: account.avatarEmoji,
                size: size,
              ),
            )
          : _EmojiAvatar(emoji: account.avatarEmoji, size: size),
    );
  }
}

class _EmojiAvatar extends StatelessWidget {
  const _EmojiAvatar({required this.emoji, required this.size});

  final String emoji;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        emoji.isEmpty ? '🐰' : emoji,
        style: TextStyle(fontSize: size * 0.5, height: 1),
      ),
    );
  }
}
