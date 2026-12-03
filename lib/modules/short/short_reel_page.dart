import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:reel/features/comments/comments_sheet.dart';
import 'package:reel/features/feed/models/feed_item.dart';
import 'package:reel/features/feed/providers/engagement_provider.dart';
import 'package:reel/features/feed/widgets/feed_overlay_bottom.dart';
import 'package:reel/features/feed/widgets/feed_sidebar.dart';
import 'package:reel/features/feed/widgets/like_burst.dart';
import 'package:reel/features/share/share_sheet.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/main.dart';
import 'package:watchtower/models/chapter.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/models/source.dart';
import 'package:watchtower/modules/manga/detail/providers/isar_providers.dart';
import 'package:watchtower/modules/manga/detail/providers/update_manga_detail_providers.dart';
import 'package:watchtower/modules/watch/detail/watch_player_stub.dart'
    if (dart.library.ffi) 'package:watchtower/modules/watch/detail/watch_player_io.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:watchtower/utils/utils.dart';

/// TikTok-style playback page for a short drama.
///
/// A short source lists series; tapping one must not land on the manga/watch
/// detail page. This page loads the series' episodes and plays them in a
/// full-screen vertical reel, reusing the same playback engine as the watch
/// player (headers, HLS, downloads, resume) and Reel's TikTok chrome.
class ShortReelPage extends ConsumerStatefulWidget {
  const ShortReelPage({
    super.key,
    required this.mangaId,
    this.initialChapterId,
  });

  final int mangaId;
  final int? initialChapterId;

  @override
  ConsumerState<ShortReelPage> createState() => _ShortReelPageState();
}

class _ShortReelPageState extends ConsumerState<ShortReelPage> {
  static const _speeds = <double>[0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

  late final WatchInlinePlayer _player;
  StreamSubscription<bool>? _completedSub;

  Manga? _manga;
  Source? _source;
  final List<Chapter> _chapters = <Chapter>[];
  Chapter? _current;

  bool _started = false;
  bool _loading = true;
  bool _loadFailed = false;
  double _speed = 1.0;
  int _loadGeneration = 0;

  Offset? _likeBurstPosition;
  int _likeBurstId = 0;

  @override
  void initState() {
    super.initState();
    _player = WatchInlinePlayer();
    _player.onLoadFailed = () {
      if (mounted) setState(() => _loadFailed = true);
    };
    _player.onQualityChanged = () {
      if (mounted) setState(() {});
    };
    _completedSub = _player.completedStream.listen((completed) {
      if (!completed || !mounted) return;
      unawaited(_player.seek(Duration.zero));
      unawaited(_player.play());
    });

    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
    );

    unawaited(_bootstrap());
  }

  Future<void> _bootstrap() async {
    _manga = isar.mangas.getSync(widget.mangaId);
    _refreshSource();
    try {
      await ref.read(
        updateMangaDetailProvider(mangaId: widget.mangaId, isInit: true).future,
      );
    } catch (_) {
      // Cached episodes still play; a failed refresh must not blank the page.
    }
    if (!mounted) return;
    _manga = isar.mangas.getSync(widget.mangaId) ?? _manga;
    _refreshSource();
    setState(() => _loading = false);
  }

  void _refreshSource() {
    final manga = _manga;
    if (manga == null) return;
    _source =
        getSource(
          manga.lang ?? '',
          manga.source ?? '',
          manga.sourceId,
          installedOnly: true,
        ) ??
        getSource(manga.lang ?? '', manga.source ?? '', manga.sourceId);
  }

  @override
  void dispose() {
    _completedSub?.cancel();
    _player.dispose();
    SystemChrome.setPreferredOrientations([]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  List<Chapter> _sortedChapters(List<Chapter> raw) {
    final seen = <String>{};
    final unique = <Chapter>[];
    for (final chapter in raw) {
      final key =
          '${chapter.name}\u0000${chapter.url}\u0000${chapter.scanlator}';
      if (seen.add(key)) unique.add(chapter);
    }
    unique.sort((a, b) {
      final na = _episodeNumber(a.name);
      final nb = _episodeNumber(b.name);
      if (na != null && nb != null && na != nb) return na.compareTo(nb);
      return (a.id ?? 0).compareTo(b.id ?? 0);
    });
    return unique;
  }

  int? _episodeNumber(String? name) {
    final match = RegExp(r'(\d+)').firstMatch(name ?? '');
    return match == null ? null : int.tryParse(match.group(1)!);
  }

  bool _sameChapters(List<Chapter> a, List<Chapter> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id) return false;
    }
    return true;
  }

