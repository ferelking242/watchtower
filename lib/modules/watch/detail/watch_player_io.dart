// Native (Android / iOS / desktop) inline video player — MovieBox-style UI
//
// Conditionally imported by watch_detail_view.dart via:
//   import 'watch_player_stub.dart' if (dart.library.ffi) 'watch_player_io.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io'
    if (dart.library.js_interop) 'package:watchtower/utils/io_stub.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:watchtower/services/watch_resume_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:isar_community/isar.dart';
import 'package:path_provider/path_provider.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:volume_controller/volume_controller.dart';
import 'package:munchtoast/munchtoast.dart';
import 'package:share_plus/share_plus.dart';
import 'package:watchtower/main.dart';
import 'package:watchtower/router/router.dart';
import 'package:watchtower/models/chapter.dart';
import 'package:watchtower/models/download.dart';
import 'package:watchtower/models/history.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/models/video.dart' as wt;
import 'package:watchtower/modules/manga/download/providers/download_provider.dart';
import 'package:watchtower/modules/more/providers/incognito_mode_state_provider.dart';
import 'package:watchtower/modules/more/settings/player/providers/player_prefs_provider.dart';
import 'package:watchtower/services/download_manager/partial/partial_playback_plan.dart';
import 'package:watchtower/services/download_manager/partial/partial_playback_resolver.dart';
import 'package:watchtower/services/get_video_list.dart';
import 'package:watchtower/services/anti_bot/browser_fetch.dart';
import 'package:watchtower/services/anti_bot/cloudflare_challenge_bus.dart';
import 'package:watchtower/services/anti_bot/anti_bot_detection.dart'
    show isCloudflareError, isRawMediaUrl;
import 'package:watchtower/services/http/persisted_request_metadata.dart'
    show safeUrlOriginForLog;
import 'package:watchtower/services/hls_adaptive_quality.dart';
import 'package:watchtower/services/hls_variant_resolver.dart';
import 'package:watchtower/services/player_codec_error.dart';
import 'package:watchtower/services/downloaded_video_preference.dart'
    as downloaded_video_preference;
import 'package:watchtower/utils/chapter_link.dart';
import 'package:watchtower/modules/watch/detail/language_display.dart';
import 'package:watchtower/modules/watch/detail/player_skip_hud.dart';
import 'package:watchtower/modules/watch/detail/player_tap_resolver.dart';
import 'package:watchtower/modules/watch/detail/player_tap_zones.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:watchtower/l10n/generated/app_localizations.dart';
import 'package:watchtower/utils/log/logger.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart'; // player controls use the Broken/Iconsax pack
import 'package:cached_network_image/cached_network_image.dart';

/// Filters media_kit subtitle tracks through a whitelist / blacklist of
/// language codes. Both lists are comma-separated. An empty whitelist and
/// blacklist leaves the tracks untouched; otherwise a track must match an
/// allowed language and must not match an excluded one. Matching is a
/// case-insensitive substring test against the track's language and title.
List<SubtitleTrack> filterSubtitleTracks(
  List<SubtitleTrack> tracks, {
  required String whitelist,
  required String blacklist,
}) {
  List<String> parse(String raw) => raw
      .split(',')
      .map((s) => s.trim().toLowerCase())
      .where((s) => s.isNotEmpty)
      .toList();
  final allow = parse(whitelist);
  final deny = parse(blacklist);
  if (allow.isEmpty && deny.isEmpty) return tracks;
  return tracks.where((t) {
    final lang = '${t.language ?? ''} ${t.title ?? ''}'.toLowerCase();
    if (allow.isNotEmpty && !allow.any(lang.contains)) return false;
    if (deny.any(lang.contains)) return false;
    return true;
  }).toList();
}

/// [filterSubtitleTracks] bound to the language lists the user configured in
/// Paramètres → Lecteur → Sous-titres.
List<SubtitleTrack> filterSubtitleTracksByPrefs(
  WidgetRef ref,
  List<SubtitleTrack> tracks,
) => filterSubtitleTracks(
  tracks,
  whitelist: ref.read(playerSubtitleWhitelistProvider),
  blacklist: ref.read(playerSubtitleBlacklistProvider),
);

// ─── Speed levels ─────────────────────────────────────────────────────────────
const _kAllSpeeds = <double>[
  0.25,
  0.5,
  0.75,
  1.0,
  1.25,
  1.5,
  1.75,
  2.0,
  3.0,
  4.0,
  6.0,
  8.0,
  12.0,
  16.0,
];

// ─── Aspect-ratio / fit cycle ─────────────────────────────────────────────────
// "Plein écran" (Fullscreen) = BoxFit.cover: the video is scaled up just
// enough to cover the whole surface with zero black bars/margins on any
// side (cropping overflow instead of letterboxing it).

/// Wall-clock budget for trying sources, across all attempts.
///
/// The per-attempt watchdog is 10 s, and expanding an HLS master into its
/// renditions can turn one entry into six. A source that answers nothing would
/// otherwise stack those watchdogs well past the point a user gives up, so the
/// loop stops here and reports the failure.
const _kMaxLoadAttemptBudgetMs = 25000;

const _kFitCycle = <BoxFit>[
  BoxFit.contain,
  BoxFit.cover,
  BoxFit.fill,
  BoxFit.fitWidth,
  BoxFit.fitHeight,
];
String _fitLabel(BoxFit fit, AppLocalizations l10n) {
  switch (fit) {
    case BoxFit.contain:
      return l10n.player_fit_contain;
    case BoxFit.cover:
      return l10n.player_fit_cover;
    case BoxFit.fill:
      return l10n.player_fit_fill;
    case BoxFit.fitWidth:
      return '16:9 →';
    case BoxFit.fitHeight:
      return l10n.player_fit_height;
    default:
      return l10n.player_fit_contain;
  }
}

bool _isLocalVideoPath(String value) {
  if (value.isEmpty) return false;
  try {
    if (File(value).existsSync()) return true;
  } catch (error) {
    AppLogger.log(
      'Ignored error (watch_player_io.dart)',
      logLevel: LogLevel.debug,
      tag: LogTag.watch,
      error: error,
    );
  }
  final uri = Uri.tryParse(value);
  if (uri?.scheme == 'file') {
    try {
      return File.fromUri(uri!).existsSync();
    } catch (_) {
      return false;
    }
  }
  return false;
}

String _displayVideoQuality(String quality) {
  return downloaded_video_preference.displayVideoQuality(quality);
}

/// Quality label plus the language tag when the rendition carries one, so two
/// downloaded files of the same resolution in different languages are not two
/// identical-looking `720p` rows in the picker.
String _displayVideoRendition(String quality) {
  final label = _displayVideoQuality(quality);
  final lang = downloaded_video_preference.videoLanguageOf(quality);
  if (lang == null) return label;
  return '$label · $lang';
}

String _videoQualityKey(String quality) =>
    downloaded_video_preference.videoQualityKey(quality);

// ─── Native-style toast (used app-wide inside the player, replaces the old
// custom purple toasts / SnackBars) ─────────────────────────────────────────
void _playerToast(String message) {
  final context = navigatorKey.currentState?.context;
  if (context == null) return;
  try {
    MunchToast.show(
      context,
      message: message,
      type: MunchToastType.info,
      position: MunchToastPosition.bottom,
      duration: const Duration(seconds: 2),
      textStyle: const TextStyle(fontSize: 14, color: Colors.white),
      margin: const EdgeInsets.only(bottom: 8, right: 12, left: 12),
      borderRadius: 12,
      elevation: 4,
    );
  } catch (_) {
    // Ne jamais crasher si l'Overlay n'est pas disponible (ex: navigation).
  }
}

/// Slider track with a restrained LED-like glow on the played segment.
class _LedSliderTrackShape extends RoundedRectSliderTrackShape {
  const _LedSliderTrackShape();

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool? isEnabled,
    bool? isDiscrete,
    required TextDirection textDirection,
    double additionalActiveTrackHeight = 0.0,
  }) {
    final rect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled ?? true,
      isDiscrete: isDiscrete ?? false,
    );
    final ledColor = sliderTheme.activeTrackColor ?? Colors.white;
    final glowPaint = Paint()
      ..color = ledColor.withValues(alpha: .55)
      ..strokeWidth = (sliderTheme.trackHeight ?? 2.2) + 3
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    context.canvas.drawLine(
      Offset(rect.left, rect.center.dy),
      Offset(
        thumbCenter.dx.clamp(rect.left, rect.right).toDouble(),
        rect.center.dy,
      ),
      glowPaint,
    );
    super.paint(
      context,
      offset,
      parentBox: parentBox,
      sliderTheme: sliderTheme,
      enableAnimation: enableAnimation,
      thumbCenter: thumbCenter,
      secondaryOffset: secondaryOffset,
      isEnabled: isEnabled ?? true,
      isDiscrete: isDiscrete ?? false,
      textDirection: textDirection,
      additionalActiveTrackHeight: additionalActiveTrackHeight,
    );
  }
}

// ─── Public API ────────────────────────────────────────────────────────────────

/// Slider track that also paints the parts of the episode which are not on disk
/// yet, so a partially-downloaded episode shows at a glance what can be played
/// and what cannot.
///
/// The gaps are painted *over* the played/inactive track on purpose: the played
/// span legitimately crosses a gap (the position jumps over it), and the missing
/// part must stay visible as a hole rather than being covered by the progress
/// fill. The playhead itself is never inside a gap, so the two never conflict.
class _PartialSliderTrackShape extends _LedSliderTrackShape {
  const _PartialSliderTrackShape({
    required this.gapRanges,
    required this.totalMs,
  });

  final List<PlayableRange> gapRanges;
  final int totalMs;

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool? isEnabled,
    bool? isDiscrete,
    required TextDirection textDirection,
    double additionalActiveTrackHeight = 0.0,
  }) {
    super.paint(
      context,
      offset,
      parentBox: parentBox,
      sliderTheme: sliderTheme,
      enableAnimation: enableAnimation,
      thumbCenter: thumbCenter,
      secondaryOffset: secondaryOffset,
      isEnabled: isEnabled ?? true,
      isDiscrete: isDiscrete ?? false,
      textDirection: textDirection,
      additionalActiveTrackHeight: additionalActiveTrackHeight,
    );
    if (totalMs <= 0 || gapRanges.isEmpty) return;
    final rect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled ?? true,
      isDiscrete: isDiscrete ?? false,
    );
    final radius = Radius.circular((rect.height / 2) + 1);
    final gapPaint = Paint()..color = const Color(0xCC1A1A1A);
    final outlinePaint = Paint()
      ..color = Colors.white24
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    for (final gap in gapRanges) {
      final left =
          rect.left + (gap.startMs / totalMs).clamp(0.0, 1.0) * rect.width;
      final right =
          rect.left + (gap.endMs / totalMs).clamp(0.0, 1.0) * rect.width;
      if (right - left < 0.5) continue;
      final gapRect = Rect.fromLTRB(left, rect.top - 1, right, rect.bottom + 1);
      final rrect = RRect.fromRectAndRadius(gapRect, radius);
      context.canvas.drawRRect(rrect, gapPaint);
      context.canvas.drawRRect(rrect, outlinePaint);
    }
  }
}

// ─── Public API ────────────────────────────────────────────────────────────────

class WatchInlinePlayer {
  late final Player _player;
  late final VideoController _controller;
  final ValueNotifier<bool> _seekingNotifier = ValueNotifier(false);

  /// Shared fit notifier — drives the Video widget in both the auto-rotate
  /// landscape view and the pushed fullscreen page. Defaults to BoxFit.fill
  /// (no black bars). The controls overlay toggles this via _toggleFit().
  final ValueNotifier<BoxFit> fitNotifier = ValueNotifier<BoxFit>(BoxFit.fill);

  String title = '';
  bool hasVideoUrl = false;
  bool loadFailed = false;

  /// Message from the extension when the source lookup blew up ("Seule la
  /// bande-annonce est disponible…"). The overlay shows it instead of the
  /// generic "échec du chargement", which told the user nothing.
  String? lastLoadError;
  int? loadedChapterId;
  List<wt.Video> loadedVideos = [];
  String? selectedQuality;
  Chapter? _activeChapter;
  StreamSubscription<Duration>? _actualDurationSub;

  /// When set, the next successful [load] seeks to this position. Used to
  /// resume a partially-watched episode opened from History.
  Duration? startPosition;

  /// Non-null while the loaded episode is a partially-downloaded HLS episode
  /// played from the fragments that are present. mpv then runs on a compressed
  /// timeline (the missing fragments are simply absent), and this plan maps
  /// that position back onto the episode's real timeline so the UI can show the
  /// true clock, paint the missing spans, and redirect a seek that lands in a
  /// gap to the next available fragment.
  PartialPlaybackPlan? partialPlan;

  /// True when the episode is being played partially.
  bool get isPartialPlayback => partialPlan != null;

  /// Set while a partial episode is being loaded, so the success handler can
  /// attach [partialPlan] once the local playlist is the stream that opened.
  PartialPlaybackMedia? _pendingPartialMedia;

  /// Real (displayed) duration. For a partial episode this is the full episode
  /// length, not the length of what happens to be on disk.
  Duration get displayDuration {
    final plan = partialPlan;
    if (plan == null) return _player.state.duration;
    return Duration(milliseconds: plan.totalDurationMs);
  }

  /// Position on the real timeline for the player's current position.
  Duration get displayPosition {
    final plan = partialPlan;
    if (plan == null) return _player.state.position;
    return Duration(
      milliseconds: plan.compressedToRealMs(
        _player.state.position.inMilliseconds,
      ),
    );
  }

  /// Seeks to a position on the real timeline. A position inside a gap is
  /// redirected to the start of the next available fragment — this is what
  /// keeps a tap at "10:34" from landing on missing data.
  Future<void> seekReal(Duration realPosition) async {
    final plan = partialPlan;
    if (plan == null) {
      await _player.seek(realPosition);
      return;
    }
    final target = plan.resolveSeek(realPosition.inMilliseconds);
    await _player.seek(Duration(milliseconds: target.compressedMs));
  }

  bool _isDisposed = false; // guard against post-dispose async calls

  /// libmpv's built-in defaults are tuned for local files, not for network
  /// streams, and they are applied before playback can start. Two of them
  /// cost several seconds of pure dead time on an HLS source:
  ///
  /// * `avformat_find_stream_info()` scans up to 5 s of the stream
  ///   (libavformat's default `analyzeduration`) before the demuxer reports
  ///   a duration, which is what we wait on to show the first frame. A
  ///   browser plays the same URL almost instantly because hls.js starts on
  ///   the first segment instead of probing. We cap this at 1 s rather than
  ///   skipping the probe: see `_tuneStartupForNetworkStreams()`.
  /// * `cache-on-disk=yes` (a media_kit default) writes the stream to a
  ///   temp file before decoding, adding I/O latency for no benefit here.
  ///
  /// These properties are set once, before the first `open()`, and persist
  /// for the lifetime of the native player.
  bool _startupTuned = false;

  /// Which stream event unblocked the loading overlay for the attempt
  /// currently in flight (position / duration / width). Diagnostic only.
  String? _readySignal;

  /// Stops at the moment `_player.open()` returned for the current attempt,
  /// so "first frame after open()" can be measured separately from the
  /// network fetch that happens before it. Diagnostic only.
  Stopwatch? _openDoneSw;

  /// Notifier for portrait overlay controls visibility (back/aide buttons sync).
  final ValueNotifier<bool> controlsVisible = ValueNotifier(true);

  /// Set to true once the currently-loaded stream is detected as a
  /// vertical/short-form ("reel") video — i.e. taller than it is wide.
  /// Detected automatically from the real decoded video dimensions once
  /// playback starts (no extension changes required). Sources such as
  /// MovieBox "TV courte" never flag this in their URLs/JSON, so aspect
  /// ratio is the only reliable signal available at runtime.
  final ValueNotifier<bool> isPortraitFormat = ValueNotifier(false);
  StreamSubscription<int?>? _widthSub;
  StreamSubscription<int?>? _heightSub;

  /// True while `demuxer-lavf-probe-info=nostreams` is in effect, i.e. the
  /// pre-playback probe is skipped. Set by [_tuneStartupForNetworkStreams],
  /// cleared by [_restoreFullProbe] once a codec failure proves this source
  /// actually needs the probe.
  bool _probeSkipped = false;

  /// Last message seen on `stream.error` for the attempt in flight, so the
  /// load loop can tell a codec failure (recoverable by restoring the probe)
  /// from a network/DRM failure (not).
  String? _lastError;

  /// Callbacks for episode navigation (set by the parent page in build()).
  VoidCallback? onPrevEpisode;
  VoidCallback? onNextEpisode;

  /// Called when the user *long-presses* the next-episode button: jump to the
  /// next library entry (the following downloaded title) instead of the next
  /// episode of the current one. Null when there is no next entry.
  VoidCallback? onNextEntry;

  /// Episode list + tap callback (set by the parent page in build()).
  List<Chapter> chapters = [];
  void Function(Chapter)? onEpisodeTap;

  /// Fired when a [load] finishes without a playable stream (all qualities
  /// failed, no URL, or an exception). The parent uses it to surface an in-player
  /// toast and the retry overlay instead of leaving the bare cover on screen.
  VoidCallback? onLoadFailed;

  /// Fired once playback has been resumed to a saved position, with the target
  /// position. The parent surfaces the "Reprise à …" toast on it.
  void Function(Duration position)? onResumed;

  /// Periodically persists the current position so a plain Library tap can
  /// resume it later. Lives here (not in an overlay) because the portrait
  /// banner has no `_FullscreenControlsOverlay`, which used to be the only
  /// place progress was written — so watching in portrait never saved anything.
  Timer? _progressSaveTimer;

  /// Cover de l'entrée (série/film) — fallback quand un épisode n'a pas sa
  /// propre miniature dans le panneau d'épisodes.
  String? coverUrl;

  /// Extension currently serving the stream (the "provider") and the callback
  /// that opens its picker. Rendered as a chip in the fullscreen top bar so a
  /// dead or wrong catalogue can be swapped without leaving the video.
  String? providerLabel;
  VoidCallback? onProviderTap;

  WatchInlinePlayer() {
    _player = Player();
    _controller = VideoController(_player);
  }

  void dispose() {
    _isDisposed = true;
    _progressSaveTimer?.cancel();
    unawaited(_saveProgressNow());
    _actualDurationSub?.cancel();
    _widthSub?.cancel();
    _heightSub?.cancel();
    _player.dispose();
    _seekingNotifier.dispose();
    fitNotifier.dispose();
    controlsVisible.dispose();
    isPortraitFormat.dispose();
  }

  /// Persists the current (title, chapter) position. Called on a 5 s timer and
  /// on dispose so leaving the page always records where the user stopped.
  Future<void> _saveProgressNow() async {
    final chapterId = loadedChapterId;
    if (chapterId == null || title.isEmpty) return;
    try {
      final state = _player.state;
      final ms = state.position.inMilliseconds;
      if (ms <= 0) return;
      final dur = state.duration;
      final completed = dur > Duration.zero && ms >= dur.inMilliseconds - 5000;
      await writeWatchResume(title, chapterId, ms, completed: completed);
      _recordHistory(chapterId);
    } catch (error) {
      AppLogger.log(
        'Ignored error (watch_player_io.dart)',
        logLevel: LogLevel.debug,
        tag: LogTag.watch,
        error: error,
      );
    }
  }

  /// Upserts the Isar `History` row for the watched title.
  ///
  /// Videos previously never touched `History`, so a watched episode could not
  /// appear on the History page and had nothing to resume from there. One row
  /// per title (keyed by `mangaId`) is kept, pointing at the latest episode.
  void _recordHistory(int chapterId) {
    if (_ref?.read(incognitoModeStateProvider) ?? false) return;
    final chapter = isar.chapters.getSync(chapterId);
    final mangaId = chapter?.mangaId ?? _activeChapter?.mangaId;
    if (chapter == null || mangaId == null) return;
    final manga = isar.mangas.getSync(mangaId);
    final now = DateTime.now().millisecondsSinceEpoch;
    final existing = isar.historys
        .where()
        .mangaIdEqualTo(mangaId)
        .findFirstSync();
    final record =
        (existing ??
              History(
                mangaId: mangaId,
                chapterId: chapterId,
                itemType: manga?.itemType ?? ItemType.anime,
                date: now.toString(),
              ))
          ..mangaId = mangaId
          ..chapterId = chapterId
          ..itemType = manga?.itemType ?? ItemType.anime
          ..date = now.toString()
          ..updatedAt = now
          ..chapter.value = chapter;
    isar.writeTxnSync(() {
      isar.historys.putSync(record);
      record.chapter.saveSync();
    });
  }

