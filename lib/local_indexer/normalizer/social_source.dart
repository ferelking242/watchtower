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

  /// Personal captures (phone camera, screen recordings, action cams). They
  /// are neither films nor episodes, so they share the "Réseau" shelf with the
  /// social clips instead of being sent to TMDB as a fake movie.
  static const camera = SocialSource._('camera', 'Caméra');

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
    camera,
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
    final base = parts.isEmpty ? path : parts.last;
    final stem = base
        .replaceFirst(RegExp(r'\.[a-zA-Z0-9]{2,5}$'), '')
        .toLowerCase();
    // Screen recordings put the app after the date:
    // "Screen_Recording_20261129_063536_TikTok.mp4". The filename wins over the
    // containing "ScreenRecorder" folder, which would otherwise file every
    // recording under the camera source. Without this the clip is parsed as a
    // series episode (the timestamp becomes a huge episode number).
    if (_screenRecording.hasMatch(stem)) {
      for (final entry in _screenRecordingApps.entries) {
        if (RegExp(
          '(?:^|[_\\-. ])${RegExp.escape(entry.key)}(?:\$|[_\\-. ])',
        ).hasMatch(stem)) {
          return entry.value;
        }
      }
    }
    for (var i = parts.length - 2; i >= 0; i--) {
      final folder = _fold(parts[i]);
      final source = _folders[folder] ?? _folderPrefix(folder);
      if (source == null) continue;
      // "Facebook/Reels" and "Instagram/Reels" belong to the parent app, not
      // to a generic Reels bucket.
      if (source == reels) {
        final parent = _nearestSource(parts, i - 1);
        if (parent == facebook || parent == instagram) return parent;
      }
      return source;
    }

    // Only `tiktok_…` / `reel-…` style names: a movie such as
    // "Snap.2017.mkv" must not become a Snapchat clip just because its title
    // starts with an app name.
    for (final entry in _filenamePrefixes.entries) {
      if (RegExp('^${entry.key}[-_]').hasMatch(stem)) {
        return entry.value;
      }
    }
    // Android camera / Pixel / GoPro / DJI names carry a date-time and no
    // release metadata. They are personal clips even outside DCIM/Camera.
    if (_cameraName.hasMatch(stem)) return camera;
    // A screen recording without a recognisable app is still a personal
    // capture, not a film. Treating it as a movie sent it to TMDB.
    if (_screenRecording.hasMatch(stem)) return camera;
    return null;
  }

  /// The clip title shown in the detail sheet. This is the real filename, not
  /// the app name: only the work card is labelled with the source.
  static String clipTitle(SocialSource source, String path) {
    final base = path.split(RegExp(r'[/\\]')).last;
    final rawStem = base.replaceFirst(RegExp(r'\.[a-zA-Z0-9]{2,5}$'), '');
    // A screen recording stored in DCIM/ScreenRecorder is filed under the camera
    // source, but its card must say "Screen Recording", not "Caméra".
    if (_screenRecording.hasMatch(rawStem.toLowerCase())) {
      final date = _screenDate.firstMatch(rawStem);
      if (date != null) {
        final label = source == camera ? 'Screen Recording' : source.label;
        return '$label ${date.group(1)}-${date.group(2)}-'
            '${date.group(3)} ${date.group(4)}:${date.group(5)}';
      }
    }
    if (source == camera) {
      final date = _cameraDate.firstMatch(rawStem);
      if (date != null) {
        return 'Caméra ${date.group(1)}-${date.group(2)}-${date.group(3)} '
            '${date.group(4)}:${date.group(5)}';
      }
    }
    var stem = rawStem
        .replaceAll(RegExp(r'\s*\(\d+\)$'), '')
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

  /// Folders such as "TikTokYou" or "Instagram Reels" still name the app.
  static SocialSource? _folderPrefix(String folder) {
    for (final entry in _folderPrefixes.entries) {
      if (folder.startsWith(entry.key)) return entry.value;
    }
    return null;
  }

  static SocialSource? _nearestSource(List<String> parts, int from) {
    for (var i = from; i >= 0; i--) {
      final source =
          _folders[_fold(parts[i])] ?? _folderPrefix(_fold(parts[i]));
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

  static final _screenRecording = RegExp(
    r'screen[ _-]?record(?:ing)?',
    caseSensitive: false,
  );

  static final _screenDate = RegExp(
    r'(20\d{2})(\d{2})(\d{2})[ _-]?(\d{2})(\d{2})\d{2}',
  );

  static final _cameraDate = RegExp(
    r'(20\d{2})[_\-]?(\d{2})[_\-]?(\d{2})[ _\-T]?(\d{2})[_\-]?(\d{2})',
  );

  /// `VID_20261202_063536`, `PXL_20261202_063536123`, `GOPR0123`,
  /// `DJI_0001`, `IMG_1234`, or a bare timestamp. A date (or the underscore
  /// form of the old camera prefixes) is required so a film called
  /// "Video 2" is not swallowed.
  static final _cameraName = RegExp(
    r'^(?:(?:vid|img|pxl|mvimg|gopr|gopro|dji|camera|video)[_\-]?'
    r'(?:20\d{6}[_\-]?\d{6}|gopr\d+|dji[_\-]?\d+)|'
    r'(?:vid|img|pxl|mvimg)[_\-]\d{3,}|'
    r'20\d{6}[_\-]?\d{6})',
    caseSensitive: false,
  );

  /// Full app names only: `fb`, `yt` or `snap` would match random screen titles.
  static const _screenRecordingApps = <String, SocialSource>{
    'tiktok': tiktok,
    'instagram': instagram,
    'facebook': facebook,
    'snapchat': snapchat,
    'youtube': youtube,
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
    'reels': reels,
  };

  /// Long, distinctive prefixes used when a folder adds a suffix ("TikTokYou").
  static const _folderPrefixes = <String, SocialSource>{
    'tiktok': tiktok,
    'instagram': instagram,
    'facebook': facebook,
    'snapchat': snapchat,
    'youtube': youtube,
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
    'camera': camera,
    'dcim': camera,
    '100andro': camera,
    'opencamera': camera,
    'mcpro': camera,
    'screenrecord': camera,
    'screenrecordings': camera,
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
    'vid': camera,
    'img': camera,
    'pxl': camera,
    'mvimg': camera,
    'gopr': camera,
    'gopro': camera,
    'dji': camera,
    'camera': camera,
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
    'vid',
    'img',
    'pxl',
    'mvimg',
    'gopr',
    'gopro',
    'dji',
    'camera',
  };
}
