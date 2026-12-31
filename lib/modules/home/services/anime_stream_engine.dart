import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:isar_community/isar.dart';
import 'package:watchtower/eval/model/m_chapter.dart';
import 'package:watchtower/eval/model/m_manga.dart';
import 'package:watchtower/main.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/models/settings.dart';
import 'package:watchtower/models/source.dart';
import 'package:watchtower/models/video.dart';
import 'package:watchtower/modules/home/services/anilist_discovery_service.dart';
import 'package:watchtower/modules/home/services/anime_source_matcher.dart';
import 'package:watchtower/modules/more/settings/browse/providers/browse_state_provider.dart';
import 'package:watchtower/remote/remote_client.dart';
import 'package:watchtower/services/fetch_sources_list.dart';
import 'package:watchtower/services/get_detail.dart';
import 'package:watchtower/services/isolate_service.dart';
import 'package:watchtower/services/search.dart';
import 'package:watchtower/utils/concurrency.dart';
import 'package:watchtower/utils/log/logger.dart';

/// One extension that actually serves the requested AniList episode.
///
/// A match is only produced once the extension's own episode list contained the
/// exact episode *and* `getVideoList` returned at least one stream, so the UI
/// can hand it straight to the player without another round-trip.
class AnimeStreamMatch {
  final Source source;
  final MManga searchResult;
  final MManga details;
  final MChapter episode;
  final int confidence;
  final int? matchedYear;
  final List<Video> videos;

  const AnimeStreamMatch({
    required this.source,
    required this.searchResult,
    required this.details,
    required this.episode,
    required this.confidence,
    required this.matchedYear,
    required this.videos,
  });

  bool get playable => videos.isNotEmpty;

  String get sourceName => source.name ?? 'Extension';

  /// Series name as the extension spells it — what the player shows in its
  /// title bar, so the user can tell which catalogue is playing.
  String get seriesName {
    final fromDetails = details.name?.trim() ?? '';
    if (fromDetails.isNotEmpty) return fromDetails;
    final fromSearch = searchResult.name?.trim() ?? '';
    if (fromSearch.isNotEmpty) return fromSearch;
    return sourceName;
  }

  String get episodeName => episode.name ?? 'Épisode';

  /// Qualities the extension advertised, best-looking first is the player's
  /// job; here we keep the declaration order for the selector.
  List<String> get qualities => videos
      .map((video) => video.quality.trim())
      .where((quality) => quality.isNotEmpty)
      .toList(growable: false);
}

/// Immutable snapshot of an [AnimeStreamEngine] run.
class AnimeStreamSnapshot {
  /// Human readable step ("Recherche dans 12 extensions…").
  final String phase;

  /// Matches found so far, best first.
  final List<AnimeStreamMatch> matches;

  /// Extensions already scanned / total eligible.
  final int scanned;
  final int total;

  /// Extensions that threw or timed out.
  final int failed;

  /// Extensions installed by the engine during this run.
  final List<String> installed;

  /// Extension currently being installed, if any.
  final String? installing;

  /// True once every eligible extension has been scanned.
  final bool done;

  /// True when no extension could be used at all (nothing installed and the
  /// automatic install failed).
  final bool noExtension;

  const AnimeStreamSnapshot({
    required this.phase,
    this.matches = const [],
    this.scanned = 0,
    this.total = 0,
    this.failed = 0,
    this.installed = const [],
    this.installing,
    this.done = false,
    this.noExtension = false,
  });

  AnimeStreamMatch? get bestPlayable {
    for (final match in matches) {
      if (match.playable) return match;
    }
    return null;
  }

  double get progress {
    if (done) return 1;
    if (total <= 0) return 0;
    return (scanned / total).clamp(0.0, 1.0);
  }

