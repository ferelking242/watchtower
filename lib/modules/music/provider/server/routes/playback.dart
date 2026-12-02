import 'dart:async';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:dio/dio.dart' hide Response;
import 'package:dio/dio.dart' as dio_lib;
import 'package:flutter/foundation.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:metadata_god/metadata_god.dart';
import 'package:path/path.dart';
import 'package:shelf/shelf.dart';
import 'package:watchtower/modules/music/models/metadata/metadata.dart';
import 'package:watchtower/modules/music/models/parser/range_headers.dart';
import 'package:watchtower/modules/music/provider/audio_player/audio_player.dart';
import 'package:watchtower/modules/music/provider/audio_player/state.dart';
import 'package:watchtower/modules/music/provider/metadata_plugin/audio_source/quality_presets.dart';

import 'package:watchtower/modules/music/provider/server/active_track_sources.dart';
import 'package:watchtower/modules/music/provider/server/sourced_track_provider.dart';
import 'package:watchtower/modules/music/provider/user_preferences/user_preferences_provider.dart';
import 'package:watchtower/modules/music/services/audio_player/audio_player.dart';
import 'package:watchtower/modules/music/services/logger/logger.dart';
import 'package:watchtower/modules/music/services/sourced_track/sourced_track.dart';
import 'package:watchtower/modules/music/utils/service_utils.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

final _deviceClients = Set.unmodifiable({
  YoutubeApiClient.ios,
  YoutubeApiClient.android,
  YoutubeApiClient.androidVr,
  YoutubeApiClient.mweb,
  YoutubeApiClient.safari,
});

/// libmpv/FFmpeg opens HTTP streams with an open-ended range (`bytes=0-`).
/// Some googlevideo URLs answer a second bounded range with 403, which left
/// mpv with a 1 MiB partial file. Relay the whole file in one request so the
/// CDN signs and serves it from offset 0; explicit ranges are passed through.
@visibleForTesting
String boundedRange(String? range) {
  final raw = range?.trim();
  final match = RegExp(r'^bytes=(\d+)-(\d*)$').firstMatch(raw ?? '');
  if (match == null) return 'bytes=0-';
  return raw!;
}

/// Hop-by-hop headers that must not be forwarded from Dio to shelf.
const _strippedProxyHeaders = {'transfer-encoding', 'connection'};

/// Returns the YouTube user-agent that matches the client type embedded in
/// [url]'s `c=` query parameter (e.g. ANDROID, IOS, MWEB).
/// Sending a mismatched user-agent causes the CDN to return 403.
/// Falls back to the Android user-agent when no match is found.
String _userAgentForUrl(String url) {
  try {
    final uri = Uri.parse(url);
    final clientType = uri.queryParameters['c']?.toUpperCase();
    if (clientType != null) {
      for (final client in _deviceClients) {
        final name = (client.payload['context']?['client']?['clientName']
                as String?)
            ?.toUpperCase();
        if (name == clientType) {
          return client.payload['context']?['client']?['userAgent'] as String?
              ?? YoutubeApiClient.android.payload['context']['client']['userAgent'] as String;
        }
      }
    }
  } catch (_) {}
  return YoutubeApiClient.android.payload['context']['client']['userAgent']
      as String;
}

class ServerPlaybackRoutes {
  final Ref ref;
  UserPreferences get userPreferences => ref.read(userPreferencesProvider);
  AudioPlayerState get playlist => ref.read(audioPlayerProvider);
  final Dio dio;

  ServerPlaybackRoutes(this.ref)
      : dio = Dio(
          BaseOptions(
            followRedirects: true,
            maxRedirects: 8,
          ),
        );

  Future<String> _getTrackCacheFilePath(SourcedTrack track) async {
    return join(
      await UserPreferencesNotifier.getMusicCacheDir(),
      ServiceUtils.sanitizeFilename(
        '${track.query.name} - ${track.query.artists.map((d) => d.name).join(",")} (${track.info.id}).${(track.qualityPreset ?? kFallbackAudioSourcePresets.first).getFileExtension()}',
      ),
    );
  }

