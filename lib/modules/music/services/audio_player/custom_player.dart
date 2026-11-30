import 'dart:async';
import 'package:watchtower/modules/music/services/logger/logger.dart';
import 'package:media_kit/media_kit.dart';
import 'package:flutter_broadcasts/flutter_broadcasts.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:audio_session/audio_session.dart';
// ignore: implementation_imports
import 'package:watchtower/modules/music/services/audio_player/playback_state.dart';
import 'package:watchtower/modules/music/utils/platform.dart';

/// MediaKit [Player] by default doesn't have a state stream.
/// This class adds a state stream to the [Player] class.
class CustomPlayer extends Player {
  final StreamController<AudioPlaybackState> _playerStateStream;

  late final List<StreamSubscription> _subscriptions;

  int _androidAudioSessionId = 0;
  String _packageName = "";
  AndroidAudioManager? _androidAudioManager;

  // MediaKit reports a failed stream as a *stream* of errors: libmpv keeps
  // retrying an unreachable host on its own, so one dead URL produced ~2000
  // identical errors and a 20 MB log in a single session. Report the first
  // occurrence, count the repeats, and stop the player when the error can
  // never clear without user action.
  String? _lastPlayerError;
  DateTime? _lastPlayerErrorAt;
  int _suppressedPlayerErrors = 0;
  bool _stoppedOnFatalError = false;
  final Set<String> _loggedMpvErrors = {};

  static final _unrecoverablePlayerError = RegExp(
    r'Failed to resolve hostname|No address associated with hostname|'
    r'Name or service not known|No such file or directory|'
    r'Protocol not found|Failed to open .*No such file|'
    r'HTTP error (?:4\d\d|5\d\d)',
    caseSensitive: false,
  );

  void _handlePlayerError(String event) {
    final now = DateTime.now();
    final repeated =
        event == _lastPlayerError &&
        _lastPlayerErrorAt != null &&
        now.difference(_lastPlayerErrorAt!) < const Duration(seconds: 10);
    _lastPlayerError = event;
    _lastPlayerErrorAt = now;
    if (repeated) {
      _suppressedPlayerErrors++;
      return;
    }
    final suppressed = _suppressedPlayerErrors;
    _suppressedPlayerErrors = 0;
    AppLogger.log.e(
      suppressed > 0
          ? '[MediaKitError] $event (same error repeated ${suppressed + 1}x in the last 10s)'
          : '[MediaKitError] $event',
    );
    if (!_stoppedOnFatalError &&
        _unrecoverablePlayerError.hasMatch(event) &&
        state.playlist.medias.isNotEmpty) {
      _stoppedOnFatalError = true;
      final index = state.playlist.index;
      final uri = (index >= 0 && index < state.playlist.medias.length)
          ? state.playlist.medias[index].uri
          : state.playlist.medias.first.uri;
      AppLogger.log.w(
        'Stopping playback: the media host cannot be reached and retrying '
        'cannot fix it ($uri)',
      );
      // Let the queue/UI react instead of leaving a silent, retrying player.
      unawaited(stop());
    }
  }

