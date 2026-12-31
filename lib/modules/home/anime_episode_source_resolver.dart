import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:isar_community/isar.dart';
import 'package:watchtower/main.dart';
import 'package:watchtower/models/chapter.dart';
import 'package:watchtower/models/history.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/models/video.dart';
import 'package:watchtower/modules/home/services/anilist_discovery_service.dart';
import 'package:watchtower/modules/home/services/anime_stream_engine.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:watchtower/utils/language.dart';

/// Lists every extension that can serve one AniList episode, with the stream
/// list each of them returned, and plays the one the user picks.
///
/// The search itself lives in [AnimeStreamEngine] — the same engine the instant
/// player uses — so both surfaces agree on the ranking, the auto-install and the
/// stream verification.
class AnimeEpisodeSourceResolver extends ConsumerStatefulWidget {
  final AnilistMedia media;
  final AniZipEpisode episode;

  const AnimeEpisodeSourceResolver({
    super.key,
    required this.media,
    required this.episode,
  });

  @override
  ConsumerState<AnimeEpisodeSourceResolver> createState() =>
      _AnimeEpisodeSourceResolverState();
}

class _AnimeEpisodeSourceResolverState
    extends ConsumerState<AnimeEpisodeSourceResolver>
    with SingleTickerProviderStateMixin {
  late final AnimationController _scanController;
  late final Animation<double> _pulse;
  late final AnimeStreamEngine _engine;
  StreamSubscription<AnimeStreamSnapshot>? _engineSub;

  AnimeStreamSnapshot _snapshot = const AnimeStreamSnapshot(
    phase: 'Préparation…',
  );
  bool _launchingPlayer = false;

  @override
  void initState() {
    super.initState();
    _scanController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1150),
    )..repeat(reverse: true);
    _pulse = CurvedAnimation(
      parent: _scanController,
      curve: Curves.easeInOut,
    );
    _engine = AnimeStreamEngine(
      ref: ref,
      media: widget.media,
      episode: widget.episode,
    );
    _engineSub = _engine.updates.listen((_) => _applySnapshot());
    unawaited(_resolve());
  }

  @override
  void dispose() {
    _engineSub?.cancel();
    _engine.dispose();
    _scanController.dispose();
    super.dispose();
  }

  void _applySnapshot() {
    if (!mounted) return;
    setState(() => _snapshot = _engine.snapshot);
  }

  Future<void> _resolve({bool force = true}) async {
    if (force) _engine.invalidateCache();
    await _engine.start(force: force);
    _applySnapshot();
  }

  Future<void> _play(AnimeStreamMatch match) async {
    if (_launchingPlayer || !match.playable) return;
    setState(() => _launchingPlayer = true);

    Id? mangaId;
    Id? chapterId;
    try {
      final series = match.details;
      final manga = Manga(
        source: match.source.name ?? '',
        sourceId: match.source.id,
        lang: match.source.lang ?? '',
        name: match.seriesName,
        link: series.link ?? match.searchResult.link ?? '',
        imageUrl: series.imageUrl ??
            match.searchResult.imageUrl ??
            widget.media.bestCover,
        description: series.description ??
            match.searchResult.description ??
            widget.media.description ??
            '',
        author: series.author ?? match.searchResult.author,
        artist: series.artist ?? match.searchResult.artist,
        genre: series.genre ?? match.searchResult.genre ?? const [],
        status: series.status ?? match.searchResult.status ?? Status.unknown,
        favorite: false,
        isManga: false,
        itemType: ItemType.anime,
        dateAdded: DateTime.now().millisecondsSinceEpoch,
      );
      final sourceEpisode = match.episode;

      await isar.writeTxn(() async {
        mangaId = await isar.mangas.put(manga);
        final chapter = Chapter(
          mangaId: mangaId,
          name: sourceEpisode.name ?? 'EP ${widget.episode.episodeNumber}',
          url: sourceEpisode.url ?? '',
          dateUpload: sourceEpisode.dateUpload ?? '',
          scanlator: sourceEpisode.scanlator ?? '',
          isFiller: sourceEpisode.isFiller ?? false,
          thumbnailUrl: sourceEpisode.thumbnailUrl,
          description: sourceEpisode.description,
          downloadSize: sourceEpisode.downloadSize,
          duration: sourceEpisode.duration,
        );
        chapterId = await isar.chapters.put(chapter);
        chapter.manga.value = manga;
        await chapter.manga.save();
      });

      if (chapterId != null && mounted) {
        await context.push('/animePlayerView', extra: chapterId);
      }
    } finally {
      if (mangaId != null || chapterId != null) {
        await isar.writeTxn(() async {
          if (mangaId != null) {
            await isar.historys.where().mangaIdEqualTo(mangaId!).deleteAll();
          }
          if (chapterId != null) await isar.chapters.delete(chapterId!);
          if (mangaId != null) await isar.mangas.delete(mangaId!);
        });
      }
      if (mounted) setState(() => _launchingPlayer = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final matches = _snapshot.matches;
    final searching = !_snapshot.done;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Recherche des sources'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.pop(),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
              child: Column(
                children: [
                  AnimatedBuilder(
                    animation: _pulse,
                    builder: (context, child) => Transform.scale(
                      scale: 0.96 + (_pulse.value * 0.09),
                      child: child,
                    ),
                    child: Container(
                      width: 94,
                      height: 94,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: cs.primary.withValues(alpha: 0.1),
                        border: Border.all(
                          color: cs.primary.withValues(alpha: 0.34),
                        ),
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          if (searching)
                            SizedBox(
                              width: 76,
                              height: 76,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  cs.primary.withValues(alpha: 0.75),
                                ),
                              ),
                            ),
                          Icon(
                            searching
                                ? Icons.travel_explore_rounded
                                : matches.isEmpty
                                ? Icons.search_off_rounded
                                : Icons.play_circle_outline_rounded,
                            size: 34,
                            color: cs.primary,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    widget.media.displayTitle,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${context.l10n.media_ep_short(widget.episode.episodeNumber)}'
                    ' · ${widget.episode.displayTitle}',
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: cs.onSurface.withValues(alpha: 0.68),
                    ),
                  ),
                  const SizedBox(height: 14),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: Text(
                      _snapshot.phase,
                      key: ValueKey(_snapshot.phase),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurface.withValues(alpha: 0.7),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: searching ? _snapshot.progress : 1,
                      minHeight: 4,
                    ),
                  ),
                  if (_snapshot.total > 0) ...[
                    const SizedBox(height: 7),
                    Text(
                      context.l10n.anime_resolve_confirmed_progress(
                        _snapshot.scanned,
                        _snapshot.total,
                        matches.length,
                      ),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: cs.onSurface.withValues(alpha: 0.52),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (matches.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
                child: Row(
                  children: [
                    Text(
                      'Épisodes trouvés',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      'Classés par correspondance',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: cs.onSurface.withValues(alpha: 0.5),
                      ),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: matches.isNotEmpty
                  ? ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      itemCount: matches.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) => _SourceMatchCard(
                        match: matches[index],
                        launching: _launchingPlayer,
                        onPlay: () => _play(matches[index]),
                      ),
                    )
                  : _buildEmptyState(cs, theme, searching),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(ColorScheme cs, ThemeData theme, bool searching) {
    if (searching) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Text(
            context.l10n.anime_resolve_hint,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: cs.onSurface.withValues(alpha: 0.58),
              height: 1.5,
            ),
          ),
        ),
      );
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _snapshot.total == 0
                  ? Icons.extension_off_rounded
                  : Icons.search_off_rounded,
              size: 38,
              color: cs.onSurface.withValues(alpha: 0.38),
            ),
            const SizedBox(height: 12),
            Text(
              _snapshot.total == 0
                  ? context.l10n.anime_resolve_none_active
                  : context.l10n.anime_resolve_none_reliable,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _snapshot.total == 0
                  ? context.l10n.anime_resolve_install_hint
                  : _snapshot.failed > 0
                  ? context.l10n.anime_resolve_failed_sources(_snapshot.failed)
                  : context.l10n.anime_resolve_no_match,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: cs.onSurface.withValues(alpha: 0.58),
                height: 1.45,
              ),
            ),
            if (_snapshot.total > 0) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () => unawaited(_resolve()),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Réessayer'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SourceMatchCard extends StatelessWidget {
  final AnimeStreamMatch match;
  final bool launching;
  final VoidCallback onPlay;

  const _SourceMatchCard({
    required this.match,
    required this.launching,
    required this.onPlay,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final sourceLang = match.source.lang?.trim() ?? '';
    final langName = sourceLang.isEmpty
        ? 'Langue non indiquée'
        : completeLanguageName(sourceLang);
    final hasVideos = match.playable;

    return Container(
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 19,
                  backgroundColor: cs.primary.withValues(alpha: 0.12),
                  child: Icon(
                    Icons.extension_rounded,
                    size: 19,
                    color: cs.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        match.sourceName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        '$langName · ${match.seriesName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurface.withValues(alpha: 0.58),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: cs.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    match.confidence >= 95
                        ? context.l10n.anime_resolve_exact
                        : context.l10n.anime_resolve_probable,
                    style: TextStyle(
                      color: cs.primary,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              match.episodeName,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            if (match.matchedYear != null) ...[
              const SizedBox(height: 3),
              Text(
                context.l10n.anime_resolve_year_detected(match.matchedYear!),
                style: TextStyle(
                  fontSize: 11,
                  color: cs.onSurface.withValues(alpha: 0.52),
                ),
              ),
            ],
            const SizedBox(height: 10),
            if (hasVideos)
              ...match.videos.map(
                (video) => Padding(
                  padding: const EdgeInsets.only(bottom: 7),
                  child: _VideoMetadataLine(video: video, colorScheme: cs),
                ),
              )
            else
              Text(
                context.l10n.anime_resolve_no_stream,
                style: TextStyle(
                  fontSize: 12,
                  color: cs.onSurface.withValues(alpha: 0.58),
                ),
              ),
            const SizedBox(height: 4),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: hasVideos && !launching ? onPlay : null,
                icon: launching
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.play_arrow_rounded, size: 19),
                label: Text(
                  hasVideos ? 'Lire avec cette extension' : 'Flux indisponible',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VideoMetadataLine extends StatelessWidget {
  final Video video;
  final ColorScheme colorScheme;

  const _VideoMetadataLine({
    required this.video,
    required this.colorScheme,
  });

  @override
  Widget build(BuildContext context) {
    final audio = _trackLabels(video.audios);
    final subtitles = _trackLabels(video.subtitles);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.42),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            video.quality.trim().isEmpty ? 'Qualité non indiquée' : video.quality,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 3),
          Text(
            'Audio : ${audio.isEmpty ? 'non indiqué' : audio.join(', ')}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              color: colorScheme.onSurface.withValues(alpha: 0.62),
            ),
          ),
          Text(
            'Sous-titres : '
            '${subtitles.isEmpty ? 'aucun indiqué' : subtitles.join(', ')}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              color: colorScheme.onSurface.withValues(alpha: 0.62),
            ),
          ),
        ],
      ),
    );
  }

  List<String> _trackLabels(List<Track>? tracks) => (tracks ?? [])
      .map((track) => track.label?.trim() ?? '')
      .where((label) => label.isNotEmpty)
      .toSet()
      .toList(growable: false);
}