  /// Dio swaps the `user-agent` for its own `Dart/…` value when it follows a
  /// redirect, and googlevideo answers that with 403. Follow redirects by hand
  /// so every hop carries the user-agent matching its `c=` client.
  Future<dio_lib.Response<ResponseBody>> _getWithRedirects(
    String url,
    Options Function(String) buildOptions,
  ) async {
    var current = url;
    for (var hop = 0; hop < 8; hop++) {
      final res = await dio.get<ResponseBody>(
        current,
        options: buildOptions(current).copyWith(
          followRedirects: false,
          validateStatus: (status) => status != null && status < 400,
        ),
      );
      final status = res.statusCode ?? 0;
      if (status < 300 || status >= 400) return res;

      final location = res.headers.value("location");
      if (res.data != null) {
        await res.data!.stream.drain<void>();
      }
      if (location == null) return res;
      current = Uri.parse(current).resolve(location).toString();
    }

    throw dio_lib.DioException(
      requestOptions: dio_lib.RequestOptions(path: current),
      message: 'Too many redirects',
    );
  }

  /// Host/client/expiry of a CDN URL, safe to log (the signature stays out of
  /// the log). This is what tells an expired URL apart from a bot-checked one.
  static String _urlTag(String url) {
    try {
      final uri = Uri.parse(url);
      return 'c=${uri.queryParameters['c'] ?? '?'} '
          'host=${uri.host} '
          'expire=${uri.queryParameters['expire'] ?? '?'}';
    } catch (_) {
      return 'invalid-url';
    }
  }

  /// Tries every URL the manifest returned for this video. A mixed-client
  /// manifest often has an Android URL that 403s and an iOS URL that still
  /// plays, so a single preferred URL is not enough.
  Future<(dio_lib.Response<ResponseBody>, String)> _getFirstWorkingStream(
    SourcedTrack track,
    Options Function(String) buildOptions,
  ) async {
    Object? lastError;
    StackTrace? lastStack;
    for (final candidate in track.streamingUrls) {
      try {
        final response = await _getWithRedirects(candidate, buildOptions);
        return (response, candidate);
      } catch (error, stack) {
        lastError = error;
        lastStack = stack;
        AppLogger.log.w(
          'CDN stream failed for ${track.query.name} (${_urlTag(candidate)})'
          '${error is dio_lib.DioException && error.response?.statusCode != null ? ' HTTP ${error.response!.statusCode}' : ': $error'}',
        );
      }
    }
    if (lastError != null) {
      Error.throwWithStackTrace(lastError, lastStack!);
    }
    throw StateError('No stream URL for ${track.query.name}');
  }

  Future<SourcedTrack?> _getSourcedTrack(
    Request request,
    String trackId,
  ) async {
    final track =
        playlist.tracks.firstWhereOrNull((element) => element.id == trackId);
    if (track == null) return null;

    final activeSourcedTrack =
        await ref.read(activeTrackSourcesProvider.future);

    final media = audioPlayer.playlist.medias.firstWhereOrNull((e) {
      if (e.uri == request.requestedUri.toString()) return true;
      // libmpv may append a query or normalise the URL; the track id in the
      // path is the stable part of our own proxy URL.
      try {
        return Uri.parse(e.uri).pathSegments.last == trackId;
      } catch (_) {
        return false;
      }
    });
    if (media == null) return null;
    final spotubeMedia =
        media is SpotubeMedia ? media : SpotubeMedia.media(media);
    final sourcedTrack = activeSourcedTrack?.track.id == track.id
        ? activeSourcedTrack?.source
        : await ref.read(
            sourcedTrackProvider(spotubeMedia.track as SpotubeFullTrackObject)
                .future,
          );

    return sourcedTrack;
  }