  /// [installing] is not carried over: every call states it explicitly, so a
  /// plain phase update clears the "installing X…" line.
  AnimeStreamSnapshot copyWith({
    String? phase,
    List<AnimeStreamMatch>? matches,
    int? scanned,
    int? total,
    int? failed,
    List<String>? installed,
    String? installing,
    bool? done,
    bool? noExtension,
  }) {
    return AnimeStreamSnapshot(
      phase: phase ?? this.phase,
      matches: matches ?? this.matches,
      scanned: scanned ?? this.scanned,
      total: total ?? this.total,
      failed: failed ?? this.failed,
      installed: installed ?? this.installed,
      installing: installing,
      done: done ?? this.done,
      noExtension: noExtension ?? this.noExtension,
    );
  }
}

/// Finds which extension can serve an AniList episode, and makes sure at least
/// one is installed to do it.
///
/// This is the single engine behind both the episode resolver screen and the
/// instant player: it scans the installed anime extensions in parallel, ranks
/// the candidates by title/episode confidence, verifies the stream list, and
/// publishes progress snapshots so the caller can start playing the first
/// playable match without waiting for the whole scan.
class AnimeStreamEngine {
  AnimeStreamEngine({
    required this.ref,
    required this.media,
    required this.episode,
  });

  final WidgetRef ref;
  final AnilistMedia media;
  final AniZipEpisode episode;

  static const _kLanes = 4;
  static const _kSearchTimeout = Duration(seconds: 7);
  static const _kDetailTimeout = Duration(seconds: 9);
  static const _kVideoTimeout = Duration(seconds: 10);
  static const _kSourceTimeout = Duration(seconds: 42);
  static const _kAutoInstallLimit = 3;
  static const _kSecondChanceInstallLimit = 2;
  static const _kCacheTtl = Duration(minutes: 20);

  static final Map<String, _EngineCacheEntry> _cache = {};

  final _controller = StreamController<AnimeStreamSnapshot>.broadcast();

  AnimeStreamSnapshot _snapshot = const AnimeStreamSnapshot(
    phase: 'Préparation…',
  );
  bool _running = false;
  bool _disposed = false;

  /// Matches accumulated across passes (a second pass appends to them).
  final _matches = <AnimeStreamMatch>[];
  int _scannedSources = 0;
  int _failedSources = 0;

  AnimeStreamSnapshot get snapshot => _snapshot;

  /// Progress snapshots, replayed for late subscribers.
  Stream<AnimeStreamSnapshot> get updates async* {
    yield _snapshot;
    yield* _controller.stream;
  }

  String get _cacheKey => '${media.id}:${episode.episodeNumber}';

  void _emit(AnimeStreamSnapshot next) {
    _snapshot = next;
    if (!_disposed && _controller.hasListener) _controller.add(next);
  }

  void _setPhase(String phase) => _emit(_snapshot.copyWith(phase: phase));

  Future<void> start({bool force = false}) async {
    if (_running) return;
    _running = true;
    try {
      final cached = force ? null : _cache[_cacheKey];
      if (cached != null && !cached.isStale) {
        _emit(
          AnimeStreamSnapshot(
            phase: cached.matches.isEmpty
                ? 'Aucune source pour cet épisode'
                : '${cached.matches.length} source(s) disponible(s)',
            matches: cached.matches,
            scanned: cached.scanned,
            total: cached.scanned,
            done: true,
            noExtension: cached.scanned == 0,
          ),
        );
        return;
      }
      await _run();
    } finally {
      _running = false;
    }
  }