  void _startProgressSaveTimer() {
    _progressSaveTimer?.cancel();
    _progressSaveTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => unawaited(_saveProgressNow()),
    );
  }

  /// Callback fired when quality changes (so the page UI can rebuild).
  VoidCallback? onQualityChanged;

  /// Switch to a different quality, preserving current playback position.
  Future<void> switchQuality(wt.Video targetVideo) async {
    final savedPos = _player.state.position;
    final previousDuration = _player.state.duration;
    selectedQuality = targetVideo.quality;
    final ua =
        targetVideo.headers?['User-Agent'] ??
        targetVideo.headers?['user-agent'] ??
        '';
    final referer =
        targetVideo.headers?['Referer'] ??
        targetVideo.headers?['referer'] ??
        '';
    try {
      final plat = _player.platform as dynamic;
      if (ua.isNotEmpty) await plat.setProperty('user-agent', ua);
      if (referer.isNotEmpty) await plat.setProperty('referrer', referer);
    } catch (error) {
      AppLogger.log(
        'Ignored error (watch_player_io.dart)',
        logLevel: LogLevel.debug,
        tag: LogTag.watch,
        error: error,
      );
    }
    if (_isDisposed) return;
    final isLocal = _isLocalVideoPath(targetVideo.url);
    if (!isLocal) await _tuneStartupForNetworkStreams();
    // Switching back to the adaptive entry must re-decide the rendition for
    // the current connection: the previous attempt may have left `hls-bitrate`
    // or a variant URL in place, and mpv reads the rendition at open() time.
    final abrUrl = isLocal ? null : await _applyAdaptiveQuality(targetVideo);
    // Bounded like the load() path: a stalled socket must not freeze the
    // settings sheet forever with no visible error.
    await _player
        .open(
          Media(
            abrUrl ?? targetVideo.url,
            httpHeaders: isLocal ? null : targetVideo.headers,
          ),
          play: true,
        )
        .timeout(
          const Duration(seconds: 8),
          onTimeout: () {
            AppLogger.log(
              '[PLAYER] switchQuality open() did not return in 8s'
              '  quality="${targetVideo.quality}"  ← CDN socket stalled',
              logLevel: LogLevel.warning,
              tag: LogTag.watch,
            );
          },
        );
    final activeChapter = _activeChapter;
    if (activeChapter != null) {
      _watchActualDuration(activeChapter, ignore: previousDuration);
    }
    // Restore position after the new stream is ready
    if (savedPos > Duration.zero) {
      try {
        await _player.stream.duration
            .firstWhere((d) => d > Duration.zero)
            .timeout(
              const Duration(seconds: 12),
              onTimeout: () => Duration.zero,
            );
        await _player.seek(savedPos);
      } catch (error) {
        AppLogger.log(
          'Ignored error (watch_player_io.dart)',
          logLevel: LogLevel.debug,
          tag: LogTag.watch,
          error: error,
        );
      }
    }
    onQualityChanged?.call();
  }

  void reset() {
    hasVideoUrl = false;
    loadFailed = false;
  }

  List<wt.Video> _localQualityVideos(Chapter chapter) {
    if (chapter.mangaId == null) return const [];
    final videos = <String, wt.Video>{};
    for (final download in isar.downloads.where().findAllSync()) {
      final path = download.filePath;
      final quality = download.quality;
      if (download.isDownload != true ||
          path == null ||
          path.isEmpty ||
          quality == null ||
          quality.isEmpty) {
        continue;
      }
      if (!_downloadMatchesChapter(download, chapter)) continue;
      if (!_isLocalVideoPath(path)) continue;
      final key = _videoQualityKey(quality);
      videos[key] = wt.Video(path, quality, path);
    }
    return videos.values.toList();
  }

  /// True when [download] belongs to the same episode as [chapter].
  bool _downloadMatchesChapter(Download download, Chapter chapter) {
    Chapter? savedChapter = download.chapter.value;
    if (savedChapter == null && !download.chapter.isLoaded) {
      try {
        download.chapter.loadSync();
        savedChapter = download.chapter.value;
      } catch (error) {
        AppLogger.log(
          'Ignored error (watch_player_io.dart)',
          logLevel: LogLevel.debug,
          tag: LogTag.watch,
          error: error,
        );
      }
    }
    savedChapter ??= download.id == null
        ? null
        : isar.chapters.getSync(download.id!);
    if (savedChapter == null) return false;
    return savedChapter.mangaId == chapter.mangaId &&
        savedChapter.name == chapter.name &&
        savedChapter.url == chapter.url &&
        savedChapter.scanlator == chapter.scanlator;
  }

  /// Finds the download row for [chapter] that can be played partially.
  Download? _partialDownloadFor(Chapter chapter) {
    if (chapter.mangaId == null) return null;
    for (final download in isar.downloads.where().findAllSync()) {
      if (download.isDownload == true) continue;
      if (!_downloadMatchesChapter(download, chapter)) continue;
      return download;
    }
    return null;
  }

  /// Resolves the partially-downloaded fragments of [chapter] into a local
  /// playlist that mpv can play directly. Returns null when the episode is not
  /// an HLS download in progress, or has nothing playable yet.
  Future<PartialPlaybackMedia?> _resolvePartialMedia(Chapter chapter) async {
    final download = _partialDownloadFor(chapter);
    if (download == null) return null;
    try {
      return await PartialPlaybackResolver().resolve(
        download,
        chapter: chapter,
      );
    } catch (error, stack) {
      AppLogger.log(
        '[PLAYER] partial playback resolution failed for chapterId=${chapter.id}',
        logLevel: LogLevel.warning,
        tag: LogTag.watch,
        error: error,
        stackTrace: stack,
      );
      return null;
    }
  }

  /// Quality label for the partial playlist entry. It must not collide with a
  /// real rendition's key, otherwise the partial stream would replace (or be
  /// replaced by) a full download in the quality list.
  String _partialQualityLabel(Chapter chapter) {
    final quality = _partialDownloadFor(chapter)?.quality?.trim();
    if (quality != null && quality.isNotEmpty) {
      return 'Partiel • ${_displayVideoQuality(quality)}';
    }
    return 'Partiel';
  }

  List<wt.Video> _mergeLocalQualityVideos(
    List<wt.Video> online,
    List<wt.Video> local,
  ) => downloaded_video_preference.mergeDownloadedVideosFirst(
    online: online,
    downloaded: local,
  );

  void _watchActualDuration(Chapter chapter, {Duration? ignore}) {
    _actualDurationSub?.cancel();
    _actualDurationSub = _player.stream.duration.listen((duration) {
      if (duration <= Duration.zero || duration == ignore) return;
      // For a partial episode mpv only sees the fragments that are present, so
      // its duration is the compressed one. Persisting it would overwrite the
      // real episode length with a shorter value.
      if (partialPlan != null) return;
      _persistActualDuration(chapter, duration);
    });
  }

  void _persistActualDuration(Chapter chapter, Duration duration) {
    if (duration <= Duration.zero || chapter.id == null) return;
    final minutes = duration.inMinutes;
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    final label = duration.inHours > 0
        ? '${duration.inHours}:'
              '${minutes.remainder(60).toString().padLeft(2, '0')}:$seconds'
        : '$minutes:$seconds';
    chapter.duration = label;
    try {
      final stored = isar.chapters.getSync(chapter.id!);
      if (stored == null) return;
      ensureChapterLinksLoaded(stored);
      if (stored.duration == label) return;
      stored.duration = label;
      isar.writeTxnSync(() {
        isar.chapters.putSync(stored);
      });
    } catch (_) {
      // Playback should never fail because a legacy Isar relation is unreadable.
    }
  }

  /// Chooses the HLS rendition for [url] from the measured connection speed
  /// and returns the URL the caller should open.
  ///
  /// FFmpeg's HLS demuxer reads `hls-bitrate` once, at `open()`, and never
  /// switches afterwards — there is no client-side ABR (a browser's hls.js
  /// does its own). Its default, `max`, is therefore a static "always take the
  /// best rendition" policy, which on a connection slower than the top
  /// rendition's bitrate means stalling on the first segments. This measures
  /// the real throughput and asks mpv for the best rendition that fits, which
  /// is what the browser does before its first frame.
  ///
  /// Returns the *variant playlist* to open instead of the master, or `null`
  /// to open [video] as-is. Opening the resolved variant is measurably faster
  /// than opening the master with a numeric `hls-bitrate`: measured on a real
  /// xnxx master, 919 ms median to the first frame for the 480p variant vs
  /// 1512 ms for the master, and 5793 ms when the master is left on
  /// `hls-bitrate=max` (the 1080p rendition gets buffered first). Since we
  /// already parsed the master to pick a rendition, we may as well hand mpv
  /// the playlist directly and skip its own selection entirely.
  ///
  /// Runs only for HLS and only on the first attempt of a load: retries happen
  /// because a rendition failed, and re-probing would only delay the fallback.
  /// Every failure path returns `null`, so this can never make playback worse
  /// than before.
  Future<String?> _applyAdaptiveQuality(wt.Video video) async {
    if (!_isHlsUrl(video.url)) return null;
    // A host that already refused this app's HTTP stack will refuse the probe
    // too. Probing it only burns the 5 s timeout before `open()` — the delay
    // users see between tapping a MissAV episode and the first frame. mpv opens
    // the master itself and switches renditions internally, so skipping the
    // plan costs nothing. Surrit is deliberately *not* marked as challenged
    // (a referer refusal is not a challenge the browser can clear), so it is
    // matched on the host directly.
    if (BrowserFetchService.nativeProbeIsPointless(video.url) ||
        BrowserFetchService.isMissAvMediaUrl(video.url)) {
      AppLogger.log(
        '[PLAYER] ABR probe skipped: ${safeUrlOriginForLog(video.url)} already '
        'refused the native client  ← opening the master directly',
        logLevel: LogLevel.debug,
        tag: LogTag.watch,
      );
      return null;
    }
    try {
      // A master that keeps its audio in `#EXT-X-MEDIA` renditions must be
      // opened as-is: ffmpeg's HLS demuxer only learns about the audio
      // playlist from the master, so handing it a bare variant plays silent.
      // The body is already cached by getVideoList's variant expansion.
      final masterBody = HlsPlaylistCache.get(video.url);
      if (masterBody != null &&
          HlsVariantResolver.hasSeparateAudio(masterBody)) {
        AppLogger.log(
          '[PLAYER] master declares separate audio renditions — keeping it '
          'instead of opening a video-only variant',
          logLevel: LogLevel.info,
          tag: LogTag.watch,
        );
        return null;
      }
      final probe = HlsAdaptiveProbe(
        fetchText: _fetchTextBounded,
        fetchRange: _fetchRangeBounded,
      );
      final sw = Stopwatch()..start();
      final plan = await probe.planFor(video.url, headers: video.headers);
      sw.stop();
      if (plan == null) {
        AppLogger.log(
          '[PLAYER] ABR probe inconclusive in ${sw.elapsedMilliseconds}ms '
          '— leaving hls-bitrate untouched on "${video.quality}"',
          logLevel: LogLevel.info,
          tag: LogTag.watch,
        );
        return null;
      }
      AppLogger.log(
        '[PLAYER] ABR ${plan.reason} (probe ${sw.elapsedMilliseconds}ms)',
        logLevel: LogLevel.info,
        tag: LogTag.watch,
      );
      final variant = plan.variant;
      if (variant != null && variant.url != video.url) {
        AppLogger.log(
          '[PLAYER] ABR opening the ${variant.label} playlist directly '
          'instead of the master  ← avoids hls-bitrate=max buffering the '
          'heaviest rendition first',
          logLevel: LogLevel.info,
          tag: LogTag.watch,
        );
        return variant.url;
      }
      if (plan.bitrate == null) return null;
      final plat = _player.platform as dynamic;
      await plat.setProperty('hls-bitrate', plan.bitrate.toString());
      return null;
    } catch (error) {
      AppLogger.log(
        '[PLAYER] ABR probe skipped: $error',
        logLevel: LogLevel.warning,
        tag: LogTag.watch,
      );
      return null;
    }
  }

  static bool _isHlsUrl(String url) {
    final lower = url.toLowerCase();
    return lower.contains('.m3u8') || lower.contains('/hls');
  }

  /// Text GET with the source's own headers, bounded by a short timeout.
  /// Used only by the ABR probe, which must never hold up `open()`.
  Future<String?> _fetchTextBounded(
    String url,
    Map<String, String>? headers,
  ) async {
    HttpClient? cli;
    try {
      cli = HttpClient()..connectionTimeout = const Duration(seconds: 5);
      final req = await cli.getUrl(Uri.parse(url));
      _applyProbeHeaders(req, headers);
      final resp = await req.close().timeout(const Duration(seconds: 5));
      if (resp.statusCode != 200) return null;
      return await resp
          .transform(const Utf8Decoder())
          .join()
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      return null;
    } finally {
      cli?.close(force: true);
    }
  }

  /// Bounded byte read used to measure throughput: reads at most [maxBytes]
  /// and stops as soon as the caller cancels by closing the client.
  Future<HttpRangeResponse?> _fetchRangeBounded(
    String url,
    int maxBytes,
    Map<String, String>? headers,
  ) async {
    HttpClient? cli;
    try {
      cli = HttpClient()..connectionTimeout = const Duration(seconds: 5);
      final req = await cli.getUrl(Uri.parse(url));
      _applyProbeHeaders(req, headers);
      req.headers.set('Range', 'bytes=0-${maxBytes - 1}');
      final resp = await req.close().timeout(const Duration(seconds: 5));
      if (resp.statusCode != 200 && resp.statusCode != 206) return null;
      var received = 0;
      await for (final chunk in resp) {
        received += chunk.length;
        // Stop reading the moment we have the sample: the rest of the segment
        // would only waste bandwidth the video needs.
        if (received >= maxBytes) break;
      }
      return HttpRangeResponse(bytes: received);
    } catch (_) {
      return null;
    } finally {
      cli?.close(force: true);
    }
  }

  void _applyProbeHeaders(HttpClientRequest req, Map<String, String>? headers) {
    headers?.forEach((key, value) {
      if (value.isNotEmpty) req.headers.set(key, value);
    });
    req.headers.set('Accept', '*/*');
  }

  /// Applies the decoder / deinterlace options the user picked in
  /// Paramètres → Lecteur vidéo → Décodeur. Idempotent, so it is safe to call
  /// on every load and after a quality switch.
  Future<void> _applyUserMpvPrefs(WidgetRef ref) async {
    if (_isDisposed) return;
    try {
      final plat = _player.platform as dynamic;
      final mode = ref.read(playerDecoderModeProvider);
      final hwdec = switch (mode) {
        'hw' => 'auto-safe',
        'sw' => 'no',
        _ => 'auto-safe',
      };
      await plat.setProperty('hwdec', hwdec);
      await plat.setProperty(
        'deinterlace',
        ref.read(playerDeinterlaceProvider) ? 'yes' : 'no',
      );
      final audioLangs = ref.read(playerAudioLanguagesProvider).trim();
      final subLangs = ref.read(playerSubtitleLanguagesProvider).trim();
      if (audioLangs.isNotEmpty) await plat.setProperty('alang', audioLangs);
      if (subLangs.isNotEmpty) await plat.setProperty('slang', subLangs);
      // Audio: keep the source channel layout or let mpv downmix.
      await plat.setProperty(
        'audio-channels',
        ref.read(playerKeepAudioChannelsProvider) ? 'auto' : 'auto-safe',
      );
      // Pitch correction keeps voices natural when the speed changes.
      await plat.setProperty(
        'audio-pitch-correction',
        ref.read(playerPitchCorrectionProvider) ? 'yes' : 'no',
      );
      // Subtitle text scale (percent → mpv multiplier).
      final subScale = ref.read(playerSubtitleScaleProvider);
      await plat.setProperty('sub-scale', (subScale / 100).toStringAsFixed(2));
    } catch (e) {
      AppLogger.log(
        '[PLAYER] user mpv prefs not applied: $e',
        logLevel: LogLevel.debug,
        tag: LogTag.watch,
      );
    }
  }

  /// Applies the network-stream libmpv properties described on
  /// [_startupTuned]. Runs at most once per [WatchInlinePlayer].
  ///
  /// The pre-playback probe is *skipped* here (`probe-info=nostreams`), which
  /// stops `avformat_find_stream_info()` from making ffmpeg fetch the head of
  /// every rendition of a multi-rendition HLS master in parallel.
  ///
  /// Measured with mpv itself (the app's real runtime) on a live xnxx master
  /// with 360p/480p/1080p renditions and 10 s segments, median time to the
  /// first frame over 7 runs:
  ///
  /// | opening              | probe-info | hls-bitrate | first frame |
  /// |----------------------|------------|-------------|-------------|
  /// | master               | default    | max         | 5793 ms     |
  /// | master               | nostreams  | max         | 5793 ms     |
  /// | master               | default    | 815104      | 1582 ms     |
  /// | master               | nostreams  | 815104      | 1512 ms     |
  /// | 480p playlist        | nostreams  | n/a         |  919 ms     |
  ///
  /// So the dominant cost is *not* the probe: it is `hls-bitrate=max`, which
  /// makes the demuxer start on the 1080p rendition and buffer it before the
  /// picture appears. `nostreams` is a smaller, real win (~70 ms), and opening
  /// the rendition playlist directly is the biggest one. See
  /// [_applyAdaptiveQuality], which now returns that playlist to open.
  ///
  /// An earlier version of this comment claimed the probe cost 10.7 s on a
  /// throttled link. That number came from an ffmpeg CLI measurement, and the
  /// ffmpeg CLI cannot express `demuxer-lavf-probe-info` at all (there is no
  /// `-probe_info` option), so it was never measuring what it claimed.
  ///
  /// See [_restoreFullProbe] for the safety net when a container genuinely
  /// needs the probe.
  Future<void> _tuneStartupForNetworkStreams() async {
    if (_startupTuned || _isDisposed) return;
    _startupTuned = true;
    try {
      final plat = _player.platform as dynamic;
      // Cap libavformat's pre-playback analysis. Its 5 s default targets
      // local files; 1 s still gives the demuxer room to find codec
      // extradata while bounding the wait on a network stream.
      await plat.setProperty('demuxer-lavf-analyzeduration', '1');
      // Skip `avformat_find_stream_info()`, which on HLS is what triggers the
      // parallel multi-variant fetch described above. MPEG-TS carries its
      // H.264 extradata inline, so the decoder still initialises; sources
      // whose container does not are covered by the retry in [load].
      await plat.setProperty('demuxer-lavf-probe-info', 'nostreams');
      _probeSkipped = true;
      // media_kit writes the packet cache to disk by default; for a network
      // stream that only adds write latency before the first frame.
      await plat.setProperty('cache-on-disk', 'no');
      // Keep the cache, but never let it gate the first frame: the browser
      // starts as soon as one segment is decodable, and `cache-pause-initial`
      // would instead wait for the read-ahead to fill, which is exactly the
      // startup delay this player is trying to remove. The adaptive rendition
      // choice below is what prevents the stalls a deeper buffer would hide.
      await plat.setProperty('cache', 'yes');
      await plat.setProperty('cache-pause', 'yes');
      await plat.setProperty('cache-pause-initial', 'no');
      // 64 MiB of read-ahead: enough for ~3 min at 2.7 Mbps, still bounded.
      await plat.setProperty('demuxer-max-bytes', '67108864');
      // Give up on a silent CDN instead of hanging the demuxer forever.
      await plat.setProperty('network-timeout', '20');
      // HLS: FFmpeg's demuxer reads this once at open() and never switches
      // (no client-side ABR, unlike hls.js). Its `max` default is why a
      // 1080p rendition gets picked even on a slow link. `_applyAdaptiveQuality`
      // sets a numeric value that fits the measured throughput before opening.
      await plat.setProperty('hls-bitrate', 'max');
      // Confirm the options really landed: a silently rejected property
      // (wrong name/type) is indistinguishable from "the tuning did nothing"
      // in a user log, which is exactly how this stayed unexplained.
      final applied = <String, String>{};
      for (final name in const [
        'demuxer-lavf-analyzeduration',
        'demuxer-lavf-probe-info',
        'cache-on-disk',
        'cache',
        'cache-pause',
        'cache-pause-initial',
        'demuxer-max-bytes',
        'hls-bitrate',
        'network-timeout',
      ]) {
        try {
          applied[name] = await plat.getProperty(name) as String;
        } catch (_) {
          applied[name] = '<unreadable>';
        }
      }
      AppLogger.log(
        '[PLAYER] mpv startup tuning applied  $applied',
        logLevel: LogLevel.info,
        tag: LogTag.watch,
      );
    } catch (tuneErr) {
      AppLogger.log(
        '[PLAYER] mpv startup tuning FAILED: $tuneErr',
        logLevel: LogLevel.warning,
        tag: LogTag.watch,
      );
    }
  }

  /// Puts the full pre-playback probe back and re-opens [video].
  ///
  /// Called when an attempt failed with a codec error while the probe was
  /// skipped: some containers only expose their codec parameters through
  /// `avformat_find_stream_info()`, and without it the decoder reports
  /// "Could not open codec". That is rare (MPEG-TS, the common HLS segment
  /// format, carries H.264 extradata inline), but when it happens the probe
  /// is the only way to play, so it is worth the multi-variant fetch.
  ///
  /// Re-opening here keeps the recovery transparent to the caller, which only
  /// sees `load()` succeed. Returns `true` when the retry completed.
  Future<bool> _restoreFullProbe(wt.Video video) async {
    if (_isDisposed) return false;
    try {
      final plat = _player.platform as dynamic;
      await plat.setProperty('demuxer-lavf-probe-info', 'auto');
      _probeSkipped = false;
      AppLogger.log(
        '[PLAYER] codec failure with the probe skipped → restoring '
        'probe-info=auto and retrying "${video.quality}"',
        logLevel: LogLevel.warning,
        tag: LogTag.watch,
      );
      await _player
          .open(Media(video.url, httpHeaders: video.headers), play: true)
          .timeout(
            const Duration(seconds: 8),
            onTimeout: () {
              AppLogger.log(
                '[PLAYER] retry open() did not return in 8s  quality="${video.quality}"',
                logLevel: LogLevel.warning,
                tag: LogTag.watch,
              );
            },
          );
      if (_isDisposed) return false;
      // Wait for the same ready signals the main loop uses, so the caller can
      // treat a successful retry exactly like a first-attempt success. The
      // subscriptions are cancelled explicitly: `Future.any` would leave the
      // two losers listening for the rest of the session.
      final ready = Completer<void>();
      final subs = <StreamSubscription<Object?>>[
        _player.stream.position.listen((p) {
          if (p > Duration.zero && !ready.isCompleted) ready.complete();
        }),
        _player.stream.width.listen((w) {
          if (w != null && w > 0 && !ready.isCompleted) ready.complete();
        }),
        _player.stream.duration.listen((d) {
          if (d > Duration.zero && !ready.isCompleted) ready.complete();
        }),
      ];
      try {
        await ready.future.timeout(const Duration(seconds: 10));
        return true;
      } finally {
        for (final s in subs) {
          await s.cancel();
        }
      }
    } catch (retryErr) {
      AppLogger.log(
        '[PLAYER] probe restore retry failed: $retryErr',
        logLevel: LogLevel.warning,
        tag: LogTag.watch,
      );
      return false;
    }
  }

  /// HEAD-probes [url] only to log the CDN's real status code. Never gates
  /// playback: callers start it with [unawaited].
  Future<void> _probeStreamStatus(String url, String ua, String referer) async {
    try {
      final cli = HttpClient();
      cli.connectionTimeout = const Duration(seconds: 8);
      final req = await cli.headUrl(Uri.parse(url));
      if (ua.isNotEmpty) req.headers.set('User-Agent', ua);
      if (referer.isNotEmpty) req.headers.set('Referer', referer);
      req.headers.set('Accept', '*/*');
      // Bound the wait for response headers too: connectionTimeout only
      // covers the handshake — a silent server could hang here forever.
      final probeSw = Stopwatch()..start();
      final resp = await req.close().timeout(const Duration(seconds: 5));
      probeSw.stop();
      AppLogger.log(
        '[PLAYER] HTTP probe  status=${resp.statusCode}'
        '  in ${probeSw.elapsedMilliseconds}ms'
        '  host=${Uri.tryParse(url)?.host ?? "unknown"}',
        logLevel: resp.statusCode == 200 || resp.statusCode == 206
            ? LogLevel.info
            : LogLevel.error,
        tag: LogTag.watch,
      );
      cli.close(force: true);
    } catch (probeErr) {
      AppLogger.log(
        '[PLAYER] HTTP probe exc: $probeErr',
        logLevel: LogLevel.warning,
        tag: LogTag.watch,
      );
    }
  }

  /// Stops the player without ever letting a stuck teardown gate the next
  /// load. The stop is best-effort: if it does not return quickly we proceed,
  /// because the upcoming `open()` replaces the media anyway.
  Future<void> _stopBestEffort(String where) async {
    final sw = Stopwatch()..start();
    try {
      await _player.stop().timeout(
        const Duration(seconds: 2),
        onTimeout: () {
          AppLogger.log(
            '[PLAYER] stop() did not return in 2s ($where)'
            '  ← previous stream teardown stalled; proceeding anyway',
            logLevel: LogLevel.warning,
            tag: LogTag.watch,
          );
        },
      );
    } catch (error) {
      AppLogger.log(
        'Ignored error (watch_player_io.dart)',
        logLevel: LogLevel.debug,
        tag: LogTag.watch,
        error: error,
      );
    }
    if (sw.elapsedMilliseconds < 200) return;
    AppLogger.log(
      '[PLAYER] stop() took ${sw.elapsedMilliseconds}ms ($where)',
      logLevel: LogLevel.debug,
      tag: LogTag.watch,
    );
  }

  /// Riverpod handle captured on [load] so player preferences can be read
  /// outside of a build method (start-position, decoder mode, …).
  WidgetRef? _ref;

  Future<void> load({required WidgetRef ref, required Chapter chapter}) async {
    _ref = ref;
    loadFailed = false;
    lastLoadError = null;
    hasVideoUrl = false;
    _startProgressSaveTimer();
    final previousDuration = _player.state.duration;
    _activeChapter = chapter;
    partialPlan = null;
    _pendingPartialMedia = null;
    await _applyUserMpvPrefs(ref);
    _actualDurationSub?.cancel();
    // Kill any ongoing playback immediately so the old audio doesn't bleed
    // into the next episode while the network request is in flight.
    await _stopBestEffort('load');
    AppLogger.log(
      '[PLAYER] load START chapterId=${chapter.id}',
      logLevel: LogLevel.info,
      tag: LogTag.watch,
    );
    final videoListSw = Stopwatch()..start();
    try {
      List<wt.Video> onlineVideos = [];
      try {
        final data = await ref.read(
          getVideoListProvider(episode: chapter).future,
        );
        onlineVideos = data.$1;
      } catch (error) {
        lastLoadError = error
            .toString()
            .replaceFirst(RegExp(r'^(Exception|Error|JsException):\s*'), '')
            .trim();
        if (lastLoadError!.isEmpty) lastLoadError = null;
        AppLogger.log(
          '[PLAYER] network source lookup failed; checking local quality files',
          logLevel: LogLevel.warning,
          tag: LogTag.watch,
          error: error,
        );
      }
      final localVideos = _localQualityVideos(chapter);
      if (localVideos.isNotEmpty) {
        AppLogger.log(
          '[PLAYER] found ${localVideos.length} downloaded video(s); '
          'trying local files before online qualities',
          logLevel: LogLevel.info,
          tag: LogTag.watch,
        );
      }
      // A partially-downloaded episode has no merged file yet, so it never
      // shows up in [localVideos]. Reconstruct what is on disk as a local
      // playlist and try it before the network: it plays instantly, on the
      // real timeline, and skipping over the missing fragments.
      final partialMedia = await _resolvePartialMedia(chapter);
      if (partialMedia != null) {
        _pendingPartialMedia = partialMedia;
        localVideos.insert(
          0,
          wt.Video(
            partialMedia.playlistPath,
            _partialQualityLabel(chapter),
            partialMedia.playlistPath,
          ),
        );
        AppLogger.log(
          '[PLAYER] partial playback available: '
          '${partialMedia.plan.availableIndices.length}/'
          '${partialMedia.plan.segments.length} fragments, '
          'real=${partialMedia.plan.totalDurationMs}ms '
          'available=${partialMedia.plan.availableDurationMs}ms',
          logLevel: LogLevel.info,
          tag: LogTag.watch,
        );
      }
      final videos = _mergeLocalQualityVideos(onlineVideos, localVideos);
      loadedVideos = videos;

      if (videos.isEmpty) {
        loadFailed = true;
        AppLogger.log(
          '[PLAYER] FAILED — 0 vidéos for chapterId=${chapter.id}'
          '  ← getVideoList a retourné 0 URLs',
          logLevel: LogLevel.error,
          tag: LogTag.watch,
        );
        _notifyLoadFailed();
        return;
      }

      videoListSw.stop();
      final loadSw = Stopwatch()..start();
      AppLogger.log(
        '[PLAYER] TIMELINE getVideoList=${videoListSw.elapsedMilliseconds}ms'
        '  sources=${videos.length}',
        logLevel: LogLevel.info,
        tag: LogTag.watch,
      );

      for (var i = 0; i < videos.length; i++) {
        final v = videos[i];
        // Rendition expansion can turn one entry into six, and the watchdog
        // below is per attempt: without a global cap a source that answers
        // nothing would stack 10 s per rendition. Stop while the user is still
        // willing to wait and report the failure instead.
        if (i > 0 && loadSw.elapsedMilliseconds > _kMaxLoadAttemptBudgetMs) {
          AppLogger.log(
            '[PLAYER] attempt budget ${_kMaxLoadAttemptBudgetMs}ms reached '
            'after ${i} of ${videos.length} source(s)'
            '  ← stopping instead of stacking another 10s watchdog',
            logLevel: LogLevel.error,
            tag: LogTag.watch,
          );
          break;
        }
        AppLogger.log(
          '[PLAYER] try [${i + 1}/${videos.length}] quality="${v.quality}" '
          'host=${Uri.tryParse(v.url)?.host ?? "unknown"}',
          logLevel: LogLevel.info,
          tag: LogTag.watch,
        );

        // Completer: blocks until the video plays OR errors OR watchdog fires
        final attemptSw = Stopwatch()..start();
        _readySignal = null;
        _openDoneSw = null;
        _lastError = null;
        final completer = Completer<bool>(); // true=success false=fail
        StreamSubscription<Duration>? durSub;
        StreamSubscription<String>? errSub;
        StreamSubscription<int?>? vidSub;
        StreamSubscription<Duration>? posSub;

        // First decoded frame is a far better "ready" signal than `duration`:
        // for HLS, mpv only learns the duration after demuxing the whole
        // playlist, so waiting on it delayed the first frame by seconds even
        // though the picture was already decodable.
        // 10 s (was 30 s): a silent first quality must fall back fast so
        // tap→play stays in the low seconds instead of stacking 30 s per try.
        final watchdog = Timer(const Duration(seconds: 10), () async {
          if (completer.isCompleted) return;
          durSub?.cancel();
          errSub?.cancel();
          vidSub?.cancel();
          posSub?.cancel();
          AppLogger.log(
            '[PLAYER] WATCHDOG 10s quality="${v.quality}"'
            '  ← no first frame: codec, DRM, URL expirée, or the demuxer is '
            'still buffering the heaviest rendition (see the ABR line above)',
            logLevel: LogLevel.error,
            tag: LogTag.watch,
          );
          // Tear the stalled stream down before the next quality opens. The
          // attempt did not fail with an error — it simply produced no frame —
          // so nothing else stops the previous `open()` from holding its
          // demuxer, cache and sockets while the fallback starts, making the
          // fallback compete for bandwidth with the stream that just stalled.
          //
          // Awaited on purpose: the load loop only proceeds once the completer
          // completes, and a `stop()` still in flight would otherwise land
          // *after* the next `open()` and blank the new stream.
          await _stopBestEffort('watchdog');
          if (!completer.isCompleted) completer.complete(false);
        });

        void succeed() {
          if (completer.isCompleted) return;
          watchdog.cancel();
          errSub?.cancel();
          durSub?.cancel();
          vidSub?.cancel();
          posSub?.cancel();
          hasVideoUrl = true;
          selectedQuality = v.quality;
          // Attach the plan when the stream that just opened is the partial
          // playlist, so every position read below is mapped to the real
          // timeline.
          final pending = _pendingPartialMedia;
          if (pending != null && v.url == pending.playlistPath) {
            partialPlan = pending.plan;
            _pendingPartialMedia = null;
          }
          final actualDuration = _player.state.duration;
          if (partialPlan != null) {
            _persistActualDuration(
              chapter,
              Duration(milliseconds: partialPlan!.totalDurationMs),
            );
          } else if (actualDuration > Duration.zero) {
            _persistActualDuration(chapter, actualDuration);
          }
          _watchActualDuration(chapter, ignore: previousDuration);
          AppLogger.log(
            '[PLAYER] PLAYING quality="${v.quality}" '
            'duration=${_player.state.duration.inSeconds}s chapterId=${chapter.id}',
            logLevel: LogLevel.info,
            tag: LogTag.watch,
          );
          AppLogger.log(
            '[PLAYER] ready signal=${_readySignal ?? "unknown"}'
            '  after open()=${_openDoneSw?.elapsedMilliseconds ?? 0}ms',
            logLevel: LogLevel.debug,
            tag: LogTag.watch,
          );
          _startPortraitDetection();
          completer.complete(true);
        }

        // Playback position moving means the stream is genuinely decoding:
        // it arrives before `duration` on HLS and does not need the video
        // surface to be attached. Subscribed only after `open()` so these
        // listeners can only ever see the newly-opened stream.
        void loadSubs() {
          posSub = _player.stream.position.listen((pos) {
            if (pos > Duration.zero) {
              _readySignal = 'position=${pos.inMilliseconds}ms';
              succeed();
            }
          });
          // Fallback for audio-only streams, which report no video dimensions.
          durSub = _player.stream.duration.listen((dur) {
            if (dur > Duration.zero) {
              _readySignal = 'duration=${dur.inSeconds}s';
              succeed();
            }
          });
          vidSub = _player.stream.width.listen((w) {
            if (w != null && w > 0) {
              _readySignal = 'width=${w}px';
              succeed();
            }
          });
          AppLogger.log(
            '[PLAYER] stream listeners attached (waiting for first frame)'
            '  after open()=${_openDoneSw?.elapsedMilliseconds ?? 0}ms',
            logLevel: LogLevel.debug,
            tag: LogTag.watch,
          );
        }

        errSub = _player.stream.error.listen((err) {
          if (completer.isCompleted) return;
          watchdog.cancel();
          durSub?.cancel();
          vidSub?.cancel();
          posSub?.cancel();
          AppLogger.log(
            '[PLAYER] ERREUR qualité="${v.quality}": $err'
            '  classified=${isCodecError(err) ? "codec" : "network/other"}'
            '  probe=${_probeSkipped ? "skipped(nostreams)" : "full(auto)"}',
            logLevel: LogLevel.error,
            tag: LogTag.watch,
          );
          _lastError = err;
          completer.complete(false);
        });

        // ── MPV headers + Dart HTTP probe (captures real CDN status code) ────────
        final _ua = v.headers?['User-Agent'] ?? v.headers?['user-agent'] ?? '';
        final _referer = v.headers?['Referer'] ?? v.headers?['referer'] ?? '';

        // Set MPV props: 'referrer' (dedicated mpv property, more reliable than http-header-fields)
        if (!_isDisposed && v.headers != null && v.headers!.isNotEmpty) {
          try {
            final _plat = _player.platform as dynamic;
            if (_ua.isNotEmpty) await _plat.setProperty('user-agent', _ua);
            if (_referer.isNotEmpty)
              await _plat.setProperty('referrer', _referer);
            AppLogger.log(
              '[PLAYER] MPV headers  ua="${_ua.isEmpty ? "default" : _ua.substring(0, _ua.length.clamp(0, 40))}"'
              '  referer="${_referer.isEmpty ? "none" : _referer}"',
              logLevel: LogLevel.debug,
              tag: LogTag.watch,
            );
          } catch (_setErr) {
            AppLogger.log(
              '[PLAYER] setProperty indispo: $_setErr',
              logLevel: LogLevel.warning,
              tag: LogTag.watch,
            );
          }
        }

        // Dart HttpClient probe: log the real HTTP status. It runs in parallel
        // with mpv: awaiting it here used to delay `open()` by up to 5 s, and
        // it only exists for diagnostics — it must never gate playback.
        final isLocalVideo = _isLocalVideoPath(v.url);
        if (!isLocalVideo) {
          unawaited(_probeStreamStatus(v.url, _ua, _referer));
        }

        if (_isDisposed) {
          watchdog.cancel();
          durSub?.cancel();
          errSub?.cancel();
          vidSub?.cancel();
          posSub?.cancel();
          return;
        }
        if (!isLocalVideo) await _tuneStartupForNetworkStreams();
        // First attempt only: a retry means this rendition already failed, so
        // re-probing would only add latency to the fallback. The ABR may hand
        // back a variant playlist to open directly instead of the master.
        final abrUrl = i == 0 && !isLocalVideo
            ? await _applyAdaptiveQuality(v)
            : null;
        final openUrl = abrUrl ?? v.url;
        if (_isDisposed) {
          watchdog.cancel();
          durSub?.cancel();
          errSub?.cancel();
          vidSub?.cancel();
          posSub?.cancel();
          return;
        }
        try {
          AppLogger.log(
            '[PLAYER] calling open()  quality="${v.quality}"'
            '  host=${Uri.tryParse(openUrl)?.host ?? "unknown"}'
            '  url=${abrUrl == null ? "master/extension" : "abr-variant"}'
            '  after ${attemptSw.elapsedMilliseconds}ms of prep',
            logLevel: LogLevel.debug,
            tag: LogTag.watch,
          );
          final openSw = Stopwatch()..start();
          // `open()` itself can block on a stalled CDN socket. The watchdog
          // below only starts counting down once `open()` returns, so an
          // unbounded await here would hang the whole quality loop. Cap it
          // under the watchdog and fail the attempt so the next quality runs.
          await _player
              .open(
                Media(openUrl, httpHeaders: isLocalVideo ? null : v.headers),
                play: true,
              )
              .timeout(
                const Duration(seconds: 8),
                onTimeout: () {
                  AppLogger.log(
                    '[PLAYER] open() did not return in 8s  quality="${v.quality}"'
                    '  ← CDN socket stalled; falling back to the next quality',
                    logLevel: LogLevel.warning,
                    tag: LogTag.watch,
                  );
                  if (!completer.isCompleted) completer.complete(false);
                },
              );
          openSw.stop();
          _openDoneSw = openSw;
          AppLogger.log(
            '[PLAYER] open() returned in ${openSw.elapsedMilliseconds}ms'
            '  quality="${v.quality}"  ← mpv accepted the URL, waiting for decode',
            logLevel: LogLevel.info,
            tag: LogTag.watch,
          );
          loadSubs();
        } catch (openError) {
          if (completer.isCompleted) continue;
          watchdog.cancel();
          durSub?.cancel();
          errSub?.cancel();
          vidSub?.cancel();
          posSub?.cancel();
          AppLogger.log(
            '[PLAYER] ouverture échouée qualité="${v.quality}": $openError',
            logLevel: LogLevel.error,
            tag: LogTag.watch,
          );
          completer.complete(false);
        }
        final success = await completer.future;
        if (success) {
          _applyStartPosition();
          AppLogger.log(
            '[PLAYER] TIMELINE attempt[${i + 1}]=${attemptSw.elapsedMilliseconds}ms'
            '  total=${loadSw.elapsedMilliseconds}ms'
            '  quality="${v.quality}"'
            '  open=${_openDoneSw?.elapsedMilliseconds ?? 0}ms'
            '  readySignal=${_readySignal ?? "unknown"}'
            '  (getVideoList=${videoListSw.elapsedMilliseconds}ms)',
            logLevel: LogLevel.info,
            tag: LogTag.watch,
          );
          return;
        }

        // The probe was skipped to stop ffmpeg fetching every variant; if this
        // source's container genuinely needs it, the decoder says so. Put it
        // back and retry once, so skipping it can only ever cost a retry —
        // never playback.
        //
        // A silent watchdog counts too: an attempt that produced no frame and
        // no error message is exactly what a container the demuxer cannot
        // identify without probing looks like. Gating the recovery on
        // `isCodecError` alone made it unreachable for the failure it was
        // written for — the watchdog path completes without ever setting
        // `_lastError`.
        final silentTimeout = _lastError == null;
        if (_probeSkipped && (isCodecError(_lastError) || silentTimeout)) {
          if (await _restoreFullProbe(v)) {
            hasVideoUrl = true;
            selectedQuality = v.quality;
            _applyStartPosition();
            AppLogger.log(
              '[PLAYER] PLAYING (probe restored) quality="${v.quality}" '
              'duration=${_player.state.duration.inSeconds}s chapterId=${chapter.id}',
              logLevel: LogLevel.info,
              tag: LogTag.watch,
            );
            AppLogger.log(
              '[PLAYER] TIMELINE attempt[${i + 1}]=${attemptSw.elapsedMilliseconds}ms'
              '  total=${loadSw.elapsedMilliseconds}ms  quality="${v.quality}"'
              '  (getVideoList=${videoListSw.elapsedMilliseconds}ms, probe-restored)',
              logLevel: LogLevel.info,
              tag: LogTag.watch,
            );
            return;
          }
          AppLogger.log(
            '[PLAYER] probe restore did not recover "${v.quality}"'
            '  ← retrying with probe-info=auto did not play either; the probe '
            'was not the cause',
            logLevel: LogLevel.warning,
            tag: LogTag.watch,
          );
        } else if (_probeSkipped && !silentTimeout) {
          AppLogger.log(
            '[PLAYER] no probe restore for "${v.quality}"'
            '  ← error classified as network/other, not codec; the probe would '
            'not help (lastError=$_lastError)',
            logLevel: LogLevel.debug,
            tag: LogTag.watch,
          );
        }

        if (i < videos.length - 1) {
          AppLogger.log(
            '[PLAYER] qualité="${v.quality}" échouée → essai qualité "${videos[i + 1].quality}"'
            '  (attempt took ${attemptSw.elapsedMilliseconds}ms)',
            logLevel: LogLevel.warning,
            tag: LogTag.watch,
          );
        }
      }

      // All qualities failed
      loadFailed = true;
      AppLogger.log(
        '[PLAYER] FAILED — all ${videos.length} quality attempts failed '
        'chapterId=${chapter.id}'
        '  total=${loadSw.elapsedMilliseconds}ms',
        logLevel: LogLevel.error,
        tag: LogTag.watch,
      );
      // A CDN that refuses the player's own client (Surrit behind MissAV) is
      // never reported through the HTTP layer: media URLs are deliberately
      // excluded from the "blocked by Cloudflare" alert, because a WebView
      // cannot serve a playlist. That left the player stuck on a failed load
      // with no way forward — the inline panel only ever opened for page
      // requests. Surface the challenge here instead, on the exact stream that
      // failed, so the bypass panel is reachable from the player box.
      _publishMediaChallenge(videos, error: _lastError);
      _notifyLoadFailed();
    } catch (e, st) {
      loadFailed = true;
      AppLogger.log(
        '[PLAYER] EXCEPTION: $e',
        logLevel: LogLevel.error,
        tag: LogTag.watch,
        error: e,
        stackTrace: st,
      );
      _notifyLoadFailed();
    }
  }

  void _notifyLoadFailed() {
    if (_isDisposed) return;
    onLoadFailed?.call();
  }

  /// Raises the inline bypass panel when the failed stream came from an
  /// anti-bot CDN that a browser session can actually clear.
  ///
  /// Only the *page* a user browses is worth replaying in a WebView; a refused
  /// playlist is not, which is why the HTTP layer stays silent on media URLs.
  /// But "silent" left a dead end when a CDN challenges the app and the user
  /// has no way to open the panel from the player. The page that hosts the
  /// stream is what the panel loads — the detail page carried by the entry's
  /// Referer — so the clearance cookie lands in the session the player reuses.
  ///
  /// MissAV's Surrit CDN is deliberately excluded: it refuses the app's TLS
  /// fingerprint rather than challenging the user, so the panel would load a
  /// perfectly healthy page and change nothing. A "Battre le challenge" button
  /// that cannot beat anything is worse than no button, so that case is fixed
  /// on the transport instead (the media requests use the Dart client).
  ///
  /// No `sourceId` is published: the chapter row carries none, and the detail
  /// screen treats a null id as "show it anyway", which is what we want here.
  void _publishMediaChallenge(List<wt.Video> videos, {String? error}) {
    if (_isDisposed) return;
    if (!isCloudflareError(error)) return;
    for (final video in videos) {
      final url = video.url;
      if (BrowserFetchService.isMissAvMediaUrl(url)) continue;
      if (!isRawMediaUrl(url)) continue;
      final page =
          BrowserFetchService.missAvMediaReferrer(url, video.headers) ??
          _activeChapter?.url ??
          url;
      AppLogger.log(
        '[PLAYER] media refused by an anti-bot CDN — opening the inline '
        'challenge panel  page=${safeUrlOriginForLog(page)}',
        logLevel: LogLevel.info,
        tag: LogTag.watch,
      );
      CloudflareChallengeBus.instance.publish(page);
      return;
    }
  }

  /// Seeks to [startPosition] once the media is open (resume from History),
  /// then clears it so a later episode change starts from the beginning.
  void _applyStartPosition() {
    final pos = startPosition;
    startPosition = null;
    if (pos == null || pos <= Duration.zero || _isDisposed) return;
    // "Reprendre là où la lecture s'est arrêtée" off → always start over.
    if (_ref != null && !_ref!.read(playerResumeFromLastPositionProvider)) {
      return;
    }
    unawaited(() async {
      try {
        await _player.stream.duration
            .firstWhere((d) => d > Duration.zero)
            .timeout(
              const Duration(seconds: 12),
              onTimeout: () => Duration.zero,
            );
        if (_isDisposed) return;
        await seekReal(pos);
        if (!_isDisposed) onResumed?.call(pos);
      } catch (error) {
        AppLogger.log(
          'Ignored error (watch_player_io.dart)',
          logLevel: LogLevel.debug,
          tag: LogTag.watch,
          error: error,
        );
      }
    }());
  }

  /// Watches the decoded video dimensions once and flips [isPortraitFormat]
  /// on if the stream is a vertical/"reel" video (height clearly > width).
  /// A 1.15 ratio margin avoids false positives on near-square content.
  void _startPortraitDetection() {
    _widthSub?.cancel();
    _heightSub?.cancel();
    isPortraitFormat.value = false;

    void check() {
      final w = _player.state.width;
      final h = _player.state.height;
      if (w == null || h == null || w <= 0 || h <= 0) return;
      final portrait = h > w * 1.15;
      if (isPortraitFormat.value != portrait) isPortraitFormat.value = portrait;
    }

    check();
    _widthSub = _player.stream.width.listen((_) => check());
    _heightSub = _player.stream.height.listen((_) => check());
  }

  // ─── Short-drama Reel page surface ────────────────────────────────────────
  // The short-drama page owns the TikTok-style chrome; it only needs the
  // decoded surface and the playback primitives from this player.

  Widget buildReelVideo({required BuildContext context}) => Video(
    controller: _controller,
    fit: BoxFit.cover,
    controls: NoVideoControls,
  );

  Stream<Duration> get positionStream => _player.stream.position;
  Stream<Duration> get durationStream => _player.stream.duration;
  Stream<bool> get playingStream => _player.stream.playing;
  Stream<bool> get completedStream => _player.stream.completed;
  Duration get position => _player.state.position;
  Duration get duration => _player.state.duration;
  bool get isPlaying => _player.state.playing;

  Future<void> play() => _player.play();
  Future<void> pause() => _player.pause();
  Future<void> togglePlayPause() => _player.playOrPause();
  Future<void> seek(Duration position) => _player.seek(position);
  Future<void> setSpeed(double speed) => _player.setRate(speed);

  /// Pushes the dedicated TikTok/reel-style fullscreen page for vertical
  /// short-form content (e.g. MovieBox "TV courte" style videos). Reuses
  /// the same [Player]/[VideoController] so playback continues seamlessly.
  void launchReelPage({
    required BuildContext context,
    required List<Chapter> chapters,
    required Chapter currentChapter,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _ReelPlayerPage(
          player: _player,
          controller: _controller,
          title: title,
          loadedVideos: loadedVideos,
          selectedQuality: selectedQuality,
          onSwitchQuality: switchQuality,
          chapters: chapters,
          currentChapter: currentChapter,
          onEpisodeTap: (c) {
            loadedChapterId = c.id;
            onEpisodeTap?.call(c);
          },
        ),
      ),
    );
  }

  // Banner overlay for portrait inline view
  Widget buildBannerOverlay({required BuildContext context}) {
    if (!hasVideoUrl) return const SizedBox.shrink();
    final accent = Theme.of(context).primaryColor;
    return _PortraitPlayerOverlay(
      player: _player,
      controller: _controller,
      accent: accent,
      title: title,
      seekingNotifier: _seekingNotifier,
      loadedVideos: loadedVideos,
      onSwitchQuality: switchQuality,
      selectedQuality: selectedQuality,
      controlsNotifier: controlsVisible,
      currentChapterId: loadedChapterId,
      onPrevEpisode: onPrevEpisode,
      onNextEpisode: onNextEpisode,
      onNextEntry: onNextEntry,
      chapters: chapters,
      onEpisodeTap: onEpisodeTap,
      coverUrl: coverUrl,
      partialPlan: partialPlan,
    );
  }

  // Fullscreen video + controls (used when device auto-rotates to landscape)
  //
  // [showBackButton] is for callers that push this surface as a whole route
  // (the instant anime player): the overlay then owns the back arrow instead of
  // the host drawing a second one over the title bar.
  Widget buildFullscreenPlayer({bool showBackButton = false}) {
    return Stack(
      children: [
        SizedBox.expand(
          child: ValueListenableBuilder<BoxFit>(
            valueListenable: fitNotifier,
            builder: (_, fit, _) => Video(
              controller: _controller,
              fit: fit,
              controls: NoVideoControls,
            ),
          ),
        ),
        Positioned.fill(
          child: _FullscreenControlsOverlay(
            player: _player,
            controller: _controller,
            title: title,
            showBackButton: showBackButton,
            fitNotifier: fitNotifier,
            loadedVideos: loadedVideos,
            onSwitchQuality: switchQuality,
            selectedQuality: selectedQuality,
            currentChapterId: loadedChapterId,
            onPrevEpisode: onPrevEpisode,
            onNextEpisode: onNextEpisode,
            onNextEntry: onNextEntry,
            chapters: chapters,
            onEpisodeTap: onEpisodeTap,
            fallbackCoverUrl: coverUrl,
            partialPlan: partialPlan,
            providerLabel: providerLabel,
            onProviderTap: onProviderTap,
          ),
        ),
      ],
    );
  }
}