  Future<dio_lib.Response> streamTrackInformation(
    Request request,
    SourcedTrack track,
  ) async {
    AppLogger.log.i(
      "HEAD request for track: ${track.query.name}\n"
      "Headers: ${request.headers}",
    );

    final trackCacheFile = File(await _getTrackCacheFilePath(track));

    if (await trackCacheFile.exists() && userPreferences.cacheMusic) {
      final fileLength = await trackCacheFile.length();

      return dio_lib.Response(
        statusCode: 200,
        headers: Headers.fromMap({
          "content-type": [
            "audio/${(track.qualityPreset ?? kFallbackAudioSourcePresets.first).name}"
          ],
          "content-length": ["$fileLength"],
          "accept-ranges": ["bytes"],
          "content-range": ["bytes 0-${fileLength - 1}/$fileLength"],
        }),
        requestOptions: RequestOptions(path: request.requestedUri.toString()),
      );
    }

    if (track.url == null) {
      await ref
          .read(sourcedTrackProvider(track.query).notifier)
          .swapWithNextSibling();
    }

    // Return a synthetic HEAD response instead of querying the CDN.
    // googlevideo rejects HEAD for videoplayback URLs; libmpv only needs
    // content-type + accept-ranges to proceed to the GET, which we proxy.
    return dio_lib.Response<Uint8List>(
      statusCode: 200,
      headers: Headers.fromMap({
        "content-type": ["audio/${track.qualityPreset?.name ?? 'mp4'}"],
        "accept-ranges": ["bytes"],
      }),
      requestOptions: RequestOptions(path: request.requestedUri.toString()),
    );
  }

  Future<dio_lib.Response> streamTrack(
    Request request,
    SourcedTrack track,
    Map<String, dynamic> headers,
  ) async {
    AppLogger.log.i(
      "GET request for track: ${track.query.name}\n"
      "Headers: ${request.headers}",
    );

    final trackCacheFile = File(await _getTrackCacheFilePath(track));

    if (await trackCacheFile.exists() && userPreferences.cacheMusic) {
      final bytes = await trackCacheFile.readAsBytes();
      final cachedFileLength = bytes.length;

      return dio_lib.Response<Uint8List>(
        statusCode: 200,
        headers: Headers.fromMap({
          "content-type": [
            "audio/${(track.qualityPreset ?? kFallbackAudioSourcePresets.first).name}"
          ],
          "content-length": ["$cachedFileLength"],
          "accept-ranges": ["bytes"],
          "content-range": [
            "bytes 0-${cachedFileLength - 1}/$cachedFileLength"
          ],
          "connection": ["close"],
        }),
        requestOptions: RequestOptions(path: request.requestedUri.toString()),
        data: bytes,
      );
    }

    Options buildOptions(String targetUrl) => Options(
          headers: {
            "user-agent": _userAgentForUrl(targetUrl),
            "Cache-Control": "max-age=3600",
            "Connection": "keep-alive",
            "Accept-Encoding": "identity",
            // Never forward a Host header: googlevideo answers with a 302 to a
            // different node, and a pinned Host makes that follow-up request
            // resolve to the wrong virtual host (403).
            if (headers.containsKey("range")) "range": headers["range"],
          },
          responseType: ResponseType.stream,
          validateStatus: (status) => status! < 400,
          followRedirects: true,
          maxRedirects: 8,
        );

    // YouTube CDN returns 403 on HEAD requests for videoplayback URLs, so we
    // skip HEAD and go straight to GET. Try every manifest URL first, then a
    // fresh manifest, then another matching video before giving up.
    final notifier = ref.read(sourcedTrackProvider(track.query).notifier);
    late dio_lib.Response<ResponseBody> res;
    late String url;
    try {
      (res, url) = await _getFirstWorkingStream(track, buildOptions);
    } catch (e, stack) {
      AppLogger.log.w(
        'All CDN URLs failed for ${track.query.name}; refreshing the stream',
        error: e,
        stackTrace: stack,
      );
      try {
        final refreshed = await notifier.refreshStreamingUrl();
        (res, url) = await _getFirstWorkingStream(refreshed, buildOptions);
      } catch (refreshError, refreshStack) {
        AppLogger.log.w(
          'Refreshing failed for ${track.query.name}; trying the next match',
          error: refreshError,
          stackTrace: refreshStack,
        );
        final sibling = await notifier.swapWithNextSibling();
        (res, url) = await _getFirstWorkingStream(sibling, buildOptions);
      }
    }

    // Check if the refreshed/initial URL is an m3u8 playlist — redirect
    // those directly because libmpv handles HLS range requests internally.
    final resolvedContentType = res.headers.value("content-type");
    if (resolvedContentType == "application/vnd.apple.mpegurl") {
      return dio_lib.Response<Uint8List>(
        statusCode: 301,
        statusMessage: "M3U8 Redirect",
        headers: Headers.fromMap({
          "location": [url],
          "content-type": ["application/vnd.apple.mpegurl"],
        }),
        requestOptions: RequestOptions(path: request.requestedUri.toString()),
        isRedirect: true,
      );
    }

    AppLogger.log.i(
      "Streaming ${track.query.name}\n"
      "Status Code: ${res.statusCode}\n"
      "Headers: ${res.headers.map}",
    );

    if (!userPreferences.cacheMusic) {
      return res;
    }

    final resStream = res.data!.stream.asBroadcastStream();

    final trackPartialCacheFile = File("${trackCacheFile.path}.part");
    if (!await trackPartialCacheFile.exists()) {
      await trackPartialCacheFile.create(recursive: true);
    }

    final partialCacheFileSink =
        trackPartialCacheFile.openWrite(mode: FileMode.writeOnlyAppend);
    final contentRange = res.headers.value("content-range") != null
        ? ContentRangeHeader.parse(res.headers.value("content-range") ?? "")
        : ContentRangeHeader(0, 0, 0);

    resStream.listen(
      (data) {
        partialCacheFileSink.add(data);
      },
      onError: (e, stack) {
        partialCacheFileSink.close();
      },
      onDone: () async {
        await partialCacheFileSink.close();

        final fileLength = await trackPartialCacheFile.length();
        if (fileLength != contentRange.total) return;

        await trackPartialCacheFile.rename(trackCacheFile.path);

        if ((track.qualityPreset ?? kFallbackAudioSourcePresets.first)
                .getFileExtension() ==
            "weba") {
          return;
        }

        final imageBytes = await ServiceUtils.downloadImage(
          track.query.album.images.asUrlString(
            placeholder: ImagePlaceholder.albumArt,
            index: 1,
          ),
        );

        await MetadataGod.writeMetadata(
          file: trackCacheFile.path,
          metadata: track.query.toMetadata(
            imageBytes: imageBytes,
            fileLength: fileLength,
          ),
        ).catchError((e, stackTrace) {
          AppLogger.reportError(e, stackTrace);
        });
      },
      cancelOnError: true,
    );

    res.data?.stream = resStream;
    return res;
  }

