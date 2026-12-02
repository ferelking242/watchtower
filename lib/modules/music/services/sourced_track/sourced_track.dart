import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:watchtower/modules/music/models/database/database.dart';
import 'package:watchtower/modules/music/models/metadata/metadata.dart';
import 'package:watchtower/modules/music/models/playback/track_sources.dart';
import 'package:watchtower/modules/music/provider/database/database.dart';
import 'package:watchtower/modules/music/provider/metadata_plugin/audio_source/quality_presets.dart';
import 'package:watchtower/modules/music/provider/metadata_plugin/metadata_plugin_provider.dart';
import 'package:watchtower/modules/music/services/logger/logger.dart';
import 'package:watchtower/modules/music/services/metadata/errors/exceptions.dart';

import 'package:watchtower/modules/music/services/sourced_track/exceptions.dart';
import 'package:watchtower/modules/music/utils/service_utils.dart';

final officialMusicRegex = RegExp(
  r"official\s(video|audio|music\svideo|lyric\svideo|visualizer)",
  caseSensitive: false,
);

class SourcedTrack extends BasicSourcedTrack {
  final Ref ref;

  SourcedTrack({
    required this.ref,
    required super.info,
    required super.query,
    required super.source,
    required super.siblings,
    required super.sources,
  });

  static Future<SourcedTrack> fetchFromTrack({
    required SpotubeFullTrackObject query,
    required Ref ref,
  }) async {
    final backends = await ref.read(audioSourceBackendsProvider.future);
    if (backends.isEmpty) {
      throw MetadataPluginException.noDefaultAudioSourcePlugin();
    }

    final database = ref.read(databaseProvider);
    Object? lastError;
    var cacheHit = false;

    // Walk the priority list: a provider whose cached match or freshly resolved
    // stream fails is skipped in favour of the next one. Only when every
    // provider fails do we surface the last error.
    for (final backend in backends) {
      final config = backend.config;
      try {
        final cachedSource = await (database.select(database.sourceMatchTable)
              ..where((s) =>
                  s.trackId.equals(query.id) &
                  s.sourceType.equals(config.slug))
              ..limit(1)
              ..orderBy([
                (s) => OrderingTerm(
                  expression: s.createdAt,
                  mode: OrderingMode.desc,
                ),
              ]))
            .get()
            .then((s) => s.firstOrNull);

        if (cachedSource != null) {
          final item = SpotubeAudioSourceMatchObject.fromJson(
            jsonDecode(cachedSource.sourceInfo),
          );
          final manifest = await backend.plugin.audioSource.streams(item);
          cacheHit = true;
          if (manifest.isEmpty) {
            lastError = TrackNotFoundError(query);
            continue;
          }
          final sourcedTrack = SourcedTrack(
            ref: ref,
            siblings: [],
            sources: manifest,
            info: item,
            query: query,
            source: config.slug,
          );
          AppLogger.log.i("${query.name}: ${sourcedTrack.url}");
          return sourcedTrack;
        }

        final siblings = await _fetchSiblingsFor(backend, query);
        if (siblings.isEmpty) {
          // This provider has no match — remember it and try the next one.
          AppLogger.log.w(
            "Audio source '${config.slug}' found no match for "
            "'${query.name}' by ${query.artists.map((a) => a.name).join(', ')}",
          );
          lastError = TrackNotFoundError(query);
          continue;
        }

        final manifest =
            await backend.plugin.audioSource.streams(siblings.first);
        if (manifest.isEmpty) {
          lastError = TrackNotFoundError(query);
          continue;
        }

        await database.into(database.sourceMatchTable).insert(
              SourceMatchTableCompanion.insert(
                trackId: query.id,
                sourceInfo: Value(jsonEncode(siblings.first)),
                sourceType: config.slug,
              ),
            );

        final sourcedTrack = SourcedTrack(
          ref: ref,
          siblings: siblings.skip(1).toList(),
          info: siblings.first,
          source: config.slug,
          sources: manifest,
          query: query,
        );
        AppLogger.log.i("${query.name}: ${sourcedTrack.url}");
        return sourcedTrack;
      } catch (error, stack) {
        AppLogger.log.w(
          "Audio source '${config.slug}' failed for '${query.name}'; "
          "trying next provider",
          error: error,
          stackTrace: stack,
        );
        lastError = error;
      }
    }

    // Every provider failed. If a stale cache entry existed but its stream could
    // not be resolved, drop it so the next attempt re-searches from scratch.
    if (cacheHit) {
      await (database.delete(database.sourceMatchTable)
            ..where((s) => s.trackId.equals(query.id)))
          .go();
    }

    throw lastError ?? TrackNotFoundError(query);
  }

