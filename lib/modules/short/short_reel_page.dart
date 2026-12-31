import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reel/features/comments/comments_sheet.dart';
import 'package:reel/features/feed/models/feed_item.dart';
import 'package:reel/features/feed/providers/engagement_provider.dart';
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
import 'package:watchtower/modules/short/short_playback_speed.dart';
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

  /// One tap walks the short-drama cycle (1 → 1.5 → 2 → 0.5 → 1), no sheet.
  void _cycleSpeed() {
    unawaited(_setSpeed(nextShortSpeed(_speed)));
    HapticFeedback.selectionClick();
  }

  /// A quick double tap snaps back to normal speed.
  void _resetSpeed() {
    if (_speed == 1.0) return;
    unawaited(_setSpeed(1.0));
    HapticFeedback.mediumImpact();
  }

  String get _speedLabel => shortSpeedLabel(_speed);

  String get _description {
    final chapterDescription = (_current?.description ?? '').trim();
    if (chapterDescription.isNotEmpty) return chapterDescription;
    return (_manga?.description ?? '').trim();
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
    final manga = mangaStream.value ?? _manga;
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
                top: topPad + 2,
                left: 2,
                child: _ReelGlassButton(
                  icon: Broken.arrow_left_2,
                  onTap: () => Navigator.of(context).pop(),
                ),
              ),
              _ReelPauseBadge(
                player: _player,
                hidden: _loadFailed || !_player.hasVideoUrl,
              ),
              if (item != null)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 10, 10),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Expanded(
                                child: _ReelCaption(
                                  title: (_current?.name ?? '').trim(),
                                  series: (_manga?.name ?? '').trim(),
                                  description: _description,
                                ),
                              ),
                              const SizedBox(width: 10),
                              _ReelRail(
                                item: item,
                                onOpenComments: _openComments,
                                onOpenShare: _openShare,
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              if (_chapters.isNotEmpty)
                                _ReelChip(
                                  icon: Broken.video_play,
                                  label:
                                      '${_currentIndex < 0 ? 1 : _currentIndex + 1}'
                                      '/${_chapters.length}',
                                  trailing: Broken.arrow_up_3,
                                  onTap: _openEpisodeSheet,
                                ),
                              const Spacer(),
                              _ReelSpeedPill(
                                label: _speedLabel,
                                active: _speed != 1.0,
                                onTap: _cycleSpeed,
                                onDoubleTap: _resetSpeed,
                              ),
                              const SizedBox(width: 4),
                              _ReelGlassButton(
                                icon: Broken.maximize,
                                onTap: _openFullscreen,
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          _ReelProgressBar(player: _player),
                        ],
                      ),
                    ),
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
              height: 132,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x99000000), Colors.transparent],
                ),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              height: 420,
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

/// Centre playback badge: it only shows while the video is paused and grows
/// out of the tap instead of popping.
class _ReelPauseBadge extends StatelessWidget {
  const _ReelPauseBadge({required this.player, required this.hidden});

  final WatchInlinePlayer player;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<bool>(
      stream: player.playingStream,
      initialData: player.isPlaying,
      builder: (context, snapshot) {
        final visible = !(snapshot.data ?? false) && !hidden;
        return IgnorePointer(
          child: Center(
            child: AnimatedScale(
              scale: visible ? 1 : .8,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutBack,
              child: AnimatedOpacity(
                opacity: visible ? 1 : 0,
                duration: const Duration(milliseconds: 180),
                child: Container(
                  width: 66,
                  height: 66,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: .32),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: .18),
                    ),
                  ),
                  child: const Icon(Broken.play, color: Colors.white, size: 30),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ReelGlassButton extends StatelessWidget {
  const _ReelGlassButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: .28),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: Colors.white, size: 21),
      ),
    );
  }
}

/// Small glass pill used for the episode selector.
class _ReelChip extends StatelessWidget {
  const _ReelChip({
    required this.icon,
    required this.label,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String label;
  final IconData? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 16),
            const SizedBox(width: 7),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 4),
              Icon(trailing, color: Colors.white70, size: 14),
            ],
          ],
        ),
      ),
    );
  }
}

/// Speed control: taps walk the cycle, a quick double tap snaps back to 1x.
/// The pill turns solid white whenever the speed is not the normal one, so the
/// state is readable at a glance without any sheet.
class _ReelSpeedPill extends StatelessWidget {
  const _ReelSpeedPill({
    required this.label,
    required this.active,
    required this.onTap,
    required this.onDoubleTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;
  final VoidCallback onDoubleTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onDoubleTap: onDoubleTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color: active
              ? Colors.white
              : Colors.white.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? Colors.black : Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w800,
            letterSpacing: .2,
          ),
        ),
      ),
    );
  }
}

