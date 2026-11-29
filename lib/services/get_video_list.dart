import 'dart:async';
import 'dart:convert';
import 'dart:io' if (dart.library.js_interop) 'package:watchtower/utils/io_stub.dart';
import 'package:flutter/foundation.dart';
import 'package:watchtower/models/chapter.dart';
import 'package:watchtower/models/video.dart';
import 'package:watchtower/modules/browse/extension/providers/extension_preferences_providers.dart';
import 'package:watchtower/providers/storage_provider.dart';
import 'package:watchtower/remote/remote_client.dart';
import 'package:watchtower/services/isolate_service.dart';
import 'package:watchtower/services/anti_bot/browser_fetch.dart';
import 'package:watchtower/services/http/persisted_request_metadata.dart';
import 'package:watchtower/services/get_source_preference.dart';
import 'package:watchtower/services/hls_variant_resolver.dart';
import 'package:watchtower/services/youtube_watch_resolver.dart';
import 'package:watchtower/services/torrent_server.dart';
import 'package:watchtower/utils/log/logger.dart';
import 'package:watchtower/utils/chapter_link.dart';
import 'package:watchtower/utils/utils.dart';
import 'package:watchtower/utils/extensions/string_extensions.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:path/path.dart' as p;

import '../models/source.dart';
part 'get_video_list.g.dart';

