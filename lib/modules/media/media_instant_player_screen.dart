import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:isar_community/isar.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/main.dart';
import 'package:watchtower/models/chapter.dart';
import 'package:watchtower/models/history.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/modules/home/services/media_stream_engine.dart';
import 'package:watchtower/modules/home/services/media_stream_matching.dart';
import 'package:watchtower/modules/media/media_source_health.dart';
import 'package:watchtower/modules/watch/detail/watch_player_stub.dart'
    if (dart.library.ffi) 'package:watchtower/modules/watch/detail/watch_player_io.dart';
import 'package:watchtower/utils/language.dart';
import 'package:watchtower/utils/log/logger.dart';

/// "fr" → "🇫🇷 Français". Empty/invalid codes come back as an upper-case code.
String languageLabel(String code) {
  final lang = code.trim().toLowerCase();
  if (lang.isEmpty) return '';
  final name = completeLanguageName(lang).trim();
  final label = name.isEmpty || name.toLowerCase() == lang
      ? lang.toUpperCase()
      : name;
  final flag = langFlagEmoji(lang);
  return flag.isEmpty ? label : '$flag $label';
}

/// Tapping "Regarder" (or an episode) in the anime, film or series hub lands
/// here.
///
/// The screen is the player: it locks landscape fullscreen immediately, shows
/// the title's artwork and a live status while [MediaStreamEngine] finds which
/// extension can serve the item (installing one first when none is installed),
/// and starts playback on the first playable match without any intermediate
/// choice. Providers found along the way stay listed — filterable by language,
/// switchable mid-playback — and the source sheet can install or remove
/// extensions without leaving the player.
class MediaInstantPlayerScreen extends ConsumerStatefulWidget {
  const MediaInstantPlayerScreen({super.key, required this.request});

  final MediaStreamRequest request;

  @override
  ConsumerState<MediaInstantPlayerScreen> createState() =>
      _MediaInstantPlayerScreenState();
}