/// Episode title, series and description, anchored under the video.
class _ReelCaption extends StatefulWidget {
  const _ReelCaption({
    required this.title,
    required this.series,
    required this.description,
  });

  final String title;
  final String series;
  final String description;

  @override
  State<_ReelCaption> createState() => _ReelCaptionState();
}

class _ReelCaptionState extends State<_ReelCaption> {
  bool _expanded = false;

  bool get _isLong => widget.description.length > 110;

  @override
  Widget build(BuildContext context) {
    final title = widget.title.isNotEmpty ? widget.title : widget.series;
    final series = widget.series == title ? '' : widget.series;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title.isNotEmpty)
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 19,
              fontWeight: FontWeight.w800,
              height: 1.2,
              letterSpacing: -.2,
              shadows: [
                Shadow(blurRadius: 12, color: Colors.black87),
                Shadow(blurRadius: 3, color: Colors.black54),
              ],
            ),
          ),
        if (series.isNotEmpty) ...[
          const SizedBox(height: 5),
          Text(
            series,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: .72),
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              shadows: const [Shadow(blurRadius: 8, color: Colors.black87)],
            ),
          ),
        ],
        if (widget.description.isNotEmpty) ...[
          const SizedBox(height: 7),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _expanded = !_expanded),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.description,
                  maxLines: _expanded ? null : 2,
                  overflow: _expanded ? null : TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: .86),
                    fontSize: 13,
                    height: 1.38,
                    shadows: const [
                      Shadow(blurRadius: 8, color: Colors.black87),
                    ],
                  ),
                ),
                if (!_expanded && _isLong)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      context.l10n.more,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: .62),
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Compact action rail: like, comments, save and share. No sound disc.
class _ReelRail extends ConsumerWidget {
  const _ReelRail({
    required this.item,
    required this.onOpenComments,
    required this.onOpenShare,
  });

  final FeedItem item;
  final VoidCallback onOpenComments;
  final VoidCallback onOpenShare;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final engagement = ref.watch(engagementProvider);
    final liked = engagement.isLiked(item.id);
    final saved = engagement.isSaved(item.id);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _ReelRailButton(
          icon: liked ? Broken.heart_filled : Broken.heart,
          color: liked ? const Color(0xFFFF3B5C) : Colors.white,
          onTap: () {
            final nowLiked = ref
                .read(engagementProvider.notifier)
                .toggleLike(item.id);
            if (nowLiked) HapticFeedback.mediumImpact();
          },
        ),
        const SizedBox(height: 10),
        _ReelRailButton(icon: Broken.message, onTap: onOpenComments),
        const SizedBox(height: 10),
        _ReelRailButton(
          icon: saved ? Broken.bookmark_2 : Broken.bookmark,
          color: saved ? const Color(0xFFFFC24B) : Colors.white,
          onTap: () {
            ref.read(engagementProvider.notifier).toggleSave(item.id);
            HapticFeedback.selectionClick();
          },
        ),
        const SizedBox(height: 10),
        _ReelRailButton(icon: Broken.send, onTap: onOpenShare),
      ],
    );
  }
}

class _ReelRailButton extends StatelessWidget {
  const _ReelRailButton({
    required this.icon,
    required this.onTap,
    this.color = Colors.white,
  });

  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: .26),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white.withValues(alpha: .12)),
        ),
        child: Icon(icon, color: color, size: 21),
      ),
    );
  }
}

/// Minimal progress line. It thickens and turns solid white while paused (or
/// while the finger is on it), and stays a hairline while playing.
class _ReelProgressBar extends StatefulWidget {
  const _ReelProgressBar({required this.player});

  final WatchInlinePlayer player;

  @override
  State<_ReelProgressBar> createState() => _ReelProgressBarState();
}

class _ReelProgressBarState extends State<_ReelProgressBar> {
  bool _dragging = false;
  double? _dragFraction;