@riverpod
Future<(List<Video>, bool, List<String>, Directory?)> getVideoList(
  Ref ref, {
  required Chapter episode,
}) async {
  (List<Video>, bool, List<String>, Directory?) result;
  final keepAlive = ref.keepAlive();

  final epManga = resolveChapterManga(episode);
  final srcLabel =
      '${epManga?.source ?? "?"}[${epManga?.lang ?? "?"}]';
  final epLabel = 'ep:${episode.id}';
  AppLogger.log(
    '[$epLabel] getVideoList START  source=$srcLabel  '
    'origin=${episode.url == null ? "n/a" : safeUrlOriginForLog(episode.url!)}  '
    'name="${episode.name}"',
    logLevel: LogLevel.info,
    tag: LogTag.watch,
  );

  // ── Web: all video resolution goes through the remote server ────────────
  if (kIsWeb) {
    try {
      if (epManga == null) {
        throw StateError('Episode ${episode.id} has no linked title '
            '(mangaId=${episode.mangaId})');
      }
      final episodeUrl = episode.url ?? '';
      final sourceId = epManga.sourceId;

      // isLocal source on web → episode.url is already a direct video URL
      final localSrc = getSource(epManga.lang!, epManga.source!, sourceId);
      if (localSrc?.isLocal == true && episodeUrl.isNotEmpty) {
        keepAlive.close();
        return ([Video(episodeUrl, episode.name ?? 'Vidéo', episodeUrl)], false, <String>[], null);
      }

      if (sourceId != null && episodeUrl.isNotEmpty &&
          RemoteClient.instance.isConfigured) {
        final data = await RemoteClient.instance.get(
          '/api/sources/$sourceId/videos',
          params: {'url': episodeUrl},
        );
        final rawVideos = (data['videos'] as List?)?.cast<Map<String, dynamic>>();
        if (rawVideos != null && rawVideos.isNotEmpty) {
          final videos = rawVideos.map((v) => Video(
            v['url'] as String? ?? '',
            v['quality'] as String? ?? episode.name ?? 'Auto',
            v['originalUrl'] as String? ?? v['url'] as String? ?? '',
            headers: (v['headers'] as Map?)?.cast<String, String>(),
          )).toList();
          final source = getSource(
            epManga.lang!,
            epManga.source!,
            sourceId,
          );
          keepAlive.close();
          return (
            _applySourcePreferences(source, videos),
            false,
            <String>[],
            null,
          );
        }
      }
    } catch (e) {
      AppLogger.log('[$epLabel] getVideoList WEB ERROR: $e',
          logLevel: LogLevel.error, tag: LogTag.watch);
    }
    keepAlive.close();
    return (<Video>[], false, <String>[], null);
  }

  try {
    if (epManga == null) {
      throw StateError('Episode ${episode.id} has no linked title '
          '(mangaId=${episode.mangaId})');
    }

    // ── Local/demo source — episode.url IS the direct video URL ──────────
    // Sources flagged isLocal=true (e.g. the FrenchStream Démo web demo
    // source) have no extension code to run and no filesystem to touch.
    // Return the chapter URL directly, exactly like webview_intercept.
    final localSource =
        getSource(epManga.lang!, epManga.source!, epManga.sourceId);
    if (localSource?.isLocal == true) {
      final videoUrl = episode.url ?? '';
      AppLogger.log(
        '[$epLabel] getVideoList LOCAL_SOURCE  '
        'origin=${safeUrlOriginForLog(videoUrl)}',
        logLevel: LogLevel.info,
        tag: LogTag.watch,
      );
      keepAlive.close();
      return (
        [Video(videoUrl, episode.name ?? 'Vidéo', videoUrl)],
        false,
        <String>[],
        null,
      );
    }

    final storageProvider = StorageProvider();
    final mpvDirectory = await storageProvider.getMpvDirectory();
    final mangaDirectory = await storageProvider.getMangaMainDirectory(episode);
    final isLocalArchive =
        (epManga.isLocalArchive ?? false) &&
        epManga.source != "torrent";
    // A linked entry is provider-backed (`isLocalArchive == false`) but its
    // chapter still points at the downloaded file. Check `archivePath` on its
    // own so linking a local series does not break playback.
    final archivePath = (episode.archivePath ?? '').trim();
    final hasArchiveFile =
        archivePath.isNotEmpty && await File(archivePath).exists();
    // Without a resolvable title there is no download folder to look in; skip
    // the on-disk check rather than crashing on a null path.
    final mp4animePath = mangaDirectory == null
        ? null
        : p.join(
            mangaDirectory.path,
            "${episode.name!.replaceForbiddenCharacters(' ').truncateToBytes(kMaxDownloadNameBytes)}.mp4",
          );
    List<String> infoHashes = [];

    // ── Local file path — no extension call needed ────────────────────────
    if ((mp4animePath != null && await File(mp4animePath).exists()) ||
        hasArchiveFile ||
        isLocalArchive) {
      final resolvedLocalPath = hasArchiveFile
          ? archivePath
          : (isLocalArchive ? episode.archivePath : mp4animePath);
      AppLogger.log(
        '[$epLabel] getVideoList LOCAL FILE  path=$resolvedLocalPath',
        logLevel: LogLevel.debug,
        tag: LogTag.watch,
      );
      final animeDir = hasArchiveFile
          ? Directory(p.dirname(archivePath))
          : null;
      final chapterDirectory = (await storageProvider.getMangaChapterDirectory(
        episode,
        mangaMainDirectory: animeDir ?? mangaDirectory,
      ))!;
      final path = resolvedLocalPath;
      if (path == null) {
        AppLogger.log(
          '[$epLabel] getVideoList local archive has no resolvable path, '
          'falling through to the extension',
          logLevel: LogLevel.warning,
          tag: LogTag.watch,
        );
      } else {
        final subtitlesDir = Directory(
          p.join('${chapterDirectory.path}_subtitles'),
        );
        List<Track> subtitles = [];
        if (subtitlesDir.existsSync()) {
          for (var element in subtitlesDir.listSync()) {
            if (element is File) {
              final subtitle = Track(
                label: element.uri.pathSegments.last.replaceAll('.srt', ''),
                file: element.uri.toString(),
              );
              subtitles.add(subtitle);
            }
          }
        }
        AppLogger.log(
          '[$epLabel] getVideoList DONE (local)  subtitles=${subtitles.length}',
          logLevel: LogLevel.info,
          tag: LogTag.watch,
        );
        keepAlive.close();
        return (
          [Video(path, episode.name!, path, subtitles: subtitles)],
          true,
          infoHashes,
          mpvDirectory,
        );
      }
    }

    // ── WebView-intercepted URL — play directly, no extension needed ──────────
    if (epManga.source == 'webview_intercept') {
      final videoUrl = episode.url ?? '';
      AppLogger.log(
        '[$epLabel] getVideoList WEBVIEW_INTERCEPT  '
        'origin=${safeUrlOriginForLog(videoUrl)}',
        logLevel: LogLevel.info,
        tag: LogTag.watch,
      );
      keepAlive.close();
      return (
        [Video(videoUrl, episode.name ?? 'Vidéo', videoUrl)],
        false,
        <String>[],
        mpvDirectory,
      );
    }

    final source = getSource(
      epManga.lang!,
      epManga.source!,
      epManga.sourceId,
    );
    // ── Torrent path ──────────────────────────────────────────────────────
    if ((source?.isTorrent ?? false) ||
        epManga.source == "torrent") {
      AppLogger.log(
        '[$epLabel] getVideoList TORRENT path  archivePath=${episode.archivePath ?? "none"}',
        logLevel: LogLevel.debug,
        tag: LogTag.watch,
      );
      List<Video> list = [];
      List<Video> torrentList = [];
      if (episode.archivePath?.isNotEmpty ?? false) {
        final (videos, infohash) = await MTorrentServer().getTorrentPlaylist(
          episode.url,
          episode.archivePath,
        );
        AppLogger.log(
          '[$epLabel] getVideoList DONE (torrent local)  videos=${videos.length}',
          logLevel: LogLevel.info,
          tag: LogTag.watch,
        );
        keepAlive.close();
        return (videos, false, [infohash ?? ""], mpvDirectory);
      }

      try {
        AppLogger.log(
          '[$epLabel] getVideoList calling extension getVideoList (torrent source)',
          logLevel: LogLevel.info,
          tag: LogTag.watch,
        );
        list = await getIsolateService.get<List<Video>>(
          url: episode.url!,
          source: source,
          serviceType: 'getVideoList',
        );
      } catch (e) {
        AppLogger.log(
          '[$epLabel] getVideoList torrent extension failed, using direct URL: $e',
          logLevel: LogLevel.warning,
          tag: LogTag.watch,
        );
        list = [Video(episode.url!, episode.name!, episode.url!)];
      }

      for (var v in list) {
        final (videos, infohash) = await MTorrentServer().getTorrentPlaylist(
          v.url,
          episode.archivePath,
        );
        for (var video in videos) {
          torrentList.add(
            video..quality = video.quality.substringBeforeLast("."),
          );
          if (infohash != null) {
            infoHashes.add(infohash);
          }
        }
      }
      AppLogger.log(
        '[$epLabel] getVideoList DONE (torrent)  videos=${torrentList.length}  hashes=${infoHashes.length}',
        logLevel: LogLevel.info,
        tag: LogTag.watch,
      );
      keepAlive.close();
      return (torrentList, false, infoHashes, mpvDirectory);
    }

    // ── Extension call ────────────────────────────────────────────────────
    AppLogger.log(
      '[$epLabel] getVideoList calling extension  source=$srcLabel  '
      'origin=${safeUrlOriginForLog(episode.url ?? "")}',
      logLevel: LogLevel.info,
      tag: LogTag.watch,
    );
    final sw = Stopwatch()..start();

    List<Video> list = await getIsolateService.get<List<Video>>(
      url: episode.url!,
      source: source,
      serviceType: 'getVideoList',
    );
    sw.stop();

    List<Video> videos = [];
    for (var video in list) {
      if (!videos.any((element) => element.quality == video.quality)) {
        videos.add(video);
      }
    }

    // Extensions report one opaque "Auto" entry for an HLS master playlist,
    // so the real renditions (250p..1080p) stay invisible and the picker can
    // only offer the CDN's default. Parsing the master costs one small GET and
    // turns that entry into a full, labelled list.
    videos = await expandHlsVariants(
      videos,
      fetchPlaylist: (url) => _fetchHlsPlaylist(url, videos),
    );

    // Some source extensions (lightweight FR streaming wrappers, mostly)
    // have no real CDN backend of their own — they just relay the official
    // YouTube embed the site uses, so they hand back the YouTube watch/embed
    // page verbatim. mpv can't play that page directly, so resolve those
    // entries into actually-playable streams via the same YouTube backend
    // already powering the Music module.
    if (videos.any(
      (v) => YoutubeWatchResolver.isYoutubeUrl(
        v.originalUrl.isNotEmpty ? v.originalUrl : v.url,
      ),
    )) {
      videos = await YoutubeWatchResolver.resolve(
        videos,
        epLabel: epLabel,
      );
    }

    if (videos.isEmpty) {
      AppLogger.log(
        '[$epLabel] getVideoList WARNING: extension returned 0 videos in ${sw.elapsedMilliseconds}ms '
        '← check extension JS or episode URL',
        logLevel: LogLevel.warning,
        tag: LogTag.watch,
      );
    } else {
      AppLogger.log(
        '[$epLabel] getVideoList DONE  ${videos.length} video(s) in ${sw.elapsedMilliseconds}ms',
        logLevel: LogLevel.info,
        tag: LogTag.watch,
      );
      for (var i = 0; i < videos.length && i < 5; i++) {
        AppLogger.log(
          '[$epLabel] getVideoList  [${i + 1}] quality="${videos[i].quality}"  '
          'origin=${safeUrlOriginForLog(videos[i].originalUrl)}',
          logLevel: LogLevel.debug,
          tag: LogTag.watch,
        );
      }
      if (videos.length > 5) {
        AppLogger.log(
          '[$epLabel] getVideoList  … +${videos.length - 5} more '
          '(switch to Extreme log mode to see all)',
          logLevel: LogLevel.debug,
          tag: LogTag.watch,
        );
      }
    }

    videos = _applySourcePreferences(source, videos);
    result = (videos, false, infoHashes, mpvDirectory);
    keepAlive.close();
    return result;
  } catch (e, st) {
    keepAlive.close();
    AppLogger.log(
      '[$epLabel] getVideoList FAILED  source=$srcLabel: $e',
      logLevel: LogLevel.error,
      tag: LogTag.watch,
      error: e,
      stackTrace: st,
    );
    // A dead CDN, expired URL, or unavailable extension must not tear down
    // the whole watch screen. The player already handles an empty result as
    // a recoverable "no playable source" state.
    return (<Video>[], false, <String>[], null);
  }
}