  Chapter _initialChapter(List<Chapter> chapters) {
    final wanted = widget.initialChapterId;
    if (wanted != null) {
      for (final chapter in chapters) {
        if (chapter.id == wanted) return chapter;
      }
    }
    return chapters.first;
  }

  Future<void> _loadEpisode(Chapter chapter) async {
    final generation = ++_loadGeneration;
    if (mounted) {
      setState(() {
        _current = chapter;
        _loading = true;
        _loadFailed = false;
      });
    }
    _player
      ..title = _manga?.name ?? ''
      ..coverUrl = _manga?.imageUrl
      ..reset()
      ..loadedChapterId = chapter.id
      ..startPosition = null;
    try {
      await _player.load(ref: ref, chapter: chapter);
    } catch (_) {
      // `load` normally reports through `loadFailed`; keep the retry overlay.
    }
    if (!mounted || generation != _loadGeneration) return;
    setState(() {
      _loading = false;
      _loadFailed = _player.loadFailed || !_player.hasVideoUrl;
    });
  }

  int get _currentIndex =>
      _chapters.indexWhere((chapter) => chapter.id == _current?.id);

  void _nextEpisode() {
    final index = _currentIndex;
    if (index >= 0 && index + 1 < _chapters.length) {
      unawaited(_loadEpisode(_chapters[index + 1]));
    }
  }

  void _previousEpisode() {
    final index = _currentIndex;
    if (index > 0) unawaited(_loadEpisode(_chapters[index - 1]));
  }