  Future<void> _run() async {
    final installedBefore = _installedExtensionNames();
    _emit(
      AnimeStreamSnapshot(
        phase: 'Lecture des métadonnées…',
        installed: installedBefore,
      ),
    );

    final metadata = await _loadMetadata();
    if (_disposed) return;

    var sources = _eligibleSources();
    final installedNames = <String>[];

    if (sources.isEmpty) {
      _setPhase('Aucune extension installée — installation automatique…');
      installedNames.addAll(await _autoInstallExtensions(_kAutoInstallLimit));
      if (_disposed) return;
      sources = _eligibleSources();
      if (sources.isEmpty) {
        _emit(
          AnimeStreamSnapshot(
            phase: 'Aucune extension disponible',
            installed: [...installedBefore, ...installedNames],
            done: true,
            noExtension: true,
          ),
        );
        return;
      }
    }

    var playable = await _scan(
      sources: sources,
      metadata: metadata,
      installed: [...installedBefore, ...installedNames],
    );
    if (_disposed) return;

    // Nothing the user already had could play this episode. Installing a
    // couple of additional catalogues is the engine's last move: once, and only
    // when it did not already install something for this run.
    if (playable == 0 && installedNames.isEmpty) {
      _setPhase('Aucune source lisible — installation d’autres extensions…');
      final extra = await _autoInstallExtensions(_kSecondChanceInstallLimit);
      if (_disposed) return;
      if (extra.isNotEmpty) {
        installedNames.addAll(extra);
        final retrySources = _eligibleSources();
        if (retrySources.isNotEmpty) {
          await _scan(
            sources: retrySources,
            metadata: metadata,
            installed: [...installedBefore, ...installedNames],
            append: true,
          );
          if (_disposed) return;
        }
      }
    }

    _cache[_cacheKey] = _EngineCacheEntry(
      matches: List.unmodifiable(_matches),
      scanned: _scannedSources,
      storedAt: DateTime.now(),
    );

    _emit(
      _snapshot.copyWith(
        phase: _matches.isEmpty
            ? 'Aucune source fiable pour cet épisode'
            : '${_matches.length} source(s) prête(s)',
        matches: List.unmodifiable(_matches),
        scanned: _scannedSources,
        total: _scannedSources,
        failed: _failedSources,
        done: true,
        noExtension: _scannedSources == 0,
      ),
    );
  }

  /// Scans [sources] with [_kLanes] workers, publishing a snapshot after each
  /// extension so the caller can start playing the first playable match.
  ///
  /// Returns how many playable matches this pass produced.
  Future<int> _scan({
    required List<Source> sources,
    required AnilistMediaDetail? metadata,
    required List<String> installed,
    bool append = false,
  }) async {
    if (!append) {
      _matches.clear();
      _scannedSources = 0;
      _failedSources = 0;
    }
    final baseScanned = _scannedSources;
    final totalAfterPass = baseScanned + sources.length;

    _emit(
      _snapshot.copyWith(
        phase: 'Recherche dans ${sources.length} extension(s)…',
        installed: installed,
        total: totalAfterPass,
        scanned: baseScanned,
        matches: List.unmodifiable(_matches),
        done: false,
        noExtension: false,
      ),
    );

    var playable = 0;

    await forEachParallel<Source>(sources, _kLanes, (source) async {
      if (_disposed) return;
      try {
        final found = await _resolveSource(source, metadata).timeout(
          _kSourceTimeout,
          onTimeout: () => const <AnimeStreamMatch>[],
        );
        if (_disposed) return;
        if (found.isNotEmpty) {
          _matches.addAll(found);
          _sortMatches(_matches);
          for (final match in found) {
            if (match.playable) playable++;
          }
        }
      } catch (error, stack) {
        _failedSources++;
        AppLogger.log(
          'AnimeStreamEngine: "${source.name}" failed',
          logLevel: LogLevel.warning,
          tag: LogTag.watch,
          error: error,
          stackTrace: stack,
        );
      } finally {
        if (!_disposed) {
          _scannedSources++;
          _emit(
            _snapshot.copyWith(
              phase: _phaseFor(_scannedSources, totalAfterPass, _matches),
              matches: List.unmodifiable(_matches),
              scanned: _scannedSources,
              total: totalAfterPass,
              failed: _failedSources,
              done: _scannedSources >= totalAfterPass,
            ),
          );
        }
      }
    }, propagateErrors: false);

    return playable;
  }

  String _phaseFor(int scanned, int total, List<AnimeStreamMatch> matches) {
    if (scanned >= total) {
      return matches.isEmpty
          ? 'Aucune source fiable pour cet épisode'
          : '${matches.length} source(s) prête(s)';
    }
    if (matches.isEmpty) return 'Vérification $scanned/$total…';
    return '${matches.length} source(s) · $scanned/$total vérifiées';
  }