  CustomPlayer({super.configuration})
      : _playerStateStream = StreamController.broadcast() {
    nativePlayer.setProperty("network-timeout", "120");
    // YouTube CDN URLs are tagged c=ANDROID; send a matching UA so the CDN
    // accepts the connection when the proxy falls back to a direct CDN URL.
    // This mirrors the UA used by youtube_explode_dart's Android client and
    // prevents 403 IP/UA mismatch on googlevideo.com.
    nativePlayer.setProperty(
      "user-agent",
      "com.google.android.youtube/19.09.37 (Linux; U; Android 13) gzip",
    );
    // Allow libmpv to follow HTTP redirects from our local proxy (http) to
    // the YouTube CDN (https). Without this flag some builds of libmpv refuse
    // cross-scheme or cross-origin redirects originating from localhost.
    nativePlayer.setProperty("force-seekable", "yes");

    _subscriptions = [
      stream.buffering.listen((event) {
        _playerStateStream.add(AudioPlaybackState.buffering);
      }),
      stream.playing.listen((playing) {
        if (playing) {
          _playerStateStream.add(AudioPlaybackState.playing);
        } else {
          _playerStateStream.add(AudioPlaybackState.paused);
        }
      }),
      stream.completed.listen((isCompleted) async {
        if (!isCompleted) return;
        _playerStateStream.add(AudioPlaybackState.completed);
      }),
      stream.playlist.listen((event) {
        // A new source deserves a fresh chance: the fatal-error latch only
        // exists to stop libmpv from retrying one dead URL forever.
        _stoppedOnFatalError = false;
        if (event.medias.isEmpty) {
          _playerStateStream.add(AudioPlaybackState.stopped);
        }
      }),
      stream.error.listen(_handlePlayerError),
      // media_kit only surfaces `cplayer`/`stream`/`ad`/`vd` errors on
      // `stream.error`; the real reason for an HTTP failure lives in an
      // `ffmpeg`/`tls`/`http` log line. Keep those so a failed open is
      // diagnosable instead of just "Failed to open <url>".
      stream.log.listen((event) {
        if (event.level != 'error') return;
        // media_kit probes optional mpv properties (`osc`, ...) that the
        // Android mpv build does not expose; the rejection is harmless.
        if (event.text.contains('property not found')) return;
        final prefix = event.prefix.trim();
        if (prefix == 'cplayer' ||
            prefix == 'stream' ||
            prefix == 'ad' ||
            prefix == 'vd') {
          return;
        }
        final line = '[mpv/$prefix] ${event.text.trim()}';
        if (_loggedMpvErrors.add(line)) AppLogger.log.e(line);
      }),
      // Guard: stale local-proxy media is never mandatory. If the stream URL
      // is unreachable (port-0 race, server disposed during a pause), log once
      // and keep the app alive instead of throwing.
      stream.completed.listen((event) {
        if (!event) return;
        try {
          final medias = state.playlist.medias;
          final index = state.playlist.index;
          final current =
              (index >= 0 && index < medias.length) ? medias[index] : null;
          if (current != null &&
              (current.uri.startsWith('http://127.0.0.1') ||
                  current.uri.startsWith('http://localhost'))) {
            AppLogger.log.w(
              'MediaKit completed on local proxy URI: ${current.uri}',
            );
          }
        } catch (_) {}
      }),
    ];
    PackageInfo.fromPlatform().then((packageInfo) {
      _packageName = packageInfo.packageName;
    });
    if (kIsAndroid) {
      _androidAudioManager = AndroidAudioManager();
      AudioSession.instance.then((session) async {
        try {
          // Configure + activate the session like Spotube upstream does.
          // Without this the player never requests audio focus, so on many
          // devices playback stays silent while mpv reports "playing" (e.g.
          // right after a video played and still holds the focus).
          await session.configure(const AudioSessionConfiguration.music());
          await session.setActive(true);

          _androidAudioSessionId =
              await _androidAudioManager!.generateAudioSessionId();
          notifyAudioSessionUpdate(true);

          await nativePlayer.setProperty(
            "audiotrack-session-id",
            _androidAudioSessionId.toString(),
          );
          await nativePlayer.setProperty("ao", "audiotrack,opensles,");
        } catch (e, st) {
          // Audio session is best-effort — never let it break playback.
          AppLogger.reportError(e, st);
        }
      });
    }
  }

  Future<void> notifyAudioSessionUpdate(bool active) async {
    if (kIsAndroid) {
      sendBroadcast(
        BroadcastMessage(
          name: active
              ? "android.media.action.OPEN_AUDIO_EFFECT_CONTROL_SESSION"
              : "android.media.action.CLOSE_AUDIO_EFFECT_CONTROL_SESSION",
          data: {
            "android.media.extra.AUDIO_SESSION": _androidAudioSessionId,
            "android.media.extra.PACKAGE_NAME": _packageName
          },
        ),
      );
    }
  }

  bool get shuffled => state.shuffle;

  Stream<AudioPlaybackState> get playerStateStream => _playerStateStream.stream;
  Stream<bool> get shuffleStream => stream.shuffle;
  Stream<int> get indexChangeStream {
    int oldIndex = state.playlist.index;
    return stream.playlist.map((event) => event.index).where((newIndex) {
      if (newIndex != oldIndex) {
        oldIndex = newIndex;
        return true;
      }
      return false;
    });
  }

  @override
  Future<void> setShuffle(bool shuffle) async {
    await super.setShuffle(shuffle);
  }

  @override
  Future<void> stop() async {
    await super.stop();

    _playerStateStream.add(AudioPlaybackState.stopped);
  }

  @override
  Future<void> dispose() async {
    for (var element in _subscriptions) {
      element.cancel();
    }
    await notifyAudioSessionUpdate(false);
    return super.dispose();
  }

  NativePlayer get nativePlayer => platform as NativePlayer;

  @override
  Future<void> open(Playable playable, {bool play = true}) async {
    // media_kit enables cache-on-disk by default; libmpv then tries to create
    // a cache file for every stream and logs "Failed to create file cache".
    await nativePlayer.setProperty('cache-on-disk', 'no');
    return super.open(playable, play: play);
  }

  Future<void> insert(int index, Media media) async {
    final addedMediaCompleter = Completer<int>();
    final playlistStream = stream.playlist.listen(
      (event) {
        final mediaAddedIndex =
            event.medias.indexWhere((m) => m.uri == media.uri);
        if (mediaAddedIndex != -1 && !addedMediaCompleter.isCompleted) {
          addedMediaCompleter.complete(mediaAddedIndex);
        }
      },
    );
    try {
      await add(media);
      final mediaAddedIndex = await addedMediaCompleter.future;
      await move(mediaAddedIndex, index);
    } finally {
      playlistStream.cancel();
    }
  }

  Future<void> setAudioNormalization(bool normalize) async {
    if (normalize) {
      await nativePlayer.setProperty('af', 'dynaudnorm=g=5:f=250:r=0.9:p=0.5');
    } else {
      await nativePlayer.setProperty('af', '');
    }
  }

  Future<void> setDemuxerBufferSize(int sizeInBytes) async {
    await nativePlayer.setProperty('demuxer-max-bytes', sizeInBytes.toString());
    await nativePlayer.setProperty(
      'demuxer-max-back-bytes',
      sizeInBytes.toString(),
    );
  }
}