  void _onVerticalDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (velocity < -220) {
      _nextEpisode();
    } else if (velocity > 220) {
      _previousEpisode();
    }
  }

  void _togglePlayback() {
    unawaited(_player.togglePlayPause());
  }

  void _likeAt(Offset position) {
    final item = _item;
    if (item == null) return;
    final engagement = ref.read(engagementProvider);
    if (!engagement.isLiked(item.id)) {
      ref.read(engagementProvider.notifier).toggleLike(item.id);
    }
    setState(() {
      _likeBurstPosition = position;
      _likeBurstId++;
    });
  }

  Future<void> _setSpeed(double speed) async {
    setState(() => _speed = speed);
    await _player.setSpeed(speed);
  }

  FeedItem? get _item {
    final chapter = _current;
    if (chapter == null) return null;
    final manga = _manga;
    final parts = <String>[
      if ((chapter.name ?? '').trim().isNotEmpty) chapter.name!.trim(),
      if ((chapter.description ?? '').trim().isNotEmpty)
        chapter.description!.trim(),
      if ((manga?.description ?? '').trim().isNotEmpty)
        manga!.description!.trim(),
    ];
    final title = parts.join('\n');
    final thumbnail = (chapter.thumbnailUrl ?? '').trim().isNotEmpty
        ? chapter.thumbnailUrl!.trim()
        : (manga?.imageUrl ?? '');
    return FeedItem(
      id: '${manga?.id ?? widget.mangaId}:${chapter.id ?? chapter.url}',
      videoUrl: chapter.url ?? '',
      thumbnailUrl: thumbnail,
      title: title.isEmpty ? (manga?.name ?? '') : title,
      authorUsername: manga?.name ?? '',
      authorAvatar: _source?.iconUrl ?? manga?.imageUrl ?? '',
      hashtags: const <String>[],
      soundName: manga?.name,
    );
  }

  void _openComments() {
    final item = _item;
    if (item == null) return;
    unawaited(showCommentsSheet(context, item: item));
  }

  void _openShare() {
    final item = _item;
    if (item == null) return;
    unawaited(showShareSheet(context, item: item));
  }

  void _openEpisodeSheet() {
    if (_chapters.isEmpty) return;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF161616),
      isScrollControlled: true,
      builder: (sheetContext) => SizedBox(
        height: MediaQuery.of(sheetContext).size.height * 0.64,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      context.l10n.media_episodes_count(_chapters.length),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white70),
                    onPressed: () => Navigator.of(sheetContext).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 0.5, color: Colors.white12),
            Expanded(
              child: GridView.builder(
                padding: const EdgeInsets.all(12),
                gridDelegate:
                    const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 5,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childAspectRatio: 1.55,
                    ),
                itemCount: _chapters.length,
                itemBuilder: (_, index) {
                  final chapter = _chapters[index];
                  final selected = chapter.id == _current?.id;
                  return GestureDetector(
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      unawaited(_loadEpisode(chapter));
                    },
                    child: Container(
                      decoration: BoxDecoration(
                        color: selected
                            ? Theme.of(context).primaryColor
                            : Colors.white.withValues(alpha: .10),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Center(
                        child: Text(
                          '${index + 1}',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: selected
                                ? FontWeight.w800
                                : FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openSpeedSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF161616),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      context.l10n.player_speed_title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white70),
                    onPressed: () => Navigator.of(sheetContext).pop(),
                  ),
                ],
              ),
            ),
            for (final speed in _speeds)
              ListTile(
                title: Text(
                  '${speed}x',
                  style: TextStyle(
                    color: _speed == speed ? Colors.white : Colors.white70,
                    fontWeight: _speed == speed
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                ),
                trailing: _speed == speed
                    ? const Icon(Icons.check, color: Colors.white)
                    : null,
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  unawaited(_setSpeed(speed));
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _openSearch() async {
    final source = _source;
    if (source == null) return;
    final query = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF161616),
      isScrollControlled: true,
      builder: (sheetContext) =>
          _ShortSearchSheet(initial: _manga?.name ?? ''),
    );
    if (!mounted || query == null || query.trim().isEmpty) return;
    await context.push('/short/search', extra: (source, query.trim()));
  }

  void _openFullscreen() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _ShortFullscreenPage(player: _player),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mangaStream = ref.watch(
      getMangaDetailStreamProvider(mangaId: widget.mangaId),
    );
    final manga = mangaStream.valueOrNull ?? _manga;
    if (manga != null && (manga.id != _manga?.id || _source == null)) {
      _manga = manga;
      _refreshSource();
    }

    final rawChapters = ref
        .watch(getChaptersStreamProvider(mangaId: widget.mangaId))
        .when(
          data: (list) => list.reversed.toList(),
          loading: () => const <Chapter>[],
          error: (_, _) => const <Chapter>[],
        );
    final sorted = _sortedChapters(rawChapters);
    if (sorted.isNotEmpty && !_sameChapters(_chapters, sorted)) {
      _chapters
        ..clear()
        ..addAll(sorted);
      _player.chapters = _chapters;
    }
    if (manga != null) {
      _player.title = manga.name ?? _player.title;
      _player.coverUrl = manga.imageUrl;
    }
    _player.onNextEpisode = _nextEpisode;
    _player.onPrevEpisode = _previousEpisode;
    if (!_started && sorted.isNotEmpty) {
      _started = true;
      final first = _initialChapter(sorted);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_loadEpisode(first));
      });
    }

    final item = _item;
    final topPad = MediaQuery.paddingOf(context).top;
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final cover = (_manga?.imageUrl ?? '').trim();

    return PopScope(
      onPopInvokedWithResult: (_, _) {
        SystemChrome.setPreferredOrientations(const []);
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _togglePlayback,
          onDoubleTapDown: (details) {
            _likeBurstPosition = details.localPosition;
          },
          onDoubleTap: () {
            final position =
                _likeBurstPosition ??
                Offset(
                  MediaQuery.sizeOf(context).width / 2,
                  MediaQuery.sizeOf(context).height / 2,
                );
            _likeAt(position);
          },
          onLongPressStart: (_) => unawaited(_player.pause()),
          onLongPressEnd: (_) => unawaited(_player.play()),
          onLongPressCancel: () => unawaited(_player.play()),
          onVerticalDragEnd: _onVerticalDragEnd,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (cover.isNotEmpty)
                CachedNetworkImage(
                  imageUrl: cover,
                  fit: BoxFit.cover,
                  placeholder: (_, _) => const ColoredBox(color: Colors.black),
                  errorWidget: (_, _, _) =>
                      const ColoredBox(color: Colors.black),
                ),
              AnimatedOpacity(
                opacity: _player.hasVideoUrl ? 1 : 0,
                duration: const Duration(milliseconds: 320),
                child: _player.buildReelVideo(context: context),
              ),
              const _ReelScrims(),
              StreamBuilder<bool>(
                stream: _player.playingStream,
                initialData: _player.isPlaying,
                builder: (_, snapshot) {
                  final playing = snapshot.data ?? false;
                  if (playing || _loadFailed || !_player.hasVideoUrl) {
                    return const SizedBox.shrink();
                  }
                  return Center(
                    child: IgnorePointer(
                      child: Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: .34),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Broken.play,
                          color: Colors.white,
                          size: 34,
                        ),
                      ),
                    ),
                  );
                },
              ),
              if (_loading ||
                  (!_player.hasVideoUrl && !_loadFailed && _current != null))
                const Center(
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    color: Colors.white70,
                  ),
                ),
              if (_loadFailed)
                _ReelLoadError(
                  message: context.l10n.player_load_failed,
                  retryLabel: context.l10n.player_retry,
                  onRetry: _current == null
                      ? null
                      : () => unawaited(_loadEpisode(_current!)),
                ),
              if (!_loading && _chapters.isEmpty)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Text(
                      context.l10n.media_episodes_load_failed,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),
              Positioned(
                top: topPad + 4,
                left: 4,
                child: IconButton(
                  icon: const Icon(
                    Broken.arrow_left_2,
                    color: Colors.white,
                    size: 26,
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
              if ((_current?.name ?? '').trim().isNotEmpty)
                Positioned(
                  top: topPad + 14,
                  left: 54,
                  right: 54,
                  child: IgnorePointer(
                    child: Text(
                      _current!.name!,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        shadows: [
                          Shadow(blurRadius: 8, color: Colors.black87),
                          Shadow(blurRadius: 2, color: Colors.black54),
                        ],
                      ),
                    ),
                  ),
                ),
              if (item != null)
                Positioned(
                  left: 16,
                  right: 88,
                  bottom: 176 + bottomPad,
                  child: FeedOverlayBottom(item: item),
                ),
              if (item != null)
                Positioned(
                  right: 6,
                  bottom: 176 + bottomPad,
                  child: FeedSidebar(
                    item: item,
                    isActive: true,
                    onOpenComments: _openComments,
                    onOpenShare: _openShare,
                  ),
                ),
              Positioned(
                left: 12,
                right: 12,
                bottom: 116 + bottomPad,
                child: _ReelProgressBar(player: _player),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: _ReelBottomBar(
                  episodesLabel: context.l10n.media_episodes_count(
                    _chapters.length,
                  ),
                  searchLabel:
                      '${context.l10n.search.replaceAll('...', '')} · '
                      '${_manga?.name ?? ''}',
                  speed: _speed,
                  bottomPadding: bottomPad,
                  onSearch: () => unawaited(_openSearch()),
                  onEpisodes: _openEpisodeSheet,
                  onSpeed: _openSpeedSheet,
                  onFullscreen: _openFullscreen,
                ),
              ),
              if (_likeBurstPosition != null)
                LikeBurst(
                  key: ValueKey(_likeBurstId),
                  position: _likeBurstPosition!,
                  onDone: () {
                    if (mounted) setState(() => _likeBurstPosition = null);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReelScrims extends StatelessWidget {
  const _ReelScrims();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          Align(
            alignment: Alignment.topCenter,
            child: Container(
              height: 190,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xAA000000), Colors.transparent],
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              height: 430,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [Color(0xF2000000), Colors.transparent],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReelProgressBar extends StatelessWidget {
  const _ReelProgressBar({required this.player});

  final WatchInlinePlayer player;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Duration>(
      stream: player.positionStream,
      initialData: player.position,
      builder: (context, positionSnapshot) {
        return StreamBuilder<Duration>(
          stream: player.durationStream,
          initialData: player.duration,
          builder: (context, durationSnapshot) {
            final position = positionSnapshot.data ?? Duration.zero;
            final duration = durationSnapshot.data ?? Duration.zero;
            final fraction = duration.inMilliseconds > 0
                ? (position.inMilliseconds / duration.inMilliseconds).clamp(
                    0.0,
                    1.0,
                  )
                : 0.0;
            return SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 2.4,
                activeTrackColor: Colors.white,
                inactiveTrackColor: Colors.white24,
                thumbColor: Colors.white,
                overlayColor: Colors.white24,
                thumbShape: const RoundSliderThumbShape(
                  enabledThumbRadius: 4.5,
                ),
                overlayShape: const RoundSliderOverlayShape(
                  overlayRadius: 10,
                ),
              ),
              child: Slider(
                value: fraction,
                onChanged: duration.inMilliseconds <= 0
                    ? null
                    : (value) {
                        unawaited(
                          player.seek(
                            Duration(
                              milliseconds:
                                  (value * duration.inMilliseconds).round(),
                            ),
                          ),
                        );
                      },
              ),
            );
          },
        );
      },
    );
  }
}

class _ReelBottomBar extends StatelessWidget {
  const _ReelBottomBar({
    required this.episodesLabel,
    required this.searchLabel,
    required this.speed,
    required this.bottomPadding,
    required this.onSearch,
    required this.onEpisodes,
    required this.onSpeed,
    required this.onFullscreen,
  });

  final String episodesLabel;
  final String searchLabel;
  final double speed;
  final double bottomPadding;
  final VoidCallback onSearch;
  final VoidCallback onEpisodes;
  final VoidCallback onSpeed;
  final VoidCallback onFullscreen;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(12, 12, 12, 8 + bottomPadding),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [Color(0xFF000000), Color(0x00000000)],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: onSearch,
            behavior: HitTestBehavior.opaque,
            child: Container(
              height: 46,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                children: [
                  const Icon(
                    Broken.search_normal,
                    color: Colors.white,
                    size: 21,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      searchLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const Icon(
                    Broken.arrow_right,
                    color: Colors.white70,
                    size: 18,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              GestureDetector(
                onTap: onEpisodes,
                behavior: HitTestBehavior.opaque,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Broken.video_play,
                      color: Colors.white,
                      size: 19,
                    ),
                    const SizedBox(width: 7),
                    Text(
                      episodesLabel,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Broken.arrow_up_3,
                      color: Colors.white,
                      size: 17,
                    ),
                  ],
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: onSpeed,
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  child: Text(
                    '${speed}x',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              GestureDetector(
                onTap: onFullscreen,
                behavior: HitTestBehavior.opaque,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                  child: Icon(
                    Broken.maximize,
                    color: Colors.white,
                    size: 21,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ReelLoadError extends StatelessWidget {
  const _ReelLoadError({
    required this.message,
    required this.retryLabel,
    this.onRetry,
  });

  final String message;
  final String retryLabel;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 32),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: .62),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Broken.video_slash,
              color: Colors.white70,
              size: 34,
            ),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 14),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 12),
              TextButton(
                onPressed: onRetry,
                child: Text(
                  retryLabel,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ShortFullscreenPage extends StatefulWidget {
  const _ShortFullscreenPage({required this.player});

  final WatchInlinePlayer player;

  @override
  State<_ShortFullscreenPage> createState() => _ShortFullscreenPageState();
}

class _ShortFullscreenPageState extends State<_ShortFullscreenPage> {
  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(child: widget.player.buildFullscreenPlayer()),
          Positioned(
            top: 8,
            left: 8,
            child: IconButton(
              icon: const Icon(
                Broken.arrow_left_2,
                color: Colors.white,
                size: 26,
              ),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
        ],
      ),
    );
  }
}

class _ShortSearchSheet extends StatefulWidget {
  const _ShortSearchSheet({required this.initial});

  final String initial;

  @override
  State<_ShortSearchSheet> createState() => _ShortSearchSheetState();
}

class _ShortSearchSheetState extends State<_ShortSearchSheet> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initial);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _controller,
            autofocus: true,
            textInputAction: TextInputAction.search,
            onSubmitted: (value) => Navigator.of(context).pop(value),
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: context.l10n.search,
              hintStyle: const TextStyle(color: Colors.white54),
              filled: true,
              fillColor: Colors.white.withValues(alpha: .10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(context.l10n.cancel),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: () =>
                      Navigator.of(context).pop(_controller.text),
                  child: Text(context.l10n.search),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