  /// Relays the CDN body through the local server.
  ///
  /// libmpv opens every stream with `Range: bytes=0-`; we forward that as-is
  /// so the CDN serves the whole file in one response. Chunking it made the
  /// second range 403 on some googlevideo URLs and left mpv with a partial
  /// file. This also keeps libmpv on plain HTTP to loopback, away from its
  /// bundled TLS stack.
  Future<Response> proxyTrack(Request request, SourcedTrack track) async {
    final requestedRange = request.headers['range'];
    final range = boundedRange(requestedRange);

    Options options(String targetUrl) => Options(
          headers: {
            'user-agent': _userAgentForUrl(targetUrl),
            'accept-encoding': 'identity',
            'referer': 'https://www.youtube.com/',
            'range': range,
          },
          responseType: ResponseType.stream,
          validateStatus: (status) => status! < 400,
          followRedirects: true,
          maxRedirects: 8,
        );

    final notifier = ref.read(sourcedTrackProvider(track.query).notifier);
    late dio_lib.Response<ResponseBody> res;
    late String url;
    AppLogger.log.i(
      'Proxy request for ${track.query.name}\n'
      'Range: $requestedRange -> $range\n'
      'URL: ${_urlTag(track.url ?? '')}',
    );
    try {
      (res, url) = await _getFirstWorkingStream(track, options);
    } catch (e) {
      // The first CDN hit often 403s on a freshly-minted URL; try a fresh
      // manifest, then another video match before surfacing the error.
      AppLogger.log.w(
        'All CDN URLs failed for ${track.query.name}; refreshing the stream',
        error: e,
      );
      try {
        final refreshed = await notifier.refreshStreamingUrl();
        (res, url) = await _getFirstWorkingStream(refreshed, options);
      } catch (refreshError) {
        AppLogger.log.w(
          'Refreshing failed for ${track.query.name}; trying the next match',
          error: refreshError,
        );
        final sibling = await notifier.swapWithNextSibling();
        (res, url) = await _getFirstWorkingStream(sibling, options);
      }
    }

    AppLogger.log.i(
      'Proxying ${track.query.name}\n'
      'Range: $requestedRange -> $range\n'
      'URL: ${_urlTag(url)}\n'
      'Status Code: ${res.statusCode}\n'
      'Headers: ${res.headers.map}',
    );

    final headers = <String, List<String>>{
      for (final entry in res.headers.map.entries)
        if (!_strippedProxyHeaders.contains(entry.key.toLowerCase()))
          entry.key: entry.value,
    };
    headers.putIfAbsent('accept-ranges', () => const ['bytes']);

    return Response(
      res.statusCode!,
      body: res.data?.stream,
      headers: headers,
    );
  }