  Future<AnilistMediaDetail?> _loadMetadata() async {
    try {
      return await ref
          .read(anilistMediaDetailProvider(media.id).future)
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      // The AniList title alone is enough: the detail only sharpens the year
      // and relation checks.
      return null;
    }
  }

  List<Source> _eligibleSources() {
    final pinnedOnly = ref.read(onlyIncludePinnedSourceStateProvider);
    final showNsfw = ref.read(showNSFWStateProvider);
    return isar.sources
        .filter()
        .itemTypeEqualTo(ItemType.anime)
        .findAllSync()
        .where(
          (source) =>
              (pinnedOnly ? source.isPinned == true : source.isAdded == true) &&
              source.isActive != false &&
              source.sourceCodeLanguage != SourceCodeLanguage.unsupported &&
              (showNsfw || source.isNsfw != true) &&
              (source.name?.trim().isNotEmpty ?? false),
        )
        .toList(growable: false);
  }

  List<String> _installedExtensionNames() => isar.sources
      .filter()
      .itemTypeEqualTo(ItemType.anime)
      .findAllSync()
      .where((source) => source.isAdded == true)
      .map((source) => source.name?.trim() ?? '')
      .where((name) => name.isNotEmpty)
      .toList(growable: false);

  // ── Automatic installation ────────────────────────────────────────────────

  /// Installs a handful of anime extensions from the configured repositories
  /// when none is installed.
  ///
  /// The catalogue is ranked for the device language first, so a French user
  /// gets French catalogues (Anime-Sama, Anime-Ultime…) instead of an English
  /// aggregator, then DRM/account/NSFW entries are skipped: they cannot play
  /// an episode without credentials.
  Future<List<String>> _autoInstallExtensions(int limit) async {
    final repos = ref.read(extensionsRepoStateProvider(ItemType.anime));
    if (repos.isEmpty) return const [];

    final installedIds = isar.sources
        .filter()
        .itemTypeEqualTo(ItemType.anime)
        .findAllSync()
        .where((source) => source.isAdded == true)
        .map((source) => source.id)
        .whereType<int>()
        .toSet();

    final preferredLang = _deviceLanguage();
    final candidates = <_InstallCandidate>[];
    for (final repo in repos) {
      try {
        final catalogue = await loadRepoCatalogue(
          repo: repo,
          itemType: ItemType.anime,
        );
        for (final source in catalogue) {
          final id = source.id;
          if (id == null || installedIds.contains(id)) continue;
          if (source.isNsfw == true) continue;
          if (source.hasDRM == true) continue;
          if (source.requiresAccount == true) continue;
          if ((source.paywall ?? '').trim().isNotEmpty) continue;
          if ((source.sourceCodeUrl ?? '').trim().isEmpty) continue;
          if (source.sourceCodeLanguage == SourceCodeLanguage.unsupported) {
            continue;
          }
          candidates.add(
            _InstallCandidate(
              repo: repo,
              source: source,
              // Language first, then an "anime"-named catalogue: within French
              // entries that puts Anime-Sama / Anime-Ultime ahead of generic
              // streaming sites that only carry a few series.
              rank: _languageRank(source.lang, preferredLang) * 10 +
                  (_looksAnime(source.name) ? 0 : 1),
            ),
          );
        }
      } catch (error) {
        AppLogger.log(
          'AnimeStreamEngine: catalogue unavailable for ${repo.jsonUrl}',
          logLevel: LogLevel.warning,
          tag: LogTag.repo,
          error: error,
        );
      }
    }
    if (candidates.isEmpty) return const [];

    candidates.sort((a, b) {
      final byRank = a.rank.compareTo(b.rank);
      if (byRank != 0) return byRank;
      return (a.source.name ?? '').compareTo(b.source.name ?? '');
    });

    final installed = <String>[];
    for (final candidate in candidates.take(limit)) {
      if (_disposed) break;
      final name = candidate.source.name ?? 'Extension';
      _emit(_snapshot.copyWith(installing: name));
      _setPhase('Installation de $name…');
      try {
        await fetchSourcesList(
          id: candidate.source.id,
          repo: candidate.repo,
          refresh: false,
          autoUpdateExtensions: true,
          itemType: ItemType.anime,
        );
        installed.add(name);
      } catch (error) {
        AppLogger.log(
          'AnimeStreamEngine: install failed for "$name"',
          logLevel: LogLevel.warning,
          tag: LogTag.extension_,
          error: error,
        );
      }
    }
    _emit(_snapshot.copyWith(installing: null, installed: installed));
    return installed;
  }

