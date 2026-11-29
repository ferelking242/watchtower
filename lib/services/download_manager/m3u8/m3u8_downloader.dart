import 'dart:io'
    if (dart.library.js_interop) 'package:watchtower/utils/io_stub.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:watchtower/models/chapter.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/models/video.dart';
import 'package:watchtower/providers/storage_provider.dart';
import 'package:watchtower/services/anti_bot/browser_fetch.dart';
import 'package:watchtower/services/http/m_client.dart';
import 'package:watchtower/services/http/rhttp/src/model/settings.dart';
import 'package:watchtower/services/download_manager/m3u8/models/download.dart';
import 'package:watchtower/services/download_manager/m3u8/models/ts_info.dart';
import 'package:watchtower/services/download_manager/partial/hls_segment_manifest.dart';
import 'package:watchtower/services/download_manager/m3u8/ffmpeg_merge_service.dart';
import 'package:watchtower/services/download_manager/download_isolate_pool.dart';
import 'package:watchtower/services/download_manager/download_settings_service.dart';
import 'package:watchtower/services/download_manager/m_downloader.dart';
import 'package:watchtower/utils/chapter_link.dart';
import 'package:watchtower/utils/extensions/string_extensions.dart';
import 'package:watchtower/utils/log/logger.dart';
import 'package:path/path.dart' as path;
import 'package:convert/convert.dart';
import 'package:http/http.dart' as http;

typedef TsMergeRunner =
    Future<void> Function(String outputFile, List<String> segmentPaths);

class M3u8Downloader {
  final String m3u8Url;
  final String downloadDir;
  final Map<String, String>? headers;
  final String fileName;
  final int concurrentDownloads;
  final Chapter chapter;
  final List<Track>? subtitles;
  @visibleForTesting
  final TsMergeRunner? mergeRunner;

  /// Source page URL — used as Referer header (anti-403 fix)
  final String? refererUrl;

  /// Extension (source) id, forwarded so a blocked CDN request can be replayed
  /// inside the browser session that already holds the clearance for it.
  final int? sourceId;

  /// Audio rendition resolved from the master playlist, muxed in at assembly.
  /// Null when the video variant carries its own audio.
  String? _audioPlaylistUrl;

  static var httpClient = MClient.httpClient(
    settings: const ClientSettings(
      throwOnStatusCode: false,
      tlsSettings: TlsSettings(verifyCertificates: true),
    ),
  );

  /// Client used for Surrit (MissAV) media.
  ///
  /// That CDN refuses the Rust client on its TLS fingerprint — with the correct
  /// referer and even after a browser session has cleared the site — while the
  /// same request from Dart's `HttpClient` is served. Playlists and segments
  /// therefore go through the Dart transport; every other host keeps the pooled
  /// Rust client it was tuned for.
  static final _dartHttpClient = MClient.httpClient(
    reqcopyWith: const {'useDartHttpClient': true},
  );

  http.Client _clientFor(String url) =>
      BrowserFetchService.isMissAvMediaUrl(url) ? _dartHttpClient : httpClient;

  M3u8Downloader({
    required this.m3u8Url,
    required this.downloadDir,
    required this.fileName,
    this.headers,
    required this.chapter,
    this.concurrentDownloads = 1,
    required this.subtitles,
    this.refererUrl,
    this.sourceId,
    this.mergeRunner,
  });

  /// Item type drives progress rendering; the chapter may arrive with an
  /// unloaded IsarLink, so resolve it (falling back to the manga default)
  /// instead of dereferencing `chapter.manga.value!`.
  ItemType get _itemType =>
      resolveChapterManga(chapter)?.itemType ?? ItemType.manga;

  void _log(String message) {
    AppLogger.log(
      '[M3u8Downloader] $message',
      logLevel: LogLevel.debug,
      tag: LogTag.hls,
    );
  }

  void close() {
    DownloadIsolatePool.instance.cancelTask('m3u8_${chapter.id}');
    isolateChapsSendPorts.remove('${chapter.id}');
  }

