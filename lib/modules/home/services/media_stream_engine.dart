import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:isar_community/isar.dart';
import 'package:watchtower/eval/model/m_chapter.dart';
import 'package:watchtower/eval/model/m_manga.dart';
import 'package:watchtower/eval/model/source_preference.dart';
import 'package:watchtower/main.dart';
import 'package:watchtower/models/changed.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/models/settings.dart';
import 'package:watchtower/models/source.dart';
import 'package:watchtower/models/video.dart';
import 'package:watchtower/modules/home/services/media_stream_matching.dart';
import 'package:watchtower/modules/media/media_source_health.dart';
import 'package:watchtower/modules/more/settings/browse/providers/browse_state_provider.dart';
import 'package:watchtower/modules/more/settings/sync/providers/sync_providers.dart';
import 'package:watchtower/remote/remote_client.dart';
import 'package:watchtower/services/fetch_sources_list.dart';
import 'package:watchtower/services/get_detail.dart';
import 'package:watchtower/services/isolate_service.dart';
import 'package:watchtower/services/layout_downloader.dart';
import 'package:watchtower/services/search.dart';
import 'package:watchtower/utils/concurrency.dart';
import 'package:watchtower/utils/log/logger.dart';

/// One extension that can actually serve the requested item.
///
/// A match only exists once the extension's own list contained the item *and*
/// `getVideoList` returned at least one stream, so the UI can hand it straight
/// to the player without another round-trip.
class MediaStreamMatch {
  final Source source;
  final MManga searchResult;
  final MManga details;
  final MChapter episode;
  final int confidence;
  final int? matchedYear;
  final List<Video> videos;