  static bool _looksAnime(String? name) =>
      (name ?? '').toLowerCase().contains('anime');

  static int _languageRank(String? sourceLang, String preferred) {
    final lang = (sourceLang ?? '').toLowerCase();
    if (lang == preferred) return 0;
    if (lang == 'multi' || lang == 'all') return 1;
    if (preferred != 'en' && lang == 'en') return 2;
    return 3;
  }

  static String _deviceLanguage() {
    final locale = WidgetsBinding.instance.platformDispatcher.locale;
    final code = locale.languageCode.toLowerCase();
    return code.isEmpty ? 'en' : code;
  }

  // ── Per-extension resolution ──────────────────────────────────────────────

  Future<List<AnimeStreamMatch>> _resolveSource(
    Source source,
    AnilistMediaDetail? metadata,
  ) async {
    final candidates = <String, MManga>{};

    for (final query in _searchTitles(source, metadata).take(3)) {
      if (_disposed) return const [];
      try {
        final pages = await ref
            .read(
              searchProvider(
                source: source,
                query: query,
                page: 1,
                filterList: const [],
              ).future,
            )
            .timeout(_kSearchTimeout);

        for (final candidate in pages?.list ?? const <MManga>[]) {
          final link = candidate.link?.trim() ?? '';
          if (link.isEmpty) continue;
          final score = AnimeSourceMatcher.scoreSeries(
            media: media,
            metadata: metadata,
            candidateName: candidate.name,
          );
          if (!score.rejected && score.score >= 65) {
            candidates.putIfAbsent('${source.id}|$link', () => candidate);
          }
        }

        final hasExactCandidate = candidates.values.any((candidate) {
          final score = AnimeSourceMatcher.scoreSeries(
            media: media,
            metadata: metadata,
            candidateName: candidate.name,
          );
          return !score.rejected && score.score >= 95;
        });
        if (hasExactCandidate) break;
      } catch (_) {
        // Try the next AniList spelling of the title.
      }
    }

    final ordered = candidates.values.toList()
      ..sort((a, b) {
        final aScore = AnimeSourceMatcher.scoreSeries(
          media: media,
          metadata: metadata,
          candidateName: a.name,
        ).score;
        final bScore = AnimeSourceMatcher.scoreSeries(
          media: media,
          metadata: metadata,
          candidateName: b.name,
        ).score;
        return bScore.compareTo(aScore);
      });

    final resolved = <AnimeStreamMatch>[];
    for (final searchResult in ordered.take(1)) {
      if (_disposed) break;
      final resultLink = searchResult.link?.trim() ?? '';
      if (resultLink.isEmpty) continue;

      MManga details = searchResult;
      if (searchResult.chapters?.isNotEmpty != true) {
        try {
          details = await ref
              .read(getDetailProvider(url: resultLink, source: source).future)
              .timeout(_kDetailTimeout);
        } catch (_) {
          continue;
        }
      }

      final verifiedName = details.name?.trim().isNotEmpty == true
          ? details.name
          : searchResult.name;
      final titleMatch = AnimeSourceMatcher.scoreSeries(
        media: media,
        metadata: metadata,
        candidateName: verifiedName,
      );
      if (titleMatch.rejected || titleMatch.score < 75) continue;

      final chapters = details.chapters?.isNotEmpty == true
          ? details.chapters!
          : searchResult.chapters ?? const <MChapter>[];
      final episodeMatch = AnimeSourceMatcher.matchEpisode(
        requested: episode,
        chapters: chapters,
        mediaFormat: media.format,
      );
      if (episodeMatch == null || (episodeMatch.url?.trim().isEmpty ?? true)) {
        continue;
      }

      List<Video> videos = const [];
      try {
        videos = await _loadVideos(source, episodeMatch.url!.trim()).timeout(
          _kVideoTimeout,
        );
      } catch (_) {
        // Keep the exact episode visible with an explicit "unavailable"
        // state instead of hiding a source whose stream resolver is slow.
      }

      resolved.add(
        AnimeStreamMatch(
          source: source,
          searchResult: searchResult,
          details: details,
          episode: episodeMatch,
          confidence: titleMatch.score,
          matchedYear: titleMatch.candidateYear,
          videos: videos,
        ),
      );
    }
    return resolved;
  }