  /// Build effective headers, injecting Referer, User-Agent, and cookies.
  Map<String, String> _buildEffectiveHeaders({String? urlOverride}) {
    final uri = Uri.tryParse(urlOverride ?? m3u8Url);
    final origin = uri != null ? '${uri.scheme}://${uri.host}' : '';
    final effectiveReferer = refererUrl ?? origin;

    final merged = <String, String>{
      'User-Agent': _appUserAgent(),
      if (effectiveReferer.isNotEmpty) 'Referer': effectiveReferer,
      if (origin.isNotEmpty) 'Origin': origin,
      ...?headers,
    };

    // Inject cookies stored for this domain
    final cookies = MClient.getCookiesPref(urlOverride ?? m3u8Url);
    if (cookies.isNotEmpty) {
      merged.addAll(cookies);
      // Only fall back to the app UA when the extension did not name one: a
      // CDN that fingerprints the client (Surrit) refuses a browser UA coming
      // from a non-browser stack, and the extension's own UA is the one that
      // was verified against it.
      if (!_headersNameUserAgent) merged['User-Agent'] = _appUserAgent();
    }

    return merged;
  }

  bool get _headersNameUserAgent => (headers ?? const {}).keys.any(
        (key) => key.toLowerCase() == 'user-agent',
      );

  String _appUserAgent() {
    return 'Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36';
  }

  Future<T> _withRetry<T>(
    Future<T> Function() operation, {
    int maxAttempts = 3,
    Duration delay = const Duration(seconds: 2),
  }) async {
    int attempts = 0;
    while (true) {
      try {
        attempts++;
        return await operation();
      } catch (e) {
        if (attempts >= maxAttempts) {
          throw M3u8DownloaderException(
            'Operation failed after $maxAttempts attempts',
            e,
          );
        }
        _log('Attempt $attempts failed, retrying in ${delay.inSeconds}s: $e');
        await Future.delayed(delay * attempts);
      }
    }
  }

  Future<(List<TsInfo>, Uint8List?, Uint8List?, int?)> _getTsList() async {
    try {
      var effectiveUrl = m3u8Url;
      // Fetch with full headers (anti-403)
      var m3u8Body = await _withRetry(() => _getM3u8Body(effectiveUrl));

      // If this is a master playlist (variant streams listed via
      // #EXT-X-STREAM-INF), follow the highest-bandwidth variant first,
      // otherwise we'd "download" the variant playlist URLs as if they were
      // TS segments (which produced a few-KB invalid mp4 file).
      if (m3u8Body.contains('#EXT-X-STREAM-INF')) {
        final masterUrl = effectiveUrl;
        final masterBody = m3u8Body;
        final variantUrl = _pickBestVariant(masterUrl, masterBody);
        if (variantUrl != null) {
          _log('Master playlist detected, switching to variant: $variantUrl');
          effectiveUrl = variantUrl;
          m3u8Body = await _withRetry(() => _getM3u8Body(effectiveUrl));
          // The variant holds no audio of its own: the rendition has to be
          // muxed in at assembly time or the file downloads silent.
          _audioPlaylistUrl = defaultAudioRenditionUrl(masterUrl, masterBody);
          if (_audioPlaylistUrl != null) {
            _log('Separate audio rendition: $_audioPlaylistUrl');
          }
        }
      }

      final tsList = _parseTsList(effectiveUrl, m3u8Body);
      final mediaSequence = _extractMediaSequence(m3u8Body);

      _log("Total TS files to download: ${tsList.length}");

      final (key, iv) = await _getM3u8KeyAndIv(m3u8Body, effectiveUrl);
      if (key != null) _log("TS Key found");
      if (iv != null) _log("TS IV found");
      if (mediaSequence != null) _log("Media sequence: $mediaSequence");

      return (tsList, key, iv, mediaSequence);
    } catch (e) {
      // If we get a 403, attempt to re-fetch with refreshed headers
      _log('Failed to get TS list, attempting header refresh: $e');
      throw M3u8DownloaderException('Failed to get TS list', e);
    }
  }