class _MediaInstantPlayerScreenState
    extends ConsumerState<MediaInstantPlayerScreen> {
  late final MediaStreamEngine _engine;
  StreamSubscription<MediaStreamSnapshot>? _engineSub;

  MediaStreamSnapshot _snapshot = const MediaStreamSnapshot(phase: 'Préparation…');
  WatchInlinePlayer? _player;
  MediaStreamMatch? _activeMatch;

  bool _autoPlayScheduled = false;
  bool _openingStream = false;
  String? _playbackError;

  /// Providers this screen already tried — the auto-switch never repeats one.
  final Set<String> _triedHealthKeys = <String>{};

  Id? _tempMangaId;
  Id? _tempChapterId;

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

    _engine = MediaStreamEngine(ref: ref, request: widget.request);
    _engineSub = _engine.updates.listen((_) => _applySnapshot(_engine.snapshot));
    unawaited(_startEngine());
  }

  @override
  void dispose() {
    _engineSub?.cancel();
    _engine.dispose();
    _player?.dispose();
    unawaited(_releaseTemporaryEntry());
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: SystemUiOverlay.values,
    );
    super.dispose();
  }

  Future<void> _startEngine({bool force = false}) async {
    if (force) {
      _engine.invalidateCache();
      if (mounted) {
        setState(() {
          _autoPlayScheduled = false;
          _playbackError = null;
        });
      }
    }
    await _engine.start(force: force);
    if (!mounted) return;
    _applySnapshot(_engine.snapshot);
  }

  void _applySnapshot(MediaStreamSnapshot next) {
    if (!mounted) return;
    setState(() => _snapshot = next);
    _maybeAutoPlay();
  }

  /// Plays the best match as soon as one is verified — the user already asked
  /// for this episode by tapping it, so there is nothing left to choose.
  void _maybeAutoPlay() {
    if (_autoPlayScheduled || _openingStream) return;
    final best = _nextUntriedPlayable();
    if (best == null) return;
    _autoPlayScheduled = true;
    unawaited(_openStream(best));
  }

  // ── Playback ───────────────────────────────────────────────────────────────

  /// Opens [match]; when the extension cannot produce a playable stream the
  /// next verified provider is tried without asking, the way CloudStream walks
  /// its mirrors. Only when every match failed does the error reach the user.
  Future<void> _openStream(MediaStreamMatch match) async {
    if (_openingStream) return;
    _autoPlayScheduled = true;
    setState(() {
      _openingStream = true;
      _activeMatch = match;
      _playbackError = null;
    });

    try {
      var attempt = match;
      var switches = 0;
      while (true) {
        _triedHealthKeys.add(attempt.healthKey);
        if (!identical(attempt, _activeMatch)) {
          setState(() => _activeMatch = attempt);
        }
        final opened = await _playMatch(attempt);
        if (!mounted) return;
        if (opened) {
          unawaited(MediaSourceHealth.instance.recordSuccess(attempt.healthKey));
          setState(() => _playbackError = null);
          return;
        }
        unawaited(MediaSourceHealth.instance.recordFailure(attempt.healthKey));

        final next = _nextUntriedPlayable();
        // Two automatic switches is enough: past that the catalogues are
        // broken, and the user is better served by the picker.
        if (next == null || switches >= 2) return;
        switches++;
        setState(() {
          _playbackError =
              '${attempt.sourceName} n’a pas ouvert — bascule sur '
              '${next.sourceName}…';
        });
        attempt = next;
      }
    } finally {
      if (mounted) setState(() => _openingStream = false);
      // Nothing opened yet and the scan is still running: let the next source
      // found by the engine take over instead of leaving the user stuck.
      if (!(_player?.hasVideoUrl ?? false) && !_snapshot.done) {
        _autoPlayScheduled = false;
      }
    }
  }

  /// First verified provider this run has not tried yet.
  MediaStreamMatch? _nextUntriedPlayable() {
    for (final match in _snapshot.matches) {
      if (!match.playable) continue;
      if (_triedHealthKeys.contains(match.healthKey)) continue;
      return match;
    }
    return null;
  }

  /// One attempt. Returns true when the player holds a playable stream.
  Future<bool> _playMatch(MediaStreamMatch match) async {
    try {
      final entry = await _createTemporaryEntry(match);
      if (!mounted) {
        await _releaseTemporaryEntry();
        return false;
      }

      final player = _player ??= WatchInlinePlayer();
      player.title = '${match.seriesName} · ${match.episodeName}';
      player.coverUrl = widget.request.posterUrl;
      player.providerLabel = match.sourceName;
      player.onProviderTap = _openProviderSheet;
      player.chapters = [entry.chapter];
      player.onEpisodeTap = null;
      player.reset();
      player.loadedChapterId = entry.chapter.id;

      await player.load(ref: ref, chapter: entry.chapter);
      if (!mounted) return false;
      if (player.hasVideoUrl) return true;
      setState(() {
        _playbackError =
            player.lastLoadError ?? '${match.sourceName} n’a pas fourni de flux.';
      });
      return false;
    } catch (error, stack) {
      AppLogger.log(
        'MediaInstantPlayer: "${match.sourceName}" could not open the stream',
        logLevel: LogLevel.error,
        tag: LogTag.watch,
        error: error,
        stackTrace: stack,
      );
      if (mounted) setState(() => _playbackError = _friendlyError(error));
      return false;
    }
  }

  String _friendlyError(Object error) {
    final message = error
        .toString()
        .replaceFirst(RegExp(r'^(Exception|Error|JsException):\s*'), '')
        .trim();
    return message.isEmpty ? 'Lecture impossible.' : message;
  }

  /// The player needs a real `Manga`/`Chapter` pair: `getVideoList` resolves the
  /// extension through the chapter's parent entry. The rows live only for the
  /// duration of this screen (the hubs are discovery surfaces, not the
  /// library), and the previous provider's rows are dropped when switching.
  Future<_PlayableEntry> _createTemporaryEntry(MediaStreamMatch match) async {
    await _releaseTemporaryEntry();

    final series = match.details;
    final manga = Manga(
      source: match.source.name ?? '',
      sourceId: match.source.id,
      lang: match.source.lang ?? '',
      name: match.seriesName,
      link: series.link ?? match.searchResult.link ?? '',
      imageUrl: series.imageUrl ??
          match.searchResult.imageUrl ??
          widget.request.posterUrl,
      description: series.description ??
          match.searchResult.description ??
          widget.request.overview ??
          '',
      author: series.author ?? match.searchResult.author,
      artist: series.artist ?? match.searchResult.artist,
      genre: series.genre ?? match.searchResult.genre ?? const [],
      status: series.status ?? match.searchResult.status ?? Status.unknown,
      favorite: false,
      isManga: false,
      itemType: widget.request.itemType,
      dateAdded: DateTime.now().millisecondsSinceEpoch,
    );
    final sourceEpisode = match.episode;
    // The web player is a plain <video> element: it can only open a media URL,
    // never run the extension itself. The engine already resolved the stream
    // through the remote server, so hand it the direct URL there.
    final playableUrl = kIsWeb && match.videos.isNotEmpty
        ? match.videos.first.url
        : (sourceEpisode.url ?? '');
    final chapter = Chapter(
      mangaId: null,
      name: sourceEpisode.name ?? widget.request.episodeLabel ?? widget.request.title,
      url: playableUrl,
      dateUpload: sourceEpisode.dateUpload ?? '',
      scanlator: sourceEpisode.scanlator ?? '',
      isFiller: sourceEpisode.isFiller ?? false,
      thumbnailUrl: sourceEpisode.thumbnailUrl ?? widget.request.posterUrl,
      description: sourceEpisode.description ?? widget.request.overview,
      downloadSize: sourceEpisode.downloadSize,
      duration: sourceEpisode.duration,
    );

    await isar.writeTxn(() async {
      _tempMangaId = await isar.mangas.put(manga);
      chapter.mangaId = _tempMangaId;
      _tempChapterId = await isar.chapters.put(chapter);
      chapter.manga.value = manga;
      await chapter.manga.save();
    });

    return _PlayableEntry(chapter: chapter);
  }

  Future<void> _releaseTemporaryEntry() async {
    final mangaId = _tempMangaId;
    final chapterId = _tempChapterId;
    _tempMangaId = null;
    _tempChapterId = null;
    if (mangaId == null && chapterId == null) return;
    try {
      await isar.writeTxn(() async {
        if (mangaId != null) {
          await isar.historys.where().mangaIdEqualTo(mangaId).deleteAll();
        }
        if (chapterId != null) await isar.chapters.delete(chapterId);
        if (mangaId != null) await isar.mangas.delete(mangaId);
      });
    } catch (error) {
      AppLogger.log(
        'MediaInstantPlayer: temporary entry cleanup failed',
        logLevel: LogLevel.warning,
        tag: LogTag.watch,
        error: error,
      );
    }
  }

  // ── Provider picker ────────────────────────────────────────────────────────

  /// Opens even with no match: the sheet is also where extensions are installed
  /// or removed, which is exactly what a user with no working source needs.
  Future<void> _openProviderSheet() async {
    final selected = await showModalBottomSheet<MediaStreamMatch>(
      context: context,
      backgroundColor: const Color(0xFF141416),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _ProviderSheet(
        matches: _snapshot.matches,
        active: _activeMatch,
        engine: _engine,
        onExtensionsChanged: () => unawaited(_startEngine(force: true)),
      ),
    );
    if (selected == null || !mounted) return;
    if (selected == _activeMatch && (_player?.hasVideoUrl ?? false)) return;
    await _openStream(selected);
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final player = _player;
    if (player != null && player.hasVideoUrl) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: player.buildFullscreenPlayer(showBackButton: true),
      );
    }
    return Scaffold(
      backgroundColor: Colors.black,
      body: _buildSearchSurface(),
    );
  }

  Widget _buildSearchSurface() {
    final backdrop = widget.request.backdropUrl ?? widget.request.posterUrl;
    final poster = widget.request.posterUrl;
    final playing = _activeMatch != null;

    return Stack(
      fit: StackFit.expand,
      children: [
        if (backdrop != null && backdrop.isNotEmpty)
          CachedNetworkImage(
            imageUrl: backdrop,
            fit: BoxFit.cover,
            errorWidget: (_, _, _) => const ColoredBox(color: Colors.black),
          ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xCC000000), Color(0xF2000000)],
            ),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildTopRow(),
                const SizedBox(height: 6),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      _buildPoster(poster),
                      const SizedBox(width: 22),
                      Expanded(child: _buildStatusColumn(playing)),
                    ],
                  ),
                ),
                _buildBottomRow(),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTopRow() {
    return Row(
      children: [
        IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Broken.arrow_left_2, color: Colors.white),
          tooltip: 'Retour',
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            widget.request.episodeLabel == null
                ? widget.request.title
                : '${widget.request.title} · ${widget.request.episodeLabel}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        if (_snapshot.total > 0)
          Text(
            '${_snapshot.scanned}/${_snapshot.total}',
            style: const TextStyle(color: Colors.white54, fontSize: 12),
          ),
      ],
    );
  }

  Widget _buildPoster(String? poster) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        width: 104,
        height: 148,
        child: poster == null || poster.isEmpty
            ? const ColoredBox(
                color: Colors.white10,
                child: Icon(Icons.movie_outlined, color: Colors.white24),
              )
            : CachedNetworkImage(
                imageUrl: poster,
                fit: BoxFit.cover,
                errorWidget: (_, _, _) => const ColoredBox(
                  color: Colors.white10,
                  child: Icon(Icons.movie_outlined, color: Colors.white24),
                ),
              ),
      ),
    );
  }

  Widget _buildStatusColumn(bool playing) {
    final match = _activeMatch ?? _snapshot.bestPlayable;
    final qualities = match?.qualities ?? const <String>[];
    final showSpinner = _playbackError == null &&
        (_openingStream || !_snapshot.done || match != null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          widget.request.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 19,
            fontWeight: FontWeight.w700,
            height: 1.15,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          widget.request.episodeLabel ?? '',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white60, fontSize: 13),
        ),
        const SizedBox(height: 14),
        // Status line: the spinner sits right next to the phase text so the
        // loading state reads as "still working", never as a frozen screen.
        Row(
          children: [
            if (showSpinner) ...[
              const SizedBox(
                width: 15,
                height: 15,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                ),
              ),
              const SizedBox(width: 9),
            ],
            Expanded(
              child: Text(
                _statusText(playing),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 12.5,
                  height: 1.35,
                ),
              ),
            ),
          ],
        ),
        if (!_snapshot.done && _snapshot.total > 0) ...[
          const SizedBox(height: 9),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: _snapshot.progress,
              minHeight: 3,
              backgroundColor: Colors.white12,
              valueColor: const AlwaysStoppedAnimation<Color>(Colors.white70),
            ),
          ),
        ],
        if (qualities.isNotEmpty) ...[
          const SizedBox(height: 12),
          _QualityStrip(
            qualities: qualities,
            sourceName: match?.sourceName ?? '',
          ),
        ],
        if (_playbackError != null) ...[
          const SizedBox(height: 10),
          Text(
            _playbackError!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Color(0xFFFF8A80), fontSize: 12),
          ),
        ],
      ],
    );
  }

  String _statusText(bool playing) {
    if (_playbackError != null) return 'Flux indisponible — choisissez une autre source.';
    if (_snapshot.noExtension) {
      return 'Aucune extension vidéo installée pour l’instant.';
    }
    if (playing) return 'Ouverture du flux…';
    if (_snapshot.installing != null) {
      return 'Installation de ${_snapshot.installing}…';
    }
    if (!_snapshot.done) return _snapshot.phase;
    final best = _snapshot.bestPlayable;
    if (best != null) return 'Lecture via ${best.sourceName}…';
    return _snapshot.phase;
  }

  Widget _buildBottomRow() {
    final matches = _snapshot.matches;
    if (matches.isEmpty) {
      if (_snapshot.done) return _buildEmptyActions();
      return const SizedBox(height: 34);
    }

    return SizedBox(
      height: 34,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: matches.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final match = matches[index];
          final isActive = identical(match, _activeMatch);
          return _ProviderChip(
            label: match.sourceName,
            lang: match.source.lang ?? '',
            playable: match.playable,
            active: isActive,
            onTap: _openingStream
                ? null
                : () {
                    if (isActive && (_player?.hasVideoUrl ?? false)) return;
                    unawaited(_openStream(match));
                  },
          );
        },
      ),
    );
  }

  Widget _buildEmptyActions() {
    final noExtension = _snapshot.noExtension;
    return Row(
      children: [
        Expanded(
          child: Text(
            noExtension
                ? 'Installez une extension vidéo pour lancer la lecture.'
                : 'Aucune source n’a fourni ce contenu.',
            maxLines: 2,
            style: const TextStyle(color: Colors.white60, fontSize: 12),
          ),
        ),
        const SizedBox(width: 12),
        TextButton.icon(
          onPressed: noExtension
              ? () => context.push('/marketplace', extra: widget.request.itemType)
              : () => unawaited(_startEngine(force: true)),
          icon: Icon(
            noExtension ? Broken.shop : Icons.refresh_rounded,
            size: 16,
            color: Colors.white,
          ),
          label: Text(
            noExtension ? 'Magasin d’extensions' : 'Réessayer',
            style: const TextStyle(color: Colors.white, fontSize: 12),
          ),
        ),
      ],
    );
  }
}