/// Fetches an HLS playlist body for [expandHlsVariants].
///
/// Reuses the headers the extension attached to the adaptive entry, because
/// these CDNs sign the URL *and* check the Referer. Bounded hard (2 s): this
/// only ever adds optional quality entries, and it sits on the startup path,
/// so a slow CDN must not delay `getVideoList` returning the playable stream.
Future<String?> _fetchHlsPlaylist(String url, List<Video> videos) async {
  final headers = videos
      .firstWhere(
        (video) => video.url == url,
        orElse: () => Video(url, '', url),
      )
      .headers;
  final sw = Stopwatch()..start();

  // A host whose native client was already answered with a challenge (the
  // Surrit CDN behind MissAV, most visibly) will refuse this probe too: the
  // verdict is on the client fingerprint, not the request. Going native first
  // only burned the 2 s budget before the browser session took over, which is
  // exactly the tap-to-play delay reported on those sources.
  if (BrowserFetchService.nativeProbeIsPointless(url)) {
    final viaBrowser = await _fetchHlsPlaylistViaBrowser(url, headers);
    if (viaBrowser != null) return viaBrowser;
    return null;
  }

  HttpClient? cli;
  try {
    cli = HttpClient()..connectionTimeout = const Duration(seconds: 2);
    final req = await cli.getUrl(Uri.parse(url));
    BrowserFetchService.applyMissAvMediaReferer(url, headers).forEach(
      (key, value) {
        if (value.isNotEmpty) req.headers.set(key, value);
      },
    );
    req.headers.set('Accept', '*/*');
    final resp = await req.close().timeout(const Duration(seconds: 2));
    if (resp.statusCode != 200) {
      // Surrit's 403 here comes from a missing or non-MissAV `Referer`, which
      // a browser replay cannot fix: it only costs a WebView round-trip and
      // raises a false "blocked by Cloudflare" alert. The extension already
      // returned the playable master, so keep it.
      if (BrowserFetchService.isMissAvHlsPlaylistRefusal(url, resp.statusCode)) {
        AppLogger.log(
          '[HLS] $url → ${resp.statusCode} · Surrit refused the request, '
          'not the user — keeping the master playlist entry',
          logLevel: LogLevel.debug,
          tag: LogTag.watch,
        );
        return null;
      }
      // The host refuses this client's fingerprint, not the request: the same
      // playlist loads in the WebView. Replay it in the browser session before
      // giving up, and remember the verdict so the next episode skips the
      // doomed native probe entirely.
      BrowserFetchService.markNativeChallenged(url);
      final viaBrowser = await _fetchHlsPlaylistViaBrowser(url, headers);
      if (viaBrowser != null) return viaBrowser;
      AppLogger.log(
        '[$url] HLS master probe status=${resp.statusCode} — keeping the '
        'extension entry only',
        logLevel: LogLevel.warning,
        tag: LogTag.watch,
      );
      return null;
    }
    final body = await resp
        .transform(const Utf8Decoder())
        .join()
        .timeout(const Duration(seconds: 2));
    return body;
  } catch (error) {
    AppLogger.log(
      'HLS master probe failed in ${sw.elapsedMilliseconds}ms: $error '
      '— keeping the extension entry only',
      logLevel: LogLevel.warning,
      tag: LogTag.watch,
    );
    return null;
  } finally {
    cli?.close(force: true);
  }
}