  Future<void> download(void Function(DownloadProgress) onProgress) async {
    final tempDir = path.join(downloadDir, 'temp');
    await StorageProvider().createDirectorySafely(tempDir);

    try {
      final (tsList, key, iv, mediaSequence) = await _getTsList();

      // Persist the playlist order and each fragment's duration before the
      // transfer starts. It is what lets an interrupted episode be played back
      // on its real timeline instead of as a truncated file.
      await _writeSegmentManifest(tsList, tempDir);

      final (tsListToDownload, completedSegments, downloadedBytes) =
          await _getResumeState(tsList, tempDir);
      _log('Downloading ${tsListToDownload.length} segments...');

      if (completedSegments > 0) {
        onProgress(
          DownloadProgress(
            completedSegments,
            tsList.length,
            _itemType,
            downloadedBytes: downloadedBytes,
          ),
        );
      }

      await _downloadSegmentsWithProgress(
        tsListToDownload,
        tempDir,
        key,
        iv,
        mediaSequence,
        onProgress,
        totalSegments: tsList.length,
        initialCompletedSegments: completedSegments,
        initialDownloadedBytes: downloadedBytes,
      );

      for (var element in subtitles ?? <Track>[]) {
        final subtitleFile = File(
          path.join('${downloadDir}_subtitles', '${element.label}.srt'),
        );
        if (subtitleFile.existsSync()) {
          _log('Subtitle file already exists: ${element.label}');
          continue;
        }
        _log('Downloading subtitle file: ${element.label}');
        if (element.file == null || element.file!.trim().isEmpty) {
          _log('Warning: No subtitle file: ${element.label}');
          continue;
        }
        subtitleFile.createSync(recursive: true);
        if (element.file!.startsWith("http")) {
          final response = await _withRetry(
            () => httpClient.get(
              Uri.parse(element.file ?? ''),
              headers: _buildEffectiveHeaders(),
            ),
          );
          if (response.statusCode != 200) {
            _log('Warning: Failed to download subtitle file: ${element.label}');
            continue;
          }
          _log('Subtitle file downloaded: ${element.label}');
          await subtitleFile.writeAsBytes(response.bodyBytes);
        } else {
          _log('Subtitle file written: ${element.label}');
          await subtitleFile.writeAsString(element.file!);
        }
      }
    } catch (e) {
      AppLogger.log("Download failed", logLevel: LogLevel.error);
      AppLogger.log(e.toString(), logLevel: LogLevel.error);
      throw M3u8DownloaderException('Download failed', e);
    } finally {
      await _removeEmptyTempDirectoryWhenOutputExists(fileName, tempDir);
      close();
    }
  }

  Future<void> _removeEmptyTempDirectoryWhenOutputExists(
    String outputFile,
    String tempDir,
  ) async {
    try {
      if (!await File(outputFile).exists()) return;
      final directory = Directory(tempDir);
      if (!await directory.exists()) return;
      if (await directory.list(followLinks: false).isEmpty) {
        await directory.delete();
      }
    } catch (error) {
      _log('Warning: failed to clean empty temporary directory: $error');
    }
  }

  @visibleForTesting
  Future<void> removeEmptyTempDirectoryWhenOutputExistsForTesting(
    String outputFile,
    String tempDir,
  ) => _removeEmptyTempDirectoryWhenOutputExists(outputFile, tempDir);

  /// Returns the pending segments plus the durable progress already present
  /// on disk. A resumed HLS task must keep the original playlist denominator;
  /// otherwise the progress bar jumps backwards when only the remaining
  /// segments are submitted to the isolate. Empty files are deliberately not
  /// counted as complete: a zero-byte segment is never valid media and must
  /// be downloaded again.
  Future<(List<TsInfo>, int, int)> _getResumeState(
    List<TsInfo> tsList,
    String tempDir,
  ) async {
    final pending = <TsInfo>[];
    var completedSegments = 0;
    var downloadedBytes = 0;

    for (final segment in tsList) {
      final tsFile = File(path.join(tempDir, '${segment.name}.ts'));
      final doneFile = File('${tsFile.path}.done');
      if (tsFile.existsSync() && doneFile.existsSync()) {
        try {
          final size = await tsFile.length();
          if (size <= 0) {
            pending.add(segment);
            continue;
          }
          completedSegments++;
          downloadedBytes += size;
        } catch (_) {
          pending.add(segment);
        }
      } else {
        pending.add(segment);
      }
    }

    return (pending, completedSegments, downloadedBytes);
  }

