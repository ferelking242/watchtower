/// A short-video source (TikTok, Instagram, Facebook Reels…) detected from
/// the folder a clip lives in.
///
/// Clips downloaded from social apps are not movies or episodes: parsing their
/// names as if they were produces works such as "Video 987" or "TikTok" and
/// sends them to TMDB/AniList for a match that cannot exist. The Smart Library
/// sets them aside under one card per app instead.
class SocialSource {
  final String id;
  final String label;

  const SocialSource._(this.id, this.label);

  static const tiktok = SocialSource._('tiktok', 'TikTok');
  static const instagram = SocialSource._('instagram', 'Instagram');
  static const facebook = SocialSource._('facebook', 'Facebook');
  static const reels = SocialSource._('reels', 'Reels');
  static const snapchat = SocialSource._('snapchat', 'Snapchat');
  static const youtube = SocialSource._('youtube', 'YouTube');
  static const twitter = SocialSource._('twitter', 'X');
  static const threads = SocialSource._('threads', 'Threads');
  static const pinterest = SocialSource._('pinterest', 'Pinterest');
  static const reddit = SocialSource._('reddit', 'Reddit');
  static const likee = SocialSource._('likee', 'Likee');
  static const kwai = SocialSource._('kwai', 'Kwai');
  static const vimeo = SocialSource._('vimeo', 'Vimeo');
  static const dailymotion = SocialSource._('dailymotion', 'Dailymotion');
  static const whatsapp = SocialSource._('whatsapp', 'WhatsApp');
  static const telegram = SocialSource._('telegram', 'Telegram');

  static const values = <SocialSource>[
    tiktok,
    instagram,
    facebook,
    reels,
    snapchat,
    youtube,
    twitter,
    threads,
    pinterest,
    reddit,
    likee,
    kwai,
    vimeo,
    dailymotion,
    whatsapp,
    telegram,
  ];

  /// Canonical key shared by every clip of this source, so they group into a
  /// single work instead of one card per file.
  String get canonicalKey => 'social:$id';

  static SocialSource? fromKey(String canonicalKey) {
    const prefix = 'social:';
    if (!canonicalKey.startsWith(prefix)) return null;
    final id = canonicalKey.substring(prefix.length);
    for (final source in values) {
      if (source.id == id) return source;
    }
    return null;
  }

  /// Detects the source from the nearest folder, then from a conservative
  /// filename prefix (`tiktok_…`, `reel-…`).
  static SocialSource? detect(String path) {
    final parts = path
        .split(RegExp(r'[/\\]'))
        .where((part) => part.isNotEmpty)
        .toList();
    for (var i = parts.length - 2; i >= 0; i--) {
      final folder = _fold(parts[i]);
      final source = _folders[folder];
      if (source == null) continue;
      // "Facebook/Reels" and "Instagram/Reels" belong to the parent app, not
      // to a generic Reels bucket.
      if (source == reels) {
        final parent = _nearestSource(parts, i - 1);
        if (parent == facebook || parent == instagram) return parent;
      }
      return source;
    }

    final base = parts.isEmpty ? path : parts.last;
    final stem = base
        .replaceFirst(RegExp(r'\.[a-zA-Z0-9]{2,5}$'), '')
        .toLowerCase();
    // Only `tiktok_…` / `reel-…` style names: a movie such as
    // "Snap.2017.mkv" must not become a Snapchat clip just because its title
    // starts with an app name.
    for (final entry in _filenamePrefixes.entries) {
      if (RegExp('^${entry.key}[-_]').hasMatch(stem)) {
        return entry.value;
      }
    }
    return null;
  }

  /// The clip title shown in the detail sheet. This is the real filename, not
  /// the app name: only the work card is labelled with the source.
  static String clipTitle(SocialSource source, String path) {
    final base = path.split(RegExp(r'[/\\]')).last;
    var stem = base
        .replaceFirst(RegExp(r'\.[a-zA-Z0-9]{2,5}$'), '')
        .replaceAll(RegExp(r'[_\.]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    var words = stem.split(' ').where((word) => word.isNotEmpty).toList();
    while (words.isNotEmpty &&
        _titlePrefixes.contains(words.first.toLowerCase())) {
      words.removeAt(0);
    }
    // "video_987" leaves only an id: it is not a title.
    if (words.length > 1 &&
        const {'video', 'clip'}.contains(words.first.toLowerCase()) &&
        _isIdentifier(words.sublist(1).join(' '))) {
      words.removeAt(0);
    }
    var title = words.join(' ').trim();
    title = title.replaceFirst(RegExp(r'^[-–—:]+'), '').trim();
    if (title.isEmpty || _isIdentifier(title)) {
      return '${source.label} clip';
    }
    return title.replaceFirstMapped(
      RegExp(r'^[a-z]'),
      (match) => match.group(0)!.toUpperCase(),
    );
  }

  static SocialSource? _nearestSource(List<String> parts, int from) {
    for (var i = from; i >= 0; i--) {
      final source = _folders[_fold(parts[i])];
      if (source != null) return source;
    }
    return null;
  }

  static bool _isIdentifier(String value) {
    final compact = value.replaceAll(RegExp(r'[\s\-_.]'), '');
    if (compact.isEmpty) return true;
    if (RegExp(r'^\d+$').hasMatch(compact)) return true;
    return RegExp(r'^[a-f0-9]{8,}$', caseSensitive: false).hasMatch(compact);
  }

  static String _fold(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[\s\-_]+'), '').trim();

  static const _folders = <String, SocialSource>{
    'tiktok': tiktok,
    'tik': tiktok,
    'instagram': instagram,
    'insta': instagram,
    'ig': instagram,
    'facebook': facebook,
    'fb': facebook,
    'reels': reels,
    'reel': reels,
    'snapchat': snapchat,
    'snap': snapchat,
    'youtube': youtube,
    'yt': youtube,
    'shorts': youtube,
    'twitter': twitter,
    'threads': threads,
    'pinterest': pinterest,
    'reddit': reddit,
    'likee': likee,
    'kwai': kwai,
    'vimeo': vimeo,
    'dailymotion': dailymotion,
    'whatsapp': whatsapp,
    'telegram': telegram,
  };

  static const _filenamePrefixes = <String, SocialSource>{
    'tiktok': tiktok,
    'instagram': instagram,
    'insta': instagram,
    'facebook': facebook,
    'fb': facebook,
    'reel': reels,
    'reels': reels,
    'snapchat': snapchat,
    'snap': snapchat,
    'youtube': youtube,
    'shorts': youtube,
    'twitter': twitter,
    'threads': threads,
    'pinterest': pinterest,
    'reddit': reddit,
    'likee': likee,
    'kwai': kwai,
    'vimeo': vimeo,
    'dailymotion': dailymotion,
    'whatsapp': whatsapp,
    'telegram': telegram,
  };

  /// Prefixes that carry the app name in a downloaded filename.
  static const _titlePrefixes = <String>{
    'tiktok',
    'instagram',
    'insta',
    'facebook',
    'fb',
    'reel',
    'reels',
    'snapchat',
    'snap',
    'youtube',
    'shorts',
    'twitter',
    'threads',
    'pinterest',
    'reddit',
    'likee',
    'kwai',
    'vimeo',
    'dailymotion',
    'whatsapp',
    'telegram',
  };
}