/// Replays the master-playlist probe inside the browser session of its host.
///
/// Returns `null` when no session can serve the host, so the caller keeps the
/// extension's own entry — the probe is only ever additive.
Future<String?> _fetchHlsPlaylistViaBrowser(
  String url,
  Map<String, String>? headers,
) async {
  if (!BrowserFetchService.isSupported) return null;
  try {
    final response = await BrowserFetchService.fetch(
      url,
      headers: headers,
      pageUrl: BrowserFetchService.pageUrlForMissAvMediaRequest(url, headers),
      omitCredentials: BrowserFetchService.isMissAvMediaUrl(url),
      referrer: BrowserFetchService.missAvMediaReferrer(url, headers),
      referrerPolicy: BrowserFetchService.isMissAvMediaUrl(url)
          ? 'unsafe-url'
          : null,
    );
    if (response.outcome != BrowserFetchOutcome.resolved) return null;
    final result = response.result!;
    if (result.statusCode != 200 || result.body.isEmpty) return null;
    return result.body;
  } catch (_) {
    return null;
  }
}

List<Video> _applySourcePreferences(Source? source, List<Video> videos) {
  if (source == null || videos.length < 2 || source.id == null) return videos;

  try {
    final qualityPreference = getSourcePreferenceEntry(
      extensionDefaultQualityKey,
      source.id!,
      seedExtensionDefaults: false,
    );
    final quality = qualityPreference.listPreference;
    final fallbackPreference = getSourcePreferenceEntry(
      extensionQualityFallbackKey,
      source.id!,
      seedExtensionDefaults: false,
    );
    final fallback = fallbackPreference.listPreference;
    final desired = quality == null ||
            quality.valueIndex == null ||
            quality.entryValues == null ||
            quality.valueIndex! < 0 ||
            quality.valueIndex! >= quality.entryValues!.length
        ? null
        : quality.entryValues![quality.valueIndex!].trim();
    final fallbackMode = fallback == null ||
            fallback.valueIndex == null ||
            fallback.entryValues == null ||
            fallback.valueIndex! < 0 ||
            fallback.valueIndex! >= fallback.entryValues!.length
        ? 'lower'
        : fallback.entryValues![fallback.valueIndex!];

    final languagePreference = getSourcePreferenceEntry(
      extensionLanguagesKey,
      source.id!,
      seedExtensionDefaults: false,
    );
    final selectedLanguages =
        languagePreference.multiSelectListPreference?.values
            ?.map((value) => value.toLowerCase())
            .where((value) => value.isNotEmpty && value != 'all')
            .toSet() ??
        const <String>{};
    var ordered = videos;
    if (selectedLanguages.isNotEmpty) {
      final matches = videos
          .where(
            (video) => selectedLanguages.any(
              (language) => video.quality.toLowerCase().contains(language),
            ),
          )
          .toList();
      if (matches.isNotEmpty) {
        ordered = [...matches, ...videos.where((video) => !matches.contains(video))];
      }
    }

    if (desired == null || desired.isEmpty || desired.toLowerCase() == 'auto') {
      return ordered;
    }
    final exact = ordered.firstWhere(
      (video) => _sameQuality(video.quality, desired),
      orElse: () => ordered.first,
    );
    if (_sameQuality(exact.quality, desired)) {
      return [exact, ...ordered.where((video) => !identical(video, exact))];
    }

    final desiredNumber = _qualityNumber(desired);
    if (desiredNumber == null) return ordered;
    final numbered = ordered
        .map((video) => (video: video, number: _qualityNumber(video.quality)))
        .where((entry) => entry.number != null)
        .toList();
    if (numbered.isEmpty) return ordered;
    final candidates = fallbackMode == 'higher'
        ? numbered.where((entry) => entry.number! >= desiredNumber).toList()
        : numbered.where((entry) => entry.number! <= desiredNumber).toList();
    candidates.sort(
      (a, b) => fallbackMode == 'higher'
          ? a.number!.compareTo(b.number!)
          : b.number!.compareTo(a.number!),
    );
    final selected = candidates.isNotEmpty ? candidates.first.video : numbered.first.video;
    return [selected, ...ordered.where((video) => !identical(video, selected))];
  } catch (_) {
    // Preferences must never prevent an extension from returning streams.
    return videos;
  }
}

bool _sameQuality(String actual, String desired) {
  if (actual.trim().toLowerCase() == desired.trim().toLowerCase()) return true;
  final actualNumber = _qualityNumber(actual);
  final desiredNumber = _qualityNumber(desired);
  return actualNumber != null && actualNumber == desiredNumber;
}

int? _qualityNumber(String value) {
  final match = RegExp(r'(\d{3,4})').firstMatch(value);
  return match == null ? null : int.tryParse(match.group(1)!);
}