  @visibleForTesting
  Future<(List<TsInfo>, int, int)> getResumeStateForTesting(
    List<TsInfo> tsList,
    String tempDir,
  ) => _getResumeState(tsList, tempDir);

  Future<void> _downloadSegmentsWithProgress(
    List<TsInfo> segments,
    String tempDir,
    Uint8List? key,
    Uint8List? iv,
    int? mediaSequence,
    void Function(DownloadProgress) onProgress, {
    required int totalSegments,
    required int initialCompletedSegments,
    required int initialDownloadedBytes,
  }) async {
    final completer = Completer<void>();
    final taskId = 'm3u8_${chapter.id}';

    isolateChapsSendPorts['${chapter.id}'] = true;

    await DownloadIsolatePool.instance.submitM3u8Download(
      taskId: taskId,
      segments: segments,
      tempDir: tempDir,
      key: key,
      iv: iv,
      mediaSequence: mediaSequence,
      totalSegments: totalSegments,
      initialCompletedSegments: initialCompletedSegments,
      initialDownloadedBytes: initialDownloadedBytes,
      concurrentDownloads: concurrentDownloads,
      headers: _buildEffectiveHeaders(),
      itemType: _itemType,
      sourceId: sourceId,
      writeMode: DownloadSettingsService.instance.downloadWriteMode,
      speedLimitKBs: DownloadSettingsService.instance.speedLimitKBs,
      onProgress: (progress) {
        onProgress(progress);
      },
      onComplete: () async {
        try {
          await _mergeSegmentsAndCleanTemp(fileName, tempDir, onProgress);
          if (!completer.isCompleted) completer.complete();
        } catch (e, st) {
          _log('Merge failed: $e\n$st');
          if (!completer.isCompleted) completer.completeError(e, st);
        }
      },
      onError: (error) {
        if (!completer.isCompleted) {
          completer.completeError(error);
        }
      },
      onCancelled: () {
        if (!completer.isCompleted) {
          completer.complete();
        }
      },
    );

    return completer.future;
  }

  /// Persists the playlist order and per-fragment durations next to the
  /// fragments. The fMP4 initialization fragment is stored separately by name
  /// so a partial playback can emit it through `#EXT-X-MAP`.
  Future<void> _writeSegmentManifest(List<TsInfo> tsList, String tempDir) async {
    String? initSegmentName;
    final mediaSegments = <HlsSegmentEntry>[];
    for (final segment in tsList) {
      if (segment.isInitialization) {
        initSegmentName = '${segment.name}.ts';
        continue;
      }
      mediaSegments.add(
        HlsSegmentEntry(name: segment.name, durationMs: segment.durationMs),
      );
    }
    await HlsSegmentManifest.write(
      tempDir,
      HlsSegmentManifest(
        segments: mediaSegments,
        initSegmentName: initSegmentName,
      ),
    );
  }

  /// Merges the downloaded fragments and removes the resumable working
  /// directory only after a successful merge.
  Future<void> _mergeSegmentsAndCleanTemp(
    String outputFile,
    String tempDir,
    void Function(DownloadProgress) onProgress,
  ) async {
    await _mergeSegments(outputFile, tempDir, onProgress);

    // A failed merge must preserve valid fragments so a retry can resume.
    // Cleanup is deliberately after _mergeSegments succeeds, rather than in
    // a finally block, so a stale output file cannot hide a failed merge.
    if (await File(outputFile).exists() && await Directory(tempDir).exists()) {
      try {
        await Directory(tempDir).delete(recursive: true);
      } catch (e) {
        _log('Warning: failed to clean temporary directory: $e');
      }
    }
  }