// ─── Fullscreen page (pushed via fullscreen button tap) ────────────────────────

class _FullscreenPlayerPage extends StatefulWidget {
  final VideoController controller;
  final Player player;
  final String title;
  final int? currentChapterId;
  final List<wt.Video> loadedVideos;
  final Future<void> Function(wt.Video)? onSwitchQuality;
  final String? selectedQuality;
  final VoidCallback? onPrevEpisode;
  final VoidCallback? onNextEpisode;

  /// Long-press on the next-episode button → next library entry.
  final VoidCallback? onNextEntry;
  final List<Chapter> chapters;
  final void Function(Chapter)? onEpisodeTap;
  final String? fallbackCoverUrl;
  final PartialPlaybackPlan? partialPlan;

  const _FullscreenPlayerPage({
    required this.controller,
    required this.player,
    required this.title,
    this.currentChapterId,
    this.loadedVideos = const [],
    this.onSwitchQuality,
    this.selectedQuality,
    this.onPrevEpisode,
    this.onNextEpisode,
    this.onNextEntry,
    this.chapters = const [],
    this.onEpisodeTap,
    this.fallbackCoverUrl,
    this.partialPlan,
  });

  @override
  State<_FullscreenPlayerPage> createState() => _FullscreenPlayerPageState();
}

class _FullscreenPlayerPageState extends State<_FullscreenPlayerPage> {
  final _fitNotifier = ValueNotifier<BoxFit>(BoxFit.contain);
  double _pinchScale = 1.0;
  double _pinchBase = 1.0;
  Offset _pinchOffset = Offset.zero;
  Offset _panFocalStart = Offset.zero;
  Offset _panOffsetStart = Offset.zero;

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void dispose() {
    _fitNotifier.dispose();
    // Revenir en portrait : évite que l'écran détail reste coincé en paysage
    // avec un layout cassé après la fermeture du plein écran.
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: SystemUiOverlay.values,
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onScaleStart: (d) {
          _pinchBase = _pinchScale;
          _panFocalStart = d.focalPoint;
          _panOffsetStart = _pinchOffset;
        },
        onScaleUpdate: (d) {
          setState(() {
            _pinchScale = (_pinchBase * d.scale).clamp(1.0, 5.0);
            if (_pinchScale > 1.0) {
              final delta = d.focalPoint - _panFocalStart;
              _pinchOffset = _panOffsetStart + delta;
            } else {
              _pinchOffset = Offset.zero;
            }
          });
        },
        onScaleEnd: (_) {
          if (_pinchScale < 1.05) {
            setState(() {
              _pinchScale = 1.0;
              _pinchOffset = Offset.zero;
            });
          }
        },
        child: Stack(
          children: [
            SizedBox.expand(
              child: ValueListenableBuilder<BoxFit>(
                valueListenable: _fitNotifier,
                builder: (_, fit, _) => Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..scaleByDouble(_pinchScale, _pinchScale, _pinchScale, 1.0)
                    ..translateByDouble(
                      _pinchOffset.dx / _pinchScale,
                      _pinchOffset.dy / _pinchScale,
                      0.0,
                      1.0,
                    ),
                  child: Video(
                    controller: widget.controller,
                    fit: fit,
                    controls: NoVideoControls,
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: _FullscreenControlsOverlay(
                player: widget.player,
                controller: widget.controller,
                title: widget.title,
                currentChapterId: widget.currentChapterId,
                showBackButton: true,
                fitNotifier: _fitNotifier,
                fallbackCoverUrl: widget.fallbackCoverUrl,
                loadedVideos: widget.loadedVideos,
                onSwitchQuality: widget.onSwitchQuality,
                selectedQuality: widget.selectedQuality,
                onPrevEpisode: widget.onPrevEpisode,
                onNextEpisode: widget.onNextEpisode,
                onNextEntry: widget.onNextEntry,
                chapters: widget.chapters,
                onEpisodeTap: widget.onEpisodeTap,
                partialPlan: widget.partialPlan,
              ),
            ),
          ],
        ), // Stack
      ), // GestureDetector
    ); // Scaffold
  }
}

// ─── Fullscreen controls overlay (MovieBox style) ─────────────────────────────

class _FullscreenControlsOverlay extends ConsumerStatefulWidget {
  final Player player;
  final VideoController controller;
  final String title;
  final bool showBackButton;
  final int? currentChapterId;
  final List<wt.Video> loadedVideos;
  final Future<void> Function(wt.Video)? onSwitchQuality;
  final String? selectedQuality;
  final ValueNotifier<BoxFit>? fitNotifier;
  final VoidCallback? onPrevEpisode;
  final VoidCallback? onNextEpisode;

  /// Long-press on the next-episode button → jump to the next library entry.
  final VoidCallback? onNextEntry;
  final List<Chapter> chapters;
  final void Function(Chapter)? onEpisodeTap;
  final String? fallbackCoverUrl;

  /// Non-null while a partially-downloaded episode is playing.
  final PartialPlaybackPlan? partialPlan;

  /// Extension serving the stream, shown as a chip in the top bar.
  final String? providerLabel;

  /// Opens the provider picker. Null hides the chip.
  final VoidCallback? onProviderTap;

  const _FullscreenControlsOverlay({
    required this.player,
    required this.controller,
    required this.title,
    required this.showBackButton,
    this.currentChapterId,
    this.loadedVideos = const [],
    this.onSwitchQuality,
    this.selectedQuality,
    this.fitNotifier,
    this.onPrevEpisode,
    this.onNextEpisode,
    this.onNextEntry,
    this.chapters = const [],
    this.onEpisodeTap,
    this.fallbackCoverUrl,
    this.partialPlan,
    this.providerLabel,
    this.onProviderTap,
  });

  @override
  ConsumerState<_FullscreenControlsOverlay> createState() =>
      _FullscreenControlsOverlayState();
}

