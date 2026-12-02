import 'dart:isolate';

  import 'package:flutter/foundation.dart';
  import 'package:http/http.dart' as http;
  import 'package:watchtower/modules/music/services/youtube_engine/newpipe_engine.dart';
  import 'package:watchtower/modules/music/services/youtube_engine/youtube_engine.dart';
  // import 'package:youtube_explode_dart/solvers.dart';
  import 'package:youtube_explode_dart/youtube_explode_dart.dart';

  import 'dart:async';

  /// The package probes the first stream with HEAD and throws away the whole
  /// manifest on 403. googlevideo routinely 403s the muxed video stream while
  /// the audio-only stream is fine, so answer the probe optimistically. The
  /// proxy performs the real request with the client-matching user-agent.
  class _HeadTolerantYoutubeHttpClient extends YoutubeHttpClient {
    _HeadTolerantYoutubeHttpClient([http.Client? inner]) : super(inner);

    @override
    Map<String, String> get headers => {
          ...super.headers,
          // youtube_explode_dart still ships a 2021 Chrome user-agent. YouTube
          // serves the bot-check page to that string on some networks, which
          // makes search return zero results and playback fail with
          // TrackNotFoundError. Keep the request looking like a current browser.
          'user-agent':
              'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
              '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
          'cookie': 'CONSENT=YES+cb; SOCS=CAI',
        };

    @override
    Future<http.StreamedResponse> send(http.BaseRequest request) async {
      if (request.method == 'HEAD') {
        return http.StreamedResponse(
          const Stream<List<int>>.empty(),
          200,
          request: request,
        );
      }
      return super.send(request);
    }
  }

  /// It contains methods that are computationally expensive
  class IsolatedYoutubeExplode {
    final Isolate _isolate;
    final SendPort _sendPort;
    final ReceivePort _receivePort;

    IsolatedYoutubeExplode._(
      Isolate isolate,
      ReceivePort receivePort,
      SendPort sendPort,
    )   : _isolate = isolate,
          _receivePort = receivePort,
          _sendPort = sendPort;

    static IsolatedYoutubeExplode? _instance;

    static IsolatedYoutubeExplode get instance => _instance!;

    static bool get isInitialized => _instance != null;

    static Future<void> initialize() async {
      if (_instance != null) {
        return;
      }

      final completer = Completer<SendPort>();

      final receivePort = ReceivePort();

      /// Listen for the main isolate to set the main port
      final subscription = receivePort.listen((message) {
        if (message is SendPort) {
          completer.complete(message);
        }
      });

      final isolate = await Isolate.spawn(_isolateEntry, receivePort.sendPort);

      _instance = IsolatedYoutubeExplode._(
        isolate,
        receivePort,
        await completer.future,
      );

      if (completer.isCompleted) {
        subscription.cancel();
      }
    }

    static Future<void> _isolateEntry(SendPort mainSendPort) async {
      final receivePort = ReceivePort();
      // final solver = await DenoEJSSolver.init();
      final youtubeExplode = YoutubeExplode(
        httpClient: _HeadTolerantYoutubeHttpClient(),
      );
      final stopWatch = kDebugMode ? Stopwatch() : null;

      /// Send the main port to the main isolate
      mainSendPort.send(receivePort.sendPort);

      receivePort.listen((message) async {
        final SendPort replyPort = message[0];
        final String methodName = message[1];
        final List<dynamic> arguments = message[2];

        if (stopWatch != null) {
          if (stopWatch.isRunning) {
            stopWatch.stop();
            final symbol = stopWatch.elapsedMilliseconds < 1000 ? "⚠️" : "️";
            debugPrint(
              "$symbol YoutubeExplode operation gap ${stopWatch.elapsedMilliseconds} ms",
            );
            stopWatch.reset();
          } else {
            stopWatch.start();
          }
        }

        // Run the requested method on YoutubeExplode
        var result = switch (methodName) {
          "search" => youtubeExplode.search
              .search(
                arguments[0] as String,
                filter: arguments.elementAtOrNull(1) ?? TypeFilters.video,
              )
              .then((s) => s.toList()),
          "video" => youtubeExplode.videos.get(arguments[0] as String),
          "manifest" => youtubeExplode.videos.streamsClient.getManifest(
              arguments[0] as String,
              requireWatchPage: arguments.elementAtOrNull(1) ?? true,
              ytClients: arguments.elementAtOrNull(2) as List<YoutubeApiClient>?,
            ),
          _ => throw ArgumentError('Invalid method name: $methodName'),
        };

        replyPort.send(await result);
      });
    }

    Future<T> _runMethod<T>(String methodName, List<dynamic> args) {
      final completer = Completer<T>();
      final responsePort = ReceivePort();

      responsePort.listen((message) {
        completer.complete(message as T);
        responsePort.close();
      });

      _sendPort.send([responsePort.sendPort, methodName, args]);
      return completer.future;
    }

    Future<List<Video>> search(
      String query, {
      SearchFilter? filter,
    }) async {
      return _runMethod<List<Video>>("search", [query]);
    }

    Future<Video> video(String videoId) async {
      return _runMethod<Video>("video", [videoId]);
    }

    Future<StreamManifest> manifest(
      String videoId, {
      bool requireWatchPage = false,
      List<YoutubeApiClient>? ytClients,
    }) async {
      return _runMethod<StreamManifest>("manifest", [
        videoId,
        requireWatchPage,
        ytClients,
      ]);
    }

    void dispose() {
      _receivePort.close();
      _isolate.kill(priority: Isolate.immediate);
    }
  }

  class YouTubeExplodeEngine implements YouTubeEngine {
    static final _youtubeExplode = IsolatedYoutubeExplode.instance;

    /// Android first: it is the client that needs no PO token, and its URLs
    /// are the least likely to be bot-checked. The other clients stay in the
    /// manifest so playback has an alternate CDN URL when one client's URL is
    /// rejected.
    static final _manifestClients = [
      YoutubeApiClient.androidSdkless,
      YoutubeApiClient.ios,
      YoutubeApiClient.android,
    ];

    static bool get isAvailableForPlatform => true;

    static Future<bool> isInstalled() async {
      return true;
    }

    static StreamManifest _mapAudioStreams(StreamManifest streamManifest) {
      final audioStreams = streamManifest.audioOnly.where(
        (stream) => stream.bitrate.bitsPerSecond >= 40960,
      );

      return StreamManifest(
        audioStreams.map(
          (stream) => AudioOnlyStreamInfo(
            stream.videoId,
            stream.tag,
            stream.url,
            stream.container,
            stream.size,
            stream.bitrate,
            stream.audioCodec,
            switch (stream.bitrate.bitsPerSecond) {
              > 130 * 1024 => "high",
              > 64 * 1024 => "medium",
              _ => "low",
            },
            stream.fragments,
            stream.codec,
            stream.audioTrack,
          ),
        ),
      );
    }

    /// The package deduplicates streams by tag, so a single manifest call with
    /// several clients keeps only the first client's URLs. Query each client
    /// separately to keep every client's CDN URL as a playback fallback.
    static Future<StreamManifest> _fetchManifestPerClient(
      String videoId,
    ) async {
      final streams = <AudioOnlyStreamInfo>[];
      Object? lastError;
      StackTrace? lastStack;

      for (final client in _manifestClients) {
        try {
          final manifest = await _youtubeExplode.manifest(
            videoId,
            requireWatchPage: false,
            ytClients: [client],
          );
          streams.addAll(_mapAudioStreams(manifest).audioOnly);
        } catch (error, stack) {
          lastError = error;
          lastStack = stack;
          debugPrint(
            '[Music] YouTube manifest failed for $videoId with '
            '${client.payload['context']?['client']?['clientName']}: $error',
          );
        }
      }

      if (streams.isEmpty && lastError != null) {
        Error.throwWithStackTrace(lastError, lastStack!);
      }
      return StreamManifest(streams);
    }

    @override
    Future<StreamManifest> getStreamManifest(String videoId) async {
      await IsolatedYoutubeExplode.initialize();

      Object? lastError;
      StackTrace? lastStack;
      try {
        final mapped = await _fetchManifestPerClient(videoId);
        if (mapped.audioOnly.isNotEmpty) return mapped;
        debugPrint(
          '[Music] YouTube manifest for $videoId had no audio streams; '
          'trying NewPipe',
        );
      } catch (error, stack) {
        lastError = error;
        lastStack = stack;
        debugPrint('[Music] YouTube manifest failed for $videoId: $error');
      }

      if (NewPipeEngine.isAvailableForPlatform) {
        try {
          final fallback = await NewPipeEngine().getStreamManifest(videoId);
          if (fallback.audioOnly.isNotEmpty) return fallback;
        } catch (error) {
          debugPrint('[Music] NewPipe manifest failed for $videoId: $error');
        }
      }

      if (lastError != null) {
        Error.throwWithStackTrace(lastError, lastStack!);
      }
      return StreamManifest(const []);
    }

    @override
    Future<Video> getVideo(String videoId) async {
      await IsolatedYoutubeExplode.initialize();
      try {
        return await _youtubeExplode.video(videoId);
      } catch (error) {
        if (NewPipeEngine.isAvailableForPlatform) {
          try {
            return await NewPipeEngine().getVideo(videoId);
          } catch (_) {}
        }
        rethrow;
      }
    }

    @override
    Future<(Video, StreamManifest)> getVideoWithStreamInfo(String videoId) async {
      await IsolatedYoutubeExplode.initialize();

      final video = await getVideo(videoId);
      final streamManifest = await getStreamManifest(videoId);

      return (video, streamManifest);
    }

    @override
    Future<List<Video>> searchVideos(String query) async {
      await IsolatedYoutubeExplode.initialize();

      try {
        final results = await _youtubeExplode.search(
          query,
          filter: TypeFilters.video,
        );
        if (results.isNotEmpty) return results;
        debugPrint('[Music] YouTube search returned no results for "$query"');
      } catch (error) {
        debugPrint('[Music] YouTube search failed for "$query": $error');
      }

      if (NewPipeEngine.isAvailableForPlatform) {
        try {
          final results = await NewPipeEngine().searchVideos(query);
          if (results.isNotEmpty) return results;
        } catch (error) {
          debugPrint('[Music] NewPipe search failed for "$query": $error');
        }
      }
      return const [];
    }

    @override
    void dispose() {
      IsolatedYoutubeExplode.instance.dispose();
    }
  }
  