  @visibleForTesting
  Future<void> mergeSegmentsAndCleanTempForTesting(
    String outputFile,
    String tempDir,
    void Function(DownloadProgress) onProgress,
  ) => _mergeSegmentsAndCleanTemp(outputFile, tempDir, onProgress);

  Future<void> _mergeSegments(
    String outputFile,
    String tempDir,
    void Function(DownloadProgress) onProgress,
  ) async {
    _log('Merging segments...');
    // Announce the second pass so the queue restarts the bar as a golden,
    // indeterminate pass. Assembly + mux copies the whole episode and can run
    // for minutes on a phone; without this the bar sits at 100% (or the last
    // segment count) and the download looks stalled. The event carries no
    // counters: it must not overwrite the stored transfer totals.
    onProgress(
      DownloadProgress(0, 0, _itemType, isMerging: true),
    );
    try {
      await _mergeTsToMp4(outputFile, tempDir);

      // Measure the actual merged file size so Isar stores the real value
      // instead of the segment-count estimate (which is always an under-estimate
      // because TS container overhead is not included in the per-segment average).
      int? actualBytes;
      try {
        actualBytes = await File(outputFile).length();
        _log(
          'Merge size: ${(actualBytes / 1024 / 1024).toStringAsFixed(1)} MB  path=$outputFile',
        );
      } catch (e) {
        _log('Warning: could not stat merged file: $e');
      }

      onProgress.call(
        DownloadProgress(
          1,
          1,
          _itemType,
          isCompleted: true,
          downloadedBytes: actualBytes,
          totalBytes: actualBytes,
        ),
      );
      _log('Merge completed successfully');
    } catch (e) {
      throw M3u8DownloaderException('Failed to merge segments', e);
    }
  }

  Future<void> _mergeTsToMp4(String fileName, String directory) async {
    try {
      final dir = Directory(directory);
      final files =
          (await dir.list().where((entity) {
            if (!entity.path.endsWith('.ts')) return false;
            final file = File(entity.path);
            final marker = File('${entity.path}.done');
            return marker.existsSync() && file.lengthSync() > 0;
          }).toList())..sort((a, b) {
            final aIndex = int.parse(
              a.path.substringAfter("TS_").substringBefore("."),
            );
            final bIndex = int.parse(
              b.path.substringAfter("TS_").substringBefore("."),
            );
            return aIndex.compareTo(bIndex);
          });

      if (files.isEmpty) {
        throw M3u8DownloaderException(
          'No valid completed TS segments found in $directory',
        );
      }

      // Assemble atomically: FFmpeg writes to <name>.mp4.part, the result is
      // validated, then it replaces the final file. A crash or a failed mux can
      // no longer leave a truncated file masquerading as a finished download.
      final partFile = File('$fileName.part');
      if (await partFile.exists()) await partFile.delete();

      final segmentPaths = files.map((file) => file.path).toList();
      final runner = mergeRunner ?? _runFfmpegMerge;
      await runner(partFile.path, segmentPaths);

      // A successful mux always leaves a non-empty file; FFmpeg exits non-zero
      // (and the runner throws) when the joined stream carries no muxable
      // streams, so a zero-byte output can only mean a broken runner.
      if (!await partFile.exists() || await partFile.length() <= 0) {
        throw M3u8DownloaderException('Assembled output is empty ($fileName)');
      }

      final out = File(fileName);
      if (await out.exists()) await out.delete();
      await partFile.rename(out.path);
    } catch (e) {
      final partFile = File('$fileName.part');
      if (await partFile.exists()) {
        try {
          await partFile.delete();
        } catch (_) {}
      }
      if (e is M3u8DownloaderException) rethrow;
      throw M3u8DownloaderException('Failed to merge TS files', e);
    }
  }

  Future<void> _runFfmpegMerge(
    String outputFile,
    List<String> segmentPaths,
  ) async {
    await FfmpegMergeService.assembleToMp4(
      outputFile: outputFile,
      segmentPaths: segmentPaths,
      audioPlaylistUrl: _audioPlaylistUrl,
      headers: _buildEffectiveHeaders(),
    );
  }