class _PlayableEntry {
  final Chapter chapter;

  const _PlayableEntry({required this.chapter});
}

class _QualityStrip extends StatelessWidget {
  const _QualityStrip({
    required this.qualities,
    required this.sourceName,
  });

  final List<String> qualities;
  final String sourceName;

  @override
  Widget build(BuildContext context) {
    final unique = <String>[];
    for (final quality in qualities) {
      if (!unique.contains(quality)) unique.add(quality);
    }
    return Row(
      children: [
        const Icon(Broken.video_square, color: Colors.white54, size: 14),
        const SizedBox(width: 6),
        if (sourceName.isNotEmpty)
          Text(
            sourceName,
            style: const TextStyle(
              color: Colors.white54,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        const SizedBox(width: 10),
        Flexible(
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final quality in unique.take(4))
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    quality,
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ProviderChip extends StatelessWidget {
  const _ProviderChip({
    required this.label,
    required this.lang,
    required this.playable,
    required this.active,
    required this.onTap,
  });

  final String label;
  final String lang;
  final bool playable;
  final bool active;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Material(
      color: active
          ? accent.withValues(alpha: 0.28)
          : Colors.white.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: active
                  ? accent.withValues(alpha: 0.7)
                  : Colors.white.withValues(alpha: 0.12),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: playable ? const Color(0xFF6EE7A8) : Colors.white24,
                ),
              ),
              const SizedBox(width: 7),
              Text(
                label,
                style: TextStyle(
                  color: active ? Colors.white : Colors.white70,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (lang.isNotEmpty) ...[
                const SizedBox(width: 6),
                Text(
                  lang.toUpperCase(),
                  style: const TextStyle(color: Colors.white38, fontSize: 9.5),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet listing every extension that answered for this item, plus the
/// extension manager: the search can be widened (install a catalogue) or
/// cleaned up (remove one that never answers) without leaving the player.
class _ProviderSheet extends StatefulWidget {
  const _ProviderSheet({
    required this.matches,
    required this.active,
    required this.engine,
    required this.onExtensionsChanged,
  });

  final List<MediaStreamMatch> matches;
  final MediaStreamMatch? active;
  final MediaStreamEngine engine;
  final VoidCallback onExtensionsChanged;

  @override
  State<_ProviderSheet> createState() => _ProviderSheetState();
}

class _ProviderSheetState extends State<_ProviderSheet> {
  bool _managing = false;
  String? _lang;
  Future<List<MediaSourceCandidate>>? _candidates;
  final _busy = <String>{};

  List<MediaStreamMatch> get _visibleMatches => _lang == null
      ? widget.matches
      : widget.matches.where((match) => match.language == _lang).toList();

  List<String> get _languages {
    final langs = <String>{};
    for (final match in widget.matches) {
      if (match.language.isNotEmpty) langs.add(match.language);
    }
    return langs.toList()..sort();
  }

  void _toggleManaging() {
    setState(() {
      _managing = !_managing;
      _candidates ??= widget.engine.catalogueCandidates();
    });
  }

  Future<void> _install(MediaSourceCandidate candidate) async {
    if (candidate.installed || _busy.contains(candidate.name)) return;
    setState(() => _busy.add(candidate.name));
    final installed = await widget.engine.installSource(candidate);
    if (!mounted) return;
    setState(() {
      _busy.remove(candidate.name);
      _candidates = widget.engine.catalogueCandidates(force: true);
    });
    if (installed) widget.onExtensionsChanged();
  }

  Future<void> _uninstall(MediaSourceCandidate candidate) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF1C1C1F),
        title: const Text(
          'Désinstaller l’extension ?',
          style: TextStyle(color: Colors.white, fontSize: 16),
        ),
        content: Text(
          '${candidate.name} sera retirée de vos sources. '
          'Elle reste disponible dans le magasin d’extensions.',
          style: const TextStyle(color: Colors.white70, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Désinstaller'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy.add(candidate.name));
    await widget.engine.uninstallSource(candidate.source);
    if (!mounted) return;
    setState(() {
      _busy.remove(candidate.name);
      _candidates = widget.engine.catalogueCandidates(force: true);
    });
    widget.onExtensionsChanged();
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.of(context).size.height * 0.78;
    final languages = _managing ? const <String>[] : _languages;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(
            width: 38,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Icon(
                  _managing ? Broken.category : Broken.ranking,
                  color: Colors.white70,
                  size: 16,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _managing ? 'Extensions' : 'Source de lecture',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: _toggleManaging,
                  icon: Icon(
                    _managing ? Broken.play_circle : Broken.setting_2,
                    size: 15,
                    color: Colors.white70,
                  ),
                  label: Text(
                    _managing ? 'Sources' : 'Gérer',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (languages.length > 1) ...[
            const SizedBox(height: 2),
            _LanguageChips(
              languages: languages,
              selected: _lang,
              onSelected: (lang) => setState(() => _lang = lang),
            ),
          ],
          const SizedBox(height: 10),
          Flexible(
            child: _managing ? _buildManager() : _buildMatches(),
          ),
        ],
      ),
    );
  }

  Widget _buildMatches() {
    final matches = _visibleMatches;
    final accent = Theme.of(context).colorScheme.primary;
    if (matches.isEmpty) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(20, 8, 20, 28),
        child: Text(
          'Aucune source pour cette langue.',
          style: TextStyle(color: Colors.white54, fontSize: 12.5),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      itemCount: matches.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final match = matches[index];
        final isActive = identical(match, widget.active);
        return Material(
          color: isActive
              ? accent.withValues(alpha: 0.18)
              : Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: match.playable
                ? () => Navigator.of(context).pop(match)
                : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 11,
              ),
              child: Row(
                children: [
                  Icon(
                    isActive ? Broken.play_circle : Broken.play,
                    color: match.playable
                        ? (isActive ? accent : Colors.white70)
                        : Colors.white24,
                    size: 20,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          match.sourceName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [
                            if (match.language.isNotEmpty)
                              languageLabel(match.language),
                            match.episodeName,
                            if (match.qualities.isNotEmpty)
                              match.qualities.join(' · ')
                            else
                              'flux indisponible',
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white54,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Builder(
                    builder: (_) {
                      final unstable =
                          MediaSourceHealth.instance.trust(match.healthKey) < 0;
                      return Text(
                        unstable
                            ? 'instable'
                            : match.confidence >= 95
                            ? 'exact'
                            : 'probable',
                        style: TextStyle(
                          color: unstable
                              ? const Color(0xFFF87171)
                              : match.confidence >= 95
                              ? const Color(0xFF6EE7A8)
                              : Colors.white38,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildManager() {
    return FutureBuilder<List<MediaSourceCandidate>>(
      future: _candidates,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 30),
            child: Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white70),
                ),
              ),
            ),
          );
        }
        final candidates = snapshot.data ?? const <MediaSourceCandidate>[];
        if (candidates.isEmpty) {
          return const Padding(
            padding: EdgeInsets.fromLTRB(20, 8, 20, 28),
            child: Text(
              'Aucun dépôt configuré. Ajoutez-en un dans le magasin d’extensions.',
              style: TextStyle(color: Colors.white54, fontSize: 12.5),
            ),
          );
        }
        final filtered = _lang == null
            ? candidates
            : candidates
                  .where((candidate) => candidate.language == _lang)
                  .toList();
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          itemCount: filtered.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, index) => _buildCandidateRow(filtered[index]),
        );
      },
    );
  }

  Widget _buildCandidateRow(MediaSourceCandidate candidate) {
    final busy = _busy.contains(candidate.name);
    return Material(
      color: Colors.white.withValues(alpha: 0.05),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    candidate.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      if (candidate.language.isNotEmpty)
                        languageLabel(candidate.language),
                      if (candidate.installed)
                        'installée'
                      else if (!candidate.hasUnlockableCode)
                        'indisponible'
                      else
                        'non installée',
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: candidate.installed
                          ? const Color(0xFF6EE7A8)
                          : Colors.white54,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            if (busy)
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white70),
                ),
              )
            else if (candidate.installed)
              IconButton(
                onPressed: candidate.source.isAdded == true
                    ? () => _uninstall(candidate)
                    : null,
                icon: const Icon(Broken.trash, size: 17),
                color: Colors.white54,
                tooltip: 'Désinstaller',
              )
            else
              IconButton(
                onPressed: candidate.hasUnlockableCode
                    ? () => _install(candidate)
                    : null,
                icon: const Icon(Broken.document_download, size: 18),
                color: Colors.white70,
                tooltip: 'Installer',
              ),
          ],
        ),
      ),
    );
  }
}

/// Language filter shared by both sheet lists: "Tout" plus every language that
/// actually has a source, so the filter never offers an empty result.
class _LanguageChips extends StatelessWidget {
  const _LanguageChips({
    required this.languages,
    required this.selected,
    required this.onSelected,
  });

  final List<String> languages;
  final String? selected;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 34,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          _chip(context, null, 'Tout'),
          for (final lang in languages) _chip(context, lang, languageLabel(lang)),
        ],
      ),
    );
  }

  Widget _chip(BuildContext context, String? value, String label) {
    final active = selected == value;
    final accent = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: active
            ? accent.withValues(alpha: 0.26)
            : Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => onSelected(value),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Center(
              child: Text(
                label,
                style: TextStyle(
                  color: active ? Colors.white : Colors.white60,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