  /// @head('/stream/<trackId>')
  Future<Response> headStreamTrackId(Request request, String trackId) async {
    try {
      final sourcedTrack = await _getSourcedTrack(request, trackId);

      if (sourcedTrack == null) {
        return Response.notFound("Track not found in the current queue");
      }

      final res = await streamTrackInformation(
        request,
        sourcedTrack,
      );

      return Response(
        res.statusCode!,
        headers: res.headers.map,
      );
    } catch (e, stack) {
      AppLogger.reportError(e, stack);
      return Response.internalServerError();
    }
  }

  /// @get('/stream/<trackId>')
  Future<Response> getStreamTrackId(Request request, String trackId) async {
    try {
      final sourcedTrack = await _getSourcedTrack(request, trackId);

      if (sourcedTrack == null) {
        return Response.notFound("Track not found in the current queue");
      }

      // Serve from the local cache when available (no YouTube request needed).
      if (userPreferences.cacheMusic) {
        final trackCacheFile =
            File(await _getTrackCacheFilePath(sourcedTrack));
        if (await trackCacheFile.exists()) {
          final res = await streamTrack(request, sourcedTrack, request.headers);
          if (res.data is ResponseBody) {
            return Response(
              res.statusCode!,
              body: (res.data as ResponseBody).stream,
              headers: res.headers.map,
            );
          }
          return Response(res.statusCode!, body: res.data, headers: res.headers.map);
        }
      }

      // Proxy every non-cached track. libmpv's native HTTP stack asks for an
      // open-ended range that googlevideo sometimes rejects, and its bundled
      // TLS stack is a second failure point; the local relay avoids both.
      try {
        return await proxyTrack(request, sourcedTrack);
      } catch (e, stack) {
        AppLogger.reportError(e, stack);
        final url = sourcedTrack.url;
        if (url != null) {
          AppLogger.log.w(
            'Proxy failed for ${sourcedTrack.query.name}, '
            'falling back to the CDN redirect',
          );
          return Response.found(url);
        }
        return Response.internalServerError();
      }
    } catch (e, stack) {
      AppLogger.reportError(e, stack);
      return Response.internalServerError();
    }
  }

  /// @get('/playback/toggle-playback')
  Future<Response> togglePlayback(Request request) async {
    audioPlayer.isPlaying
        ? await audioPlayer.pause()
        : await audioPlayer.resume();

    return Response.ok("Playback toggled");
  }

  /// @get('/playback/previous')
  Future<Response> previousTrack(Request request) async {
    await audioPlayer.skipToPrevious();
    return Response.ok("Previous track");
  }

  /// @get('/playback/next')
  Future<Response> nextTrack(Request request) async {
    await audioPlayer.skipToNext();
    return Response.ok("Next track");
  }
}

final serverPlaybackRoutesProvider =
    Provider((ref) => ServerPlaybackRoutes(ref));