  Future<String> _getM3u8Body(String url) async {
    final effectiveHeaders = _buildEffectiveHeaders(urlOverride: url);

    // A host whose native client was already challenged (Surrit behind MissAV)
    // refuses every native attempt: the verdict is on the client fingerprint,
    // not the request. Skipping the doomed GET here removes two refused
    // round-trips per playlist and per segment, which is what made the download
    // crawl before the browser session even started.
    if (BrowserFetchService.nativeProbeIsPointless(url)) {
      final viaBrowser = await _m3u8BodyViaBrowser(url, effectiveHeaders);
      if (viaBrowser != null) return viaBrowser;
    }

    final response = await _clientFor(url).get(
      Uri.parse(url),
      headers: effectiveHeaders,
    );

    if (response.statusCode == 403) {
      // Remember the verdict so the variant playlist and every later call skip
      // the native probe too.
      BrowserFetchService.markNativeChallenged(url);
      _log('403 Forbidden — retrying with refreshed headers...');
      // Wait briefly and retry with cookies refreshed
      await Future.delayed(const Duration(seconds: 1));
      final retryHeaders = _buildEffectiveHeaders(urlOverride: url);
      final retryResponse = await _clientFor(url).get(
        Uri.parse(url),
        headers: retryHeaders,
      );
      if (retryResponse.statusCode == 200) return retryResponse.body;
      // The host refuses this client's fingerprint, not the request: the same
      // URL loads in the WebView. Replay the playlist in the browser session
      // that already holds the clearance before giving up.
      final viaBrowser = await _m3u8BodyViaBrowser(url, effectiveHeaders);
      if (viaBrowser != null) return viaBrowser;
      throw M3u8DownloaderException(
        'Failed to load m3u8 body (status ${retryResponse.statusCode} after retry)',
      );
    }

    if (response.statusCode != 200) {
      final viaBrowser = await _m3u8BodyViaBrowser(url, effectiveHeaders);
      if (viaBrowser != null) return viaBrowser;
      throw M3u8DownloaderException(
        'Failed to load m3u8 body (status ${response.statusCode})',
      );
    }
    return response.body;
  }

  /// Replays the playlist request inside the browser session of its host.
  ///
  /// Returns `null` when no session can serve the host, so the native error
  /// stands and the caller keeps its original message.
  Future<String?> _m3u8BodyViaBrowser(
    String url,
    Map<String, String> headers,
  ) async {
    if (!BrowserFetchService.isSupported) return null;
    // The session must land on an HTML page to clear the challenge: a WebView
    // navigated straight to a playlist never resolves it. The media host's own
    // origin keeps the later fetch same-origin, so the browser does not need
    // CORS to hand the body back.
    try {
      final response = await BrowserFetchService.fetch(
        url,
        sourceId: sourceId,
        headers: headers,
        pageUrl:
            BrowserFetchService.pageUrlForMissAvMediaRequest(url, headers) ??
            _originOf(url),
        // Surrit answers `Access-Control-Allow-Origin: https://missav.ws` but
        // sends no `Access-Control-Allow-Credentials`, so a credentialed
        // in-page fetch is discarded as a `TypeError` even after the CDN
        // served the bytes. It also refuses a request with no MissAV referrer,
        // which the page's own `Referrer-Policy: same-origin` would strip from
        // a cross-origin fetch — so both are set explicitly here.
        omitCredentials: BrowserFetchService.isMissAvMediaUrl(url),
        referrer: BrowserFetchService.missAvMediaReferrer(url, headers),
        referrerPolicy: BrowserFetchService.isMissAvMediaUrl(url)
            ? 'unsafe-url'
            : null,
      );
      if (response.outcome != BrowserFetchOutcome.resolved) return null;
      final result = response.result!;
      if (result.statusCode != 200 || result.body.isEmpty) return null;
      _log('m3u8 body served by the browser session (${result.statusCode})');
      return result.body;
    } catch (_) {
      return null;
    }
  }

  static String? _originOf(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return null;
    return '${uri.scheme}://${uri.host}/';
  }