  static List<SpotubeAudioSourceMatchObject> rankResults(
    List<SpotubeAudioSourceMatchObject> results,
    SpotubeFullTrackObject track,
  ) {
    return results
        .map((sibling) {
          int score = 0;

          for (final artist in track.artists) {
            final isSameChannelArtist =
                sibling.artists.any((a) => a.toLowerCase() == artist.name);

            if (isSameChannelArtist) {
              score += 1;
            }

            final titleContainsArtist =
                sibling.title.toLowerCase().contains(artist.name.toLowerCase());

            if (titleContainsArtist) {
              score += 1;
            }
          }

          final titleContainsTrackName =
              sibling.title.toLowerCase().contains(track.name.toLowerCase());

          final hasOfficialFlag =
              officialMusicRegex.hasMatch(sibling.title.toLowerCase());

          if (titleContainsTrackName) {
            score += 3;
          }

          if (hasOfficialFlag) {
            score += 1;
          }

          if (hasOfficialFlag && titleContainsTrackName) {
            score += 2;
          }

          return (sibling: sibling, score: score);
        })
        .sorted((a, b) => b.score.compareTo(a.score))
        .map((e) => e.sibling)
        .toList();
  }

  static Future<List<SpotubeAudioSourceMatchObject>> _fetchSiblingsFor(
    AudioSourceBackend backend,
    SpotubeFullTrackObject query,
  ) async {
    final videoResults = <SpotubeAudioSourceMatchObject>[];

    final searchResults = await backend.plugin.audioSource.matches(query);

    if (ServiceUtils.onlyContainsEnglish(query.name)) {
      videoResults.addAll(searchResults);
    } else {
      videoResults.addAll(rankResults(searchResults, query));
    }

    return videoResults.toSet().toList();
  }

  Future<SourcedTrack> copyWithSibling() async {
    if (siblings.isNotEmpty) {
      return this;
    }
    // Fetch from the backend that actually resolved this track, not blindly the
    // primary one, so a track resolved by a fallback provider still swaps
    // within the same provider.
    final backend = await _backendForSource();
    final fetchedSiblings = await _fetchSiblingsFor(backend, query);

    return SourcedTrack(
      ref: ref,
      siblings: fetchedSiblings.where((s) => s.id != info.id).toList(),
      source: source,
      sources: sources,
      info: info,
      query: query,
    );
  }

  /// Resolves the backend whose configuration matches this track's resolved
  /// source. Falls back to the primary backend when the track's source plugin
  /// has since been uninstalled, so refresh/swap still have a provider to use.
  Future<AudioSourceBackend> _backendForSource() async {
    final backends = await ref.read(audioSourceBackendsProvider.future);
    if (backends.isEmpty) {
      throw MetadataPluginException.noDefaultAudioSourcePlugin();
    }
    return backends.firstWhere(
      (b) => b.config.slug == source,
      orElse: () => backends.first,
    );
  }

  Future<SourcedTrack?> swapWithSibling(
    SpotubeAudioSourceMatchObject sibling,
  ) async {
    if (sibling.id == info.id) {
      return null;
    }

    final backend = await _backendForSource();
    final audioSourceConfig = backend.config;

    // a sibling source that was fetched from the search results
    final isStepSibling = siblings.none((s) => s.id == sibling.id);

    final newSourceInfo = isStepSibling
        ? sibling
        : siblings.firstWhere((s) => s.id == sibling.id);

    final newSiblings = siblings.where((s) => s.id != sibling.id).toList()
      ..insert(0, info);

    final manifest = await backend.plugin.audioSource.streams(newSourceInfo);
    if (manifest.isEmpty) return null;

    final database = ref.read(databaseProvider);

    // Delete the old Entry
    await (database.sourceMatchTable.delete()
          ..where(
            (table) =>
                table.trackId.equals(query.id) &
                table.sourceType.equals(audioSourceConfig.slug),
          ))
        .go();

    await database.into(database.sourceMatchTable).insert(
          SourceMatchTableCompanion.insert(
            trackId: query.id,
            sourceInfo: Value(jsonEncode(sibling)),
            sourceType: audioSourceConfig.slug,
            createdAt: Value(DateTime.now()),
          ),
          mode: InsertMode.replace,
        );

    return SourcedTrack(
      ref: ref,
      source: source,
      siblings: newSiblings,
      sources: manifest,
      info: newSourceInfo,
      query: query,
    );
  }

  Future<SourcedTrack?> swapWithSiblingOfIndex(int index) {
    return swapWithSibling(siblings[index]);
  }