  const MediaStreamMatch({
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

  /// Language of the catalogue, used by the provider filter.
  String get language => (source.lang ?? '').trim().toLowerCase();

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

  /// Qualities the extension advertised, best first and deduplicated.
  List<String> get qualities => videos
      .map((video) => video.quality.trim())
      .where((quality) => quality.isNotEmpty)
      .toSet()
      .toList(growable: false);

  /// Resolution of the best link, 0 when the extension did not say.
  int get bestQuality => qualityRank(videos.first.quality);

  String? get bestQualityLabel => videos.isEmpty ? null : videos.first.quality;

  /// Identity used by [MediaSourceHealth].
  String get healthKey =>
      MediaSourceHealth.keyOf(source.id, source.name);
}

/// Immutable snapshot of a [MediaStreamEngine] run.
class MediaStreamSnapshot {
  /// Human readable step ("Recherche dans 12 extensions…").
  final String phase;

  /// Matches found so far, best first.
  final List<MediaStreamMatch> matches;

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

  const MediaStreamSnapshot({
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

  MediaStreamMatch? get bestPlayable {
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

  /// Languages present in the current matches, most common first.
  List<String> get languages {
    final counts = <String, int>{};
    for (final match in matches) {
      final lang = match.language;
      if (lang.isEmpty) continue;
      counts[lang] = (counts[lang] ?? 0) + 1;
    }
    final langs = counts.keys.toList();
    langs.sort((a, b) {
      final byCount = counts[b]!.compareTo(counts[a]!);
      return byCount != 0 ? byCount : a.compareTo(b);
    });
    return langs;
  }

  /// [installing] is not carried over: every call states it explicitly, so a
  /// plain phase update clears the "installing X…" line.
  MediaStreamSnapshot copyWith({
    String? phase,
    List<MediaStreamMatch>? matches,
    int? scanned,
    int? total,
    int? failed,
    List<String>? installed,
    String? installing,
    bool? done,
    bool? noExtension,
  }) {
    return MediaStreamSnapshot(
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

/// An extension the player can offer, installed or not.
class MediaSourceCandidate {
  final Source source;
  final Repo? repo;
  final bool installed;

  const MediaSourceCandidate({
    required this.source,
    required this.installed,
    this.repo,
  });

  String get name => source.name ?? 'Extension';
  String get language => (source.lang ?? '').trim().toLowerCase();
  bool get hasUnlockableCode => (source.sourceCodeUrl ?? '').trim().isNotEmpty;
}

/// Finds which extension can serve one hub item — anime episode, film or series
/// episode — and makes sure at least one is installed to do it.
///
/// One engine for every watch hub: the search/detail/video phases, the install
/// policy, the concurrency lanes and the cache are shared, and only the matching
/// rules differ (see [MediaMatchStrategy]).
class MediaStreamEngine {
  MediaStreamEngine({required this.ref, required this.request});

  final WidgetRef ref;
  final MediaStreamRequest request;

  static const _kLanes = 4;
  static const _kSearchTimeout = Duration(seconds: 7);
  static const _kDetailTimeout = Duration(seconds: 9);
  static const _kVideoTimeout = Duration(seconds: 10);
  static const _kSourceTimeout = Duration(seconds: 42);
  static const _kAutoInstallLimit = 3;
  static const _kSecondChanceInstallLimit = 2;
  static const _kCacheTtl = Duration(minutes: 20);
  static const _kCatalogueTtl = Duration(minutes: 10);

  static final Map<String, _EngineCacheEntry> _cache = {};
  static final Map<ItemType, _CatalogueCache> _catalogues = {};

  final _controller = StreamController<MediaStreamSnapshot>.broadcast();

  MediaStreamSnapshot _snapshot = const MediaStreamSnapshot(
    phase: 'Préparation…',
  );
  bool _running = false;
  bool _disposed = false;

  /// Matches accumulated across passes (a second pass appends to them).
  final _matches = <MediaStreamMatch>[];
  int _scannedSources = 0;
  int _failedSources = 0;

  MediaStreamSnapshot get snapshot => _snapshot;

  /// Progress snapshots, replayed for late subscribers.
  Stream<MediaStreamSnapshot> get updates async* {
    yield _snapshot;
    yield* _controller.stream;
  }

  String get _cacheKey => request.cacheKey;

  MediaMatchStrategy get _strategy => request.strategy;

  void _emit(MediaStreamSnapshot next) {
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
          MediaStreamSnapshot(
            phase: cached.matches.isEmpty
                ? 'Aucune source pour ce contenu'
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
    await MediaSourceHealth.instance.ensureLoaded();
    final installedBefore = _installedExtensionNames();
    _emit(
      MediaStreamSnapshot(
        phase: 'Lecture des métadonnées…',
        installed: installedBefore,
      ),
    );

    await _strategy.prepare(ref);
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
          MediaStreamSnapshot(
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
      installed: [...installedBefore, ...installedNames],
    );
    if (_disposed) return;

    // Nothing the user already had could play this item. Installing a couple of
    // additional catalogues is the engine's last move: once, and only when it
    // did not already install something for this run.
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
            ? 'Aucune source fiable pour ce contenu'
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
        final found = await _resolveSource(source).timeout(
          _kSourceTimeout,
          onTimeout: () => const <MediaStreamMatch>[],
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
          'MediaStreamEngine: "${source.name}" failed',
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

  String _phaseFor(int scanned, int total, List<MediaStreamMatch> matches) {
    if (scanned >= total) {
      return matches.isEmpty
          ? 'Aucune source fiable pour ce contenu'
          : '${matches.length} source(s) prête(s)';
    }
    if (matches.isEmpty) return 'Vérification $scanned/$total…';
    return '${matches.length} source(s) · $scanned/$total vérifiées';
  }

  // ── Extension set ─────────────────────────────────────────────────────────

  List<Source> _eligibleSources() {
    final pinnedOnly = ref.read(onlyIncludePinnedSourceStateProvider);
    final showNsfw = ref.read(showNSFWStateProvider);
    return isar.sources
        .filter()
        .itemTypeEqualTo(request.itemType)
        .findAllSync()
        .where(
          (source) =>
              (pinnedOnly ? source.isPinned == true : source.isAdded == true) &&
              source.isActive != false &&
              source.sourceCodeLanguage != SourceCodeLanguage.unsupported &&
              (showNsfw || source.isNsfw != true) &&
              (source.name?.trim().isNotEmpty ?? false),
        )
        // Extensions that recently played something cleanly go first: the
        // first snapshot decides which one auto-plays.
        .toList()
      ..sort((a, b) {
        final byTrust = MediaSourceHealth.instance
            .trust(MediaSourceHealth.keyOf(b.id, b.name))
            .compareTo(MediaSourceHealth.instance.trust(
              MediaSourceHealth.keyOf(a.id, a.name),
            ));
        if (byTrust != 0) return byTrust;
        return 0;
      });
  }

  List<String> _installedExtensionNames() => isar.sources
      .filter()
      .itemTypeEqualTo(request.itemType)
      .findAllSync()
      .where((source) => source.isAdded == true)
      .map((source) => source.name?.trim() ?? '')
      .where((name) => name.isNotEmpty)
      .toList(growable: false);

  /// Installed extensions plus every catalogue entry the player can offer,
  /// filtered like the scan (no DRM/account/paywall, current language first).
  ///
  /// This is what the provider sheet shows as "extensions to install", so the
  /// user can widen the search without leaving the player.
  Future<List<MediaSourceCandidate>> catalogueCandidates({
    bool force = false,
  }) async {
    final installedSources = isar.sources
        .filter()
        .itemTypeEqualTo(request.itemType)
        .findAllSync()
        .where((source) => source.isAdded == true)
        .toList(growable: false);
    final installedIds = installedSources
        .map((source) => source.id)
        .whereType<int>()
        .toSet();
    final installedById = {
      for (final source in installedSources) source.id: source,
    };

    final catalogues = await _loadCatalogues(force: force);
    final byId = <int?, MediaSourceCandidate>{};
    for (final candidate in catalogues) {
      final id = candidate.source.id;
      // The catalogue row never carries `isAdded`/`sourceCode`: hand the sheet
      // the database row when the extension is installed, so it can uninstall.
      byId[id] = MediaSourceCandidate(
        source: installedById[id] ?? candidate.source,
        repo: candidate.repo,
        installed: installedIds.contains(id),
      );
    }
    // Extensions installed from a file or a removed repo still belong in the
    // list: the sheet is the only place that can uninstall them.
    for (final source in installedSources) {
      byId.putIfAbsent(
        source.id,
        () => MediaSourceCandidate(source: source, installed: true),
      );
    }

    final candidates = byId.values.toList();
    candidates.sort((a, b) {
      final byInstalled = (b.installed ? 1 : 0).compareTo(a.installed ? 1 : 0);
      if (byInstalled != 0) return byInstalled;
      final byLang = _languageRank(
        a.language,
        _deviceLanguage(),
      ).compareTo(_languageRank(b.language, _deviceLanguage()));
      if (byLang != 0) return byLang;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return candidates;
  }

  Future<bool> installSource(MediaSourceCandidate candidate) async {
    if (candidate.installed) return true;
    final id = candidate.source.id;
    if (id == null) return false;
    final repo = candidate.repo;
    _setPhase('Installation de ${candidate.name}…');
    try {
      await fetchSourcesList(
        id: id,
        repo: repo,
        refresh: false,
        autoUpdateExtensions: true,
        itemType: request.itemType,
      );
      return isar.sources.getSync(id)?.isAdded == true;
    } catch (error) {
      AppLogger.log(
        'MediaStreamEngine: install failed for "${candidate.name}"',
        logLevel: LogLevel.warning,
        tag: LogTag.extension_,
        error: error,
      );
      return false;
    }
  }

  /// Mirrors the marketplace uninstall: the row keeps its identity (favourite
  /// links, saved preferences keys) but loses its code and installed flag.
  Future<bool> uninstallSource(Source source) async {
    final id = source.id;
    if (id == null || (source.isAdded != true)) return false;
    try {
      final current = await isar.sources.get(id);
      if (current == null) return false;
      final prefIds = await isar.sourcePreferences
          .filter()
          .sourceIdEqualTo(id)
          .findAll()
          .then((items) => items.map((item) => item.id!).toList());
      final prefStringIds = await isar.sourcePreferenceStringValues
          .filter()
          .sourceIdEqualTo(id)
          .findAll()
          .then((items) => items.map((item) => item.id).toList());
      await isar.writeTxn(() async {
        if (current.isObsolete ?? false) {
          await isar.sources.delete(id);
          ref
              .read(synchingProvider(syncId: 1).notifier)
              .addChangedPart(ActionType.removeExtension, id, '{}', false);
        } else {
          await isar.sources.put(
            current
              ..sourceCode = ''
              ..isAdded = false
              ..isPinned = false
              ..updatedAt = DateTime.now().millisecondsSinceEpoch,
          );
        }
        await isar.sourcePreferences.deleteAll(prefIds);
        await isar.sourcePreferenceStringValues.deleteAll(prefStringIds);
      });
      await LayoutDownloader.instance.remove(current);
      return true;
    } catch (error) {
      AppLogger.log(
        'MediaStreamEngine: uninstall failed for "${source.name}"',
        logLevel: LogLevel.warning,
        tag: LogTag.extension_,
        error: error,
      );
      return false;
    }
  }

  // ── Automatic installation ────────────────────────────────────────────────

  Future<List<_InstallCandidate>> _loadCatalogues({bool force = false}) async {
    final cached = _catalogues[request.itemType];
    if (!force && cached != null && !cached.isStale) return cached.candidates;

    final repos = ref.read(extensionsRepoStateProvider(request.itemType));
    final candidates = <_InstallCandidate>[];
    for (final repo in repos) {
      try {
        final catalogue = await loadRepoCatalogue(
          repo: repo,
          itemType: request.itemType,
        );
        for (final source in catalogue) {
          if (!_isPlayableCandidate(source)) continue;
          candidates.add(_InstallCandidate(repo: repo, source: source));
        }
      } catch (error) {
        AppLogger.log(
          'MediaStreamEngine: catalogue unavailable for ${repo.jsonUrl}',
          logLevel: LogLevel.warning,
          tag: LogTag.repo,
          error: error,
        );
      }
    }
    _catalogues[request.itemType] = _CatalogueCache(
      candidates: List.unmodifiable(candidates),
      storedAt: DateTime.now(),
    );
    return candidates;
  }

  /// Installs a handful of extensions from the configured repositories when
  /// none is installed: device language first, then anything without DRM, an
  /// account requirement or a paywall.
  Future<List<String>> _autoInstallExtensions(int limit) async {
    final catalogues = await _loadCatalogues();
    if (catalogues.isEmpty) return const [];

    final installedIds = isar.sources
        .filter()
        .itemTypeEqualTo(request.itemType)
        .findAllSync()
        .where((source) => source.isAdded == true)
        .map((source) => source.id)
        .whereType<int>()
        .toSet();

    final preferredLang = _deviceLanguage();
    final candidates = catalogues
        .where((candidate) => !installedIds.contains(candidate.source.id))
        .toList()
      ..sort((a, b) {
        final byLang = _languageRank(
          a.source.lang,
          preferredLang,
        ).compareTo(_languageRank(b.source.lang, preferredLang));
        if (byLang != 0) return byLang;
        final byName = _animeFirst(a.source.name, b.source.name);
        if (byName != 0) return byName;
        return (a.source.name ?? '').compareTo(b.source.name ?? '');
      });
    if (candidates.isEmpty) return const [];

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
          itemType: request.itemType,
        );
        installed.add(name);
      } catch (error) {
        AppLogger.log(
          'MediaStreamEngine: install failed for "$name"',
          logLevel: LogLevel.warning,
          tag: LogTag.extension_,
          error: error,
        );
      }
    }
    _emit(_snapshot.copyWith(installing: null, installed: installed));
    return installed;
  }

  static bool _isPlayableCandidate(Source source) {
    if (source.id == null) return false;
    if (source.isNsfw == true) return false;
    if (source.hasDRM == true) return false;
    if (source.requiresAccount == true) return false;
    if ((source.paywall ?? '').trim().isNotEmpty) return false;
    if ((source.sourceCodeUrl ?? '').trim().isEmpty) return false;
    if (source.sourceCodeLanguage == SourceCodeLanguage.unsupported) {
      return false;
    }
    return true;
  }

  /// Within one language, "anime"-named catalogues first: they are dedicated
  /// anime/film mirrors instead of a generic streaming site.
  static int _animeFirst(String? a, String? b) {
    final aAnime = (a ?? '').toLowerCase().contains('anime');
    final bAnime = (b ?? '').toLowerCase().contains('anime');
    return (bAnime ? 1 : 0).compareTo(aAnime ? 1 : 0);
  }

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

  Future<List<MediaStreamMatch>> _resolveSource(Source source) async {
    final candidates = <String, MManga>{};

    for (final query in _strategy.queryTitles(source, request).take(3)) {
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
          final score = _strategy.scoreTitle(candidate.name);
          if (!score.rejected && score.score >= 65) {
            candidates.putIfAbsent('${source.id}|$link', () => candidate);
          }
        }

        final hasExactCandidate = candidates.values.any((candidate) {
          final score = _strategy.scoreTitle(candidate.name);
          return !score.rejected && score.score >= 95;
        });
        if (hasExactCandidate) break;
      } catch (_) {
        // Try the next spelling of the title.
      }
    }

    final ordered = candidates.values.toList()
      ..sort(
        (a, b) => _strategy
            .scoreTitle(b.name)
            .score
            .compareTo(_strategy.scoreTitle(a.name).score),
      );

    final resolved = <MediaStreamMatch>[];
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
      final titleMatch = _strategy.scoreTitle(verifiedName);
      if (titleMatch.rejected || titleMatch.score < 75) continue;

      final chapters = details.chapters?.isNotEmpty == true
          ? details.chapters!
          : searchResult.chapters ?? const <MChapter>[];
      final episodeMatch = _strategy.pickEpisode(chapters);
      if (episodeMatch == null || (episodeMatch.url?.trim().isEmpty ?? true)) {
        continue;
      }

      List<Video> videos = const [];
      try {
        videos = await _loadVideos(source, episodeMatch.url!.trim()).timeout(
          _kVideoTimeout,
        );
      } catch (_) {
        // Keep the exact episode visible with an explicit "unavailable" state
        // instead of hiding a source whose stream resolver is slow.
      }

      resolved.add(
        MediaStreamMatch(
          source: source,
          searchResult: searchResult,
          details: details,
          episode: episodeMatch,
          confidence: titleMatch.score,
          matchedYear: titleMatch.candidateYear,
          videos: rankVideos(videos),
        ),
      );
    }
    return resolved;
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

  void _sortMatches(List<MediaStreamMatch> matches) {
    final preferred = _deviceLanguage();
    matches.sort((a, b) {
      final confidence = b.confidence.compareTo(a.confidence);
      if (confidence != 0) return confidence;
      final playable = _boolRank(b.playable).compareTo(_boolRank(a.playable));
      if (playable != 0) return playable;
      // Same confidence and same playability: prefer the sharper link.
      final byQuality = b.bestQuality.compareTo(a.bestQuality);
      if (byQuality != 0) return byQuality;
      // Then serve the viewer's language.
      final byLang = _languageRank(
        a.source.lang,
        preferred,
      ).compareTo(_languageRank(b.source.lang, preferred));
      if (byLang != 0) return byLang;
      return a.sourceName.compareTo(b.sourceName);
    });
  }

  /// Forgets the cached result for this item (used by "Réessayer").
  void invalidateCache() => _cache.remove(_cacheKey);

  void dispose() {
    _disposed = true;
    _controller.close();
  }
}

class _InstallCandidate {
  final Repo repo;
  final Source source;

  const _InstallCandidate({required this.repo, required this.source});
}

class _CatalogueCache {
  final List<_InstallCandidate> candidates;
  final DateTime storedAt;

  const _CatalogueCache({required this.candidates, required this.storedAt});

  bool get isStale =>
      DateTime.now().difference(storedAt) > MediaStreamEngine._kCatalogueTtl;
}

class _EngineCacheEntry {
  final List<MediaStreamMatch> matches;
  final int scanned;
  final DateTime storedAt;

  const _EngineCacheEntry({
    required this.matches,
    required this.scanned,
    required this.storedAt,
  });

  bool get isStale =>
      DateTime.now().difference(storedAt) > MediaStreamEngine._kCacheTtl;
}