  /// Parse a master playlist and return the absolute URL of the variant
  /// stream with the highest BANDWIDTH (best quality available).
  @visibleForTesting
  static String? pickBestVariantForTesting(String baseUrl, String body) =>
      _pickBestVariant(baseUrl, body);

  /// Whether the stream carries its audio in a separate `#EXT-X-MEDIA`
  /// rendition instead of muxing it into the video variant.
  ///
  /// The segment path follows the highest-bandwidth variant only, so without
  /// the rendition below such a stream is written to a silent MP4.
  @visibleForTesting
  static bool hasSeparateAudioRendition(String playlist) {
    final audioGroups = _audioGroups(playlist);
    if (audioGroups.isEmpty) return false;
    for (final line in playlist.split('\n')) {
      if (!line.startsWith('#EXT-X-STREAM-INF')) continue;
      final group = RegExp(
        r'AUDIO="([^"]*)"',
        caseSensitive: false,
      ).firstMatch(line)?.group(1);
      if (group != null && audioGroups.contains(group)) return true;
    }
    return false;
  }

  /// Absolute URL of the audio rendition to mux next to the video variant, or
  /// null when the playlist muxes its own audio.
  @visibleForTesting
  static String? defaultAudioRenditionUrl(String baseUrl, String playlist) {
    if (!hasSeparateAudioRendition(playlist)) return null;
    final audioGroups = _audioGroups(playlist);
    String? firstUri;
    for (final line in playlist.split('\n')) {
      if (!line.contains('#EXT-X-MEDIA')) continue;
      if (!RegExp(r'TYPE=AUDIO', caseSensitive: false).hasMatch(line)) continue;
      final group = RegExp(
        r'GROUP-ID="([^"]*)"',
        caseSensitive: false,
      ).firstMatch(line)?.group(1);
      if (group == null || !audioGroups.contains(group)) continue;
      final uri = RegExp(
        r'URI="([^"]*)"',
        caseSensitive: false,
      ).firstMatch(line)?.group(1);
      if (uri == null || uri.isEmpty) continue;
      final absolute = Uri.parse(baseUrl).resolve(uri).toString();
      // The rendition the player would pick by default is the one the
      // downloaded file must carry.
      if (RegExp(
        r'DEFAULT=YES',
        caseSensitive: false,
      ).hasMatch(line)) {
        return absolute;
      }
      firstUri ??= absolute;
    }
    return firstUri;
  }

  static Set<String> _audioGroups(String playlist) {
    final groups = <String>{};
    for (final line in playlist.split('\n')) {
      if (!line.contains('#EXT-X-MEDIA')) continue;
      if (!RegExp(r'TYPE=AUDIO', caseSensitive: false).hasMatch(line)) continue;
      final group = RegExp(
        r'GROUP-ID="([^"]*)"',
        caseSensitive: false,
      ).firstMatch(line)?.group(1);
      if (group != null && group.isNotEmpty) groups.add(group);
    }
    return groups;
  }