class _FullscreenControlsOverlayState
    extends ConsumerState<_FullscreenControlsOverlay> {
  bool _showControls = true;
  bool _locked = false;
  bool _showSettings = false;
  double _speed = 1.0;
  BoxFit _fit = BoxFit.contain;
  Timer? _hideTimer;

  // ── Speed / Quality / Language / More inline pickers ──────────────────────
  bool _showSpeedPicker = false;
  bool _showQualityPicker = false;
  bool _downloadPickerMode = false;
  bool _showMorePanel = false;
  bool _showEpPanel = false;

  // ── More panel state ───────────────────────────────────────────────────────
  bool _loopOne = false;
  bool _loopAll = false;
  bool _mirrorMode = false;
  bool _nightMode = false;
  bool _abRepeatOn = false;
  Duration? _abStart;
  Duration? _abEnd;

  // ── Brightness / Volume swipe ─────────────────────────────────────────────
  double _brightness = 0.5;
  double _volume = 0.5;
  bool _showBrightnessHUD = false;
  bool _showVolumeHUD = false;
  Offset? _dragStartPos;
  Timer? _hudTimer;

  /// Size of the surface this overlay covers, captured by the [LayoutBuilder]
  /// in [build]. Every tap zone is a proportion of *this* box, never of the
  /// screen: the overlay also runs inside the 230 px portrait banner.
  Size? _surfaceSize;

  /// Anchors [_toSurface]: zones are surface-relative, pointer positions are
  /// global, so the two only agree when the surface starts at the screen edge.
  final GlobalKey _surfaceKey = GlobalKey();

  // ── Hold-right speed boost + horizontal speed swipe ──────────────────────
  bool _holdSpeedActive = false;
  double _preHoldSpeed = 1.0;
  double _holdBoostSpeed = 2.0;
  double? _horizDragStartX;
  double _horizDragStartSpeed = 1.0;
  bool _showSpeedBoostHUD = false;

  // ── Seek + mute + orientation + audio-only ────────────────────────────────
  int _seekSeconds = 15;
  bool _doubleTapSeekEnabled = true;
  int _doubleTapSeekSeconds = 10;
  bool _swipeGesturesEnabled = true;
  bool _doubleTapToPauseEnabled = true;
  bool _askNextEpisodeEnabled = true;
  bool _gestureOverlayEnabled = true;
  bool _lockLandscape = false;
  bool _muted = false;
  bool _landscapeIsLeft = true;
  bool _audioOnly = false;
  bool _showSubPanel = false;

  // ── Double-tap skip (skip zones) ──────────────────────────────────────────
  // One burst per double-tap sequence: the label reads the running total
  // (`+15`, `+30`, …) while the reveal always restarts at a single arrow.
  final _skipBurst = SkipBurst();
  bool _showLeftSkipHUD = false;
  bool _showRightSkipHUD = false;
  Timer? _skipHudTimer;
  // Bumped on every double-tap so the HUD replays its `>` → `>>` → `>>+15`
  // animation from the start instead of keeping the previous frame.
  int _skipHudToken = 0;
  // Debounce: accumulate delta, fire ONE seek per rapid-tap burst
  // Tap / double-tap / hold resolver shared with the portrait overlay. A
  // `Listener` never competes in the gesture arena, so a double-tap cannot be
  // lost to the overlay's drag / long-press recognizers (which happened "une
  // fois sur six" in landscape).
  late final PlayerTapResolver _tapResolver = PlayerTapResolver(
    onTap: _onTap,
    onTapRevert: _revertTap,
    onDoubleTap: (x) => _dispatchDoubleTap(x),
    // Right-half press-and-hold = speed boost. Handled here, on the same raw
    // pointer stream as the taps, so no long-press recognizer competes with the
    // double-tap detection (which used to drop it "une fois sur six").
    onHoldStart: _onHoldStart,
    onHoldMove: _onHoldMove,
    onHoldEnd: _onHoldEnd,
    // Swipes live on the same stream: one slop decides tap vs swipe, so a
    // drifting thumb can never be consumed by the drag recognizer instead of
    // the tap (see the build method).
    swipeGesturesEnabled: _swipeGesturesEnabled,
    onSwipeStart: _onSwipeStart,
    onSwipeUpdate: _onSwipeUpdate,
    onSwipeEnd: _onSwipeEnd,
    toLocal: _toSurface,
  );

  /// Converts a global pointer position into the player surface's coordinates.
  ///
  /// The tap zones are fractions of the surface, so the raw pointer x — which
  /// is in screen space — only matches them when the surface covers the whole
  /// screen from x=0. In landscape the notch inset and the rotated fullscreen
  /// route shift it, which is why "double-tap gauche/droite" only worked on the
  /// outermost sixth of the surface.
  Offset _toSurface(Offset global) {
    final box = _surfaceKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return global;
    return box.globalToLocal(global);
  }

  // ── Current quality (synced with loadedVideos) ────────────────────────────
  String? _currentQuality;

  /// Audio language currently filtered in the quality picker, or `null` for
  /// "all languages". Only set when the episode ships more than one.
  String? _pickerLanguage;

  // ── Miniature preview (YouTube-style) ────────────────────────────────────
  final _SeekThumbPreview _thumbPreview = _SeekThumbPreview();

  // ── Seekbar drag state (smooth preview without seeking on every frame) ─────
  bool _seekDragging = false;
  double _seekDragValue = 0.0;

  // ── Buffer fraction (updated from stream) ─────────────────────────────────
  double _bufferFrac = 0.0;
  StreamSubscription<Duration>? _bufSub;

  // ── Buffering indicator debounce ──────────────────────────────────────────
  bool _showBuffering = false;
  Timer? _bufDebounce;
  Timer? _bufWatchdog;
  Duration _bufAnchor = Duration.zero;
  StreamSubscription<bool>? _bufferingSub;
  StreamSubscription<bool>? _completedSub;

  // ── Horizontal swipe → seek ───────────────────────────────────────────────
  Duration _horizSeekStartPos = Duration.zero;
  int _horizSeekDelta = 0;
  bool _showSeekSwipeHUD = false;

  // ── Auto Next Episode (Netflix-style) ─────────────────────────────────────
  bool _showNextEpCard = false;
  int _nextEpCountdown = 20;
  Timer? _nextEpTimer;
  bool _nextEpTriggered = false;

  // ── Continue Watching ─────────────────────────────────────────────────────
  Timer? _saveProgressTimer;

  // ── Rotation lock mode: 0=auto 1=portrait 2=landscape-L 3=landscape-R ─────
  int _rotationMode = 2;
  bool _showRotationPicker = false;

  // ── Capture d'écran — confirmation pill en haut à gauche ──────────────────
  bool _showScreenshotHud = false;
  bool _screenshotSuccess = false;
  Timer? _screenshotHudTimer;

  // ── Pinch to zoom ─────────────────────────────────────────────────────────
  double _pinchScale = 1.0;
  Offset _pinchOffset = Offset.zero;
  Offset? _panStart;

  // ── Subtitle delay ────────────────────────────────────────────────────────
  double _subDelaySec = 0.0;

  // ── Adaptive hide: track recent taps ─────────────────────────────────────
  DateTime _lastTapTime = DateTime.now();

  /// Set while the last single tap toggled the controls, so a follow-up tap
  /// that turns out to be the second half of a double-tap can undo exactly that
  /// toggle instead of guessing from the current visibility.
  bool _tapToggledControls = false;

  @override
  void initState() {
    super.initState();
    _resetHideTimer();
    _initMedia();
    _doubleTapSeekEnabled = ref.read(playerDoubleTapSeekProvider);
    _doubleTapSeekSeconds = ref.read(playerDoubleTapSeekSecondsProvider);
    _seekSeconds = _doubleTapSeekSeconds;
    _swipeGesturesEnabled = ref.read(playerSwipeGesturesProvider);
    _doubleTapToPauseEnabled = ref.read(playerDoubleTapToPauseProvider);
    _askNextEpisodeEnabled = ref.read(playerAskNextEpisodeProvider);
    _gestureOverlayEnabled = ref.read(playerGestureOverlayProvider);
    _lockLandscape = ref.read(playerOrientationLandscapeProvider);
    if (_lockLandscape) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    }
    _currentQuality =
        widget.selectedQuality ??
        (widget.loadedVideos.isNotEmpty
            ? widget.loadedVideos.first.quality
            : null);
    _startPositionWatcher();
    _loadSavedProgress();
    // Buffer fraction stream
    _bufSub = widget.player.stream.buffer.listen((buf) {
      if (!mounted) return;
      // For a partial episode the buffered span is measured in compressed
      // time; the slider value is on the real timeline, so the fraction must be
      // taken against the real (full) duration to stay aligned.
      final dur = _realDuration;
      if (dur.inMilliseconds > 0) {
        setState(
          () => _bufferFrac = (buf.inMilliseconds / dur.inMilliseconds).clamp(
            0.0,
            1.0,
          ),
        );
      }
    });
    // Buffering dots — debounced 800ms to avoid spurious flickers.
    // Only shown when actually mid-playback (position > 0 or playing),
    // not during initial load (which has its own _LoadingBannerPulse).
    _bufferingSub = widget.player.stream.buffering.listen((buf) {
      if (!mounted) return;
      _bufDebounce?.cancel();
      if (buf) {
        _bufAnchor = widget.player.state.position;
        _bufDebounce = Timer(const Duration(milliseconds: 800), () {
          if (!mounted) return;
          final st = widget.player.state;
          // Guard: only show if still buffering AND mid-stream
          if (st.buffering && (st.playing || st.position > Duration.zero)) {
            setState(() => _showBuffering = true);
          }
        });
      } else {
        // Short delay before hiding so we don't flicker on brief rebuffers
        _bufDebounce = Timer(const Duration(milliseconds: 120), () {
          if (mounted) setState(() => _showBuffering = false);
        });
      }
    });
    // Always clear buffering overlay at episode end — mpv sometimes never
    // emits buffering=false at EOS, leaving the indicator stuck on screen.
    _completedSub = widget.player.stream.completed.listen((done) {
      if (!mounted || !done) return;
      _bufDebounce?.cancel();
      setState(() => _showBuffering = false);
    });
    // Fallback watchdog — mpv/media_kit sometimes never emits buffering=false
    // once playback resumes.  Poll the live PlayerState every 250ms: if we're
    // no longer buffering, or the position has moved past the stall point, the
    // video IS really playing → drop the dots immediately instead of leaving
    // them stuck over the picture.
    _bufWatchdog = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted || !_showBuffering) return;
      final st = widget.player.state;
      if (!st.buffering ||
          st.position > _bufAnchor + const Duration(milliseconds: 250)) {
        setState(() => _showBuffering = false);
      }
    });
  }

  @override
  void didUpdateWidget(_FullscreenControlsOverlay old) {
    super.didUpdateWidget(old);
    // Episode changed (previous/next or an explicit pick): the parent rebuilt
    // us with a new `currentChapterId`. Drop the stale auto-next countdown so
    // it cannot carry over to the new episode. The resume itself is driven by
    // the parent (`startPosition` → `_applyStartPosition`), not here.
    if (widget.currentChapterId != old.currentChapterId) {
      _nextEpTimer?.cancel();
      _nextEpTriggered = false;
      _showNextEpCard = false;
    }
  }

  // ── Position watcher: auto-next + save progress ───────────────────────────
  StreamSubscription<Duration>? _posSub;

  void _startPositionWatcher() {
    _posSub = widget.player.stream.position.listen((pos) {
      if (!mounted) return;
      final dur = widget.player.state.duration;
      if (dur <= Duration.zero) return;

      // Sécurité: mpv n'émet parfois jamais buffering=false → dès que la
      // position avance au-delà du point de mise en tampon, la lecture a repris
      // (pas besoin d'attendre l'état "playing") → on masque les points.
      if (_showBuffering &&
          pos > _bufAnchor + const Duration(milliseconds: 250)) {
        setState(() => _showBuffering = false);
      }

      // Auto Next Episode: show card 20s before end
      final remaining = dur - pos;
      if (_askNextEpisodeEnabled &&
          !_nextEpTriggered &&
          remaining.inSeconds <= 20 &&
          remaining.inSeconds > 0 &&
          widget.onNextEpisode != null) {
        _nextEpTriggered = true;
        setState(() {
          _showNextEpCard = true;
          _nextEpCountdown = remaining.inSeconds.clamp(1, 20);
        });
        _startNextEpCountdown();
      } else if (remaining.inSeconds > 22) {
        if (_nextEpTriggered) {
          _nextEpTriggered = false;
          _nextEpTimer?.cancel();
          setState(() => _showNextEpCard = false);
        }
      }
    });
  }

  void _startNextEpCountdown() {
    _nextEpTimer?.cancel();
    _nextEpTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        _nextEpCountdown--;
        if (_nextEpCountdown <= 0) {
          _nextEpTimer?.cancel();
          _showNextEpCard = false;
          widget.onNextEpisode?.call();
        }
      });
    });
  }

  // ── Save/load progress ─────────────────────────────────────────────────────
  Future<void> _loadSavedProgress() async {
    final chapterId = widget.currentChapterId;
    if (chapterId == null) return;
    final resume = await readWatchResume(widget.title, chapterId);
    if (resume == null || resume.ms <= 5000) return;
    // Wait for the player to be ready, then restore.
    Future.delayed(const Duration(milliseconds: 800), () async {
      if (!mounted) return;
      try {
        await widget.player.seek(Duration(milliseconds: resume.ms));
      } catch (error) {
        AppLogger.log(
          'Ignored error (watch_player_io.dart)',
          logLevel: LogLevel.debug,
          tag: LogTag.watch,
          error: error,
        );
      }
      if (mounted) {
        _playerToast(
          context.l10n.player_resume_at(
            _fmt(Duration(milliseconds: resume.ms)),
          ),
        );
      }
    });
  }

  void _startSaveProgressTimer() {
    _saveProgressTimer?.cancel();
    _saveProgressTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => unawaited(_saveProgress()),
    );
  }

  Future<void> _saveProgress() async {
    if (!mounted) return;
    final chapterId = widget.currentChapterId;
    if (chapterId == null) return;
    final state = widget.player.state;
    final ms = state.position.inMilliseconds;
    final dur = state.duration;
    final completed =
        dur > Duration.zero && ms >= dur.inMilliseconds - 5000 && ms > 0;
    await writeWatchResume(widget.title, chapterId, ms, completed: completed);
  }

  Future<void> _initMedia() async {
    try {
      _brightness = await ScreenBrightness().application;
    } catch (error) {
      AppLogger.log(
        'Ignored error (watch_player_io.dart)',
        logLevel: LogLevel.debug,
        tag: LogTag.watch,
        error: error,
      );
    }
    try {
      // Hide the native OS volume overlay (Android/iOS) — we draw our own
      // in-app volume HUD, so the system one must not appear on top of it.
      VolumeController.instance.showSystemUI = false;
      _volume = await VolumeController.instance.getVolume();
    } catch (error) {
      AppLogger.log(
        'Ignored error (watch_player_io.dart)',
        logLevel: LogLevel.debug,
        tag: LogTag.watch,
        error: error,
      );
    }
    _startSaveProgressTimer();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _hudTimer?.cancel();
    _skipHudTimer?.cancel();
    _tapResolver.dispose();
    _nextEpTimer?.cancel();
    _saveProgressTimer?.cancel();
    unawaited(_saveProgress());
    _posSub?.cancel();
    _bufSub?.cancel();
    _bufferingSub?.cancel();
    _completedSub?.cancel();
    _screenshotHudTimer?.cancel();
    _bufDebounce?.cancel();
    _bufWatchdog?.cancel();
    _thumbPreview.dispose();
    super.dispose();
  }

  // ── Rotation lock cycling ─────────────────────────────────────────────────
  // 0=auto, 1=portrait, 2=landscape-L, 3=landscape-R
  IconData _rotationModeIcon() {
    switch (_rotationMode) {
      case 0:
        return Icons.screen_rotation_rounded;
      case 1:
        return Icons.stay_current_portrait_outlined;
      case 2:
        return Icons.stay_current_landscape_outlined;
      case 3:
        return Icons.screen_rotation_alt_outlined;
      default:
        return Icons.screen_rotation_rounded;
    }
  }

  String _rotationModeLabel(AppLocalizations l10n) {
    switch (_rotationMode) {
      case 1:
        return l10n.player_portrait;
      case 2:
        return l10n.player_landscape_left;
      case 3:
        return l10n.player_landscape_right;
      default:
        return l10n.player_auto;
    }
  }

  void _setRotationMode(int mode) {
    _showRotationPicker = false;
    setState(() => _rotationMode = mode % 4);
    switch (_rotationMode) {
      case 0:
        SystemChrome.setPreferredOrientations([
          DeviceOrientation.portraitUp,
          DeviceOrientation.portraitDown,
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]);
        break;
      case 1:
        SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
        break;
      case 2:
        SystemChrome.setPreferredOrientations([
          DeviceOrientation.landscapeLeft,
        ]);
        break;
      case 3:
        SystemChrome.setPreferredOrientations([
          DeviceOrientation.landscapeRight,
        ]);
        break;
    }
    _playerToast(
      context.l10n.player_rotation_toast(_rotationModeLabel(context.l10n)),
    );
    _resetHideTimer();
  }

  // Option compacte dans le sélecteur d'orientation dépliant
  Widget _buildRotOption(int mode, IconData icn, String tip) {
    final sel = _rotationMode == mode;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _setRotationMode(mode),
      child: Tooltip(
        message: tip,
        child: Container(
          width: 34,
          height: 34,
          margin: const EdgeInsets.symmetric(horizontal: 3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: sel
                ? Theme.of(context).primaryColor.withValues(alpha: 0.25)
                : Colors.transparent,
            border: Border.all(
              color: sel ? Theme.of(context).primaryColor : Colors.white24,
              width: sel ? 1.6 : 1,
            ),
          ),
          child: Icon(
            icn,
            color: sel ? Colors.white : Colors.white60,
            size: 17,
          ),
        ),
      ),
    );
  }

  // ── PiP (Picture-in-Picture) ─────────────────────────────────────────────
  Future<void> _enterPiP() async {
    const ch = MethodChannel('com.watchtower.app.pip');
    try {
      await ch.invokeMethod('enterPiP');
    } catch (error) {
      AppLogger.log(
        'Ignored error (watch_player_io.dart)',
        logLevel: LogLevel.debug,
        tag: LogTag.watch,
        error: error,
      );
    }
  }

  // ── Double-tap seek ─────────────────────────────────────────────────────────
  // Each double-tap seeks one step immediately; the HUD label shows the running
  // total of the burst and its reveal always replays from a single arrow.
  void _handleDoubleTap({required bool isRight}) {
    if (_locked) return;
    if (!_doubleTapSeekEnabled) {
      // "Double-tap pour mettre en pause" replaces the seek zones when the
      // seek gestures are switched off.
      if (_doubleTapToPauseEnabled) widget.player.playOrPause();
      return;
    }
    _skipBurst.stepSeconds = _seekSeconds;
    final delta = _skipBurst.add(isRight: isRight);
    _seek(delta);

    // Re-keyed every tap: the HUD replays `>` → `>>` → `>>+N` from the start.
    _skipHudTimer?.cancel();
    setState(() {
      _skipHudToken++;
      _showLeftSkipHUD = !isRight;
      _showRightSkipHUD = isRight;
    });
    _skipHudTimer = Timer(const Duration(milliseconds: 800), () {
      if (!mounted) return;
      setState(() {
        _showLeftSkipHUD = false;
        _showRightSkipHUD = false;
      });
      _skipBurst.reset();
    });
  }

  // ── Raw-pointer tap / double-tap detection ────────────────────────────────
  // Delegated to [PlayerTapResolver] (shared with the portrait overlay): a
  // `GestureDetector` double-tap recognizer kept losing the gesture arena to
  // the overlay's drag/long-press recognizers, so a double-tap landed "une
  // fois sur six". A raw `Listener` never enters the arena and cannot lose.

  /// Left 30% seeks back, right 30% seeks forward, the centre toggles
  /// pause/resume (when that gesture is enabled) — the same split as portrait.
  void _dispatchDoubleTap(double x) {
    if (_locked) return;
    // The zone is a fraction of the player surface, not of the screen: the
    // surface is full-bleed in landscape but a 230 px banner in portrait.
    switch (playerTapZoneAt(x, _surfaceSize?.width ?? 0)) {
      case PlayerTapZone.rewind:
        _handleDoubleTap(isRight: false);
      case PlayerTapZone.forward:
        _handleDoubleTap(isRight: true);
      case PlayerTapZone.pause:
        if (_doubleTapToPauseEnabled) {
          widget.player.playOrPause();
          _resetHideTimer();
        }
      case null:
        break;
    }
  }

  // ── Press-and-hold on the right half = speed boost ────────────────────────
  // Driven by [PlayerTapResolver]'s raw-pointer hold callbacks (see there for
  // why it no longer uses a `GestureDetector` long-press recognizer).
  //
  // The hold is only armed inside the right *seek* zone, not the whole right
  // half. The centre 40 % owns double-tap-to-pause, and a press there that
  // lasted past the long-press delay used to be accepted as a speed boost: the
  // hold swallowed the first tap, the second one started a fresh single tap,
  // and the centre double-tap therefore never paused in landscape (portrait has
  // no hold callback at all, which is why it always worked there). Keeping the
  // hold inside the same zone as "seek forward" gives landscape exactly the
  // three tap zones portrait already has.
  bool _onHoldStart(double x) {
    if (_locked) return false;
    // The hold owns exactly the "seek forward" zone; the centre tap keeps its
    // pause and the left third keeps its rewind.
    if (playerTapZoneAt(x, _surfaceSize?.width ?? 0) != PlayerTapZone.forward) {
      return false;
    }
    _preHoldSpeed = _speed;
    _holdBoostSpeed = 2.0;
    _speed = 2.0;
    _holdSpeedActive = true;
    widget.player.setRate(2.0);
    _hideTimer?.cancel();
    setState(() => _showSpeedBoostHUD = true);
    return true;
  }

  void _onHoldMove(double dxFromOrigin) {
    if (!_holdSpeedActive) return;
    final shift = (dxFromOrigin / 50).round().clamp(-6, 6);
    const base2xIdx = 7;
    final newIdx = (base2xIdx + shift).clamp(0, _kAllSpeeds.length - 1);
    final newSpeed = _kAllSpeeds[newIdx];
    if (newSpeed != _holdBoostSpeed) {
      _holdBoostSpeed = newSpeed;
      _speed = newSpeed;
      widget.player.setRate(newSpeed);
      setState(() {});
    }
  }

  void _onHoldEnd() {
    if (!_holdSpeedActive) return;
    _holdSpeedActive = false;
    _speed = _preHoldSpeed;
    _holdBoostSpeed = 2.0;
    widget.player.setRate(_preHoldSpeed);
    setState(() => _showSpeedBoostHUD = false);
    _resetHideTimer();
  }

  void _resetHideTimer() {
    _hideTimer?.cancel();
    // Si un panneau (réglages / sous-titres / more) ou le sélecteur
    // d'orientation est ouvert, on ne programme PAS le masquage auto :
    // l'utilisateur doit pouvoir choisir tranquillement (sinon le picker
    // se refermait tout seul au bout de ~1 s).
    if (_showRotationPicker || _showSettings) return;
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) {
        setState(() {
          _showControls = false;
          _showRotationPicker = false;
        });
      }
    });
  }

  // ── Capture d'écran : masque les contrôles le temps du shot, sauvegarde en
  // fichiers temporaires, puis pill de confirmation en HAUT À GAUCHE.
  // Deux tentatives : le premier appel peut renvoyer null tant que le
  // contexte de rendu mpv n'est chaud (accélération matérielle).
  Future<void> _captureScreenshot() async {
    _hideTimer?.cancel();
    setState(() => _showControls = false);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    bool ok = false;
    if (mounted) {
      for (var attempt = 0; attempt < 2 && !ok; attempt++) {
        if (attempt > 0) {
          await Future<void>.delayed(const Duration(milliseconds: 300));
        }
        try {
          final bytes = await widget.player.screenshot();
          if (bytes != null && bytes.isNotEmpty) {
            final dir = await getTemporaryDirectory();
            final path =
                '${dir.path}/wt_${DateTime.now().millisecondsSinceEpoch}.jpg';
            await File(path).writeAsBytes(bytes);
            ok = true;
          }
        } catch (error) {
          AppLogger.log(
            'Ignored error (watch_player_io.dart)',
            logLevel: LogLevel.debug,
            tag: LogTag.watch,
            error: error,
          );
        }
      }
    }
    if (!mounted) return;
    _screenshotHudTimer?.cancel();
    setState(() {
      _showControls = true;
      _showScreenshotHud = true;
      _screenshotSuccess = ok;
    });
    _screenshotHudTimer = Timer(const Duration(milliseconds: 2400), () {
      if (mounted) setState(() => _showScreenshotHud = false);
    });
  }

  void _resetScreenshotHudTimer() {
    _screenshotHudTimer?.cancel();
    _screenshotHudTimer = null;
  }

  void _onTap() {
    if (_locked) return;
    if (_showSettings) {
      setState(() => _showSettings = false);
      _resetHideTimer();
      return;
    }
    if (_showScreenshotHud) {
      _screenshotHudTimer?.cancel();
      setState(() => _showScreenshotHud = false);
    }
    _tapToggledControls = true;
    setState(() => _showControls = !_showControls);
    if (_showControls)
      _resetHideTimer();
    else
      _hideTimer?.cancel();
  }

  /// Undoes [_onTap] when that tap turned out to be the first half of a
  /// double-tap, so a seek never leaves the controls toggled behind it.
  void _revertTap() {
    if (_locked || !_tapToggledControls) return;
    _tapToggledControls = false;
    setState(() => _showControls = !_showControls);
    if (_showControls) {
      _resetHideTimer();
    } else {
      _hideTimer?.cancel();
    }
  }

  void _seek(int deltaSeconds) {
    final pos = _realPosition;
    final dur = _realDuration;
    final next = pos + Duration(seconds: deltaSeconds);
    _seekReal(next.isNegative ? Duration.zero : (next > dur ? dur : next));
    _resetHideTimer();
  }

  void _toggleFit() {
    final idx = _kFitCycle.indexOf(_fit);
    setState(() => _fit = _kFitCycle[(idx + 1) % _kFitCycle.length]);
    widget.fitNotifier?.value = _fit;
    _playerToast(_fitLabel(_fit, context.l10n));
    _resetHideTimer();
  }

  String _fmt(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  /// Real-timeline duration: the full episode length for a partially-downloaded
  /// episode, mpv's own (compressed) duration otherwise.
  Duration get _realDuration {
    final plan = widget.partialPlan;
    return plan == null
        ? widget.player.state.duration
        : Duration(milliseconds: plan.totalDurationMs);
  }

  /// Player position mapped onto the real timeline.
  Duration get _realPosition {
    final plan = widget.partialPlan;
    final pos = widget.player.state.position;
    return plan == null
        ? pos
        : Duration(milliseconds: plan.compressedToRealMs(pos.inMilliseconds));
  }

  /// Seeks to a position on the real timeline, redirecting a position inside a
  /// gap to the next available fragment.
  Future<void> _seekReal(Duration real) async {
    final plan = widget.partialPlan;
    if (plan == null) {
      await widget.player.seek(real);
      return;
    }
    final target = plan.resolveSeek(real.inMilliseconds);
    await widget.player.seek(Duration(milliseconds: target.compressedMs));
  }

  void _showSpeedSheet() {
    _hideTimer?.cancel();
    final speeds = _kAllSpeeds;
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1C1C1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (_, setSt) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(0, 12, 0, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFF8E8E93),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      context.l10n.player_speed_title,
                      style: const TextStyle(
                        color: Color(0xFF8E8E93),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  height: 40,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    itemCount: speeds.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (_, i) {
                      final s = speeds[i];
                      final sel = s == _speed;
                      return GestureDetector(
                        onTap: () {
                          setState(() => _speed = s);
                          setSt(() {});
                          widget.player.setRate(s);
                          Navigator.pop(ctx);
                          _resetHideTimer();
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: sel
                                ? Theme.of(context).primaryColor
                                : const Color(0xFF2C2C2E),
                            borderRadius: BorderRadius.circular(10),
                            border: sel
                                ? null
                                : Border.all(
                                    color: const Color(0xFF3A3A3C),
                                    width: 0.8,
                                  ),
                          ),
                          child: Text(
                            s == s.roundToDouble() ? '${s.toInt()}x' : '${s}x',
                            style: TextStyle(
                              color: sel
                                  ? Colors.white
                                  : const Color(0xFF8E8E93),
                              fontSize: 13,
                              fontWeight: sel
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
    ).then((_) => _resetHideTimer());
  }

  @override
  Widget build(BuildContext context) {
    // Measured on the surface the overlay actually covers, not on the screen:
    // the tap zones are proportions of the video box (see
    // [_dispatchDoubleTap]), and in portrait that box is a 230 px banner.
    return LayoutBuilder(
      builder: (context, constraints) {
        _surfaceSize = constraints.biggest;
        return _buildSurface(context);
      },
    );
  }

  Widget _buildSurface(BuildContext context) {
    final size = _surfaceSize ?? MediaQuery.of(context).size;
    // No GestureDetector here any more: the swipes are driven by
    // [_tapResolver], on the same raw pointer stream as the taps. A drag
    // recognizer wins the arena at kTouchSlop (18 px) while the resolver's tap
    // slop is 48 px, so in landscape — where a thumb resting on the glass drifts
    // well past 18 px — the drag used to steal the press, fire a brightness or
    // volume HUD, and drop the tap. That single mismatch is why a double-tap
    // landed "un tap sur six" and why the centre tap never paused.
    return SizedBox.expand(
      key: _surfaceKey,
      child: Stack(
        children: [
          // ── Audio-only mode overlay ───────────────────────────────────────────
          if (_audioOnly)
            IgnorePointer(
              child: Container(
                color: Colors.black87,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 88,
                        height: 88,
                        decoration: BoxDecoration(
                          color: const Color(0xFF2C2C2E),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white12, width: 1),
                        ),
                        child: const Icon(
                          Broken.musicnote,
                          color: Colors.white70,
                          size: 44,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        widget.title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 2,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      StreamBuilder<Duration>(
                        stream: widget.player.stream.position,
                        initialData: widget.player.state.position,
                        builder: (_, posSnap) {
                          final plan = widget.partialPlan;
                          final rawPos = posSnap.data ?? Duration.zero;
                          final pos = plan == null
                              ? rawPos
                              : Duration(
                                  milliseconds: plan.compressedToRealMs(
                                    rawPos.inMilliseconds,
                                  ),
                                );
                          final dur = plan == null
                              ? widget.player.state.duration
                              : Duration(milliseconds: plan.totalDurationMs);
                          return Text(
                            '${_fmt(pos)} / ${_fmt(dur)}',
                            style: const TextStyle(
                              color: Colors.white54,
                              fontSize: 13,
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // Buffering indicator — debounced, hidden while seek-dragging
          IgnorePointer(
            child: Center(
              child: AnimatedOpacity(
                opacity:
                    (_showBuffering && !_seekDragging && !_showSeekSwipeHUD)
                    ? 1.0
                    : 0.0,
                duration: const Duration(milliseconds: 250),
                child: _BufferingDotsIndicator(bufferFrac: _bufferFrac),
              ),
            ),
          ),

          // Main controls overlay (auto-hides) — fades in/out instead of
          // popping instantly, and stays mounted so it can animate.
          if (!_locked)
            IgnorePointer(
              ignoring: !_showControls,
              child: AnimatedOpacity(
                opacity: _showControls ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOut,
                child: _buildControlsOverlay(),
              ),
            ),

          // Lock indicator — compact chip pinned top-right, clear of the
          // video content and of every other control (which are hidden
          // anyway while locked).
          if (_locked)
            Positioned(
              top: MediaQuery.of(context).padding.top + 10,
              right: 14,
              child: _claim(GestureDetector(
                onTap: () {
                  setState(() {
                    _locked = false;
                    _showControls = true;
                  });
                  _resetHideTimer();
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Broken.lock, color: Colors.white, size: 16),
                      const SizedBox(width: 6),
                      Text(
                        context.l10n.player_unlock,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              )),
            ),

          // Left controls (unlocked): Lock + Mute.
          //
          // `_claim` wraps the button cluster, not the full-height `Center`:
          // a claim box spanning the whole screen height sits right in the
          // middle band where double-tap-to-seek happens, and in landscape that
          // is most of the left seek zone.
          if (_showControls && !_locked)
            Positioned(
              left: 20,
              top: 0,
              bottom: 0,
              child: Center(
                child: _claim(
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildLockButton(),
                      const SizedBox(height: 12),
                      _buildMuteButton(),
                    ],
                  ),
                ),
              ),
            ),

          // Right controls (unlocked): Screenshot + Rotate
          if (_showControls && !_locked)
            Positioned(
              right: 20,
              top: 0,
              bottom: 0,
              child: Center(
                child: _claim(
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildIconCircle(
                      icon: Broken.camera,
                      tooltip: context.l10n.player_capture,
                      onTap: () {
                        _resetScreenshotHudTimer();
                        _captureScreenshot();
                      },
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Choix d'orientation — se déplie vers la gauche
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 160),
                          transitionBuilder: (c, anim) => ClipRect(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              widthFactor: anim.value,
                              child: FadeTransition(opacity: anim, child: c),
                            ),
                          ),
                          child: !_showRotationPicker
                              ? const SizedBox(width: 0, height: 40)
                              : Container(
                                  key: const ValueKey('rotOpts'),
                                  height: 40,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                  ),
                                  margin: const EdgeInsets.only(right: 8),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.55),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(
                                      color: Colors.white24,
                                      width: 0.8,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      _buildRotOption(
                                        0,
                                        Icons.screen_rotation_rounded,
                                        context.l10n.player_auto,
                                      ),
                                      _buildRotOption(
                                        1,
                                        Icons.stay_current_portrait_outlined,
                                        context.l10n.player_portrait,
                                      ),
                                      _buildRotOption(
                                        2,
                                        Icons.stay_current_landscape_outlined,
                                        context.l10n.player_landscape_left,
                                      ),
                                      _buildRotOption(
                                        3,
                                        Icons.screen_rotation_alt_outlined,
                                        context.l10n.player_landscape_right,
                                      ),
                                    ],
                                  ),
                                ),
                        ),
                        _buildIconCircle(
                          icon: _rotationModeIcon(),
                          tooltip: context.l10n.player_orientation,
                          onTapDown: () => _hideTimer?.cancel(),
                          onTap: () {
                            _hideTimer?.cancel();
                            setState(
                              () => _showRotationPicker = !_showRotationPicker,
                            );
                          },
                        ),
                      ],
                    ),
                  ],
                ),
                ),
              ),
            ),

          // Capture d'écran — pill de confirmation en HAUT à GAUCHE
          if (_showScreenshotHud)
            Positioned(
              top: MediaQuery.of(context).padding.top + 10,
              left: 14,
              child: IgnorePointer(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0.0, end: 1.0),
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                  builder: (_, t, child) => Opacity(
                    opacity: t.clamp(0.0, 1.0),
                    child: Transform.translate(
                      offset: Offset(0, -8 * (1 - t)),
                      child: child,
                    ),
                  ),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _screenshotSuccess
                              ? Icons.check_rounded
                              : Icons.close_rounded,
                          color: _screenshotSuccess
                              ? Theme.of(context).primaryColor
                              : Colors.white70,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _screenshotSuccess
                              ? context.l10n.player_capture_saved
                              : context.l10n.player_capture_failed,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

          // Subtitles / audio side panel
          if (_showSubPanel)
            Positioned.fill(
              child: _claim(
                _SettingsPanel(
                  player: widget.player,
                  accent: Theme.of(context).primaryColor,
                  onDownload: _startDownload,
                  onClose: () {
                    setState(() => _showSubPanel = false);
                    _resetHideTimer();
                  },
                ),
              ),
            ),

          // Réglages du lecteur — la même box que le panneau sous-titres
          if (_showSettings)
            Positioned.fill(
              child: _claim(
                _PlayerSettingsPanel(
                  player: widget.player,
                  accent: Theme.of(context).primaryColor,
                  seekSeconds: _seekSeconds,
                  onSeekSeconds: (sec) => setState(() => _seekSeconds = sec),
                  fit: _fit,
                  onFit: (fit) {
                    setState(() => _fit = fit);
                    widget.fitNotifier?.value = fit;
                  },
                  onClose: () {
                    setState(() => _showSettings = false);
                    _resetHideTimer();
                  },
                ),
              ),
            ),

          // Luminosité / Volume — pilule horizontale en HAUT au centre
          if (_gestureOverlayEnabled && (_showBrightnessHUD || _showVolumeHUD))
            Positioned(
              top: MediaQuery.of(context).padding.top + 10,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Center(
                  child: _showBrightnessHUD
                      ? _buildTopMediaHud(icon: Broken.sun, value: _brightness)
                      : _buildTopMediaHud(
                          icon: _volume <= 0
                              ? Broken.volume_slash
                              : _volume < 0.5
                              ? Broken.volume_low
                              : Broken.volume_high,
                          value: _volume,
                        ),
                ),
              ),
            ),

          // Speed boost HUD — center top
          if (_showSpeedBoostHUD)
            Positioned(
              top: 40,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Broken.forward,
                              color: Colors.white,
                              size: 18,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _holdBoostSpeed == _holdBoostSpeed.roundToDouble()
                                  ? '${_holdBoostSpeed.toInt()}x'
                                  : '${_holdBoostSpeed}x',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        SizedBox(
                          width: 120,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(3),
                            child: LinearProgressIndicator(
                              value:
                                  ((_kAllSpeeds.indexOf(_holdBoostSpeed) + 1) /
                                          _kAllSpeeds.length)
                                      .clamp(0.0, 1.0),
                              backgroundColor: Colors.white24,
                              valueColor: const AlwaysStoppedAnimation(
                                Colors.white,
                              ),
                              minHeight: 3,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

          // Seek swipe HUD — juste au-dessus de la barre de progression
          if (_gestureOverlayEnabled && _showSeekSwipeHUD)
            Positioned(
              bottom: 84,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Vignette position cible (style YouTube)
                      ValueListenableBuilder<Uint8List?>(
                        valueListenable: _thumbPreview.frame,
                        builder: (_, frame, _) => frame == null
                            ? const SizedBox.shrink()
                            : Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: Colors.white24,
                                    width: 0.8,
                                  ),
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(7),
                                  child: Image.memory(
                                    frame,
                                    width: 180,
                                    height: 101,
                                    fit: BoxFit.cover,
                                    gaplessPlayback: true,
                                  ),
                                ),
                              ),
                      ),
                      _buildSeekSwipeHUD(),
                    ],
                  ),
                ),
              ),
            ),

          // ── Skip HUD double-tap — centre-gauche / centre-droite.
          //
          // A sibling of the auto-hiding controls overlay, never a child: that
          // overlay is wrapped in `IgnorePointer(ignoring: !_showControls)`, so
          // a HUD nested inside it is invisible exactly when a double-tap
          // happens on a resting screen — which read as "l'animation n'est
          // jamais faite". Portrait has always kept it a sibling.
          if (_showLeftSkipHUD || _showRightSkipHUD)
            Positioned.fill(
              child: IgnorePointer(
                child: Align(
                  alignment: _showRightSkipHUD
                      ? const Alignment(0.5, 0)
                      : const Alignment(-0.5, 0),
                  child: _buildSkipHUD(
                    isRight: _showRightSkipHUD,
                    seconds: _skipBurst.total == 0
                        ? _seekSeconds
                        : _skipBurst.total,
                  ),
                ),
              ),
            ),

          // ── Tap layer, topmost: see [_buildTapLayer].
          //
          // Outside the controls overlay on purpose. `_buildControlsOverlay`
          // sits under `IgnorePointer(ignoring: !_showControls)` and fades to
          // opacity 0 after 3 s, so a tap layer nested in there stopped
          // receiving pointers — and the skip HUD stopped being drawn — the
          // moment the chrome auto-hid, which is precisely when a double-tap
          // is most likely. Portrait never had the problem because its tap
          // layer is a sibling of the chrome, not a child of the hiding
          // wrapper.
          _buildTapLayer(),
        ],
      ),
    );
  }

  void _handleSwipeDrag(double startX, double dy, Size size) {
    final isLeft = startX < size.width / 2;

    if (isLeft) {
      // ── Brightness ──────────────────────────────────────────────────────
      final next = (_brightness - dy / size.height * 2.5).clamp(0.0, 1.0);
      _brightness = next;
      try {
        ScreenBrightness().setApplicationScreenBrightness(next);
      } catch (error) {
        AppLogger.log(
          'Ignored error (watch_player_io.dart)',
          logLevel: LogLevel.debug,
          tag: LogTag.watch,
          error: error,
        );
      }
      _hudTimer?.cancel();
      setState(() {
        _showBrightnessHUD = true;
        _showVolumeHUD = false;
      });
      _hudTimer = Timer(const Duration(milliseconds: 1200), () {
        if (mounted) setState(() => _showBrightnessHUD = false);
      });
    } else {
      // ── Volume — up to 200% (extra gain via player, hardware caps at 100%)
      final next = (_volume - dy / size.height * 2.5).clamp(0.0, 2.0);
      _volume = next;
      try {
        VolumeController.instance.setVolume(next.clamp(0.0, 1.0));
      } catch (error) {
        AppLogger.log(
          'Ignored error (watch_player_io.dart)',
          logLevel: LogLevel.debug,
          tag: LogTag.watch,
          error: error,
        );
      }
      widget.player.setVolume(next * 100);
      _hudTimer?.cancel();
      setState(() {
        _showVolumeHUD = true;
        _showBrightnessHUD = false;
      });
      _hudTimer = Timer(const Duration(milliseconds: 1200), () {
        if (mounted) setState(() => _showVolumeHUD = false);
      });
    }
  }

  // ── Skip HUD double-tap — flèches qui s'accumulent : ‹ → ‹‹ → ‹‹‹,
  // placé bien au centre de sa moitié (pas collé au bord) ──────────────────
  Widget _buildSkipHUD({required bool isRight, required int seconds}) {
    // Re-keyed per double-tap: a fresh State replays `>` → `>>` → `>>+15`
    // from the start every time, instead of resuming mid-animation.
    return PlayerSkipHud(
      key: ValueKey<int>(_skipHudToken),
      isRight: isRight,
      seconds: seconds,
      token: _skipHudToken,
    );
  }

  /// The raw-pointer tap layer: topmost and translucent.
  ///
  /// Sitting on top is what makes taps reliable in landscape — no painted
  /// widget (a bar background, a title, a panel scrim) can swallow the press
  /// before [PlayerTapResolver] sees it, which is what dropped "un tap sur six"
  /// there while portrait kept working. Translucent means the chrome underneath
  /// still receives the same event, and every real control calls
  /// [PlayerTapResolver.claimPointer] so the resolver knows to stay out of it.
  Widget _buildTapLayer() {
    return Positioned.fill(
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: _tapResolver.onPointerDown,
        onPointerMove: _tapResolver.onPointerMove,
        onPointerUp: _tapResolver.onPointerUp,
        onPointerCancel: _tapResolver.onPointerCancel,
      ),
    );
  }

  /// Wraps interactive chrome so the tap layer above it cannot also seek or
  /// pause the video behind a button.
  ///
  /// [deferToChild] is for containers whose box is much larger than their
  /// controls — the top and bottom bars, which stretch across the screen with a
  /// `Spacer` in the middle. With `translucent` the wrapper claims *any* press
  /// inside its box, so a double-tap in the gap between two buttons was eaten
  /// by the bar. `deferToChild` claims only presses that actually landed on a
  /// child control.
  Widget _claim(Widget child, {bool deferToChild = false}) {
    return Listener(
      behavior: deferToChild
          ? HitTestBehavior.deferToChild
          : HitTestBehavior.translucent,
      onPointerDown: (e) => _tapResolver.claimPointer(e.pointer),
      onPointerUp: (e) => _tapResolver.releasePointer(e.pointer),
      onPointerCancel: (e) => _tapResolver.releasePointer(e.pointer),
      child: child,
    );
  }

  // ── Swipes, driven by [PlayerTapResolver] ─────────────────────────────────
  // The overlay used to own these with its own drag recognizers, which fire at
  // kTouchSlop (18 px). A thumb resting on the glass in landscape drifts past
  // that during a plain tap, so the drag won the arena and the tap was lost.
  // The resolver applies its own 48 px slop before reporting a swipe, so a
  // press is either a tap or a swipe — never both, never neither.

  /// Where the current swipe started; also the split between brightness (left)
  /// and volume (right).
  Offset _swipeOrigin = Offset.zero;

  bool _onSwipeStart(Offset origin, bool horizontal) {
    if (_locked || _holdSpeedActive || !_swipeGesturesEnabled) return false;
    _swipeOrigin = origin;
    _dragStartPos = origin;
    _hideTimer?.cancel();
    if (horizontal) {
      _horizDragStartX = origin.dx;
      _horizSeekStartPos = _realPosition;
      _horizSeekDelta = 0;
    }
    return true;
  }

  void _onSwipeUpdate(Offset position, Offset delta, bool horizontal) {
    if (horizontal) {
      final startX = _horizDragStartX;
      if (startX == null || _holdSpeedActive) return;
      final realDur = _realDuration;
      if (realDur.inSeconds <= 0) return;
      // Vitesse adaptative : un swipe pleine largeur couvre ~1/4 de la durée du
      // flux (clip de 20 min → précis, film de 2 h → rapide).
      final width = _surfaceSize?.width ?? MediaQuery.sizeOf(context).width;
      final secondsPerScreen = (realDur.inSeconds / 4).clamp(20.0, 900.0);
      _horizSeekDelta = ((position.dx - startX) / width * secondsPerScreen)
          .round();
      setState(() => _showSeekSwipeHUD = true);
      final target = _horizSeekStartPos + Duration(seconds: _horizSeekDelta);
      _requestThumb(
        (target.inMilliseconds / realDur.inMilliseconds).clamp(0.0, 1.0),
      );
      return;
    }
    _handleSwipeDrag(_swipeOrigin.dx, delta.dy, _surfaceSize ?? MediaQuery.sizeOf(context));
  }

  void _onSwipeEnd(bool horizontal, bool cancelled) {
    _dragStartPos = null;
    if (horizontal) {
      if (!cancelled && _horizDragStartX != null && _horizSeekDelta != 0) {
        final realDur = _realDuration;
        final next = _horizSeekStartPos + Duration(seconds: _horizSeekDelta);
        _seekReal(
          next < Duration.zero
              ? Duration.zero
              : (next > realDur ? realDur : next),
        );
        _tapResolver.suppressPendingTap();
      }
      _horizDragStartX = null;
      _horizSeekDelta = 0;
      setState(() => _showSeekSwipeHUD = false);
      _thumbPreview.clearRequest();
    } else if (_showBrightnessHUD || _showVolumeHUD) {
      _tapResolver.suppressPendingTap();
    }
    _resetHideTimer();
  }

  // ── Pilule Luminosité/Volume — horizontale, en haut au centre ────────────
  Widget _buildTopMediaHud({required IconData icon, required double value}) {
    final base = value.clamp(0.0, 1.0); // 0→100 % : remplissage blanc
    final extra = (value - 1.0).clamp(0.0, 1.0); // >100 % : 2e couche jaune
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      builder: (_, t, child) => Opacity(opacity: t, child: child),
      child: Container(
        width: 240,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              color: extra > 0 ? Colors.amber : Colors.white,
              size: 20,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: SizedBox(
                  height: 6,
                  child: Stack(
                    children: [
                      Container(color: Colors.white24),
                      FractionallySizedBox(
                        widthFactor: base,
                        alignment: Alignment.centerLeft,
                        child: Container(color: Colors.white),
                      ),
                      // 2e remplissage jaune par-dessus (volume > 100 %)
                      if (extra > 0)
                        FractionallySizedBox(
                          widthFactor: extra,
                          alignment: Alignment.centerLeft,
                          child: Container(color: Colors.amber),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 40,
              child: Text(
                '${(value * 100).round()}%',
                textAlign: TextAlign.right,
                style: TextStyle(
                  color: extra > 0 ? Colors.amber : Colors.white70,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSeekSwipeHUD() {
    final pos = _horizSeekStartPos + Duration(seconds: _horizSeekDelta);
    final dur = _realDuration;
    final clamped = pos < Duration.zero
        ? Duration.zero
        : (pos > dur ? dur : pos);
    final sign = _horizSeekDelta >= 0 ? '+' : '';
    // Pilule minimale centrée au-dessus de la barre de progression
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            _horizSeekDelta >= 0 ? Broken.forward : Broken.backward,
            color: Colors.white70,
            size: 15,
          ),
          const SizedBox(width: 6),
          Text(
            '$sign${_horizSeekDelta}s',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 10),
          Text(
            _fmt(clamped),
            style: const TextStyle(color: Colors.white60, fontSize: 13),
          ),
        ],
      ),
    );
  }

  // ── Miniature preview : flux courant + position demandée ───────────────────
  wt.Video? get _currentVideo {
    final vids = widget.loadedVideos;
    for (final v in vids) {
      if (v.quality == (widget.selectedQuality ?? _currentQuality)) return v;
    }
    if (vids.isNotEmpty) return vids.first;
    // Fallback : flux en cours de lecture quand loadedVideos est vide
    // (sinon l'aperçu miniature ne s'affiche jamais).
    try {
      final medias = widget.player.state.playlist.medias;
      if (medias.isNotEmpty) {
        final uri = medias.first.uri.toString();
        if (uri.isNotEmpty) {
          return wt.Video(uri, widget.selectedQuality ?? 'auto', uri);
        }
      }
    } catch (error) {
      AppLogger.log(
        'Ignored error (watch_player_io.dart)',
        logLevel: LogLevel.debug,
        tag: LogTag.watch,
        error: error,
      );
    }
    return null;
  }

  void _requestThumb(double fraction) {
    final dur = widget.player.state.duration;
    final v = _currentVideo;
    if (v == null || dur <= Duration.zero) return;
    _thumbPreview.request(
      url: v.url,
      headers: v.headers,
      position: Duration(milliseconds: (fraction * dur.inMilliseconds).round()),
    );
  }

  // The download action opens the same resolution list as the player quality
  // picker; the selected item is queued through the persistent download manager.
  Future<void> _startDownload() async {
    if (widget.loadedVideos.isEmpty) {
      _playerToast(context.l10n.player_no_source_to_download);
      return;
    }
    setState(() => _downloadPickerMode = true);
    try {
      await showModalBottomSheet<void>(
        context: context,
        backgroundColor: Colors.transparent,
        isScrollControlled: true,
        builder: (_) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: _buildQualityPickerOverlay(),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _downloadPickerMode = false);
    }
  }

  Future<void> _queuePlayerQualityDownload(wt.Video video) async {
    if (_isLocalVideoPath(video.url)) {
      _playerToast(context.l10n.player_already_downloaded);
      return;
    }
    final chapterId = widget.currentChapterId;
    final chapter = chapterId == null ? null : isar.chapters.getSync(chapterId);
    if (chapter == null) {
      _playerToast(context.l10n.player_episode_not_in_library);
      return;
    }
    try {
      final queued = await queueVideoQualityDownload(
        container: ProviderScope.containerOf(context, listen: false),
        chapter: chapter,
        quality: video.quality,
        originalUrl: video.originalUrl,
      );
      if (!mounted) return;
      _playerToast(
        queued
            ? context.l10n.player_download_added(
                _displayVideoQuality(video.quality),
              )
            : context.l10n.player_download_duplicate,
      );
    } catch (error, stackTrace) {
      AppLogger.log(
        'Watch player queue request failed',
        logLevel: LogLevel.warning,
        tag: LogTag.download,
        error: error,
        stackTrace: stackTrace,
      );
      if (mounted) _playerToast(context.l10n.player_queue_failed);
    }
  }

  Widget _buildControlsOverlay() {
    final safeArea = MediaQuery.of(context).padding;
    return Stack(
      children: [
        // Scrim — deliberately NOT hit-testable: a full-screen ColoredBox is
        // opaque and would swallow every tap, so the seek/pause tap zones
        // below this overlay would never receive a double-tap while the
        // controls are visible. Only the real bars/buttons absorb their taps.
        const Positioned.fill(
          child: IgnorePointer(child: ColoredBox(color: Color(0x55000000))),
        ),
        Padding(
          padding: EdgeInsets.only(
            left: safeArea.left,
            right: safeArea.right,
            top: safeArea.top,
            bottom: safeArea.bottom,
          ),
          child: Column(
            children: [
              // The bars are only claimed where their own controls sit: a
              // full-width claim box would cover the whole top and bottom band
              // of the screen, and in landscape those bands are most of the
              // surface. `_claim` defers to its child, so a tap in the empty
              // `Spacer` between two buttons still reaches the tap layer.
              _claim(_buildTopBar(), deferToChild: true),
              Expanded(child: SizedBox.shrink()),
              _claim(_buildBottomSection(), deferToChild: true),
            ],
          ),
        ),
        // Speed picker — expands upward from bottom-right
        if (_showSpeedPicker)
          Positioned(
            bottom: safeArea.bottom + 52,
            right: safeArea.right + 50,
            child: _claim(_buildSpeedPickerOverlay()),
          ),
        // Quality picker — expands upward from bottom-right
        if (_showQualityPicker)
          Positioned(
            bottom: safeArea.bottom + 52,
            right: safeArea.right + 130,
            child: _claim(_buildQualityPickerOverlay()),
          ),
        // Episode list panel — right side
        if (_showEpPanel)
          Positioned.fill(
            child: _claim(_EpisodePanel(
              chapters: widget.chapters,
              currentChapterId: widget.currentChapterId,
              fallbackCoverUrl: widget.fallbackCoverUrl,
              accent: Theme.of(context).primaryColor,
              onTap: (ch) {
                setState(() => _showEpPanel = false);
                widget.onEpisodeTap?.call(ch);
                _resetHideTimer();
              },
              onClose: () {
                setState(() => _showEpPanel = false);
                _resetHideTimer();
              },
            )),
          ),
        // More panel (PLAYit-style) — right side
        if (_showMorePanel)
          Positioned.fill(
            child: _claim(_MorePanel(
              player: widget.player,
              accent: Theme.of(context).primaryColor,
              loopOne: _loopOne,
              loopAll: _loopAll,
              mirrorMode: _mirrorMode,
              nightMode: _nightMode,
              abRepeatOn: _abRepeatOn,
              abStart: _abStart,
              abEnd: _abEnd,
              audioOnly: _audioOnly,
              onLoopOne: (v) {
                setState(() {
                  _loopOne = v;
                  _loopAll = false;
                });
                if (v)
                  widget.player.setPlaylistMode(PlaylistMode.single);
                else
                  widget.player.setPlaylistMode(PlaylistMode.none);
              },
              onLoopAll: (v) {
                setState(() {
                  _loopAll = v;
                  _loopOne = false;
                });
                if (v)
                  widget.player.setPlaylistMode(PlaylistMode.loop);
                else
                  widget.player.setPlaylistMode(PlaylistMode.none);
              },
              onMirror: (v) => setState(() => _mirrorMode = v),
              onNight: (v) => setState(() => _nightMode = v),
              onAbRepeat: (v) => setState(() => _abRepeatOn = v),
              onAbStartSet: () =>
                  setState(() => _abStart = widget.player.state.position),
              onAbEndSet: () =>
                  setState(() => _abEnd = widget.player.state.position),
              onAudioOnly: (v) {
                setState(() => _audioOnly = v);
                if (v)
                  widget.player.setVideoTrack(VideoTrack.no());
                else {
                  final vt = widget.player.state.tracks.video;
                  if (vt.isNotEmpty) widget.player.setVideoTrack(vt.first);
                }
              },
              onClose: () {
                setState(() => _showMorePanel = false);
                _resetHideTimer();
              },
            )),
          ),
        // Night mode overlay
        if (_nightMode)
          IgnorePointer(
            child: Container(color: Colors.orange.withValues(alpha: 0.18)),
          ),
        // Auto Next Episode card (Netflix-style)
        if (_showNextEpCard && widget.onNextEpisode != null)
          Positioned(
            bottom: 80,
            right: 20,
            child: _claim(
              _NextEpCard(
              countdown: _nextEpCountdown,
              accent: Theme.of(context).primaryColor,
              onNow: () {
                _nextEpTimer?.cancel();
                setState(() => _showNextEpCard = false);
                widget.onNextEpisode?.call();
              },
              onCancel: () {
                _nextEpTimer?.cancel();
                setState(() {
                  _showNextEpCard = false;
                  _nextEpTriggered = true;
                });
                _resetHideTimer();
              },
              ),
            ),
          ),

      ],
    );
  }

  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Row(
        children: [
          if (widget.showBackButton)
            IconButton(
              icon: const Icon(
                Broken.arrow_left_2,
                color: Colors.white,
                size: 22,
              ),
              onPressed: () => Navigator.of(context).pop(),
              padding: const EdgeInsets.all(8),
            ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              widget.title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          // Provider chip — the extension currently feeding the stream. Tapping
          // it opens the provider picker, so a slow or wrong catalogue is one
          // tap away from another one, without leaving playback.
          if ((widget.providerLabel ?? '').isNotEmpty &&
              widget.onProviderTap != null)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: GestureDetector(
                onTap: () {
                  widget.onProviderTap!.call();
                  _resetHideTimer();
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.22),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Broken.ranking,
                        color: Colors.white,
                        size: 14,
                      ),
                      const SizedBox(width: 5),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 130),
                        child: Text(
                          widget.providerLabel!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          IconButton(
            icon: const Icon(Broken.subtitle, color: Colors.white70, size: 20),
            onPressed: () {
              _hideTimer?.cancel();
              setState(() {
                _showSubPanel = true;
                _showSpeedPicker = false;
                _showQualityPicker = false;
                _showSettings = false;
              });
            },
            padding: const EdgeInsets.all(8),
          ),
          // Episode list — hidden for movies (single item)
          if (widget.chapters.length > 1)
            IconButton(
              icon: Icon(
                Broken.music_playlist,
                color: _showEpPanel
                    ? Theme.of(context).primaryColor
                    : Colors.white70,
                size: 22,
              ),
              onPressed: () {
                _hideTimer?.cancel();
                setState(() {
                  _showEpPanel = !_showEpPanel;
                  _showSpeedPicker = false;
                  _showQualityPicker = false;
                  _showMorePanel = false;
                });
              },
              padding: const EdgeInsets.all(8),
            ),
          // Réglages (même box glissante que le panneau sous-titres,
          // mais avec les réglages du lecteur dedans)
          IconButton(
            icon: Icon(Broken.setting_2, color: Colors.white, size: 22),
            onPressed: () {
              _hideTimer?.cancel();
              setState(() {
                _showSettings = true;
                _showSubPanel = false;
                _showMorePanel = false;
                _showEpPanel = false;
                _showSpeedPicker = false;
                _showQualityPicker = false;
              });
            },
            padding: const EdgeInsets.all(8),
          ),
        ],
      ),
    );
  }

  Widget _buildLockButton() {
    return GestureDetector(
      onTap: () {
        setState(() {
          _locked = true;
          _showControls = false;
          _showRotationPicker = false;
        });
        _hideTimer?.cancel();
      },
      child: Container(
        padding: const EdgeInsets.all(11),
        decoration: const BoxDecoration(
          color: Colors.black45,
          shape: BoxShape.circle,
        ),
        child: const Icon(Broken.unlock, color: Colors.white, size: 20),
      ),
    );
  }

  Widget _buildBottomSection() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildSeekRow(),
        const SizedBox(height: 2),
        _buildToolbar(),
        const SizedBox(height: 6),
      ],
    );
  }

  Widget _buildSeekRow() {
    return StreamBuilder<Duration>(
      stream: widget.player.stream.position,
      initialData: widget.player.state.position,
      builder: (_, posSnap) {
        final plan = widget.partialPlan;
        final rawDur = widget.player.state.duration;
        final rawPos = posSnap.data ?? Duration.zero;
        // On a partially-downloaded episode mpv's clock is the compressed one
        // (only the fragments present). The UI shows the real episode timeline
        // instead, so the user sees the true length and position.
        final dur = plan == null
            ? rawDur
            : Duration(milliseconds: plan.totalDurationMs);
        final pos = plan == null
            ? rawPos
            : Duration(
                milliseconds: plan.compressedToRealMs(rawPos.inMilliseconds),
              );
        final progress = dur.inMilliseconds > 0
            ? (pos.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0)
            : 0.0;
        // Seek-preview: target position while dragging
        final previewDur = dur.inMilliseconds > 0
            ? Duration(
                milliseconds: (_seekDragValue * dur.inMilliseconds).round(),
              )
            : Duration.zero;

        return LayoutBuilder(
          builder: (_, constraints) {
            // Approx x position of slider thumb (between time labels ~40px each + 12px padding)
            const timeLabelW = 46.0;
            const hPad = 12.0;
            final sliderW = constraints.maxWidth - timeLabelW * 2 - hPad * 2;
            final displayValue = _seekDragging ? _seekDragValue : progress;
            final thumbX = hPad + timeLabelW + displayValue * sliderW;

            return Stack(
              clipBehavior: Clip.none,
              children: [
                Row(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: hPad),
                      child: SizedBox(
                        width: timeLabelW - hPad,
                        child: Text(
                          _fmt(pos),
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 2.5,
                          trackShape: plan == null
                              ? null
                              : _PartialSliderTrackShape(
                                  gapRanges: plan.gapRanges,
                                  totalMs: plan.totalDurationMs,
                                ),
                          thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 6,
                          ),
                          overlayShape: const RoundSliderOverlayShape(
                            overlayRadius: 14,
                          ),
                          activeTrackColor: Theme.of(context).primaryColor,
                          inactiveTrackColor: Colors.white24,
                          secondaryActiveTrackColor: Colors.white54,
                          thumbColor: Colors.white,
                          overlayColor: Colors.white24,
                        ),
                        child: Slider(
                          value: displayValue,
                          secondaryTrackValue: _bufferFrac,
                          onChangeStart: (v) {
                            setState(() => _seekDragging = true);
                            _hideTimer?.cancel();
                            _requestThumb(v);
                          },
                          onChanged: (v) {
                            setState(() => _seekDragValue = v);
                            _requestThumb(v);
                          },
                          onChangeEnd: (v) {
                            _thumbPreview.clearRequest();
                            if (dur.inMilliseconds > 0) {
                              final realTarget = Duration(
                                milliseconds: (v * dur.inMilliseconds).round(),
                              );
                              widget.player.seek(
                                plan == null
                                    ? realTarget
                                    : Duration(
                                        milliseconds: plan
                                            .resolveSeek(
                                              realTarget.inMilliseconds,
                                            )
                                            .compressedMs,
                                      ),
                              );
                            }
                            setState(() => _seekDragging = false);
                            _resetHideTimer();
                          },
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: hPad),
                      child: SizedBox(
                        width: timeLabelW - hPad,
                        child: Text(
                          _fmt(dur),
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                // ── Aperçu miniature + bulle temps (YouTube-style) ────────────
                if (_seekDragging)
                  Positioned(
                    left: (thumbX - 75).clamp(
                      0.0,
                      (constraints.maxWidth - 160).clamp(0.0, double.infinity),
                    ),
                    bottom: 26,
                    child: IgnorePointer(
                      child: ValueListenableBuilder<Uint8List?>(
                        valueListenable: _thumbPreview.frame,
                        builder: (_, frame, _) => Column(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            if (frame != null)
                              Container(
                                margin: const EdgeInsets.only(bottom: 6),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: Colors.white24,
                                    width: 0.8,
                                  ),
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(7),
                                  child: Image.memory(
                                    frame,
                                    width: 150,
                                    height: 84,
                                    fit: BoxFit.cover,
                                    gaplessPlayback: true,
                                  ),
                                ),
                              ),
                            Container(
                              width: 60,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.85),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                _fmt(previewDur),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildToolbar() {
    final speedLabel = _speed == _speed.roundToDouble()
        ? '${_speed.toInt()}x'
        : '${_speed}x';
    final fitLabel = _fitLabel(_fit, context.l10n);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          // Play/Pause
          StreamBuilder<bool>(
            stream: widget.player.stream.playing,
            initialData: widget.player.state.playing,
            builder: (_, snap) => IconButton(
              icon: Icon(
                (snap.data ?? false) ? Broken.pause : Broken.play,
                color: Colors.white,
                size: 24,
              ),
              onPressed: () {
                widget.player.playOrPause();
                _resetHideTimer();
              },
              padding: const EdgeInsets.all(4),
              constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
            ),
          ),
          // Previous episode
          IconButton(
            icon: Icon(
              Broken.previous,
              color: widget.onPrevEpisode != null
                  ? Colors.white70
                  : Colors.white24,
              size: 24,
            ),
            onPressed: widget.onPrevEpisode != null
                ? () {
                    widget.onPrevEpisode!();
                    _resetHideTimer();
                  }
                : null,
            padding: const EdgeInsets.all(4),
            constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
          ),
          // Next episode. A 2 s press-and-hold skips the whole title and jumps
          // to the next library entry — the same target the button falls back
          // to when this title has no further downloaded episode.
          _NextEpisodeButton(
            onTap: widget.onNextEpisode == null
                ? null
                : () {
                    widget.onNextEpisode!();
                    _resetHideTimer();
                  },
            onHold: widget.onNextEntry,
            onHoldFired: _resetHideTimer,
            color: widget.onNextEpisode != null || widget.onNextEntry != null
                ? Colors.white70
                : Colors.white24,
            showHoldProgress: true,
          ),
          const Spacer(),
          // Fit (cycle through modes)
          _ToolbarChip(icon: Broken.crop, label: fitLabel, onTap: _toggleFit),
          // Quality picker chip
          _ToolbarChip(
            icon: Icons.hd_outlined,
            label: _qualityLabel(),
            active: _showQualityPicker,
            onTap: () {
              _hideTimer?.cancel();
              setState(() {
                _showQualityPicker = !_showQualityPicker;
                _showSpeedPicker = false;
              });
            },
          ),
          const SizedBox(width: 8),
          // Speed chip — vertical picker
          _ToolbarChip(
            label: speedLabel,
            active: _showSpeedPicker,
            onTap: () {
              _hideTimer?.cancel();
              setState(() {
                _showSpeedPicker = !_showSpeedPicker;
                _showQualityPicker = false;
              });
            },
          ),
          const SizedBox(width: 8),
          // Fullscreen exit
          if (widget.showBackButton)
            IconButton(
              icon: const Icon(
                Icons.fullscreen_exit,
                color: Colors.white,
                size: 22,
              ),
              onPressed: () => Navigator.of(context).pop(),
              padding: const EdgeInsets.all(4),
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            ),
        ],
      ),
    );
  }

  // ─── Speed picker — vertical list expanding upward ─────────────────────────
  Widget _buildSpeedPickerOverlay() {
    final speeds = _kAllSpeeds.reversed.toList();
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      builder: (_, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 12 * (1 - t)),
          child: child,
        ),
      ),
      child: Container(
        constraints: const BoxConstraints(maxHeight: 320),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.88),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white12, width: 0.7),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
              child: Text(
                context.l10n.player_speed_short,
                style: const TextStyle(
                  color: Colors.white54,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const Divider(height: 1, color: Colors.white12),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: speeds.map((s) {
                    final sel = s == _speed;
                    final label = s == s.roundToDouble()
                        ? '${s.toInt()}x'
                        : '${s}x';
                    return GestureDetector(
                      onTap: () {
                        setState(() {
                          _speed = s;
                          _showSpeedPicker = false;
                        });
                        widget.player.setRate(s);
                        _resetHideTimer();
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 120),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 11,
                        ),
                        color: sel
                            ? Colors.white.withValues(alpha: 0.10)
                            : Colors.transparent,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 48,
                              child: Text(
                                label,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: sel ? Colors.white : Colors.white70,
                                  fontSize: 14,
                                  fontWeight: sel
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                ),
                              ),
                            ),
                            if (sel) ...[
                              const SizedBox(width: 8),
                              Icon(
                                Icons.check_rounded,
                                color: Theme.of(context).primaryColor,
                                size: 14,
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }

  // ─── Quality label for chip ────────────────────────────────────────────────
  String _qualityLabel() {
    if (_currentQuality != null && _currentQuality!.isNotEmpty)
      return _displayVideoQuality(_currentQuality!);
    if (widget.loadedVideos.isNotEmpty)
      return _displayVideoQuality(widget.loadedVideos.first.quality);
    return context.l10n.player_quality_label;
  }

  // ─── Quality picker — uses loadedVideos from parent ────────────────────────
  Widget _buildQualityPickerOverlay() {
    final all = widget.loadedVideos;
    // A source that ships several audio languages exposes them on the rendition
    // labels (`720p VF` / `720p VOSTFR`). Filtering here keeps the quality list
    // short instead of showing the same resolution once per language.
    final languages = <String>[
      for (final v in all)
        if (downloaded_video_preference.videoLanguageOf(v.quality)
            case final lang?)
          lang,
    ].toSet().toList()..sort();
    final videos = languages.length > 1 && _pickerLanguage != null
        ? all
              .where(
                (v) =>
                    downloaded_video_preference.videoLanguageOf(v.quality) ==
                    _pickerLanguage,
              )
              .toList()
        : all;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      builder: (_, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 12 * (1 - t)),
          child: child,
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 320),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.88),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white12, width: 0.7),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                child: Text(
                  _downloadPickerMode
                      ? context.l10n.player_download_quality
                      : context.l10n.player_quality_label,
                  style: TextStyle(
                    color: Colors.white54,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const Divider(height: 1, color: Colors.white12),
              if (languages.length > 1)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: languages.map((lang) {
                      final sel = _pickerLanguage == lang;
                      return GestureDetector(
                        onTap: () =>
                            setState(() => _pickerLanguage = sel ? null : lang),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: sel
                                ? Theme.of(
                                    context,
                                  ).primaryColor.withValues(alpha: 0.22)
                                : Colors.white10,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: sel
                                  ? Theme.of(context).primaryColor
                                  : Colors.white24,
                              width: 0.8,
                            ),
                          ),
                          child: Text(
                            lang,
                            style: TextStyle(
                              color: sel
                                  ? Theme.of(context).primaryColor
                                  : Colors.white,
                              fontSize: 12,
                              fontWeight: sel
                                  ? FontWeight.bold
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              if (videos.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 14,
                  ),
                  child: Text(
                    context.l10n.player_no_quality,
                    style: const TextStyle(color: Colors.white54, fontSize: 13),
                  ),
                )
              else
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: videos.map((v) {
                        final isCurrent = _currentQuality == v.quality;
                        return GestureDetector(
                          onTap: () async {
                            if (_downloadPickerMode) {
                              Navigator.of(context).pop();
                              await _queuePlayerQualityDownload(v);
                              return;
                            }
                            _currentQuality = v.quality;
                            final qualityToast = context.l10n
                                .player_quality_toast(
                                  _displayVideoQuality(v.quality),
                                );
                            setState(() => _showQualityPicker = false);
                            _resetHideTimer();
                            if (widget.onSwitchQuality != null)
                              await widget.onSwitchQuality!(v);
                            _playerToast(qualityToast);
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 120),
                            color: isCurrent
                                ? Colors.white.withValues(alpha: 0.10)
                                : Colors.transparent,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 11,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  width: 110,
                                  child: Text(
                                    _displayVideoRendition(v.quality),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: isCurrent
                                          ? Theme.of(context).primaryColor
                                          : Colors.white,
                                      fontSize: 14,
                                      fontWeight: isCurrent
                                          ? FontWeight.bold
                                          : FontWeight.w500,
                                    ),
                                  ),
                                ),
                                if (_isLocalVideoPath(v.url))
                                  const Icon(
                                    Icons.download_done_rounded,
                                    color: Colors.white70,
                                    size: 14,
                                  )
                                else if (isCurrent)
                                  Icon(
                                    Icons.check_rounded,
                                    color: Theme.of(context).primaryColor,
                                    size: 14,
                                  ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
              const SizedBox(height: 4),
            ],
          ),
        ),
      ),
    );
  }

  // ─── Open settings sheet ────────────────────────────────────────────────────
  void _openSettings([int initialTab = 0]) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1C1C1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => _FullscreenSettingsSheet(
        player: widget.player,
        accent: Theme.of(context).primaryColor,
        initialTab: initialTab,
        seekSeconds: _seekSeconds,
        onSeekSeconds: (s) => setState(() => _seekSeconds = s),
        fit: _fit,
        onFit: (f) {
          setState(() => _fit = f);
          widget.fitNotifier?.value = f;
        },
      ),
    ).then((_) => _resetHideTimer());
  }

  // ─── Mute button ────────────────────────────────────────────────────────────
  Widget _buildMuteButton() {
    return GestureDetector(
      onTap: () {
        setState(() => _muted = !_muted);
        widget.player.setVolume(_muted ? 0 : _volume * 100);
      },
      child: Container(
        padding: const EdgeInsets.all(11),
        decoration: const BoxDecoration(
          color: Colors.black45,
          shape: BoxShape.circle,
        ),
        child: Icon(
          _muted ? Broken.volume_slash : Broken.volume_high,
          color: Colors.white,
          size: 20,
        ),
      ),
    );
  }

  // ─── Circle icon button (right side) ────────────────────────────────────────
  Widget _buildIconCircle({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    VoidCallback? onTapDown,
  }) {
    return GestureDetector(
      onTap: onTap,
      onTapDown: onTapDown == null ? null : (_) => onTapDown(),
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.black45,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: Colors.white, size: 20),
      ),
    );
  }
}

// ─── Audio track label helper ─────────────────────────────────────────────────

String _audioTrackLabel(AudioTrack t, int index, AppLocalizations l10n) {
  if (t.id == 'no' || t.id == '-1') return l10n.player_track_none;
  if (t.title?.isNotEmpty == true) return t.title!;
  final lang = t.language?.toLowerCase() ?? '';
  if (lang.isNotEmpty) {
    // kLanguageNames already carries the name in every UI language; the
    // fallback keeps unknown tags readable as their ISO code.
    return localizedLanguageLabel(lang, l10n.localeName);
  }
  return l10n.player_track_n(index + 1);
}

// ─── Toolbar chip button ───────────────────────────────────────────────────────

/// The "next episode" button, with a deliberate 2 s press-and-hold.
///
/// `GestureDetector.onLongPress` fires at [kLongPressTimeout] (500 ms), which is
/// inside the range of a normal "press the button and let go", so the button
/// jumped to the next library entry on an ordinary tap-and-hold. The hold is
/// timed explicitly, and the release that ends a completed hold is swallowed so
/// it cannot also advance to the next episode.
class _NextEpisodeButton extends StatefulWidget {
  const _NextEpisodeButton({
    this.onTap,
    this.onHold,
    this.onHoldFired,
    this.color = Colors.white70,
    this.size = 24,
    this.showHoldProgress = false,
  });

  final VoidCallback? onTap;
  final VoidCallback? onHold;
  final VoidCallback? onHoldFired;
  final Color color;
  final double size;

  /// Draws the 2 s countdown ring while the button is held, so the user can see
  /// how far the "skip the whole title" gesture has progressed.
  final bool showHoldProgress;

  @override
  State<_NextEpisodeButton> createState() => _NextEpisodeButtonState();
}

class _NextEpisodeButtonState extends State<_NextEpisodeButton>
    with SingleTickerProviderStateMixin {
  static const _holdDuration = Duration(seconds: 2);

  late final AnimationController _hold = AnimationController(
    vsync: this,
    duration: _holdDuration,
  )..addStatusListener((status) {
    if (status != AnimationStatus.completed) return;
    _holdFired = true;
    widget.onHold?.call();
    widget.onHoldFired?.call();
  });

  bool _holdFired = false;

  @override
  void dispose() {
    _hold.dispose();
    super.dispose();
  }

  void _startHold() {
    if (widget.onHold == null) return;
    _holdFired = false;
    _hold.forward(from: 0);
  }

  void _cancelHold() {
    _hold.stop();
    // A hold that never completed must not leave the ring half-drawn.
    _hold.value = 0;
  }

  void _handleTap() {
    if (_holdFired) {
      _holdFired = false;
      return;
    }
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final icon = Icon(Broken.next, color: widget.color, size: widget.size);
    return Listener(
      onPointerDown: (_) => _startHold(),
      onPointerUp: (_) => _cancelHold(),
      onPointerCancel: (_) => _cancelHold(),
      child: IconButton(
        icon: widget.showHoldProgress && widget.onHold != null
            ? AnimatedBuilder(
                animation: _hold,
                builder: (_, _) => Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: widget.size + 10,
                      height: widget.size + 10,
                      child: CircularProgressIndicator(
                        value: _hold.value,
                        strokeWidth: 2,
                        color: widget.color,
                        backgroundColor: Colors.transparent,
                      ),
                    ),
                    icon,
                  ],
                ),
              )
            : icon,
        onPressed: widget.onTap != null || widget.onHold != null
            ? _handleTap
            : null,
        padding: const EdgeInsets.all(4),
        constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
      ),
    );
  }
}