  Future<SourcedTrack> refreshStream() async {
    final backend = await _backendForSource();

    // Always fetch fresh CDN URLs from the plugin.  HEAD validation is
    // skipped because YouTube CDN returns 403 for HEAD requests issued by
    // Dart's HttpClient (TLS fingerprint mismatch).
    final freshStreams = await backend.plugin.audioSource.streams(info);

    // Falling back to the old sources here reuses an expired URL: the retry
    // then 403s again and the log only shows a generic CDN failure. Surface
    // the empty manifest so playback can move to the next sibling/provider.
    if (freshStreams.isEmpty) {
      throw TrackNotFoundError(query);
    }

    final sourcedTrack = SourcedTrack(
      ref: ref,
      siblings: siblings,
      source: source,
      sources: freshStreams,
      info: info,
      query: query,
    );

    AppLogger.log.i("Refreshing ${query.name}: ${sourcedTrack.url}");

    return sourcedTrack;
  }

  String? get url {
    final preferences = ref.read(audioSourcePresetsProvider);
    final preset = preferences.presets.elementAtOrNull(
      preferences.selectedStreamingContainerIndex,
    );
    if (preset == null) return null;
    return getUrlOfQuality(preset, preferences.selectedStreamingQualityIndex);
  }

  /// The preferred URL first, then every other URL the plugin returned for this
  /// video. A manifest can mix clients (Android, iOS) and one client's CDN URL
  /// may 403 while another one still plays, so playback tries these in order
  /// before refreshing the manifest or swapping to a different video.
  Iterable<String> get streamingUrls sync* {
    final seen = <String>{};
    final preferred = url;
    if (preferred != null && seen.add(preferred)) yield preferred;
    for (final source in sources) {
      if (seen.add(source.url)) yield source.url;
    }
  }

  /// Returns the URL of the track based on the codec and quality preferences.
  /// If an exact match is not found, it will return the closest match based on
  /// the user's audio quality preference.
  ///
  /// If no sources match the codec, it will return the first or last source
  /// based on the user's audio quality preference.
  SpotubeAudioSourceStreamObject? getStreamOfQuality(
    SpotubeAudioSourceContainerPreset preset,
    int qualityIndex,
  ) {
    if (sources.isEmpty) return null;
    if (preset.qualities.isEmpty) return null;

    final quality =
        preset.qualities[qualityIndex.clamp(0, preset.qualities.length - 1)];

    final exactMatch = sources.firstWhereOrNull(
      (source) {
        if (source.container != preset.name) return false;

        if (quality case SpotubeAudioLosslessContainerQuality()) {
          return source.sampleRate == quality.sampleRate &&
              source.bitDepth == quality.bitDepth;
        } else {
          return source.bitrate ==
              (quality as SpotubeAudioLossyContainerQuality).bitrate;
        }
      },
    );

    if (exactMatch != null) {
      return exactMatch;
    }

    // Find the preset with closest quality to the supplied quality. When the
    // plugin returned no stream for the selected container (a webm-only
    // manifest against the mp4 fallback, for example), fall back to every
    // source instead of reducing an empty iterable and failing playback.
    final matching =
        sources.where((source) => source.container == preset.name).toList();
    final candidates = matching.isEmpty ? sources : matching;

    return candidates.reduce((prev, curr) {
      if (quality is SpotubeAudioLosslessContainerQuality) {
        final prevDiff = ((prev.sampleRate ?? 0) - quality.sampleRate).abs() +
            ((prev.bitDepth ?? 0) - quality.bitDepth).abs();
        final currDiff = ((curr.sampleRate ?? 0) - quality.sampleRate).abs() +
            ((curr.bitDepth ?? 0) - quality.bitDepth).abs();
        return currDiff < prevDiff ? curr : prev;
      } else {
        final prevDiff = ((prev.bitrate ?? 0) -
                (quality as SpotubeAudioLossyContainerQuality).bitrate)
            .abs();
        final currDiff = ((curr.bitrate ?? 0) - quality.bitrate).abs();
        return currDiff < prevDiff ? curr : prev;
      }
    });
  }

  String? getUrlOfQuality(
    SpotubeAudioSourceContainerPreset preset,
    int qualityIndex,
  ) {
    if (preset.qualities.isEmpty) return null;
    final index = qualityIndex.clamp(0, preset.qualities.length - 1);
    return getStreamOfQuality(preset, index)?.url;
  }

  SpotubeAudioSourceContainerPreset? get qualityPreset {
    final presetState = ref.read(audioSourcePresetsProvider);
    return presetState.presets
        .elementAtOrNull(presetState.selectedStreamingContainerIndex);
  }
}
