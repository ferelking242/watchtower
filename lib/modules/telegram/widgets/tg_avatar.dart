import 'package:flutter/material.dart';

/// Telegram's avatar palette: one colour per chat, picked from the title so a
/// chat keeps the same colour across sessions and devices.
const _tgAvatarColors = <Color>[
  Color(0xFFE17076),
  Color(0xFFFAA774),
  Color(0xFFA695E7),
  Color(0xFF7BC862),
  Color(0xFF6EC9CB),
  Color(0xFF65AADD),
  Color(0xFFEE7AAE),
];

/// A round chat avatar: the real profile photo when the bridge serves one, the
/// coloured initials Telegram itself draws otherwise.
class TgAvatar extends StatelessWidget {
  const TgAvatar({
    super.key,
    required this.title,
    this.url,
    this.size = 54,
    this.foreground,
  });

  final String title;
  final Uri? url;
  final double size;

  /// Overrides the initials colour, used on coloured headers.
  final Color? foreground;

  Color get _color {
    if (title.isEmpty) return _tgAvatarColors.first;
    var hash = 0;
    for (final unit in title.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return _tgAvatarColors[hash % _tgAvatarColors.length];
  }

  String get _initials {
    final words = title
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList(growable: false);
    if (words.isEmpty) return '?';
    String head(String word) =>
        word.isEmpty ? '' : word.substring(0, 1).toUpperCase();
    if (words.length == 1) {
      final word = words.first;
      return word.length == 1
          ? word.toUpperCase()
          : word.substring(0, 2).toUpperCase();
    }
    return head(words[0]) + head(words[1]);
  }

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: _color, shape: BoxShape.circle),
      child: Text(
        _initials,
        style: TextStyle(
          color: foreground ?? Colors.white,
          fontSize: size * 0.38,
          fontWeight: FontWeight.w600,
          height: 1,
        ),
      ),
    );
    final source = url;
    if (source == null) return fallback;

    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: Image.network(
          source.toString(),
          fit: BoxFit.cover,
          width: size,
          height: size,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => fallback,
          loadingBuilder: (context, child, progress) =>
              progress == null ? child : fallback,
        ),
      ),
    );
  }
}