class _ToolbarChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback onTap;
  final bool active;

  const _ToolbarChip({
    required this.label,
    this.icon,
    required this.onTap,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).primaryColor;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: active ? accent.withValues(alpha: 0.18) : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: active ? accent.withValues(alpha: 0.65) : Colors.transparent,
            width: 0.7,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, color: active ? accent : Colors.white60, size: 14),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TextStyle(
                color: active ? accent : Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Fullscreen settings sheet (PLAYit-style) ─────────────────────────────────

class _FullscreenSettingsSheet extends ConsumerStatefulWidget {
  final Player player;
  final Color accent;
  final int initialTab;
  final int seekSeconds;
  final ValueChanged<int> onSeekSeconds;
  final BoxFit fit;
  final ValueChanged<BoxFit> onFit;

  const _FullscreenSettingsSheet({
    required this.player,
    required this.accent,
    required this.initialTab,
    required this.seekSeconds,
    required this.onSeekSeconds,
    required this.fit,
    required this.onFit,
  });

  @override
  ConsumerState<_FullscreenSettingsSheet> createState() =>
      _FullscreenSettingsSheetState();
}

class _FullscreenSettingsSheetState
    extends ConsumerState<_FullscreenSettingsSheet>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  late int _seekSeconds;
  late BoxFit _fit;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(
      length: 3,
      vsync: this,
      initialIndex: widget.initialTab,
    );
    _seekSeconds = widget.seekSeconds;
    _fit = widget.fit;
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const seekOptions = [5, 10, 15, 30, 60];
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Handle bar
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFF8E8E93),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 10),
            TabBar(
              controller: _tabCtrl,
              indicatorColor: widget.accent,
              labelColor: Colors.white,
              unselectedLabelColor: const Color(0xFF8E8E93),
              tabs: [
                Tab(text: context.l10n.player_tab_playback),
                Tab(text: context.l10n.player_tab_audio),
                Tab(text: context.l10n.player_tab_subtitles),
              ],
            ),
            SizedBox(
              height: 260,
              child: TabBarView(
                controller: _tabCtrl,
                children: [
                  // ── Lecture tab ──────────────────────────────────────────
                  ListView(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    children: [
                      Text(
                        context.l10n.player_seek_interval,
                        style: TextStyle(
                          color: Color(0xFF8E8E93),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: seekOptions.map((s) {
                          final sel = s == _seekSeconds;
                          return GestureDetector(
                            onTap: () {
                              setState(() => _seekSeconds = s);
                              widget.onSeekSeconds(s);
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 150),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: sel
                                    ? widget.accent
                                    : const Color(0xFF2C2C2E),
                                borderRadius: BorderRadius.circular(10),
                                border: sel
                                    ? null
                                    : Border.all(
                                        color: const Color(0xFF3A3A3C),
                                        width: 0.8,
                                      ),
                              ),
                              child: Text(
                                '${s}s',
                                style: TextStyle(
                                  color: sel
                                      ? Colors.white
                                      : const Color(0xFF8E8E93),
                                  fontSize: 13,
                                  fontWeight: sel
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        context.l10n.player_video_adjust,
                        style: TextStyle(
                          color: Color(0xFF8E8E93),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _kFitCycle.map((f) {
                          final lbl = _fitLabel(f, context.l10n);
                          return _FitOption(
                            label: lbl,
                            fit: f,
                            currentFit: _fit,
                            accent: widget.accent,
                            onTap: () {
                              setState(() => _fit = f);
                              widget.onFit(f);
                              _playerToast(lbl);
                            },
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                  // ── Audio tab ────────────────────────────────────────────
                  StreamBuilder(
                    stream: widget.player.stream.tracks,
                    initialData: widget.player.state.tracks,
                    builder: (_, snap) {
                      final tracks = snap.data?.audio ?? [];
                      if (tracks.isEmpty) {
                        return Center(
                          child: Text(
                            context.l10n.player_no_audio_track,
                            style: const TextStyle(color: Colors.white54),
                          ),
                        );
                      }
                      return ListView.builder(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: tracks.length,
                        itemBuilder: (_, i) {
                          final t = tracks[i];
                          final sel = widget.player.state.track.audio == t;
                          return ListTile(
                            dense: true,
                            title: Text(
                              t.language ??
                                  t.title ??
                                  context.l10n.player_track_n(i + 1),
                              style: TextStyle(
                                color: sel ? Colors.white : Colors.white70,
                                fontSize: 13,
                              ),
                            ),
                            trailing: sel
                                ? Icon(
                                    Icons.check_rounded,
                                    color: widget.accent,
                                    size: 16,
                                  )
                                : null,
                            onTap: () {
                              widget.player.setAudioTrack(t);
                              setState(() {});
                            },
                          );
                        },
                      );
                    },
                  ),
                  // ── Sous-titres tab ──────────────────────────────────────
                  StreamBuilder(
                    stream: widget.player.stream.tracks,
                    initialData: widget.player.state.tracks,
                    builder: (_, snap) {
                      final tracks = filterSubtitleTracksByPrefs(
                        ref,
                        snap.data?.subtitle ?? const <SubtitleTrack>[],
                      );
                      if (tracks.isEmpty) {
                        return Center(
                          child: Text(
                            context.l10n.player_no_subtitle,
                            style: const TextStyle(color: Colors.white54),
                          ),
                        );
                      }
                      return ListView.builder(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: tracks.length,
                        itemBuilder: (_, i) {
                          final t = tracks[i];
                          final sel = widget.player.state.track.subtitle == t;
                          return ListTile(
                            dense: true,
                            title: Text(
                              t.language ??
                                  t.title ??
                                  (i == 0
                                      ? context.l10n.player_disabled
                                      : context.l10n.player_subtitle_n(i)),
                              style: TextStyle(
                                color: sel ? Colors.white : Colors.white70,
                                fontSize: 13,
                              ),
                            ),
                            trailing: sel
                                ? Icon(
                                    Icons.check_rounded,
                                    color: widget.accent,
                                    size: 16,
                                  )
                                : null,
                            onTap: () {
                              widget.player.setSubtitleTrack(t);
                              setState(() {});
                            },
                          );
                        },
                      );
                    },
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

class _FitOption extends StatelessWidget {
  final String label;
  final BoxFit fit;
  final BoxFit currentFit;
  final Color accent;
  final VoidCallback onTap;

  const _FitOption({
    required this.label,
    required this.fit,
    required this.currentFit,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final sel = fit == currentFit;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        decoration: BoxDecoration(
          color: sel ? accent : const Color(0xFF2C2C2E),
          borderRadius: BorderRadius.circular(10),
          border: sel
              ? null
              : Border.all(color: const Color(0xFF3A3A3C), width: 0.8),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: sel ? Colors.white : const Color(0xFF8E8E93),
            fontSize: 13,
            fontWeight: sel ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }
}

// ─── Settings panel — slides from right (Audio + Sous-titre side by side) ─────

class _SettingsPanel extends ConsumerStatefulWidget {
  final Player player;
  final Color accent;
  final VoidCallback onClose;
  final Future<void> Function()? onDownload;

  const _SettingsPanel({
    required this.player,
    required this.accent,
    required this.onClose,
    this.onDownload,
  });

  @override
  ConsumerState<_SettingsPanel> createState() => _SettingsPanelState();
}

class _SettingsPanelState extends ConsumerState<_SettingsPanel> {
  bool _bilingual = false;
  double _subDelay = 0.0;
  bool _subBoldBox = false;
  double _subFontSize = 24;
  static const Color _kBlue = Color(0xFF2E6CEF);

  /// Filters the player's subtitle tracks through the user's preferred /
  /// excluded language lists (Paramètres → Lecteur → Sous-titres).
  List<SubtitleTrack> _filterSubtitleTracks(List<SubtitleTrack> tracks) =>
      filterSubtitleTracksByPrefs(ref, tracks);

  /// Bilingual subtitles: play a second subtitle track via mpv `secondary-sid`.
  void _applyBilingual() {
    final plat = widget.player.platform as dynamic;
    try {
      if (_bilingual) {
        final cur = widget.player.state.track.subtitle;
        final others = widget.player.state.tracks.subtitle
            .where((t) => t.id != 'no' && t.id != '-1' && t.id != cur.id)
            .toList();
        if (others.isNotEmpty) {
          plat.setProperty('secondary-sid', others.first.id);
        } else {
          _bilingual = false; // nothing to pair with
        }
      } else {
        plat.setProperty('secondary-sid', 'no');
      }
    } catch (error) {
      AppLogger.log(
        'Ignored error (watch_player_io.dart)',
        logLevel: LogLevel.debug,
        tag: LogTag.watch,
        error: error,
      );
    }
  }

  /// Apply subtitle styling via mpv properties.
  void _applySubStyle() {
    final plat = widget.player.platform as dynamic;
    try {
      plat.setProperty('sub-font-size', _subFontSize.round().toString());
      plat.setProperty('sub-border-style', _subBoldBox ? '3' : '1');
      plat.setProperty(
        'sub-back-color',
        _subBoldBox ? '&H80000000' : '&H00000000',
      );
      plat.setProperty('sub-shadow', '0');
    } catch (error) {
      AppLogger.log(
        'Ignored error (watch_player_io.dart)',
        logLevel: LogLevel.debug,
        tag: LogTag.watch,
        error: error,
      );
    }
  }

  Widget _subSizeBtn(IconData icon, double delta) {
    return GestureDetector(
      onTap: () {
        setState(() => _subFontSize = (_subFontSize + delta).clamp(14.0, 64.0));
        _applySubStyle();
      },
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: Colors.white12,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Icon(icon, color: Colors.white, size: 14),
      ),
    );
  }

  Widget _styleChip(String label, bool selected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? widget.accent.withValues(alpha: 0.2)
              : Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? widget.accent : Colors.white12),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? widget.accent : Colors.white70,
            fontSize: 12,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final audioTracks = widget.player.state.tracks.audio;
    final subTracks = _filterSubtitleTracks(
      widget.player.state.tracks.subtitle,
    );
    final curAudio = widget.player.state.track.audio;
    final curSub = widget.player.state.track.subtitle;

    final screenH = MediaQuery.of(context).size.height;
    final safeArea = MediaQuery.of(context).padding;
    final panelW = MediaQuery.of(context).size.width * 0.52;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onClose,
      child: Container(
        color: Colors.transparent,
        alignment: Alignment.topRight,
        padding: EdgeInsets.only(
          top: safeArea.top + 4,
          right: safeArea.right,
          bottom: safeArea.bottom + 4,
        ),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {},
          child: TweenAnimationBuilder<Offset>(
            tween: Tween(begin: const Offset(1.0, 0.0), end: Offset.zero),
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            builder: (_, offset, child) => Transform.translate(
              offset: Offset(offset.dx * panelW, offset.dy * screenH),
              child: child,
            ),
            child: ClipRRect(
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(18),
                bottomLeft: Radius.circular(18),
              ),
              child: Container(
                width: panelW,
                constraints: BoxConstraints(maxHeight: screenH * 0.90),
                decoration: const BoxDecoration(
                  color: Color(0xD1000000),
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(18),
                    bottomLeft: Radius.circular(18),
                  ),
                ),
                child: SafeArea(
                  child: Column(
                    children: [
                      // Header: Audio | Sous-titre + toggle
                      Container(
                        padding: const EdgeInsets.fromLTRB(0, 12, 0, 10),
                        decoration: const BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                              color: Colors.white24,
                              width: 0.8,
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(left: 16),
                                child: Text(
                                  context.l10n.player_tab_audio,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                            Container(
                              width: 0.8,
                              height: 20,
                              color: Colors.white24,
                            ),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                child: Row(
                                  children: [
                                    Text(
                                      context.l10n.player_tab_subtitles,
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const Spacer(),
                                    Transform.scale(
                                      scale: 0.75,
                                      child: Switch(
                                        value:
                                            curSub.id != 'no' &&
                                            curSub.id != '-1',
                                        onChanged: (v) {
                                          if (!v) {
                                            widget.player.setSubtitleTrack(
                                              SubtitleTrack.no(),
                                            );
                                          } else {
                                            final t = subTracks.firstWhere(
                                              (t) =>
                                                  t.id != 'no' && t.id != '-1',
                                              orElse: () => subTracks.first,
                                            );
                                            widget.player.setSubtitleTrack(t);
                                          }
                                          setState(() {});
                                        },
                                        thumbColor:
                                            WidgetStateProperty.resolveWith(
                                              (states) =>
                                                  states.contains(
                                                    WidgetState.selected,
                                                  )
                                                  ? _kBlue
                                                  : Colors.white70,
                                            ),
                                        trackColor:
                                            WidgetStateProperty.resolveWith(
                                              (states) =>
                                                  states.contains(
                                                    WidgetState.selected,
                                                  )
                                                  ? _kBlue.withValues(
                                                      alpha: 0.85,
                                                    )
                                                  : Colors.white24,
                                            ),
                                        overlayColor: WidgetStateProperty.all(
                                          Colors.transparent,
                                        ),
                                        materialTapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Content: two columns
                      Expanded(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Audio column
                            Expanded(
                              child: ListView(
                                padding: EdgeInsets.zero,
                                children: [
                                  if (audioTracks.isEmpty)
                                    Padding(
                                      padding: const EdgeInsets.all(16),
                                      child: Text(
                                        context.l10n.player_no_track,
                                        style: const TextStyle(
                                          color: Colors.white54,
                                          fontSize: 12,
                                        ),
                                      ),
                                    )
                                  else
                                    ...audioTracks.map((t) {
                                      final sel = t.id == curAudio.id;
                                      final label = t.title?.isNotEmpty == true
                                          ? t.title!
                                          : (t.language?.isNotEmpty == true
                                                ? t.language!
                                                : context.l10n.player_track_n(
                                                    t.id,
                                                  ));
                                      return _TrackTile(
                                        label: label,
                                        selected: sel,
                                        accent: widget.accent,
                                        onTap: () {
                                          widget.player.setAudioTrack(t);
                                          setState(() {});
                                        },
                                      );
                                    }),
                                ],
                              ),
                            ),
                            Container(width: 0.8, color: Colors.white12),

                            // Subtitle column
                            Expanded(
                              child: ListView(
                                padding: EdgeInsets.zero,
                                children: [
                                  // Bilingue toggle
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      12,
                                      10,
                                      4,
                                      4,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            context.l10n.player_bilingual,
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 13,
                                            ),
                                          ),
                                        ),
                                        Transform.scale(
                                          scale: 0.75,
                                          child: Switch(
                                            value: _bilingual,
                                            onChanged: (v) {
                                              setState(() => _bilingual = v);
                                              _applyBilingual();
                                            },
                                            activeThumbColor: _kBlue,
                                            activeTrackColor: _kBlue,
                                            materialTapTargetSize:
                                                MaterialTapTargetSize
                                                    .shrinkWrap,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Container(height: 0.6, color: Colors.white12),
                                  if (subTracks.isEmpty)
                                    Padding(
                                      padding: const EdgeInsets.all(16),
                                      child: Text(
                                        context.l10n.player_no_subtitle,
                                        style: const TextStyle(
                                          color: Colors.white54,
                                          fontSize: 12,
                                        ),
                                      ),
                                    )
                                  else ...[
                                    _TrackTile(
                                      label: context.l10n.player_disable,
                                      selected:
                                          curSub.id == 'no' ||
                                          curSub.id == '-1',
                                      accent: widget.accent,
                                      onTap: () {
                                        widget.player.setSubtitleTrack(
                                          SubtitleTrack.no(),
                                        );
                                        setState(() {});
                                      },
                                    ),
                                    ...subTracks
                                        .where(
                                          (t) => t.id != 'no' && t.id != '-1',
                                        )
                                        .map((t) {
                                          final sel = t.id == curSub.id;
                                          final label =
                                              t.title?.isNotEmpty == true
                                              ? t.title!
                                              : (t.language?.isNotEmpty == true
                                                    ? t.language!
                                                    : context.l10n.player_sub_n(
                                                        t.id,
                                                      ));
                                          return _TrackTile(
                                            label: label,
                                            selected: sel,
                                            accent: widget.accent,
                                            onTap: () {
                                              widget.player.setSubtitleTrack(t);
                                              if (_bilingual) _applyBilingual();
                                              setState(() {});
                                            },
                                          );
                                        }),
                                  ],
                                  Container(height: 0.6, color: Colors.white12),
                                  // Subtitle delay control
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          context.l10n.player_subtitle_offset,
                                          style: const TextStyle(
                                            color: Colors.white70,
                                            fontSize: 11,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Row(
                                          children: [
                                            GestureDetector(
                                              onTap: () {
                                                final newVal = (_subDelay - 0.5)
                                                    .clamp(-10.0, 10.0);
                                                _subDelay = newVal;
                                                setState(() {});
                                                try {
                                                  final plat =
                                                      widget.player.platform
                                                          as dynamic;
                                                  plat.setProperty(
                                                    'sub-delay',
                                                    newVal.toStringAsFixed(1),
                                                  );
                                                } catch (error) {
                                                  AppLogger.log(
                                                    'Ignored error (watch_player_io.dart)',
                                                    logLevel: LogLevel.debug,
                                                    tag: LogTag.watch,
                                                    error: error,
                                                  );
                                                }
                                              },
                                              child: Container(
                                                padding: const EdgeInsets.all(
                                                  6,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: Colors.white12,
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: const Icon(
                                                  Icons.remove_rounded,
                                                  color: Colors.white,
                                                  size: 14,
                                                ),
                                              ),
                                            ),
                                            Expanded(
                                              child: Center(
                                                child: Text(
                                                  '${_subDelay >= 0 ? '+' : ''}${_subDelay.toStringAsFixed(1)}s',
                                                  style: TextStyle(
                                                    color: _subDelay != 0
                                                        ? widget.accent
                                                        : Colors.white54,
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ),
                                            ),
                                            GestureDetector(
                                              onTap: () {
                                                final newVal = (_subDelay + 0.5)
                                                    .clamp(-10.0, 10.0);
                                                _subDelay = newVal;
                                                setState(() {});
                                                try {
                                                  final plat =
                                                      widget.player.platform
                                                          as dynamic;
                                                  plat.setProperty(
                                                    'sub-delay',
                                                    newVal.toStringAsFixed(1),
                                                  );
                                                } catch (error) {
                                                  AppLogger.log(
                                                    'Ignored error (watch_player_io.dart)',
                                                    logLevel: LogLevel.debug,
                                                    tag: LogTag.watch,
                                                    error: error,
                                                  );
                                                }
                                              },
                                              child: Container(
                                                padding: const EdgeInsets.all(
                                                  6,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: Colors.white12,
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: const Icon(
                                                  Icons.add_rounded,
                                                  color: Colors.white,
                                                  size: 14,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  Container(height: 0.6, color: Colors.white12),
                                  Container(height: 0.6, color: Colors.white12),
                                  // ── Style des sous-titres ──────────────────────────────
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          context.l10n.player_subtitle_style,
                                          style: TextStyle(
                                            color: Colors.white54,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Row(
                                          children: [
                                            _styleChip(
                                              context.l10n.player_style_outline,
                                              !_subBoldBox,
                                              () {
                                                setState(
                                                  () => _subBoldBox = false,
                                                );
                                                _applySubStyle();
                                              },
                                            ),
                                            const SizedBox(width: 8),
                                            _styleChip(
                                              context
                                                  .l10n
                                                  .player_style_background,
                                              _subBoldBox,
                                              () {
                                                setState(
                                                  () => _subBoldBox = true,
                                                );
                                                _applySubStyle();
                                              },
                                            ),
                                            const Spacer(),
                                            _subSizeBtn(
                                              Icons.remove_rounded,
                                              -2,
                                            ),
                                            Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                  ),
                                              child: Text(
                                                '${_subFontSize.round()}',
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                            _subSizeBtn(Icons.add_rounded, 2),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  Container(height: 0.6, color: Colors.white12),
                                  // ── Langue (pistes audio) — mêmes boxes que le picker ──
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      12,
                                      10,
                                      12,
                                      2,
                                    ),
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        context.l10n.player_language,
                                        style: const TextStyle(
                                          color: Colors.white54,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      12,
                                      6,
                                      12,
                                      10,
                                    ),
                                    child: Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: widget.player.state.tracks.audio
                                          .asMap()
                                          .entries
                                          .map((e) {
                                            final i = e.key;
                                            final t = e.value;
                                            final sel =
                                                t.id ==
                                                widget
                                                    .player
                                                    .state
                                                    .track
                                                    .audio
                                                    .id;
                                            return GestureDetector(
                                              onTap: () {
                                                widget.player.setAudioTrack(t);
                                                setState(() {});
                                              },
                                              child: AnimatedContainer(
                                                duration: const Duration(
                                                  milliseconds: 120,
                                                ),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 12,
                                                      vertical: 7,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: sel
                                                      ? widget.accent
                                                            .withValues(
                                                              alpha: 0.2,
                                                            )
                                                      : Colors.white.withValues(
                                                          alpha: 0.06,
                                                        ),
                                                  borderRadius:
                                                      BorderRadius.circular(20),
                                                  border: Border.all(
                                                    color: sel
                                                        ? widget.accent
                                                        : Colors.white12,
                                                  ),
                                                ),
                                                child: Text(
                                                  _audioTrackLabel(
                                                    t,
                                                    i,
                                                    context.l10n,
                                                  ),
                                                  style: TextStyle(
                                                    color: sel
                                                        ? widget.accent
                                                        : Colors.white70,
                                                    fontSize: 12,
                                                  ),
                                                ),
                                              ),
                                            );
                                          })
                                          .toList(),
                                    ),
                                  ),
                                  Container(height: 0.6, color: Colors.white12),
                                  InkWell(
                                    onTap: () => widget.onDownload?.call(),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 12,
                                      ),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              context.l10n.download,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 13,
                                              ),
                                            ),
                                          ),
                                          const Icon(
                                            Icons.chevron_right_rounded,
                                            color: Colors.white54,
                                            size: 16,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Réglages du lecteur — MÊME box que le panneau sous-titres (copie
// identique : glisse depuis la droite, mêmes coins/couleurs). Contenu adapté
// à Watchtower (pas de décodeur ici) : intervalle de navigation, vitesse,
// ajustement vidéo, boucle et luminosité. ────────────────────────────────────

class _PlayerSettingsPanel extends StatefulWidget {
  final Player player;
  final Color accent;
  final VoidCallback onClose;
  // Null → la section est masquée (l'overlay n'expose pas la valeur).
  final int? seekSeconds;
  final ValueChanged<int>? onSeekSeconds;
  final BoxFit? fit;
  final ValueChanged<BoxFit>? onFit;

  const _PlayerSettingsPanel({
    required this.player,
    required this.accent,
    required this.onClose,
    this.seekSeconds,
    this.onSeekSeconds,
    this.fit,
    this.onFit,
  });

  @override
  State<_PlayerSettingsPanel> createState() => _PlayerSettingsPanelState();
}

class _PlayerSettingsPanelState extends State<_PlayerSettingsPanel> {
  static const List<int> _kSeekChoices = [5, 10, 15, 30, 60];
  static const List<double> _kSpeedChoices = [
    0.25,
    0.5,
    0.75,
    1.0,
    1.25,
    1.5,
    1.75,
    2.0,
  ];
  double _brightness = 0.5;

  @override
  void initState() {
    super.initState();
    // Luminosité actuelle récupérée en tâche de fond (API asynchrone).
    ScreenBrightness().application
        .then((v) {
          if (mounted) {
            setState(() => _brightness = v.clamp(0.0, 1.0));
          }
        })
        .catchError((_) {});
  }

  double get _currentRate => widget.player.state.rate;

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          title,
          style: const TextStyle(
            color: Colors.white54,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? widget.accent.withValues(alpha: 0.2)
              : Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? widget.accent : Colors.white12),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? widget.accent : Colors.white70,
            fontSize: 12,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenH = MediaQuery.of(context).size.height;
    final screenW = MediaQuery.of(context).size.width;
    final safeArea = MediaQuery.of(context).padding;
    // Même box que le panneau sous-titres ; en portrait l'écran est étroit,
    // on élargit légèrement pour que les chips tiennent.
    final panelW = screenW * (screenW < screenH ? 0.62 : 0.52);
    final playlistMode = widget.player.state.playlistMode;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onClose,
      child: Container(
        color: Colors.transparent,
        alignment: Alignment.topRight,
        padding: EdgeInsets.only(
          top: safeArea.top + 4,
          right: safeArea.right,
          bottom: safeArea.bottom + 4,
        ),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {},
          child: TweenAnimationBuilder<Offset>(
            tween: Tween(begin: const Offset(1.0, 0.0), end: Offset.zero),
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            builder: (_, offset, child) => Transform.translate(
              offset: Offset(offset.dx * panelW, offset.dy * screenH),
              child: child,
            ),
            child: ClipRRect(
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(18),
                bottomLeft: Radius.circular(18),
              ),
              child: Container(
                width: panelW,
                constraints: BoxConstraints(maxHeight: screenH * 0.90),
                decoration: const BoxDecoration(
                  color: Color(0xD1000000),
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(18),
                    bottomLeft: Radius.circular(18),
                  ),
                ),
                child: SafeArea(
                  child: Column(
                    children: [
                      // Header — même style que le panneau sous-titres
                      Container(
                        padding: const EdgeInsets.fromLTRB(0, 12, 0, 10),
                        decoration: const BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                              color: Colors.white24,
                              width: 0.8,
                            ),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.only(left: 16),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              context.l10n.player_player_settings,
                              style: TextStyle(
                                color: widget.accent,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: ListView(
                          padding: EdgeInsets.zero,
                          children: [
                            // ── Intervalle de navigation ────────────────
                            if (widget.onSeekSeconds != null) ...[
                              _sectionTitle(context.l10n.player_seek_interval),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  12,
                                  6,
                                  12,
                                  10,
                                ),
                                child: Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: _kSeekChoices.map((sec) {
                                    return _chip(
                                      '${sec}s',
                                      sec == widget.seekSeconds,
                                      () => widget.onSeekSeconds!(sec),
                                    );
                                  }).toList(),
                                ),
                              ),
                              Container(height: 0.6, color: Colors.white12),
                            ],
                            // ── Vitesse de lecture ──────────────────────
                            _sectionTitle(context.l10n.player_speed_title),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                              child: Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: _kSpeedChoices.map((speed) {
                                  final label = speed == speed.roundToDouble()
                                      ? '${speed.toInt()}x'
                                      : '${speed}x';
                                  return _chip(
                                    label,
                                    speed == _currentRate,
                                    () {
                                      setState(() {});
                                      widget.player.setRate(speed);
                                    },
                                  );
                                }).toList(),
                              ),
                            ),
                            Container(height: 0.6, color: Colors.white12),
                            // ── Ajustement vidéo ────────────────────────
                            if (widget.onFit != null && widget.fit != null) ...[
                              _sectionTitle(context.l10n.player_video_adjust),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  12,
                                  6,
                                  12,
                                  10,
                                ),
                                child: Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: _kFitCycle.map((fit) {
                                    return _chip(
                                      _fitLabel(fit, context.l10n),
                                      fit == widget.fit,
                                      () => widget.onFit!(fit),
                                    );
                                  }).toList(),
                                ),
                              ),
                              Container(height: 0.6, color: Colors.white12),
                            ],
                            // ── Boucle ──────────────────────────────────
                            _sectionTitle(context.l10n.player_loop),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                              child: Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  _chip(
                                    context.l10n.player_loop_none,
                                    playlistMode == PlaylistMode.none,
                                    () => setState(() {
                                      widget.player.setPlaylistMode(
                                        PlaylistMode.none,
                                      );
                                    }),
                                  ),
                                  _chip(
                                    context.l10n.player_loop_one,
                                    playlistMode == PlaylistMode.single,
                                    () => setState(() {
                                      widget.player.setPlaylistMode(
                                        PlaylistMode.single,
                                      );
                                    }),
                                  ),
                                  _chip(
                                    context.l10n.player_loop_all,
                                    playlistMode == PlaylistMode.loop,
                                    () => setState(() {
                                      widget.player.setPlaylistMode(
                                        PlaylistMode.loop,
                                      );
                                    }),
                                  ),
                                ],
                              ),
                            ),
                            Container(height: 0.6, color: Colors.white12),
                            // ── Luminosité ──────────────────────────────
                            _sectionTitle(context.l10n.player_brightness),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(12, 2, 16, 14),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.brightness_low_rounded,
                                    color: Colors.white70,
                                    size: 16,
                                  ),
                                  Expanded(
                                    child: SliderTheme(
                                      data: SliderTheme.of(context).copyWith(
                                        trackHeight: 3,
                                        thumbColor: Colors.white,
                                        activeTrackColor: widget.accent,
                                        inactiveTrackColor: Colors.white24,
                                        overlayShape:
                                            const RoundSliderOverlayShape(
                                              overlayRadius: 12,
                                            ),
                                      ),
                                      child: Slider(
                                        value: _brightness,
                                        onChanged: (v) {
                                          setState(() => _brightness = v);
                                          try {
                                            ScreenBrightness()
                                                .setApplicationScreenBrightness(
                                                  v,
                                                );
                                          } catch (error) {
                                            AppLogger.log(
                                              'Ignored error (watch_player_io.dart)',
                                              logLevel: LogLevel.debug,
                                              tag: LogTag.watch,
                                              error: error,
                                            );
                                          }
                                        },
                                      ),
                                    ),
                                  ),
                                  const Icon(
                                    Icons.brightness_high_rounded,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TrackTile extends StatelessWidget {
  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  const _TrackTile({
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: selected ? accent : Colors.white,
                  fontSize: 13,
                ),
              ),
            ),
            if (selected) Icon(Icons.check_rounded, color: accent, size: 16),
          ],
        ),
      ),
    );
  }
}

// ─── Inline controls (portrait banner) — MovieBox layout ─────────────────────
// Layout: [▶ | ─────●───── time | PiP | ⛶]

// ─── Portrait player overlay (with tap-to-toggle controls) ───────────────────

class _PortraitPlayerOverlay extends ConsumerStatefulWidget {
  final Player player;
  final VideoController controller;
  final Color accent;
  final String title;
  final ValueNotifier<bool> seekingNotifier;
  final List<wt.Video> loadedVideos;
  final Future<void> Function(wt.Video)? onSwitchQuality;
  final String? selectedQuality;
  final ValueNotifier<bool>? controlsNotifier;
  final int? currentChapterId;
  final VoidCallback? onPrevEpisode;
  final VoidCallback? onNextEpisode;
  final VoidCallback? onNextEntry;
  final List<Chapter> chapters;
  final void Function(Chapter)? onEpisodeTap;
  final String? coverUrl;

  /// Non-null while a partially-downloaded episode is playing. Drives the
  /// gap-aware progress bar and the seek redirection.
  final PartialPlaybackPlan? partialPlan;

  const _PortraitPlayerOverlay({
    required this.player,
    required this.controller,
    required this.accent,
    required this.title,
    required this.seekingNotifier,
    this.loadedVideos = const [],
    this.onSwitchQuality,
    this.selectedQuality,
    this.controlsNotifier,
    this.currentChapterId,
    this.onPrevEpisode,
    this.onNextEpisode,
    this.onNextEntry,
    this.chapters = const [],
    this.onEpisodeTap,
    this.coverUrl,
    this.partialPlan,
  });

  @override
  ConsumerState<_PortraitPlayerOverlay> createState() =>
      _PortraitPlayerOverlayState();
}

class _PortraitPlayerOverlayState
    extends ConsumerState<_PortraitPlayerOverlay> {
  bool _showControls = true;
  bool _showSettingsPanel = false;
  Timer? _hideTimer;

  /// Set while the last single tap toggled the controls, so a follow-up tap
  /// that turns out to be the second half of a double-tap undoes exactly that
  /// toggle (see [PlayerTapResolver.onTapRevert]).
  bool _tapToggledControls = false;

  // ── Gesture / overlay preferences (mirror the fullscreen overlay) ─────────
  bool _swipeGesturesEnabled = true;
  bool _doubleTapSeekEnabled = true;
  int _seekSeconds = 15;
  bool _doubleTapToPauseEnabled = true;
  bool _gestureOverlayEnabled = true;

  // ── Brightness / Volume swipe ──────────────────────────────────────────────
  double _brightness = 0.5;
  double _volume = 0.5;
  bool _showBrightnessHUD = false;
  bool _showVolumeHUD = false;
  Offset? _dragStartPos;
  Timer? _hudTimer;

  /// Anchors [_toSurface]: see the fullscreen overlay.
  final GlobalKey _surfaceKey = GlobalKey();

  /// Converts a global pointer position into this surface's coordinates.
  ///
  /// Zones are fractions of the surface; a raw pointer x is in screen space and
  /// only matches them when the surface happens to start at the screen edge.
  Offset _toSurface(Offset global) {
    final box = _surfaceKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return global;
    return box.globalToLocal(global);
  }

  // ── Double-tap skip ────────────────────────────────────────────────────────
  // Skip HUD — one burst per double-tap sequence, same as the fullscreen
  // overlay: the label shows the running total, the reveal always replays.
  final _skipBurst = SkipBurst();
  bool _showLeftSkipHUD = false;
  bool _showRightSkipHUD = false;
  Timer? _skipHudTimer;
  // Bumped on every double-tap so the HUD replays its animation (see fullscreen).
  int _skipHudToken = 0;

  /// Size of the surface this overlay covers, captured by the [LayoutBuilder]
  /// in [build]; the tap zones are fractions of it, never of the screen.
  Size? _surfaceSize;
  // Tap / double-tap / hold resolver shared with the fullscreen overlay (see
  // [PlayerTapResolver] for why a raw Listener replaced the GestureDetector).
  late final PlayerTapResolver _tapResolver = PlayerTapResolver(
    onTap: _onTap,
    onTapRevert: _revertTap,
    onDoubleTap: (x) => _dispatchDoubleTap(x),
    // Swipes ride the same pointer stream as the taps for the same reason as in
    // the fullscreen overlay: one slop, so a press is a tap or a swipe, never
    // both and never neither.
    swipeGesturesEnabled: _swipeGesturesEnabled,
    onSwipeStart: _onSwipeStart,
    onSwipeUpdate: _onSwipeUpdate,
    onSwipeEnd: _onSwipeEnd,
    toLocal: _toSurface,
  );

  // ── Horizontal seek (swipe timeline) ─────────────────────────────────────
  double? _horizDragStartX;
  Duration _horizSeekStartPos = Duration.zero;
  int _horizSeekDelta = 0;
  bool _showSeekSwipeHUD = false;
  final _SeekThumbPreview _thumbPreview = _SeekThumbPreview();

  @override
  void initState() {
    super.initState();
    // Immediately sync external notifier so back/aide buttons match initial state
    widget.controlsNotifier?.value = _showControls;
    _swipeGesturesEnabled = ref.read(playerSwipeGesturesProvider);
    _doubleTapSeekEnabled = ref.read(playerDoubleTapSeekProvider);
    _seekSeconds = ref.read(playerDoubleTapSeekSecondsProvider);
    _doubleTapToPauseEnabled = ref.read(playerDoubleTapToPauseProvider);
    _gestureOverlayEnabled = ref.read(playerGestureOverlayProvider);
    _resetHideTimer();
    _initMedia();
  }

  Future<void> _initMedia() async {
    try {
      _brightness = await ScreenBrightness().application;
    } catch (error) {
      AppLogger.log(
        'Ignored error (watch_player_io.dart)',
        logLevel: LogLevel.debug,
        tag: LogTag.watch,
        error: error,
      );
    }
    try {
      // Hide the native OS volume overlay (Android/iOS) — we draw our own
      // in-app volume HUD, so the system one must not appear on top of it.
      VolumeController.instance.showSystemUI = false;
      _volume = await VolumeController.instance.getVolume();
    } catch (error) {
      AppLogger.log(
        'Ignored error (watch_player_io.dart)',
        logLevel: LogLevel.debug,
        tag: LogTag.watch,
        error: error,
      );
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _hudTimer?.cancel();
    _skipHudTimer?.cancel();
    _tapResolver.dispose();
    _thumbPreview.dispose();
    super.dispose();
  }

  void _setVisible(bool v) {
    setState(() => _showControls = v);
    widget.controlsNotifier?.value = v;
  }

  void _resetHideTimer() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) _setVisible(false);
    });
  }

  void _onTap() {
    _tapToggledControls = true;
    _setVisible(!_showControls);
    if (_showControls)
      _resetHideTimer();
    else
      _hideTimer?.cancel();
  }

  /// Undoes [_onTap] when that tap was the first half of a double-tap.
  void _revertTap() {
    if (!_tapToggledControls) return;
    _tapToggledControls = false;
    _setVisible(!_showControls);
    if (_showControls) {
      _resetHideTimer();
    } else {
      _hideTimer?.cancel();
    }
  }

  void _seek(int deltaSeconds) {
    final pos = _realPosition;
    final dur = _realDuration;
    final next = pos + Duration(seconds: deltaSeconds);
    _seekReal(next.isNegative ? Duration.zero : (next > dur ? dur : next));
  }

  /// Real-timeline duration: the full episode length for a partially-downloaded
  /// episode, mpv's own (compressed) duration otherwise.
  Duration get _realDuration {
    final plan = widget.partialPlan;
    return plan == null
        ? widget.player.state.duration
        : Duration(milliseconds: plan.totalDurationMs);
  }

  /// Player position mapped onto the real timeline.
  Duration get _realPosition {
    final plan = widget.partialPlan;
    final pos = widget.player.state.position;
    return plan == null
        ? pos
        : Duration(milliseconds: plan.compressedToRealMs(pos.inMilliseconds));
  }

  /// Seeks to a position on the real timeline, redirecting a position inside a
  /// gap to the next available fragment.
  Future<void> _seekReal(Duration real) async {
    final plan = widget.partialPlan;
    if (plan == null) {
      await widget.player.seek(real);
      return;
    }
    final target = plan.resolveSeek(real.inMilliseconds);
    await widget.player.seek(Duration(milliseconds: target.compressedMs));
  }

  void _handleDoubleTap({required bool isRight}) {
    if (!_doubleTapSeekEnabled) {
      // "Double-tap pour mettre en pause" replaces the seek zones when the
      // seek gestures are switched off.
      if (_doubleTapToPauseEnabled) widget.player.playOrPause();
      return;
    }
    _skipBurst.stepSeconds = _seekSeconds;
    _seek(_skipBurst.add(isRight: isRight));

    _skipHudTimer?.cancel();
    setState(() {
      _skipHudToken++;
      _showLeftSkipHUD = !isRight;
      _showRightSkipHUD = isRight;
    });
    _skipHudTimer = Timer(const Duration(milliseconds: 800), () {
      if (!mounted) return;
      setState(() {
        _showLeftSkipHUD = false;
        _showRightSkipHUD = false;
      });
      _skipBurst.reset();
    });
  }

  // ── Raw-pointer tap / double-tap detection (portrait) ─────────────────────
  // Delegated to [PlayerTapResolver], shared with the fullscreen overlay.

  /// Left 30% seeks back, right 30% seeks forward, the centre toggles
  /// pause/resume (when that gesture is enabled).
  void _dispatchDoubleTap(double x) {
    switch (playerTapZoneAt(x, _surfaceSize?.width ?? 0)) {
      case PlayerTapZone.rewind:
        _handleDoubleTap(isRight: false);
      case PlayerTapZone.forward:
        _handleDoubleTap(isRight: true);
      case PlayerTapZone.pause:
        if (_doubleTapToPauseEnabled) {
          widget.player.playOrPause();
          _resetHideTimer();
        }
      case null:
        break;
    }
  }

  // ── Swipes, driven by [PlayerTapResolver] ─────────────────────────────────
  // One slop decides tap vs swipe, so a press drifting under the resolver's
  // 48 px never becomes a swipe behind the tap's back.

  /// Where the current swipe started; also the brightness (left) / volume
  /// (right) split.
  Offset _swipeOrigin = Offset.zero;

  bool _onSwipeStart(Offset origin, bool horizontal) {
    if (!_swipeGesturesEnabled) return false;
    _swipeOrigin = origin;
    _dragStartPos = origin;
    _hideTimer?.cancel();
    if (horizontal) {
      _horizDragStartX = origin.dx;
      _horizSeekStartPos = _realPosition;
      _horizSeekDelta = 0;
    }
    return true;
  }

  void _onSwipeUpdate(Offset position, Offset delta, bool horizontal) {
    if (horizontal) {
      final startX = _horizDragStartX;
      if (startX == null) return;
      final realDur = _realDuration;
      if (realDur.inSeconds <= 0) return;
      // Vitesse adaptative : ~1/4 de la durée par swipe pleine largeur.
      final width = _surfaceSize?.width ?? MediaQuery.sizeOf(context).width;
      final secondsPerScreen = (realDur.inSeconds / 4).clamp(20.0, 900.0);
      _horizSeekDelta = ((position.dx - startX) / width * secondsPerScreen)
          .round();
      setState(() => _showSeekSwipeHUD = true);
      // Vignette de la position cible (style YouTube)
      final target = _horizSeekStartPos + Duration(seconds: _horizSeekDelta);
      _requestThumb(
        (target.inMilliseconds / realDur.inMilliseconds).clamp(0.0, 1.0),
      );
      return;
    }
    _handleSwipeDrag(_swipeOrigin.dx, delta.dy, _surfaceSize ?? MediaQuery.sizeOf(context));
  }

  void _onSwipeEnd(bool horizontal, bool cancelled) {
    _dragStartPos = null;
    if (horizontal) {
      if (!cancelled && _horizDragStartX != null && _horizSeekDelta != 0) {
        final dur = _realDuration;
        final next = _horizSeekStartPos + Duration(seconds: _horizSeekDelta);
        _seekReal(
          next < Duration.zero ? Duration.zero : (next > dur ? dur : next),
        );
        _tapResolver.suppressPendingTap();
      }
      _horizDragStartX = null;
      _horizSeekDelta = 0;
      setState(() => _showSeekSwipeHUD = false);
      _thumbPreview.clearRequest();
    } else if (_showBrightnessHUD || _showVolumeHUD) {
      _tapResolver.suppressPendingTap();
    }
    _resetHideTimer();
  }

  String _fmtPos(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  // ── Miniature preview (YouTube-style) : flux courant + position ─────
  wt.Video? get _previewVideo {
    final vids = widget.loadedVideos;
    for (final v in vids) {
      if (v.quality == widget.selectedQuality) return v;
    }
    if (vids.isNotEmpty) return vids.first;
    // Fallback : flux en cours de lecture quand loadedVideos est vide
    try {
      final medias = widget.player.state.playlist.medias;
      if (medias.isNotEmpty) {
        final uri = medias.first.uri.toString();
        if (uri.isNotEmpty) {
          return wt.Video(uri, widget.selectedQuality ?? 'auto', uri);
        }
      }
    } catch (error) {
      AppLogger.log(
        'Ignored error (watch_player_io.dart)',
        logLevel: LogLevel.debug,
        tag: LogTag.watch,
        error: error,
      );
    }
    return null;
  }

  void _requestThumb(double fraction) {
    final dur = widget.player.state.duration;
    final v = _previewVideo;
    if (v == null || dur <= Duration.zero) return;
    _thumbPreview.request(
      url: v.url,
      headers: v.headers,
      position: Duration(milliseconds: (fraction * dur.inMilliseconds).round()),
    );
  }

  Widget _buildSeekSwipeHUD() {
    final pos = _horizSeekStartPos + Duration(seconds: _horizSeekDelta);
    final dur = _realDuration;
    final clamped = pos < Duration.zero
        ? Duration.zero
        : (pos > dur ? dur : pos);
    final sign = _horizSeekDelta >= 0 ? '+' : '';
    // Pilule minimale centrée au-dessus de la barre de progression
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            _horizSeekDelta >= 0 ? Broken.forward : Broken.backward,
            color: Colors.white70,
            size: 15,
          ),
          const SizedBox(width: 6),
          Text(
            '$sign${_horizSeekDelta}s',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 10),
          Text(
            _fmtPos(clamped),
            style: const TextStyle(color: Colors.white60, fontSize: 13),
          ),
        ],
      ),
    );
  }

  void _handleSwipeDrag(double startX, double dy, Size size) {
    final isLeft = startX < size.width / 2;
    if (isLeft) {
      final next = (_brightness - dy / size.height * 2.5).clamp(0.0, 1.0);
      _brightness = next;
      try {
        ScreenBrightness().setApplicationScreenBrightness(next);
      } catch (error) {
        AppLogger.log(
          'Ignored error (watch_player_io.dart)',
          logLevel: LogLevel.debug,
          tag: LogTag.watch,
          error: error,
        );
      }
      _hudTimer?.cancel();
      setState(() {
        _showBrightnessHUD = true;
        _showVolumeHUD = false;
      });
      _hudTimer = Timer(const Duration(milliseconds: 1200), () {
        if (mounted) setState(() => _showBrightnessHUD = false);
      });
    } else {
      // Volume — up to 200% (extra gain via player, hardware caps at 100%)
      final next = (_volume - dy / size.height * 2.5).clamp(0.0, 2.0);
      _volume = next;
      try {
        VolumeController.instance.setVolume(next.clamp(0.0, 1.0));
      } catch (error) {
        AppLogger.log(
          'Ignored error (watch_player_io.dart)',
          logLevel: LogLevel.debug,
          tag: LogTag.watch,
          error: error,
        );
      }
      widget.player.setVolume(next * 100);
      _hudTimer?.cancel();
      setState(() {
        _showVolumeHUD = true;
        _showBrightnessHUD = false;
      });
      _hudTimer = Timer(const Duration(milliseconds: 1200), () {
        if (mounted) setState(() => _showVolumeHUD = false);
      });
    }
  }

  // ── Pilule Luminosité/Volume — horizontale, en haut au centre ────────────
  Widget _buildTopMediaHud({required IconData icon, required double value}) {
    final base = value.clamp(0.0, 1.0); // 0→100 % : remplissage blanc
    final extra = (value - 1.0).clamp(0.0, 1.0); // >100 % : 2e couche jaune
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      builder: (_, t, child) => Opacity(opacity: t, child: child),
      child: Container(
        width: 200,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(22),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              color: extra > 0 ? Colors.amber : Colors.white,
              size: 18,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: SizedBox(
                  height: 5,
                  child: Stack(
                    children: [
                      Container(color: Colors.white24),
                      FractionallySizedBox(
                        widthFactor: base,
                        alignment: Alignment.centerLeft,
                        child: Container(color: Colors.white),
                      ),
                      // 2e remplissage jaune par-dessus (volume > 100 %)
                      if (extra > 0)
                        FractionallySizedBox(
                          widthFactor: extra,
                          alignment: Alignment.centerLeft,
                          child: Container(color: Colors.amber),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              '${(value * 100).round()}%',
              style: TextStyle(
                color: extra > 0 ? Colors.amber : Colors.white70,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Skip HUD double-tap — flèches qui s'accumulent : ‹ → ‹‹ → ‹‹‹
  Widget _buildSkipHUD({required bool isRight, required int seconds}) {
    // Re-keyed per double-tap: a fresh State replays `>` → `>>` → `>>+15`
    // from the start every time, instead of resuming mid-animation.
    return PlayerSkipHud(
      key: ValueKey<int>(_skipHudToken),
      isRight: isRight,
      seconds: seconds,
      token: _skipHudToken,
    );
  }

  /// See the fullscreen overlay's `_claim`: marks the press as belonging to a
  /// control, so the translucent tap layer above it does not also seek or
  /// pause the video.
  Widget _claim(Widget child) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) => _tapResolver.claimPointer(e.pointer),
      onPointerUp: (e) => _tapResolver.releasePointer(e.pointer),
      onPointerCancel: (e) => _tapResolver.releasePointer(e.pointer),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Same measurement as the fullscreen overlay: the tap zones are fractions
    // of the video box, and reading the screen width breaks as soon as that box
    // is not full-bleed.
    return LayoutBuilder(
      builder: (context, constraints) {
        _surfaceSize = constraints.biggest;
        return _buildSurface(context);
      },
    );
  }

  Widget _buildSurface(BuildContext context) {
    final safeTop = MediaQuery.of(context).padding.top;
    // No GestureDetector: swipes come from [_tapResolver] like the taps, so a
    // press cannot be swallowed by a drag recognizer that wins at kTouchSlop.
    return Stack(
      key: _surfaceKey,
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          child: Video(
            controller: widget.controller,
            fit: BoxFit.contain,
            controls: NoVideoControls,
          ),
        ),
        // Bottom gradient
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: IgnorePointer(
            child: Container(
              height: 80,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [Color(0xEE000000), Colors.transparent],
                ),
              ),
            ),
          ),
        ),
        // Loading / buffering overlay
        Positioned.fill(
          child: _PlayerStateOverlay(
            player: widget.player,
            seekingNotifier: widget.seekingNotifier,
          ),
        ),
        // ── Skip HUD double-tap — flèches cumulées ‹ ‹‹ ‹‹‹, bien posées
        // au centre-gauche / centre-droite (pas collées au bord)
        if (_showLeftSkipHUD || _showRightSkipHUD)
          Positioned.fill(
            child: IgnorePointer(
              child: Align(
                alignment: _showRightSkipHUD
                    ? const Alignment(0.4, 0)
                    : const Alignment(-0.4, 0),
                child: _buildSkipHUD(
                  isRight: _showRightSkipHUD,
                  seconds: _skipBurst.total == 0
                      ? _seekSeconds
                      : _skipBurst.total,
                ),
              ),
            ),
          ),
        // ── Luminosité/Volume — pilule horizontale en HAUT au centre ─────
        if (_gestureOverlayEnabled && (_showBrightnessHUD || _showVolumeHUD))
          Positioned(
            top: safeTop + 8,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Center(
                child: _showBrightnessHUD
                    ? _buildTopMediaHud(icon: Broken.sun, value: _brightness)
                    : _buildTopMediaHud(
                        icon: _volume <= 0
                            ? Broken.volume_slash
                            : _volume < 0.5
                            ? Broken.volume_low
                            : Broken.volume_high,
                        value: _volume,
                      ),
              ),
            ),
          ),
        // ── Seek swipe HUD — juste au-dessus de la barre de progression ──
        if (_gestureOverlayEnabled && _showSeekSwipeHUD)
          Positioned(
            bottom: 52,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Vignette position cible (style YouTube)
                    ValueListenableBuilder<Uint8List?>(
                      valueListenable: _thumbPreview.frame,
                      builder: (_, frame, _) => frame == null
                          ? const SizedBox.shrink()
                          : Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: Colors.white24,
                                  width: 0.8,
                                ),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(7),
                                child: Image.memory(
                                  frame,
                                  width: 160,
                                  height: 90,
                                  fit: BoxFit.cover,
                                  gaplessPlayback: true,
                                ),
                              ),
                            ),
                    ),
                    _buildSeekSwipeHUD(),
                  ],
                ),
              ),
            ),
          ),
        // ── Icône Paramètres haut-droite (portrait only) — cercle opaque
        // et ouvre la même box glissante que les sous-titres ───────────────
        if (_showControls && !_showSettingsPanel)
          Positioned(
            top: safeTop + 2,
            right: 6,
            child: _claim(
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  _hideTimer?.cancel();
                  setState(() => _showSettingsPanel = true);
                },
                child: Container(
                  padding: const EdgeInsets.all(9),
                  decoration: const BoxDecoration(
                    color: Colors.black54,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Broken.setting_2,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
              ),
            ),
          ),
        // ── Inline controls bas — visible quand _showControls ─────────────
        if (_showControls)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _claim(
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {}, // absorb taps on controls area
                child: _InlineControls(
                player: widget.player,
                controller: widget.controller,
                accent: widget.accent,
                title: widget.title,
                seekingNotifier: widget.seekingNotifier,
                loadedVideos: widget.loadedVideos,
                onSwitchQuality: widget.onSwitchQuality,
                selectedQuality: widget.selectedQuality,
                onPrevEpisode: widget.onPrevEpisode,
                onNextEpisode: widget.onNextEpisode,
                onNextEntry: widget.onNextEntry,
                chapters: widget.chapters,
                onEpisodeTap: widget.onEpisodeTap,
                fallbackCoverUrl: widget.coverUrl,
                partialPlan: widget.partialPlan,
              ),
              ),
            ),
          ),
        // ── Réglages du lecteur (portrait) — même box glissante que le
        // panneau sous-titres, au-dessus de toutes les barres ──────────────
        if (_showSettingsPanel)
          Positioned.fill(
            child: _claim(
              _PlayerSettingsPanel(
                player: widget.player,
                accent: widget.accent,
                onClose: () {
                  setState(() => _showSettingsPanel = false);
                  _resetHideTimer();
                },
              ),
            ),
          ),

        // ── Tap layer, topmost and translucent: same model as the fullscreen
        // overlay, so a portrait tap and a landscape tap go through the same
        // path. The chrome above claims the presses that belong to a control.
        Positioned.fill(
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: _tapResolver.onPointerDown,
            onPointerMove: _tapResolver.onPointerMove,
            onPointerUp: _tapResolver.onPointerUp,
            onPointerCancel: _tapResolver.onPointerCancel,
          ),
        ),
      ],
    );
  }
}

class _InlineControls extends StatefulWidget {
  final Player player;
  final VideoController controller;
  final Color accent;
  final String title;
  final ValueNotifier<bool> seekingNotifier;
  final List<wt.Video> loadedVideos;
  final Future<void> Function(wt.Video)? onSwitchQuality;
  final String? selectedQuality;
  final VoidCallback? onPrevEpisode;
  final VoidCallback? onNextEpisode;

  /// Long-press on the next-episode button → next library entry.
  final VoidCallback? onNextEntry;
  final List<Chapter> chapters;
  final void Function(Chapter)? onEpisodeTap;
  final String? fallbackCoverUrl;

  /// Non-null while a partially-downloaded episode is playing.
  final PartialPlaybackPlan? partialPlan;

  const _InlineControls({
    required this.player,
    required this.controller,
    required this.accent,
    required this.title,
    required this.seekingNotifier,
    this.loadedVideos = const [],
    this.onSwitchQuality,
    this.selectedQuality,
    this.onPrevEpisode,
    this.onNextEpisode,
    this.onNextEntry,
    this.chapters = const [],
    this.onEpisodeTap,
    this.fallbackCoverUrl,
    this.partialPlan,
  });

  @override
  State<_InlineControls> createState() => _InlineControlsState();
}

class _InlineControlsState extends State<_InlineControls> {
  bool _dragActive = false;
  double _dragValue = 0.0;
  final _SeekThumbPreview _thumbPreview = _SeekThumbPreview();

  Player get _p => widget.player;
  VideoController get _c => widget.controller;

  String _fmt(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  @override
  void dispose() {
    _thumbPreview.dispose();
    super.dispose();
  }

  // ── Miniature preview (YouTube-style) ────────────────────────────────
  wt.Video? get _currentVideo {
    final vids = widget.loadedVideos;
    for (final v in vids) {
      if (v.quality == widget.selectedQuality) return v;
    }
    if (vids.isNotEmpty) return vids.first;
    // Fallback : flux en cours de lecture quand loadedVideos est vide
    try {
      final medias = _p.state.playlist.medias;
      if (medias.isNotEmpty) {
        final uri = medias.first.uri.toString();
        if (uri.isNotEmpty) {
          return wt.Video(uri, widget.selectedQuality ?? 'auto', uri);
        }
      }
    } catch (error) {
      AppLogger.log(
        'Ignored error (watch_player_io.dart)',
        logLevel: LogLevel.debug,
        tag: LogTag.watch,
        error: error,
      );
    }
    return null;
  }

  void _requestThumb(double fraction) {
    final dur = _p.state.duration;
    final v = _currentVideo;
    if (v == null || dur <= Duration.zero) return;
    _thumbPreview.request(
      url: v.url,
      headers: v.headers,
      position: Duration(milliseconds: (fraction * dur.inMilliseconds).round()),
    );
  }

  Future<void> _enterPiP() async {
    const ch = MethodChannel('com.watchtower.app.pip');
    try {
      await ch.invokeMethod('enterPiP');
    } catch (_) {
      if (mounted) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => _FullscreenPlayerPage(
              controller: _c,
              player: _p,
              title: widget.title,
              loadedVideos: widget.loadedVideos,
              onSwitchQuality: widget.onSwitchQuality,
              selectedQuality: widget.selectedQuality,
              onPrevEpisode: widget.onPrevEpisode,
              onNextEpisode: widget.onNextEpisode,
              onNextEntry: widget.onNextEntry,
              chapters: widget.chapters,
              onEpisodeTap: widget.onEpisodeTap,
              fallbackCoverUrl: widget.fallbackCoverUrl,
              partialPlan: widget.partialPlan,
            ),
          ),
        );
      }
    }
  }

  void _openFullscreen() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _FullscreenPlayerPage(
          controller: _c,
          player: _p,
          title: widget.title,
          loadedVideos: widget.loadedVideos,
          onSwitchQuality: widget.onSwitchQuality,
          selectedQuality: widget.selectedQuality,
          onPrevEpisode: widget.onPrevEpisode,
          onNextEpisode: widget.onNextEpisode,
          onNextEntry: widget.onNextEntry,
          chapters: widget.chapters,
          onEpisodeTap: widget.onEpisodeTap,
          fallbackCoverUrl: widget.fallbackCoverUrl,
          partialPlan: widget.partialPlan,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // ── Play / Pause ─────────────────────────────────────────────────
          StreamBuilder<bool>(
            stream: _p.stream.playing,
            initialData: _p.state.playing,
            builder: (_, snap) => GestureDetector(
              onTap: _p.playOrPause,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                child: Icon(
                  (snap.data ?? false) ? Broken.pause : Broken.play,
                  color: Colors.white,
                  size: 26,
                ),
              ),
            ),
          ),

          // ── Seek bar (Expanded) ──────────────────────────────────────────
          Expanded(
            child: StreamBuilder<Duration>(
              stream: _p.stream.position,
              initialData: _p.state.position,
              builder: (_, posSnap) {
                final plan = widget.partialPlan;
                final rawDur = _p.state.duration;
                final rawPos = posSnap.data ?? Duration.zero;
                final dur = plan == null
                    ? rawDur
                    : Duration(milliseconds: plan.totalDurationMs);
                final pos = plan == null
                    ? rawPos
                    : Duration(
                        milliseconds: plan.compressedToRealMs(
                          rawPos.inMilliseconds,
                        ),
                      );
                final progress = dur.inMilliseconds > 0
                    ? (pos.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0)
                    : 0.0;
                final bufFrac = dur.inMilliseconds > 0
                    ? (_p.state.buffer.inMilliseconds / dur.inMilliseconds)
                          .clamp(0.0, 1.0)
                    : 0.0;
                final displayValue = _dragActive ? _dragValue : progress;
                final previewDur = dur.inMilliseconds > 0
                    ? Duration(
                        milliseconds: (displayValue * dur.inMilliseconds)
                            .round(),
                      )
                    : Duration.zero;
                return LayoutBuilder(
                  builder: (_, constraints) {
                    final thumbX = displayValue * constraints.maxWidth;
                    return Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.centerLeft,
                      children: [
                        SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: 2.5,
                            trackShape: plan == null
                                ? null
                                : _PartialSliderTrackShape(
                                    gapRanges: plan.gapRanges,
                                    totalMs: plan.totalDurationMs,
                                  ),
                            thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 5,
                            ),
                            overlayShape: const RoundSliderOverlayShape(
                              overlayRadius: 11,
                            ),
                            activeTrackColor: widget.accent,
                            inactiveTrackColor: Colors.white24,
                            secondaryActiveTrackColor: Colors.white54,
                            thumbColor: Colors.white,
                            overlayColor: Colors.white24,
                          ),
                          child: Slider(
                            value: displayValue,
                            secondaryTrackValue: bufFrac,
                            onChangeStart: (v) {
                              setState(() {
                                _dragActive = true;
                                _dragValue = v;
                              });
                              widget.seekingNotifier.value = true;
                              _requestThumb(v);
                            },
                            onChanged: (v) {
                              setState(() => _dragValue = v);
                              _requestThumb(v);
                            },
                            onChangeEnd: (v) {
                              _thumbPreview.clearRequest();
                              if (dur.inMilliseconds > 0) {
                                final realTarget = Duration(
                                  milliseconds: (v * dur.inMilliseconds)
                                      .round(),
                                );
                                _p.seek(
                                  plan == null
                                      ? realTarget
                                      : Duration(
                                          milliseconds: plan
                                              .resolveSeek(
                                                realTarget.inMilliseconds,
                                              )
                                              .compressedMs,
                                        ),
                                );
                              }
                              setState(() => _dragActive = false);
                              widget.seekingNotifier.value = false;
                            },
                          ),
                        ),
                        if (_dragActive)
                          Positioned(
                            left: (thumbX - 70).clamp(
                              0.0,
                              (constraints.maxWidth - 150).clamp(
                                0.0,
                                double.infinity,
                              ),
                            ),
                            bottom: 34,
                            child: IgnorePointer(
                              child: ValueListenableBuilder<Uint8List?>(
                                valueListenable: _thumbPreview.frame,
                                builder: (_, frame, _) => Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    if (frame != null)
                                      Container(
                                        margin: const EdgeInsets.only(
                                          bottom: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                          border: Border.all(
                                            color: Colors.white24,
                                            width: 0.8,
                                          ),
                                        ),
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            7,
                                          ),
                                          child: Image.memory(
                                            frame,
                                            width: 140,
                                            height: 79,
                                            fit: BoxFit.cover,
                                            gaplessPlayback: true,
                                          ),
                                        ),
                                      ),
                                    Container(
                                      width: 56,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.black.withValues(
                                          alpha: 0.85,
                                        ),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        _fmt(previewDur),
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                );
              },
            ),
          ),

          // ── Time label: pos / dur ────────────────────────────────────────
          StreamBuilder<Duration>(
            stream: _p.stream.position,
            initialData: _p.state.position,
            builder: (_, snap) {
              final pos = snap.data ?? Duration.zero;
              final dur = _p.state.duration;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  '${_fmt(pos)}/${_fmt(dur)}',
                  style: const TextStyle(color: Colors.white70, fontSize: 10),
                ),
              );
            },
          ),

          // ── Next episode / next entry ────────────────────────────────────
          // Same contract as the fullscreen toolbar: a tap walks the
          // downloaded episodes, a 2 s hold leaves for the next library entry.
          _NextEpisodeButton(
            onTap: widget.onNextEpisode,
            onHold: widget.onNextEntry,
            color: widget.onNextEpisode != null || widget.onNextEntry != null
                ? Colors.white
                : Colors.white24,
            size: 20,
            showHoldProgress: true,
          ),

          // ── PiP ─────────────────────────────────────────────────────────
          GestureDetector(
            onTap: _enterPiP,
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 5, vertical: 6),
              child: Icon(
                Broken.screenmirroring,
                color: Colors.white,
                size: 18,
              ),
            ),
          ),

          // ── Fullscreen ───────────────────────────────────────────────────
          GestureDetector(
            onTap: _openFullscreen,
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 5, vertical: 6),
              child: Icon(Broken.maximize, color: Colors.white, size: 22),
            ),
          ),

          const SizedBox(width: 2),
        ],
      ),
    );
  }
}

// ─── Player state overlay (loading/buffering anim for inline banner) ──────────

class _PlayerStateOverlay extends StatefulWidget {
  final Player player;
  final ValueNotifier<bool> seekingNotifier;

  const _PlayerStateOverlay({
    required this.player,
    required this.seekingNotifier,
  });

  @override
  State<_PlayerStateOverlay> createState() => _PlayerStateOverlayState();
}

class _PlayerStateOverlayState extends State<_PlayerStateOverlay> {
  String? _anim;
  bool _firstDuration = true;
  bool _successShown = false;

  Timer? _bufDebounce;
  StreamSubscription<Duration>? _durSub;
  StreamSubscription<bool>? _bufSub;
  StreamSubscription<bool>? _completedSub;
  StreamSubscription<Duration>? _posSub;
  Duration? _bufStartPos;
  Timer? _watchdog;

  @override
  void initState() {
    super.initState();
    _anim = 'loading';

    // If the player is already loaded / playing when this overlay mounts
    // (returning from fullscreen, resuming "continue watching", fast episode
    // switch…) then stream.duration will never re-emit and the loading dots
    // would stay stuck on screen forever while the video plays.  Seed the
    // finished state straight from the live PlayerState instead.
    if (widget.player.state.duration > Duration.zero) {
      _firstDuration = false;
      _successShown = true;
      _bufStartPos = widget.player.state.position;
      _anim = null;
    }

    _durSub = widget.player.stream.duration.listen((dur) {
      if (!mounted) return;
      if (_firstDuration && dur > Duration.zero) {
        _firstDuration = false;
        _successShown = true;
        setState(() => _anim = 'success');
        Future.delayed(const Duration(milliseconds: 900), () {
          if (mounted && _anim == 'success') setState(() => _anim = null);
        });
      }
    });
    _bufSub = widget.player.stream.buffering.listen((buf) {
      if (!mounted) return;
      if (_successShown) {
        _bufDebounce?.cancel();
        if (buf) {
          _bufStartPos = widget.player.state.position;
          _bufDebounce = Timer(const Duration(milliseconds: 800), () {
            if (!mounted) return;
            final st = widget.player.state;
            final anchor = _bufStartPos;
            // Only show if we are STILL stalled — never while the position is
            // already moving again (video playing).
            if (st.buffering &&
                (anchor == null ||
                    st.position <=
                        anchor + const Duration(milliseconds: 250))) {
              setState(() => _anim = 'loading');
            }
          });
        } else {
          // Short delay avoids flicker on very brief rebuffers
          _bufDebounce = Timer(const Duration(milliseconds: 120), () {
            if (mounted) setState(() => _anim = null);
          });
        }
      }
    });
    // mpv sometimes never emits buffering=false at EOS; clear overlay ourselves
    _completedSub = widget.player.stream.completed.listen((done) {
      if (!mounted || !done) return;
      _bufDebounce?.cancel();
      setState(() => _anim = null);
    });

    // Watchdog — mpv/media_kit sometimes never emits buffering=false once
    // playback resumes (or the media reports no duration at all).  As soon as
    // the position is actually moving while "playing", or the live state says
    // we're no longer buffering, the video IS playing → drop the dots.
    _posSub = widget.player.stream.position.listen((pos) {
      if (!mounted || _anim != 'loading') return;
      final st = widget.player.state;
      final anchor = _bufStartPos;
      final playing = st.playing || pos > Duration.zero;
      final resumed =
          !st.buffering ||
          (anchor != null && pos > anchor + const Duration(milliseconds: 250));
      if (playing && resumed) {
        _bufDebounce?.cancel();
        _firstDuration = false;
        _successShown = true;
        setState(() => _anim = null);
      }
    });

    // Same watchdog, but polled: some sinks deliver sparse/no position events,
    // whereas reading PlayerState directly always reflects reality.
    _watchdog = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted || _anim != 'loading' || !_successShown) return;
      final st = widget.player.state;
      final anchor = _bufStartPos;
      if (!st.buffering ||
          (anchor != null &&
              st.position > anchor + const Duration(milliseconds: 250))) {
        _bufDebounce?.cancel();
        setState(() => _anim = null);
      }
    });
  }

  @override
  void dispose() {
    _bufDebounce?.cancel();
    _watchdog?.cancel();
    _durSub?.cancel();
    _bufSub?.cancel();
    _completedSub?.cancel();
    _posSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_anim == null) return const SizedBox.shrink();
    if (_anim == 'loading') {
      return Center(
        child: ValueListenableBuilder<bool>(
          valueListenable: widget.seekingNotifier,
          builder: (_, seeking, _) => seeking
              ? const SizedBox.shrink()
              : const _BufferingDotsIndicator(), // bufferFrac omitted → no % label in inline banner
        ),
      );
    }
    if (_anim == 'success') {
      return Center(
        child: Icon(
          Icons.check_circle_outline_rounded,
          color: Colors.white.withValues(alpha: 0.85),
          size: 40,
        ),
      );
    }
    return const SizedBox.shrink();
  }
}

// ─── PLAYit-style More Panel ──────────────────────────────────────────────────

class _MorePanel extends StatefulWidget {
  final Player player;
  final Color accent;
  final bool loopOne, loopAll, mirrorMode, nightMode, abRepeatOn, audioOnly;
  final Duration? abStart, abEnd;
  final ValueChanged<bool> onLoopOne,
      onLoopAll,
      onMirror,
      onNight,
      onAbRepeat,
      onAudioOnly;
  final VoidCallback onAbStartSet, onAbEndSet, onClose;

  const _MorePanel({
    required this.player,
    required this.accent,
    required this.loopOne,
    required this.loopAll,
    required this.mirrorMode,
    required this.nightMode,
    required this.abRepeatOn,
    required this.abStart,
    required this.abEnd,
    required this.audioOnly,
    required this.onLoopOne,
    required this.onLoopAll,
    required this.onMirror,
    required this.onNight,
    required this.onAbRepeat,
    required this.onAudioOnly,
    required this.onAbStartSet,
    required this.onAbEndSet,
    required this.onClose,
  });

  @override
  State<_MorePanel> createState() => _MorePanelState();
}

class _MorePanelState extends State<_MorePanel> {
  double _brightness = 0.5;
  static const Color _kBlue = Color(0xFF2E6CEF);

  // Toggle tile — same visual language as the subtitle panel tiles.
  Widget _toggleTile(String label, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: active
              ? _kBlue.withValues(alpha: 0.16)
              : Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: active ? _kBlue : Colors.white12, width: 1),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: active ? _kBlue : Colors.white,
                  fontSize: 13,
                ),
              ),
            ),
            Icon(
              active
                  ? Broken.tick_circle
                  : Icons.radio_button_unchecked_rounded,
              color: active ? _kBlue : Colors.white38,
              size: 18,
            ),
          ],
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    ScreenBrightness.instance.application
        .then((v) {
          if (mounted) setState(() => _brightness = v);
        })
        .catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final safeArea = MediaQuery.of(context).padding;
    final panelW = MediaQuery.of(context).size.width * 0.58;
    final audioTracks = widget.player.state.tracks.audio;
    final curAudio = widget.player.state.track.audio;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onClose,
      child: Container(
        color: Colors.black38,
        alignment: Alignment.centerRight,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {},
          child: TweenAnimationBuilder<Offset>(
            tween: Tween(begin: const Offset(1, 0), end: Offset.zero),
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            builder: (_, off, child) => Transform.translate(
              offset: Offset(off.dx * panelW, 0),
              child: child,
            ),
            child: Container(
              width: panelW,
              height: double.infinity,
              color: const Color(0xEE1A1A1A),
              padding: EdgeInsets.fromLTRB(
                14,
                safeArea.top + 10,
                14,
                safeArea.bottom + 10,
              ),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header
                    Row(
                      children: [
                        Text(
                          context.l10n.player_more,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const Spacer(),
                        GestureDetector(
                          onTap: widget.onClose,
                          child: const Icon(
                            Icons.close_rounded,
                            color: Colors.white54,
                            size: 20,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Divider(color: Colors.white12, height: 1),
                    const SizedBox(height: 14),
                    // Row 1: Audio tracks + Mirror + Night + Minuteur
                    _toggleTile(
                      context.l10n.player_audio_only,
                      widget.audioOnly,
                      () => widget.onAudioOnly(!widget.audioOnly),
                    ),
                    _toggleTile(
                      context.l10n.player_mirror,
                      widget.mirrorMode,
                      () => widget.onMirror(!widget.mirrorMode),
                    ),
                    _toggleTile(
                      context.l10n.player_night_mode,
                      widget.nightMode,
                      () => widget.onNight(!widget.nightMode),
                    ),
                    const SizedBox(height: 14),
                    const Divider(color: Colors.white12, height: 1),
                    const SizedBox(height: 10),
                    // Loop section
                    Text(
                      context.l10n.player_loop,
                      style: TextStyle(
                        color: Colors.white54,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _toggleTile(
                            context.l10n.player_loop_episode,
                            widget.loopOne,
                            () => widget.onLoopOne(!widget.loopOne),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _toggleTile(
                            context.l10n.player_loop_all,
                            widget.loopAll,
                            () => widget.onLoopAll(!widget.loopAll),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    const Divider(color: Colors.white12, height: 1),
                    const SizedBox(height: 10),
                    // AB Repeat section
                    Text(
                      context.l10n.player_ab_repeat,
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: widget.onAbStartSet,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 120),
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              decoration: BoxDecoration(
                                color: widget.abStart != null
                                    ? widget.accent.withValues(alpha: 0.2)
                                    : Colors.white10,
                                borderRadius: BorderRadius.circular(10),
                                border: widget.abStart != null
                                    ? Border.all(color: widget.accent, width: 1)
                                    : null,
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                widget.abStart != null
                                    ? 'A: ${_fmtDur(widget.abStart!)}'
                                    : context.l10n.player_ab_set_a,
                                style: TextStyle(
                                  color: widget.abStart != null
                                      ? widget.accent
                                      : Colors.white60,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: GestureDetector(
                            onTap: widget.onAbEndSet,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 120),
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              decoration: BoxDecoration(
                                color: widget.abEnd != null
                                    ? widget.accent.withValues(alpha: 0.2)
                                    : Colors.white10,
                                borderRadius: BorderRadius.circular(10),
                                border: widget.abEnd != null
                                    ? Border.all(color: widget.accent, width: 1)
                                    : null,
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                widget.abEnd != null
                                    ? 'B: ${_fmtDur(widget.abEnd!)}'
                                    : context.l10n.player_ab_set_b,
                                style: TextStyle(
                                  color: widget.abEnd != null
                                      ? widget.accent
                                      : Colors.white60,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: () => widget.onAbRepeat(!widget.abRepeatOn),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 120),
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: widget.abRepeatOn
                                  ? widget.accent.withValues(alpha: 0.2)
                                  : Colors.white10,
                              borderRadius: BorderRadius.circular(10),
                              border: widget.abRepeatOn
                                  ? Border.all(color: widget.accent, width: 1)
                                  : null,
                            ),
                            child: Icon(
                              Broken.repeate_music,
                              color: widget.abRepeatOn
                                  ? widget.accent
                                  : Colors.white60,
                              size: 18,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    const Divider(color: Colors.white12, height: 1),
                    const SizedBox(height: 10),
                    // Audio track
                    Text(
                      context.l10n.player_audio_track,
                      style: TextStyle(
                        color: Colors.white54,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (audioTracks.isEmpty)
                      Text(
                        context.l10n.player_no_track,
                        style: const TextStyle(
                          color: Colors.white38,
                          fontSize: 12,
                        ),
                      )
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: audioTracks.asMap().entries.map((e) {
                          final i = e.key;
                          final t = e.value;
                          final sel = t.id == curAudio.id;
                          return GestureDetector(
                            onTap: () {
                              widget.player.setAudioTrack(t);
                              setState(() {});
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 120),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: sel
                                    ? widget.accent.withValues(alpha: 0.2)
                                    : Colors.white10,
                                borderRadius: BorderRadius.circular(20),
                                border: sel
                                    ? Border.all(color: widget.accent)
                                    : null,
                              ),
                              child: Text(
                                _audioTrackLabel(t, i, context.l10n),
                                style: TextStyle(
                                  color: sel ? widget.accent : Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    const SizedBox(height: 14),
                    const Divider(color: Colors.white12, height: 1),
                    const SizedBox(height: 10),
                    // Brightness slider
                    Text(
                      context.l10n.player_brightness,
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(Broken.sun, color: Colors.white38, size: 16),
                        Expanded(
                          child: Slider(
                            value: _brightness,
                            min: 0.0,
                            max: 1.0,
                            activeColor: widget.accent,
                            inactiveColor: Colors.white24,
                            onChanged: (v) {
                              setState(() => _brightness = v);
                              ScreenBrightness.instance
                                  .setApplicationScreenBrightness(v)
                                  .catchError((_) {});
                            },
                          ),
                        ),
                        const Icon(Broken.sun, color: Colors.white70, size: 16),
                      ],
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _fmtDur(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}

// ─── Episode list panel ───────────────────────────────────────────────────────

class _EpisodePanel extends StatefulWidget {
  final List<Chapter> chapters;
  final int? currentChapterId;
  final Color accent;
  final void Function(Chapter) onTap;
  final VoidCallback onClose;
  final String? fallbackCoverUrl;

  const _EpisodePanel({
    required this.chapters,
    required this.currentChapterId,
    required this.accent,
    required this.onTap,
    required this.onClose,
    this.fallbackCoverUrl,
  });

  @override
  State<_EpisodePanel> createState() => _EpisodePanelState();
}

class _EpisodePanelState extends State<_EpisodePanel> {
  final ScrollController _scroll = ScrollController();
  bool _didAutoScroll = false;

  static const _noSeasonSentinel = -999999;

  // S1E12 / S01E02 / Season 3 … → saison ; E12/Ep.12/Episode 12 → numéro.
  static final _seasonRe = RegExp(
    r'(?:[sS]|season\s*)(\d{1,2})',
    caseSensitive: false,
  );
  static final _epRe = RegExp(
    r'(?:[eE]|[eE]p\.?|[eE]pisode\s*)(\d{1,4})',
    caseSensitive: false,
  );

  int? _seasonOf(Chapter ch) {
    final m = _seasonRe.firstMatch(ch.name ?? '');
    return m == null ? null : int.tryParse(m.group(1)!);
  }

  int? _epNumOf(Chapter ch) {
    final name = ch.name ?? '';
    // Éviter que le "S" de "S1" soit consommé : chercher après le marqueur saison.
    for (final m in _epRe.allMatches(name)) {
      final before = name.substring(0, m.start);
      if (!before.toUpperCase().endsWith('S')) {
        return int.tryParse(m.group(1)!);
      }
    }
    return null;
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final safeArea = MediaQuery.of(context).padding;
    final panelW = MediaQuery.of(context).size.width * 0.55;

    // ── Regroupement par saison (ordre préservé) → liste plate de rows ──
    final sections = <int?, List<Chapter>>{};
    for (final ch in widget.chapters) {
      sections.putIfAbsent(_seasonOf(ch), () => []).add(ch);
    }
    final rows = <_EpRow>[];
    for (final entry in sections.entries) {
      final s = entry.key;
      // Entête affiché dès qu'on a une vraie saison, ou si mélange avec/sans saison.
      if (s != null || sections.length > 1) {
        rows.add(_EpRow(season: s));
      }
      for (final ch in entry.value) {
        rows.add(_EpRow(chapter: ch));
      }
    }

    // ── Auto-scroll vers l'épisode en cours ──
    final curRowIdx = rows.indexWhere(
      (r) => r.chapter?.id == widget.currentChapterId,
    );
    if (curRowIdx > 0 && !_didAutoScroll) {
      _didAutoScroll = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_scroll.hasClients) return;
        double target = 0;
        for (var i = 0; i < curRowIdx; i++) {
          target += rows[i].chapter != null ? 86.0 : 40.0;
        }
        _scroll.jumpTo(target.clamp(0.0, _scroll.position.maxScrollExtent));
      });
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onClose,
      child: Container(
        color: Colors.black38,
        alignment: Alignment.centerRight,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {},
          child: TweenAnimationBuilder<Offset>(
            tween: Tween(begin: const Offset(1, 0), end: Offset.zero),
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            builder: (_, off, child) => Transform.translate(
              offset: Offset(off.dx * panelW, 0),
              child: child,
            ),
            child: Container(
              width: panelW,
              height: double.infinity,
              color: const Color(0xEE1A1A1A),
              child: Column(
                children: [
                  SizedBox(height: safeArea.top + 8),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Row(
                      children: [
                        Text(
                          context.l10n.player_episodes,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const Spacer(),
                        GestureDetector(
                          onTap: widget.onClose,
                          child: const Icon(
                            Icons.close_rounded,
                            color: Colors.white54,
                            size: 20,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Divider(color: Colors.white12, height: 1),
                  Expanded(
                    child: rows.isEmpty
                        ? Center(
                            child: Text(
                              context.l10n.player_no_episode,
                              style: const TextStyle(color: Colors.white38),
                            ),
                          )
                        : ListView.builder(
                            controller: _scroll,
                            padding: EdgeInsets.only(
                              bottom: safeArea.bottom + 8,
                            ),
                            itemCount: rows.length,
                            itemBuilder: (_, i) {
                              final row = rows[i];
                              if (row.season != _noSeasonSentinel) {
                                return Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    14,
                                    14,
                                    14,
                                    6,
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 3,
                                        height: 14,
                                        decoration: BoxDecoration(
                                          color: widget.accent,
                                          borderRadius: BorderRadius.circular(
                                            2,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        context.l10n.media_season_n(row.season),
                                        style: const TextStyle(
                                          color: Colors.white70,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }
                              return _buildTile(row.chapter!);
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTile(Chapter ch) {
    final isCur = ch.id == widget.currentChapterId;
    final epNum = _epNumOf(ch);
    final hasThumb = ch.thumbnailUrl?.isNotEmpty ?? false;
    final coverUrl = hasThumb ? ch.thumbnailUrl! : widget.fallbackCoverUrl;
    return GestureDetector(
      onTap: () => widget.onTap(ch),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: isCur
              ? widget.accent.withValues(alpha: 0.14)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isCur
                ? widget.accent.withValues(alpha: 0.5)
                : Colors.white.withValues(alpha: 0.06),
            width: 1,
          ),
        ),
        child: Row(
          children: [
            // ── Cover épisode, fallback cover de l'entrée ──
            Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    width: 96,
                    height: 54,
                    color: Colors.white.withValues(alpha: 0.07),
                    child: (coverUrl?.isNotEmpty ?? false)
                        ? CachedNetworkImage(
                            imageUrl: coverUrl!,
                            fit: BoxFit.cover,
                            fadeInDuration: Duration.zero,
                            errorWidget: (_, _, _) => const Center(
                              child: Icon(
                                Broken.video,
                                color: Colors.white24,
                                size: 20,
                              ),
                            ),
                          )
                        : const Center(
                            child: Icon(
                              Broken.video,
                              color: Colors.white24,
                              size: 20,
                            ),
                          ),
                  ),
                ),
                if (isCur)
                  Positioned(
                    right: 4,
                    bottom: 4,
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: widget.accent,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Broken.play, color: Colors.black87, size: 10),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 10),
            // ── Nom + meta ──
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ch.name ?? context.l10n.player_episode_n(epNum ?? 0),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isCur ? widget.accent : Colors.white,
                      fontSize: 13,
                      fontWeight: isCur ? FontWeight.w700 : FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    ch.duration?.isNotEmpty == true
                        ? ch.duration!
                        : context.l10n.player_episode_n(epNum ?? 0),
                    style: TextStyle(
                      color: isCur
                          ? widget.accent.withValues(alpha: 0.8)
                          : Colors.white38,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Text(
                context.l10n.player_ep_short(epNum ?? 0),
                style: TextStyle(
                  color: isCur ? widget.accent : Colors.white24,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Une ligne du panneau : entête de saison ou épisode.
class _EpRow {
  final Chapter? chapter;
  final int season;
  _EpRow({this.chapter, int? season})
    : season = season ?? _EpisodePanelState._noSeasonSentinel;
}

// ─── Auto Next Episode Card (Netflix-style) ────────────────────────────────────

class _NextEpCard extends StatelessWidget {
  final int countdown;
  final Color accent;
  final VoidCallback onNow;
  final VoidCallback onCancel;

  const _NextEpCard({
    required this.countdown,
    required this.accent,
    required this.onNow,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      builder: (_, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(30 * (1 - t), 0),
          child: child,
        ),
      ),
      child: Container(
        width: 220,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xEE1A1A1A),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white12, width: 0.8),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Broken.next, color: Colors.white70, size: 16),
                const SizedBox(width: 6),
                Text(
                  context.l10n.player_next_episode_in,
                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: accent, width: 2),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '$countdown',
                    style: TextStyle(
                      color: accent,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GestureDetector(
                        onTap: onNow,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: accent,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            context.l10n.player_play_now,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 5),
                      GestureDetector(
                        onTap: onCancel,
                        child: Text(
                          context.l10n.cancel,
                          style: TextStyle(color: Colors.white38, fontSize: 11),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ─── 3-dots buffering indicator ───────────────────────────────────────────────
// ─── Buffering overlay ─────────────────────────────────────────────────────────
// Uses the same bouncing-dots animation as the initial-load indicator
// (_ThreeDotsAnimation in watch_detail_view.dart).  Shows how much of the
// stream is buffered (0–100 %) so the user can gauge when playback resumes.

class _BufferingDotsIndicator extends StatelessWidget {
  /// Fraction of total duration already buffered (0.0–1.0).
  /// Pass –1 to omit the percentage label.
  final double bufferFrac;
  const _BufferingDotsIndicator({this.bufferFrac = -1});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const _PlayerJumpingDots(),
        if (bufferFrac >= 0) ...[
          const SizedBox(height: 8),
          Text(
            '${(bufferFrac * 100).round()} %',
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ],
    );
  }
}

/// Bouncing-dots animation (same visual as _ThreeDotsAnimation in the detail
/// view, duplicated here to avoid a circular import).
class _PlayerJumpingDots extends StatefulWidget {
  const _PlayerJumpingDots();
  @override
  State<_PlayerJumpingDots> createState() => _PlayerJumpingDotsState();
}

class _PlayerJumpingDotsState extends State<_PlayerJumpingDots>
    with TickerProviderStateMixin {
  final List<AnimationController> _ctrls = [];
  final List<Animation<double>> _anims = [];

  @override
  void initState() {
    super.initState();
    for (int i = 0; i < 3; i++) {
      final c = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 500),
      );
      _ctrls.add(c);
      _anims.add(
        Tween<double>(
          begin: 0,
          end: -9,
        ).animate(CurvedAnimation(parent: c, curve: Curves.easeInOut)),
      );
      Future.delayed(Duration(milliseconds: i * 140), () {
        if (mounted) c.repeat(reverse: true);
      });
    }
  }

  @override
  void dispose() {
    for (final c in _ctrls) c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(3, (i) {
        return AnimatedBuilder(
          animation: _anims[i],
          builder: (_, _) => Transform.translate(
            offset: Offset(0, _anims[i].value),
            child: Container(
              width: 7,
              height: 7,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.85),
                shape: BoxShape.circle,
              ),
            ),
          ),
        );
      }),
    );
  }
}

// ─── Reel player — TikTok/MovieBox "TV courte" style fullscreen page ─────────
//
// Full-bleed vertical (9:16) playback with a top bar (back + episode label),
// a right-side action rail (download / bookmark / share), a bottom info
// block (poster + title + synopsis), and a bottom control bar with an
// episode-picker pill, speed, quality and language shortcuts — matching the
// MovieBox reel player reference screenshot.
class _ReelPlayerPage extends StatefulWidget {
  final Player player;
  final VideoController controller;
  final String title;
  final List<wt.Video> loadedVideos;
  final String? selectedQuality;
  final Future<void> Function(wt.Video)? onSwitchQuality;
  final List<Chapter> chapters;
  final Chapter currentChapter;
  final void Function(Chapter)? onEpisodeTap;

  const _ReelPlayerPage({
    required this.player,
    required this.controller,
    required this.title,
    required this.chapters,
    required this.currentChapter,
    this.loadedVideos = const [],
    this.selectedQuality,
    this.onSwitchQuality,
    this.onEpisodeTap,
  });

  @override
  State<_ReelPlayerPage> createState() => _ReelPlayerPageState();
}

class _ReelPlayerPageState extends State<_ReelPlayerPage> {
  bool _showControls = true;
  Timer? _hideTimer;
  bool _bookmarked = false;
  late Chapter _current;
  late String? _quality;
  double _speed = 1.0;

  Player get _p => widget.player;

  @override
  void initState() {
    super.initState();
    _current = widget.currentChapter;
    _quality = widget.selectedQuality;
    _bookmarked = _current.isBookmarked ?? false;
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _resetHideTimer();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: SystemUiOverlay.values,
    );
    super.dispose();
  }

  void _resetHideTimer() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _showControls = false);
    });
  }

  void _onTap() {
    setState(() => _showControls = !_showControls);
    if (_showControls)
      _resetHideTimer();
    else
      _hideTimer?.cancel();
  }

  List<Chapter> get _sorted {
    final list = [...widget.chapters];
    list.sort((a, b) => (a.id ?? 0).compareTo(b.id ?? 0));
    return list;
  }

  void _selectEpisode(Chapter c) {
    setState(() => _current = c);
    widget.onEpisodeTap?.call(c);
  }

  void _toggleBookmark() {
    setState(() => _bookmarked = !_bookmarked);
    _current.isBookmarked = _bookmarked;
    try {
      isar.writeTxnSync(() => isar.chapters.putSync(_current));
    } catch (error) {
      AppLogger.log(
        'Ignored error (watch_player_io.dart)',
        logLevel: LogLevel.debug,
        tag: LogTag.watch,
        error: error,
      );
    }
  }

  void _share() {
    final url = _current.url ?? '';
    if (url.isNotEmpty) SharePlus.instance.share(ShareParams(text: url));
  }

  void _setSpeed(double v) {
    setState(() => _speed = v);
    _p.setRate(v);
    Navigator.of(context).pop();
  }

  Future<void> _setQuality(wt.Video v) async {
    Navigator.of(context).pop();
    setState(() => _quality = v.quality);
    await widget.onSwitchQuality?.call(v);
  }

  void _openEpisodeSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _ReelEpisodeSheet(
        episodes: _sorted,
        current: _current,
        onTap: (c) {
          Navigator.of(context).pop();
          _selectEpisode(c);
        },
      ),
    );
  }

  void _openSpeedSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _ReelPickerSheet(
        title: context.l10n.player_speed_title,
        options: _kAllSpeeds.map((s) => '${s}x').toList(),
        selected: '${_speed}x',
        onSelect: (s) => _setSpeed(double.parse(s.replaceAll('x', ''))),
      ),
    );
  }

  void _openQualitySheet() {
    if (widget.loadedVideos.isEmpty) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _ReelPickerSheet(
        title: context.l10n.player_quality_label,
        options: widget.loadedVideos.map((v) => v.quality).toList(),
        selected: _quality ?? '',
        onSelect: (label) {
          final v = widget.loadedVideos.firstWhere(
            (v) => v.quality == label,
            orElse: () => widget.loadedVideos.first,
          );
          _setQuality(v);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top;
    final botPad = MediaQuery.of(context).padding.bottom;
    return PopScope(
      onPopInvokedWithResult: (_, _) {
        SystemChrome.setPreferredOrientations([]);
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _onTap,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // ── Video (vertical, cropped to fill like a real reel) ──────────
              Video(
                controller: widget.controller,
                fit: BoxFit.cover,
                controls: NoVideoControls,
              ),

              // ── Bottom gradient for legibility ───────────────────────────────
              const Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 260,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [Color(0xEE000000), Colors.transparent],
                      ),
                    ),
                  ),
                ),
              ),

              // ── Center play/pause tap feedback ───────────────────────────────
              IgnorePointer(
                ignoring: !_showControls,
                child: AnimatedOpacity(
                  opacity: _showControls ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 200),
                  child: Center(
                    child: StreamBuilder<bool>(
                      stream: _p.stream.playing,
                      initialData: _p.state.playing,
                      builder: (_, snap) => GestureDetector(
                        onTap: () {
                          _p.playOrPause();
                          _resetHideTimer();
                        },
                        child: Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: .42),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: .72),
                              width: 1.2,
                            ),
                            boxShadow: const [
                              BoxShadow(
                                color: Colors.black54,
                                blurRadius: 12,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                          child: Icon(
                            (snap.data ?? false) ? Broken.pause : Broken.play,
                            color: Colors.white,
                            size: 24,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // ── Top bar: back + episode label ────────────────────────────────
              AnimatedOpacity(
                opacity: _showControls ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 200),
                child: IgnorePointer(
                  ignoring: !_showControls,
                  child: Padding(
                    padding: EdgeInsets.only(
                      top: topPad + 4,
                      left: 4,
                      right: 12,
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          icon: const Icon(
                            Broken.arrow_left_2,
                            color: Colors.white,
                            size: 20,
                          ),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                        Expanded(
                          child: Text(
                            _current.name ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              shadows: [
                                Shadow(blurRadius: 6, color: Colors.black87),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // ── Right action rail: download / bookmark / share ───────────────
              Positioned(
                right: 8,
                bottom: 120 + botPad,
                child: Column(
                  children: [
                    _ReelActionButton(
                      icon: Broken.document_download,
                      label: context.l10n.download,
                      onTap: () {},
                    ),
                    const SizedBox(height: 18),
                    _ReelActionButton(
                      icon: _bookmarked ? Broken.bookmark : Broken.bookmark_2,
                      iconColor: _bookmarked
                          ? const Color(0xFFFFC107)
                          : Colors.white,
                      label: '',
                      onTap: _toggleBookmark,
                    ),
                    const SizedBox(height: 18),
                    _ReelActionButton(
                      icon: Broken.share,
                      label: context.l10n.media_share,
                      onTap: _share,
                    ),
                  ],
                ),
              ),

              // ── Bottom info + controls bar ───────────────────────────────────
              Positioned(
                left: 0,
                right: 0,
                bottom: botPad + 6,
                child: AnimatedOpacity(
                  opacity: _showControls ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 200),
                  child: IgnorePointer(
                    ignoring: !_showControls,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Poster + title + synopsis
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 0, 90, 10),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if ((_current.thumbnailUrl ?? '').isNotEmpty)
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: Image.network(
                                    _current.thumbnailUrl!,
                                    width: 34,
                                    height: 46,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) =>
                                        const SizedBox(width: 34, height: 46),
                                  ),
                                ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      widget.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    if ((_current.description ?? '').isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 2),
                                        child: Text(
                                          '${_current.name ?? ''} | ${_current.description}',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white70,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        // Episode picker pill
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: GestureDetector(
                            onTap: _openEpisodeSheet,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.layers_outlined,
                                    color: Colors.white,
                                    size: 14,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    '${_current.name ?? ''} / ${context.l10n.player_ep_short(_sorted.length.toString().padLeft(2, '0'))}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(
                                    Broken.arrow_up_3,
                                    color: Colors.white,
                                    size: 16,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        // Seek bar
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: StreamBuilder<Duration>(
                            stream: _p.stream.position,
                            initialData: _p.state.position,
                            builder: (_, snap) {
                              final pos = snap.data ?? Duration.zero;
                              final dur = _p.state.duration;
                              final progress = dur.inMilliseconds > 0
                                  ? (pos.inMilliseconds / dur.inMilliseconds)
                                        .clamp(0.0, 1.0)
                                  : 0.0;
                              return SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  trackHeight: 2.2,
                                  thumbShape: const RoundSliderThumbShape(
                                    enabledThumbRadius: 5,
                                  ),
                                  overlayShape: const RoundSliderOverlayShape(
                                    overlayRadius: 10,
                                  ),
                                  activeTrackColor: Theme.of(
                                    context,
                                  ).primaryColor,
                                  inactiveTrackColor: Colors.white24,
                                  thumbColor: Colors.white,
                                  trackShape: const _LedSliderTrackShape(),
                                ),
                                child: Slider(
                                  value: progress,
                                  onChanged: (v) {
                                    if (dur.inMilliseconds > 0) {
                                      _p.seek(
                                        Duration(
                                          milliseconds: (v * dur.inMilliseconds)
                                              .round(),
                                        ),
                                      );
                                    }
                                  },
                                ),
                              );
                            },
                          ),
                        ),
                        // Speed / quality / language row
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Row(
                            children: [
                              GestureDetector(
                                onTap: _openSpeedSheet,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Broken.speedometer,
                                      color: Colors.white70,
                                      size: 15,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${_speed}x',
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Spacer(),
                              GestureDetector(
                                onTap: _openQualitySheet,
                                child: Text(
                                  _quality ?? context.l10n.player_auto,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Broken.subtitle,
                                    color: Colors.white70,
                                    size: 15,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    context.l10n.player_language,
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReelActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color iconColor;
  final VoidCallback onTap;

  const _ReelActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.iconColor = Colors.white,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              color: iconColor,
              size: 30,
              shadows: const [Shadow(blurRadius: 6, color: Colors.black54)],
            ),
            if (label.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  shadows: [Shadow(blurRadius: 4, color: Colors.black54)],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ─── Episode picker bottom sheet (reel mode) ──────────────────────────────────
class _ReelEpisodeSheet extends StatelessWidget {
  final List<Chapter> episodes;
  final Chapter current;
  final void Function(Chapter) onTap;

  const _ReelEpisodeSheet({
    required this.episodes,
    required this.current,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.6,
        ),
        decoration: const BoxDecoration(
          color: Color(0xFF181818),
          borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              margin: const EdgeInsets.symmetric(vertical: 10),
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${context.l10n.player_ep_short('01')} / ${context.l10n.player_ep_short(episodes.length.toString().padLeft(2, '0'))}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Flexible(
              child: GridView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 5,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.6,
                ),
                itemCount: episodes.length,
                itemBuilder: (_, i) {
                  final ep = episodes[i];
                  final active = ep.id == current.id;
                  return GestureDetector(
                    onTap: () => onTap(ep),
                    child: Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: active
                            ? const Color(0xFFFF5A36)
                            : Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${i + 1}',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: active
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Generic picker sheet (speed / quality) for the reel player ──────────────
class _ReelPickerSheet extends StatelessWidget {
  final String title;
  final List<String> options;
  final String selected;
  final void Function(String) onSelect;

  const _ReelPickerSheet({
    required this.title,
    required this.options,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.5,
        ),
        decoration: const BoxDecoration(
          color: Color(0xFF181818),
          borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              margin: const EdgeInsets.symmetric(vertical: 10),
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: options.map((o) {
                  final active = o == selected;
                  return ListTile(
                    onTap: () => onSelect(o),
                    title: Text(
                      o,
                      style: TextStyle(
                        color: active ? const Color(0xFFFF5A36) : Colors.white,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                      ),
                    ),
                    trailing: active
                        ? const Icon(
                            Icons.check,
                            color: Color(0xFFFF5A36),
                            size: 18,
                          )
                        : null,
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Seekbar miniature preview (YouTube-style) ────────────────────────────────
// Second player muet dédié aux vignettes : on ouvre le même flux en pause,
// on seek à la position demandée (debounce) puis on capture la frame décodée.
class _SeekThumbPreview {
  Player? _player;
  String? _loadedUrl;
  bool _ready = false;
  int _seq = 0;
  Timer? _debounce;

  final ValueNotifier<Uint8List?> frame = ValueNotifier(null);

  void request({
    required String url,
    required Map<String, String>? headers,
    required Duration position,
  }) {
    _seq++;
    final mySeq = _seq;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 260), () async {
      try {
        final p = _player ??= Player(
          configuration: const PlayerConfiguration(bufferSize: 4 * 1024 * 1024),
        );
        if (_loadedUrl != url || !_ready) {
          _loadedUrl = url;
          _ready = false;
          try {
            await p.setVolume(0.0);
          } catch (error) {
            AppLogger.log(
              'Ignored error (watch_player_io.dart)',
              logLevel: LogLevel.debug,
              tag: LogTag.watch,
              error: error,
            );
          }
          try {
            await (p.platform as dynamic).setProperty('audio', 'no');
          } catch (error) {
            AppLogger.log(
              'Ignored error (watch_player_io.dart)',
              logLevel: LogLevel.debug,
              tag: LogTag.watch,
              error: error,
            );
          }
          await p.open(Media(url, httpHeaders: headers), play: false);
          // Attend que le flux soit prêt (durée connue) avant de seeker.
          await p.stream.duration
              .firstWhere((d) => d > Duration.zero)
              .timeout(
                const Duration(seconds: 10),
                onTimeout: () => Duration.zero,
              );
          _ready = true;
        }
        if (mySeq != _seq) return;
        await p.seek(position);
        // Laisse mpv décoder la frame demandée.
        await Future.delayed(const Duration(milliseconds: 180));
        if (mySeq != _seq) return;
        final shot = await p.screenshot();
        if (shot != null && mySeq == _seq) {
          frame.value = shot;
        }
      } catch (error) {
        AppLogger.log(
          'Ignored error (watch_player_io.dart)',
          logLevel: LogLevel.debug,
          tag: LogTag.watch,
          error: error,
        );
      }
    });
  }

  void clearRequest() {
    _seq++;
    _debounce?.cancel();
  }

  void dispose() {
    _seq++;
    _debounce?.cancel();
    try {
      _player?.dispose();
    } catch (error) {
      AppLogger.log(
        'Ignored error (watch_player_io.dart)',
        logLevel: LogLevel.debug,
        tag: LogTag.watch,
        error: error,
      );
    }
    frame.dispose();
  }
}