  List<String> _searchTitles(Source source, AnilistMediaDetail? metadata) {
    final isJapaneseExtension =
        (source.lang ?? '').toLowerCase().startsWith('ja');
    final titles = <String>[
      if (isJapaneseExtension) media.titleNative ?? '',
      if (isJapaneseExtension) media.titleRomaji ?? '',
      if (!isJapaneseExtension) media.displayTitle,
      media.titleEnglish ?? '',
      media.titleRomaji ?? '',
      media.titleNative ?? '',
      ...media.synonyms,
      ...?metadata?.base.synonyms,
    ];
    final unique = <String>{};
    for (final title in titles) {
      final trimmed = title.trim();
      if (trimmed.isNotEmpty) unique.add(trimmed);
      if (unique.length == 4) break;
    }
    return unique.toList(growable: false);
  }

  Future<List<Video>> _loadVideos(Source source, String episodeUrl) async {
    if (kIsWeb) {
      if (source.id == null || !RemoteClient.instance.isConfigured) {
        return const [];
      }
      final data = await RemoteClient.instance.get(
        '/api/sources/${source.id}/videos',
        params: {'url': episodeUrl},
      );
      final rawVideos = (data['videos'] as List?)
          ?.whereType<Map>()
          .map((video) => Video.fromJson(video.cast<String, dynamic>()))
          .toList(growable: false);
      return (rawVideos ?? const <Video>[])
          .where((video) => video.url.trim().isNotEmpty)
          .toList(growable: false);
    }
    final videos = await getIsolateService.get<List<Video>>(
      url: episodeUrl,
      source: source,
      serviceType: 'getVideoList',
    );
    return videos
        .where((video) => video.url.trim().isNotEmpty)
        .toList(growable: false);
  }

  static int _boolRank(bool value) => value ? 1 : 0;

  static void _sortMatches(List<AnimeStreamMatch> matches) {
    matches.sort((a, b) {
      final confidence = b.confidence.compareTo(a.confidence);
      if (confidence != 0) return confidence;
      final playable = _boolRank(b.playable).compareTo(_boolRank(a.playable));
      if (playable != 0) return playable;
      return a.sourceName.compareTo(b.sourceName);
    });
  }

  /// Forgets the cached result for this episode (used by "Réessayer").
  void invalidateCache() => _cache.remove(_cacheKey);

  void dispose() {
    _disposed = true;
    _controller.close();
  }
}

class _InstallCandidate {
  final Repo repo;
  final Source source;
  final int rank;

  const _InstallCandidate({
    required this.repo,
    required this.source,
    required this.rank,
  });
}

class _EngineCacheEntry {
  final List<AnimeStreamMatch> matches;
  final int scanned;
  final DateTime storedAt;

  const _EngineCacheEntry({
    required this.matches,
    required this.scanned,
    required this.storedAt,
  });

  bool get isStale =>
      DateTime.now().difference(storedAt) > AnimeStreamEngine._kCacheTtl;
}