  void _seekTo(double dx, double width, int totalMs) {
    if (totalMs <= 0) return;
    final fraction = (dx / width).clamp(0.0, 1.0);
    setState(() => _dragFraction = fraction);
    unawaited(
      widget.player.seek(Duration(milliseconds: (fraction * totalMs).round())),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<bool>(
      stream: widget.player.playingStream,
      initialData: widget.player.isPlaying,
      builder: (context, playingSnapshot) {
        final playing = playingSnapshot.data ?? false;
        return StreamBuilder<Duration>(
          stream: widget.player.positionStream,
          initialData: widget.player.position,
          builder: (context, positionSnapshot) {
            final position = positionSnapshot.data ?? Duration.zero;
            return StreamBuilder<Duration>(
              stream: widget.player.durationStream,
              initialData: widget.player.duration,
              builder: (context, durationSnapshot) {
                final duration = durationSnapshot.data ?? Duration.zero;
                final totalMs = duration.inMilliseconds;
                final live = totalMs > 0
                    ? (position.inMilliseconds / totalMs).clamp(0.0, 1.0)
                    : 0.0;
                final fraction = _dragFraction ?? live;
                final emphasis = (!playing || _dragging) ? 1.0 : 0.0;
                return LayoutBuilder(
                  builder: (context, constraints) => GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (details) => _seekTo(
                      details.localPosition.dx,
                      constraints.maxWidth,
                      totalMs,
                    ),
                    onHorizontalDragStart: (_) =>
                        setState(() => _dragging = true),
                    onHorizontalDragUpdate: (details) => _seekTo(
                      details.localPosition.dx,
                      constraints.maxWidth,
                      totalMs,
                    ),
                    onHorizontalDragEnd: (_) => setState(() {
                      _dragging = false;
                      _dragFraction = null;
                    }),
                    onHorizontalDragCancel: () => setState(() {
                      _dragging = false;
                      _dragFraction = null;
                    }),
                    child: SizedBox(
                      height: 24,
                      child: Center(
                        child: TweenAnimationBuilder<double>(
                          tween: Tween<double>(begin: 0, end: emphasis),
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOut,
                          builder: (context, value, _) => CustomPaint(
                            size: Size(constraints.maxWidth, 24),
                            painter: _ProgressTrackPainter(
                              fraction: fraction,
                              emphasis: value,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}

class _ProgressTrackPainter extends CustomPainter {
  const _ProgressTrackPainter({required this.fraction, required this.emphasis});

  final double fraction;
  final double emphasis;

  @override
  void paint(Canvas canvas, Size size) {
    final centerY = size.height / 2;
    final trackHeight = 2.6 + emphasis * 1.2;
    final radius = Radius.circular(trackHeight / 2);
    final width = size.width;

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, centerY - trackHeight / 2, width, trackHeight),
        radius,
      ),
      Paint()..color = Colors.white.withValues(alpha: .18 + emphasis * .16),
    );

    final filled = (width * fraction).clamp(0.0, width);
    if (filled > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, centerY - trackHeight / 2, filled, trackHeight),
          radius,
        ),
        Paint()..color = Colors.white.withValues(alpha: .86 + emphasis * .14),
      );
    }

    final dotRadius = 3.2 + emphasis * 2.8;
    final dotX = width <= dotRadius * 2
        ? width / 2
        : filled.clamp(dotRadius, width - dotRadius);
    if (emphasis > .01) {
      canvas.drawCircle(
        Offset(dotX, centerY),
        dotRadius + 5 * emphasis,
        Paint()..color = Colors.white.withValues(alpha: .18 * emphasis),
      );
    }
    canvas.drawCircle(
      Offset(dotX, centerY),
      dotRadius,
      Paint()..color = Colors.white.withValues(alpha: .9 + emphasis * .1),
    );
  }

  @override
  bool shouldRepaint(_ProgressTrackPainter oldDelegate) =>
      oldDelegate.fraction != fraction || oldDelegate.emphasis != emphasis;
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

/// Portrait fullscreen playback: the video fills the screen with no feed
/// chrome, the system bars slide away, and a tap brings the minimal controls
/// back. Shorts stay vertical — never rotated to landscape.
class _ShortFullscreenPage extends StatefulWidget {
  const _ShortFullscreenPage({required this.player});

  final WatchInlinePlayer player;

  @override
  State<_ShortFullscreenPage> createState() => _ShortFullscreenPageState();
}

class _ShortFullscreenPageState extends State<_ShortFullscreenPage> {
  bool _chromeVisible = true;

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  void _onTap() {
    unawaited(widget.player.togglePlayPause());
    setState(() => _chromeVisible = !_chromeVisible);
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.paddingOf(context).top;
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _onTap,
        onVerticalDragEnd: (details) {
          if ((details.primaryVelocity ?? 0) > 260) Navigator.of(context).pop();
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            widget.player.buildReelVideo(context: context),
            AnimatedOpacity(
              opacity: _chromeVisible ? 1 : 0,
              duration: const Duration(milliseconds: 220),
              child: IgnorePointer(
                ignoring: !_chromeVisible,
                child: Stack(
                  children: [
                    Positioned(
                      top: topPad + 2,
                      left: 2,
                      child: _ReelGlassButton(
                        icon: Broken.arrow_left_2,
                        onTap: () => Navigator.of(context).pop(),
                      ),
                    ),
                    Positioned(
                      left: 20,
                      right: 20,
                      bottom: bottomPad + 16,
                      child: _ReelProgressBar(player: widget.player),
                    ),
                  ],
                ),
              ),
            ),
            _ReelPauseBadge(player: widget.player, hidden: false),
          ],
        ),
      ),
    );
  }
}