  static String? _pickBestVariant(String baseUrl, String body) {
    final lines = body.split('\n');
    int bestBw = -1;
    String? bestUrl;
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (!line.startsWith('#EXT-X-STREAM-INF')) continue;
      final bwMatch = RegExp(
        r'BANDWIDTH=(\d+)',
        caseSensitive: false,
      ).firstMatch(line);
      final bw = bwMatch != null
          ? int.tryParse(bwMatch.group(1) ?? '') ?? 0
          : 0;
      // The next non-comment, non-empty line is the variant URL.
      String? variant;
      for (var j = i + 1; j < lines.length; j++) {
        final cand = lines[j].trim();
        if (cand.isEmpty || cand.startsWith('#')) continue;
        variant = cand;
        break;
      }
      if (variant == null) continue;
      final absolute = Uri.parse(baseUrl).resolve(variant).toString();
      if (bw > bestBw) {
        bestBw = bw;
        bestUrl = absolute;
      }
    }
    return bestUrl;
  }

  @visibleForTesting
  static List<TsInfo> parseTsListForTesting(String baseUrl, String body) =>
      _parseTsList(baseUrl, body);

  static List<TsInfo> _parseTsList(String baseUrl, String body) {
    final lines = body.split('\n');
    final tsList = <TsInfo>[];
    var index = 1;

    // fMP4 playlists need their initialization fragment before all media
    // fragments. Dropping EXT-X-MAP produces files that may play briefly but
    // fail when seeking.
    String? initRef;
    for (final line in lines) {
      if (!line.trim().startsWith('#EXT-X-MAP')) continue;
      initRef = RegExp(
        r'URI="([^"]+)"',
        caseSensitive: false,
      ).firstMatch(line)?.group(1);
      if (initRef != null && initRef.isNotEmpty) break;
    }
    if (initRef != null && initRef.isNotEmpty) {
      tsList.add(
        TsInfo(
          'TS_0',
          Uri.parse(baseUrl).resolve(initRef).toString(),
          isInitialization: true,
        ),
      );
    }

    // `#EXTINF:<seconds>,` applies to the next URI line. Reading it lets the
    // segment manifest carry the real duration of each fragment, which is what
    // a partial download needs to keep the original timeline when the missing
    // segments are left out.
    var pendingDurationMs = 0;
    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      if (trimmed.startsWith('#EXTINF:')) {
        final value = trimmed.substringAfter('#EXTINF:').substringBefore(',');
        final seconds = double.tryParse(value.trim());
        if (seconds != null && seconds > 0) {
          pendingDurationMs = (seconds * 1000).round();
        }
        continue;
      }
      if (trimmed.startsWith('#')) continue;
      final tsUrl = Uri.parse(baseUrl).resolve(trimmed).toString();
      tsList.add(TsInfo('TS_$index', tsUrl, durationMs: pendingDurationMs));
      pendingDurationMs = 0;
      index++;
    }
    return tsList;
  }

  Future<(Uint8List?, Uint8List?)> _getM3u8KeyAndIv(
    String m3u8Body,
    String playlistUrl,
  ) async {
    try {
      for (final line in m3u8Body.split('\n')) {
        if (!line.contains('#EXT-X-KEY')) continue;

        final (keyUrl, iv) = _extractKeyAttributes(line, playlistUrl);
        if (keyUrl == null) break;

        final response = await _withRetry(
          () => httpClient.get(
            Uri.parse(keyUrl),
            headers: _buildEffectiveHeaders(urlOverride: keyUrl),
          ),
        );
        if (response.statusCode == 200) {
          return (Uint8List.fromList(response.bodyBytes), iv);
        }
      }
      return (null, null);
    } catch (e) {
      throw M3u8DownloaderException('Failed to get m3u8 key and IV', e);
    }
  }

  @visibleForTesting
  static (String?, Uint8List?) extractKeyAttributesForTesting(
    String content,
    String baseUrl,
  ) => _extractKeyAttributes(content, baseUrl);

  static (String?, Uint8List?) _extractKeyAttributes(
    String content,
    String baseUrl,
  ) {
    final keyPattern = RegExp(
      r'#EXT-X-KEY:METHOD=AES-128(?:,URI="([^"]+)")?(?:,IV=0x([A-F0-9]+))?',
      caseSensitive: false,
    );
    final match = keyPattern.firstMatch(content);
    if (match == null) return (null, null);

    String? uri = match.group(1);
    if (uri != null) {
      uri = Uri.parse(baseUrl).resolve(uri).toString();
    }

    final ivStr = match.group(2);
    final iv = ivStr != null
        ? Uint8List.fromList(hex.decode(ivStr.replaceFirst('0x', '')))
        : null;

    return (uri, iv);
  }

  int? _extractMediaSequence(String content) {
    for (final line in content.split('\n')) {
      if (!line.startsWith('#EXT-X-MEDIA-SEQUENCE')) continue;
      return int.tryParse(line.substringAfter(':').trim());
    }
    return null;
  }
}

class M3u8DownloaderException implements Exception {
  final String message;
  final dynamic originalError;

  M3u8DownloaderException(this.message, [this.originalError]);

  @override
  String toString() =>
      'M3u8DownloaderException: $message${originalError != null ? ' ($originalError)' : ''}';
}
