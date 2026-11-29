import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:watchtower/eval/model/m_manga.dart';
import 'package:watchtower/eval/model/m_chapter.dart';
import 'package:watchtower/models/chapter.dart' as db_chapter;
import 'package:watchtower/models/manga.dart' as db_manga;
import 'package:watchtower/models/source.dart';
import 'package:watchtower/modules/media/app_ui_components.dart'
    show AppShimmerBlock;
import 'package:watchtower/modules/manga/download/providers/download_provider.dart'
    show QualityFallback;
import 'package:watchtower/modules/media/extension_image_headers.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:watchtower/modules/media/widgets/bulk_download_formats.dart';
import 'package:watchtower/modules/media/widgets/download_unit.dart';
import 'package:watchtower/modules/more/download_queue/moviebox_card_widgets.dart';
import 'package:watchtower/modules/watch/home/extension_collection_route.dart';
import 'package:watchtower/services/get_detail.dart';
import 'package:watchtower/services/get_video_list.dart';
import 'package:watchtower/services/isolate_service.dart';
import 'package:watchtower/services/update_notification_service.dart';
import 'package:watchtower/models/video.dart';
import 'package:watchtower/utils/cached_network.dart';
import 'package:watchtower/utils/concurrency.dart';
import 'package:watchtower/utils/cover_url.dart';

/// One catalogue entry resolved for the batch: its detail, the episodes kept
/// and the quality/language to download them in.
class BulkDownloadItem {
  BulkDownloadItem({
    required this.item,
    required this.detail,
    required this.chapters,
    this.quality,
    this.language,
    this.estimatedBytesPerVideo,
    this.fallback = QualityFallback.exact,
  });

  final MManga item;
  final MManga detail;
  final List<MChapter> chapters;
  final String? quality;
  final String? language;
  final int? estimatedBytesPerVideo;

  /// Strategy used by the engine when [quality] is absent from the episode's
  /// real video list (supérieure / inférieure / exacte).
  final QualityFallback fallback;
}

/// Everything the batch needs to start, once the user confirmed the sheet.
class BulkDownloadPlan {
  const BulkDownloadPlan({required this.items});

  final List<BulkDownloadItem> items;

  int get totalVideos =>
      items.fold(0, (sum, item) => sum + item.chapters.length);

  int get totalEstimatedBytes => items.fold(
    0,
    (sum, item) =>
        sum + (item.estimatedBytesPerVideo ?? 0) * item.chapters.length,
  );

  int get unestimatedVideos => items.fold(
    0,
    (sum, item) =>
        sum + (item.estimatedBytesPerVideo == null ? item.chapters.length : 0),
  );

  /// Exact total of the videos whose stream could be weighed. Never an
  /// estimate: videos whose stream could not be measured are counted as
  /// "unknown" instead of being folded into a made-up number.
  String get estimatedSizeSummary {
    final label = formatVideoBytes(totalEstimatedBytes);
    if (label == null) return 'Poids indisponible';
    if (unestimatedVideos > 0) return '$label connus · $unestimatedVideos inconnus';
    return '$label au total';
  }
}

const LinearGradient _kSheetGradient = LinearGradient(
  begin: Alignment.centerLeft,
  end: Alignment.centerRight,
  colors: [Color(0xFF1EA7EF), Color(0xFF36E07D)],
);

/// Fetches one more catalogue page for a bulk download.
///
/// The sheet opens first and calls this while it is already on screen, so the
/// box never waits for the drain: paginating a whole extension listing (up to
/// 250 pages, ~1s each) used to delay the sheet by several minutes. Returns the
/// entries known so far and whether the catalogue has more pages.
typedef CataloguePageLoader =
    Future<({List<MManga> items, bool hasMore})> Function();

/// Pages a [CatalogueDrain] fetches at once. A source runtime is serial *inside*
/// an isolate, so a lane only buys time when it is pinned to another worker
/// ([GetIsolateService.runOnWorkerSlot]); [kCatalogueDrainLanes] keeps the
/// concurrency polite for the site.
const int kCatalogueDrainLanes = 4;

/// Parallel lanes available to a drain: one per healthy extension worker,
/// capped. Web and single-worker devices fall back to fetching page by page.
int catalogueDrainLanes() {
  if (kIsWeb) return 1;
  final workers = getIsolateService.workerCount;
  if (workers <= 1) return 1;
  return workers > kCatalogueDrainLanes ? kCatalogueDrainLanes : workers;
}

/// Entries a bulk download can actually queue: a collection row (studio,
/// person…) opens a sub-list instead of a video, and an entry without a link
/// cannot be resolved.
bool isBulkDownloadTarget(MManga item) =>
    item.link?.trim().isNotEmpty == true &&
    ExtensionCollectionRoute.fromItem(item) == null;

/// Pulls the remaining catalogue pages one by one for a bulk download.
///
/// The download sheet is already open when this runs, so the drain never gates
/// the box: every page is merged into [items] and handed to [onPage], which
/// appends the matching rows. A page that adds nothing is not proof of the end
/// (listings repeat a card across a page boundary), so it only stops after
/// [maxStalls] consecutive empty pages.
class CatalogueDrain {
  CatalogueDrain({
    required this.loadMore,
    this.onPage,
    this.limit,
    this.maxStalls = 3,
  });

  final CataloguePageLoader loadMore;
  final void Function(List<MManga> fresh, int pages)? onPage;

  /// Row cap for the "Télécharger N" entries; null means every entry.
  final int? limit;
  final int maxStalls;

  /// Downloadable entries collected so far, deduplicated by link.
  final List<MManga> items = [];

  /// Pages fetched so far, including the ones that added nothing.
  int pages = 0;

  bool _stopped = false;

  bool get stopped => _stopped;

  void stop() => _stopped = true;

  Future<void> run() async {
    final cap = limit;
    var stalls = 0;
    while (!_stopped) {
      if (cap != null && items.length >= cap) return;
      final before = items.length;
      final page = await loadMore();
      if (_stopped) return;
      pages++;
      final fresh = _merge(page.items, cap);
      if (fresh.isNotEmpty) onPage?.call(fresh, pages);
      if (!page.hasMore) return;
      stalls = items.length == before ? stalls + 1 : 0;
      if (stalls >= maxStalls) return;
    }
  }

  List<MManga> _merge(List<MManga> batch, int? cap) {
    final known = {for (final item in items) item.link ?? item.name ?? ''};
    final fresh = <MManga>[];
    for (final item in batch) {
      if (!isBulkDownloadTarget(item)) continue;
      if (!known.add(item.link ?? item.name ?? '')) continue;
      if (cap != null && items.length + fresh.length >= cap) break;
      fresh.add(item);
    }
    items.addAll(fresh);
    return fresh;
  }
}

/// Opens the batch configuration sheet: one row per catalogue video with its
/// own quality box, plus a header that applies a single quality/language to the
/// whole batch. Returns null when the user backs out.
///
/// [limit] caps the rows (the "Télécharger N" entries) and [loadMore] lets the
/// sheet keep filling itself from the remaining catalogue pages while the user
/// reads the rows already there.
Future<BulkDownloadPlan?> showCatalogBulkDownloadSheet({
  required BuildContext context,
  required WidgetRef ref,
  required Source source,
  required List<MManga> items,
  int? limit,
  CataloguePageLoader? loadMore,
}) {
  return showModalBottomSheet<BulkDownloadPlan>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    elevation: 0,
    builder: (_) => _CatalogBulkDownloadSheet(
      ref: ref,
      source: source,
      items: items,
      limit: limit,
      loadMore: loadMore,
    ),
  );
}

class _ResolvedVideo {
  _ResolvedVideo(this.item);
  final MManga item;
  MManga? detail;
  List<MChapter> chapters = const [];
  Set<int> selected = {};
  String? quality;
  String? language;
  List<String> qualities = const [];
  List<String> languages = const [];
  bool formatsLoading = false;
  bool sizesLoading = false;

  /// Size in bytes per resolution key, filled asynchronously by
  /// [probeFormatSizeBytes] so the row renders before the probes finish.
  Map<String, int> sizeBytesByResolution = {};
  Set<String> completedSizeResolutions = {};

  /// Stream of every resolution the extension published, so a size can be
  /// measured when the user picks that format.
  Map<String, Video> videosByResolution = const {};

  /// Resolution key of the stream an "Auto" download would take.
  String? autoResolutionKey;

  /// Resolutions already downloaded for this item. They are removed from the
  /// picker so a second identical download is never offered.
  Set<String> downloadedKeys = {};

  /// Season label picked for this series (`S01`, …), or null for "Toutes".
  String? season;
  List<String> seasons = const [];
  bool loading = true;
  String? error;

  /// Set once [getDetail] was attempted, so the resolve loop can tell a row
  /// that was just appended from one already handled.
  bool resolved = false;

  /// Whether the row's episode list is unfolded (drives the chevron).
  bool expanded = false;

  /// Episode indices currently shown, i.e. those of [seasons]-matching
  /// [season] when one is picked.
  List<int> get visibleIndices {
    if (season == null) return [for (var i = 0; i < chapters.length; i++) i];
    return [
      for (var i = 0; i < chapters.length; i++)
        if (seasonOf(chapters[i].name) == season) i,
    ];
  }
}

/// Seasons declared by a list of episode names, as `S01`-style labels, sorted.
List<String> _seasonsOf(List<MChapter> chapters) {
  final found = <String>{
    for (final chapter in chapters)
      if (seasonOf(chapter.name) != null) seasonOf(chapter.name)!,
  };
  final list = found.toList()..sort();
  return list;
}

/// Extracts the `Sxx` season marker of an episode name, or null when the name
/// carries none (extensions often number episodes without a season).
String? seasonOf(String? name) {
  final raw = (name ?? '').trim();
  if (raw.isEmpty) return null;
  final m = RegExp(
    r'\b(?:S(?:aison)?|Season)\s*(\d{1,3})(?![0-9])',
    caseSensitive: false,
  ).firstMatch(raw);
  if (m == null) return null;
  return 'Saison ${int.parse(m.group(1)!)}';
}

class _CatalogBulkDownloadSheet extends StatefulWidget {
  const _CatalogBulkDownloadSheet({
    required this.ref,
    required this.source,
    required this.items,
    this.limit,
    this.loadMore,
  });

  final WidgetRef ref;
  final Source source;
  final List<MManga> items;

  /// Row cap for the "Télécharger N" entries; null means every entry.
  final int? limit;

  /// Fetches the next catalogue page while the sheet is open.
  final CataloguePageLoader? loadMore;

  @override
  State<_CatalogBulkDownloadSheet> createState() =>
      _CatalogBulkDownloadSheetState();
}

class _CatalogBulkDownloadSheetState extends State<_CatalogBulkDownloadSheet> {
  late final List<_ResolvedVideo> _rows;
  String? _bulkQuality;
  QualityFallback _bulkFallback = QualityFallback.higher;
  String? _bulkLanguage;
  String? _bulkSeason;

  /// True while the remaining catalogue pages are still being fetched.
  bool _draining = false;
  CatalogueDrain? _drain;
  int _drainedPages = 0;

  static final RegExp _languageInQuality = RegExp(
    r'\b(VOSTFR|VOSTA|MULTI|ENGLISH|FRENCH|FRANÇAIS|SPANISH|ESPAÑOL|'
    r'JAPANESE|JAPONAIS|PORTUGUESE|PORTUGAIS|GERMAN|DEUTSCH|ITALIAN|'
    r'ITALIANO|KOREAN|CHINESE|ARABIC|RUSSIAN|VF|VO|EN|FR|JAP?|ENG?)\b',
    caseSensitive: false,
  );

  /// Every season declared by the resolved series, for the header box.
  List<String> get _headerSeasons {
    final found = <String>{for (final row in _rows) ...row.seasons};
    return found.toList()..sort();
  }

  /// Formats offered by the header box: the resolutions the rows' extensions
  /// actually returned, never the static `source.videoQualities` list. That
  /// list is a hint about the source in general, so offering it here promised
  /// downloads this episode does not publish (and the engine then failed).
  List<String> get _formats {
    final values = <String>{for (final row in _rows) ...row.qualities};
    return values.toList()..sort((a, b) => _resRank(a).compareTo(_resRank(b)));
  }

  /// Formats offered for one row: what [getVideoList] returned for its first
  /// episode, minus the resolutions already in the library. Empty means the
  /// extension published nothing measurable, and the row only offers "Auto".
  List<String> _qualitiesFor(_ResolvedVideo row) {
    final filtered = [
      for (final quality in row.qualities)
        if (!row.downloadedKeys.contains(resolutionKey(quality))) quality,
    ];
    return filtered.toSet().toList()
      ..sort((a, b) => _resRank(a).compareTo(_resRank(b)));
  }

  List<String> get _headerLanguages {
    final values = <String>{};
    final keys = <String>{};
    for (final row in _rows) {
      for (final language in row.languages) {
        if (keys.add(language.toLowerCase())) values.add(language);
      }
    }
    return values.toList()..sort();
  }

  /// Manga (and webtoon) chapters are page galleries, not streams: there is no
  /// quality, no language track and no season to pick. The quality/language
  /// boxes are hidden and the rows keep only the chapter list.
  bool get _isMangaLike => widget.source.itemType == db_manga.ItemType.manga;

  @override
  void initState() {
    super.initState();
    _rows = [for (final item in widget.items) _ResolvedVideo(item)];
    unawaited(_resolveAll());
    if (widget.loadMore != null) unawaited(_drainCatalogue());
  }

  @override
  void dispose() {
    _drain?.stop();
    unawaited(
      WatchtowerNotificationService.instance.showCatalogueLoadingProgress(
        items: _rows.length,
        pages: _drainedPages,
        finished: true,
      ),
    );
    super.dispose();
  }

  /// Keeps resolving rows until the drain is over, so pages appended while the
  /// sheet is open are resolved as they arrive instead of waiting for a second
  /// pass at the end.
  Future<void> _resolveAll() async {
    // Each extension runtime is non-reentrant. Pin independent catalogue
    // entries to separate isolates so their getDetail/getVideoList calls can
    // actually run in parallel instead of merely queuing on one runtime.
    if (!kIsWeb) await getIsolateService.start();
    final workerCount = kIsWeb
        ? 1
        : (getIsolateService.workerCount > 0
              ? getIsolateService.workerCount
              : 1);
    while (mounted) {
      final pending = [
        for (final row in _rows)
          if (!row.resolved) row,
      ];
      if (pending.isEmpty) {
        if (!_draining) return;
        await Future<void>.delayed(const Duration(milliseconds: 120));
        continue;
      }
      await forEachParallelWithWorkerSlots(
        pending,
        workerCount,
        (row, workerSlot) =>
            getIsolateService.runOnWorkerSlot(workerSlot, () => _resolveOne(row)),
      );
    }
  }

  /// Fills the sheet page after page. The box is already on screen, so the
  /// drain only appends rows — it never gates the user.
  Future<void> _drainCatalogue() async {
    final loadMore = widget.loadMore;
    if (loadMore == null) return;
    // Plain assignment: this starts from initState, so the first build already
    // sees the banner.
    _draining = true;
    unawaited(_publishCatalogueNotice());
    final drain = CatalogueDrain(
      loadMore: loadMore,
      limit: widget.limit,
      onPage: (fresh, pages) {
        _drainedPages = pages;
        if (mounted) {
          setState(() => _rows.addAll(fresh.map(_ResolvedVideo.new)));
        }
        unawaited(_publishCatalogueNotice());
      },
    );
    _drain = drain;
    try {
      await drain.run();
    } catch (_) {
      // A failing page ends the drain: what is loaded stays downloadable.
    } finally {
      _draining = false;
      if (mounted) setState(() {});
      unawaited(
        WatchtowerNotificationService.instance.showCatalogueLoadingProgress(
          items: _rows.length,
          pages: _drainedPages,
          finished: true,
        ),
      );
    }
  }

  Future<void> _publishCatalogueNotice() =>
      WatchtowerNotificationService.instance.showCatalogueLoadingProgress(
        items: _rows.length,
        pages: _drainedPages,
        finished: false,
      );

  Future<void> _resolveOne(_ResolvedVideo row) async {
    try {
      final url = row.item.link?.trim();
      if (url == null || url.isEmpty) {
        row
          ..loading = false
          ..error = 'Lien manquant';
        return;
      }
      try {
        final detail = await widget.ref.read(
          getDetailProvider(url: url, source: widget.source).future,
        );
        final chapters = [
          for (final c in detail.chapters ?? const <MChapter>[])
            if ((c.url ?? '').trim().isNotEmpty) c,
        ];
        row.detail = detail;
        row.chapters = chapters;
        row.seasons = _seasonsOf(chapters);
        row.selected = {for (var i = 0; i < chapters.length; i++) i};
        row.season = _bulkSeason;
        row.selected = {...row.visibleIndices};
        row.loading = false;
        if (mounted) setState(() {});
        await _loadVideoOptions(row, detail);
      } catch (e) {
        row
          ..loading = false
          ..error = e.toString();
      }
    } finally {
      row.resolved = true;
      row.loading = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _loadVideoOptions(_ResolvedVideo row, MManga detail) async {
    if (row.chapters.isEmpty) return;
    // A manga chapter resolves to page images at download time; probing a
    // "video list" would call the extension once per title for nothing, which
    // is what made "Tout télécharger" crawl on manga sources.
    if (_isMangaLike) return;
    row.formatsLoading = true;
    if (mounted) setState(() {});
    try {
      final first = row.chapters.first;
      final manga = db_manga.Manga(
        source: widget.source.name ?? '',
        author: detail.author ?? '',
        artist: detail.artist ?? '',
        genre: detail.genre ?? row.item.genre,
        imageUrl: detail.imageUrl ?? row.item.imageUrl,
        lang: widget.source.lang ?? '',
        link: row.item.link,
        name: detail.name ?? row.item.name ?? '',
        status: db_manga.Status.unknown,
        description: detail.description ?? '',
        sourceId: widget.source.id,
        itemType: widget.source.itemType,
        isManga: widget.source.itemType == db_manga.ItemType.manga,
      );
      final episode = db_chapter.Chapter(
        mangaId: manga.id,
        name: first.name ?? row.item.name,
        url: first.url,
        dateUpload: first.dateUpload,
        scanlator: first.scanlator,
        thumbnailUrl: first.thumbnailUrl,
      )..manga.value = manga;
      final result = await widget.ref.read(
        getVideoListProvider(episode: episode).future,
      );
      final videos = result.$1;
      final qualities = <String>{};
      final languages = <String>{};
      for (final video in videos) {
        final quality = _normQuality(video.quality);
        if (quality.trim().isNotEmpty) qualities.add(quality);
        for (final audio in video.audios ?? const []) {
          final label = audio.label?.trim();
          if (label != null && label.isNotEmpty) languages.add(label);
        }
        for (final match in _languageInQuality.allMatches(video.quality)) {
          final label = match.group(0)?.trim();
          if (label != null && label.isNotEmpty) languages.add(label);
        }
      }
      if (qualities.isNotEmpty) {
        row.qualities = qualities.toList()
          ..sort((a, b) => _resRank(a).compareTo(_resRank(b)));
      } else {
        row.qualities = _qualitiesFor(row);
      }
      row.languages = languages.toList()..sort();
      row.videosByResolution = {
        for (final video in videos)
          if (resolutionKey(video.quality).isNotEmpty)
            resolutionKey(video.quality): video,
      };
      // "Auto" is not a stream: the engine takes the progressive file when the
      // episode publishes one, else the adaptive entry. Following that choice
      // here keeps the row's weight the weight of what will be downloaded.
      final defaultVideo = videos.isEmpty
          ? null
          : videos.firstWhere(
              (video) => !isHlsStream(video),
              orElse: () => videos.first,
            );
      row.autoResolutionKey = defaultVideo == null
          ? null
          : resolutionKey(defaultVideo.quality);
      // Drop resolutions already in the library so the picker never offers a
      // second download of the same quality (the engine refuses it anyway).
      // Only for single-episode items: the library lookup is manga-wide, so a
      // series where one episode has 720p must keep 720p for the others.
      row.downloadedKeys = row.chapters.length <= 1
          ? downloadedResolutionKeys(widget.source, row.item.link)
          : const <String>{};
      if (row.downloadedKeys.isNotEmpty) {
        row.qualities = [
          for (final quality in row.qualities)
            if (!row.downloadedKeys.contains(resolutionKey(quality))) quality,
        ];
      }
      final bulkQuality = _bulkQuality;
      if (bulkQuality != null) {
        row.quality = _resolveQuality(
          _qualitiesFor(row),
          bulkQuality,
          _bulkFallback,
          exclude: row.downloadedKeys,
        );
      }
      if (_bulkLanguage != null &&
          row.languages.any(
            (language) =>
                language.toLowerCase() == _bulkLanguage!.toLowerCase(),
          )) {
        row.language = _bulkLanguage;
      }
      if (mounted) setState(() {});
      // Sizes arrive after the list is already usable, in a bounded pool so
      // dozens of videos are probed together instead of one after another.
      unawaited(_probeRowSizes(row, videos));
    } catch (_) {
      row.qualities = _qualitiesFor(row);
    } finally {
      row.formatsLoading = false;
      if (mounted) setState(() {});
    }
  }

  /// Measures the weights of the formats worth showing.
  ///
  /// A progressive file answers its exact size in one request, so every one is
  /// measured. An HLS stream costs one request per segment, so only the
  /// selected rendition is weighed — the others show no number rather than an
  /// estimate, and get measured if the user picks them ([_ensureRowSize]).
  Future<void> _probeRowSizes(_ResolvedVideo row, List<Video> videos) async {
    final targets = <String, Video>{};
    for (final video in videos) {
      final key = resolutionKey(video.quality);
      if (key.isEmpty || isHlsStream(video)) continue;
      targets.putIfAbsent(key, () => video);
    }
    final selectedKey = _selectedResolutionKey(row);
    final selected = selectedKey == null
        ? null
        : row.videosByResolution[selectedKey];
    if (selected != null) targets[selectedKey!] = selected;
    if (targets.isEmpty) return;
    row.sizesLoading = true;
    if (mounted) setState(() {});
    try {
      final sizes = await probeFormatSizeBytes(
        targets.values.toList(),
        priorityResolutionKey: selectedKey,
        onProbeComplete: (key, bytes) {
          if (!mounted) return;
          setState(() {
            row.completedSizeResolutions.add(key);
            if (bytes != null) row.sizeBytesByResolution[key] = bytes;
          });
        },
      );
      if (!mounted) return;
      setState(() => row.sizeBytesByResolution.addAll(sizes));
    } finally {
      row.sizesLoading = false;
      if (mounted) setState(() {});
    }
  }

  /// Weighs one format of [row] on demand, after the user picked it.
  Future<void> _ensureRowSize(_ResolvedVideo row) async {
    final key = _selectedResolutionKey(row);
    if (key == null) return;
    if (row.sizeBytesByResolution.containsKey(key) ||
        row.completedSizeResolutions.contains(key)) {
      return;
    }
    final video = row.videosByResolution[key];
    if (video == null) return;
    row.sizesLoading = true;
    if (mounted) setState(() {});
    try {
      final sizes = await probeFormatSizeBytes(
        [video],
        priorityResolutionKey: key,
      );
      if (!mounted) return;
      setState(() {
        row.completedSizeResolutions.add(key);
        row.sizeBytesByResolution.addAll(sizes);
      });
    } finally {
      row.sizesLoading = false;
      if (mounted) setState(() {});
    }
  }

  /// Applies the header selection to every row. A missing resolution is
  /// replaced by the closest one above/below according to [_bulkFallback].
  void _applyBulkQuality(String? target) {
    setState(() {
      _bulkQuality = target;
      for (final row in _rows) {
        row.quality = target == null
            ? null
            : _resolveQuality(
                _qualitiesFor(row),
                target,
                _bulkFallback,
                exclude: row.downloadedKeys,
              );
      }
    });
  }

  void _applyBulkFallback(QualityFallback fallback) {
    setState(() => _bulkFallback = fallback);
    if (_bulkQuality != null) _applyBulkQuality(_bulkQuality);
  }

  void _applyBulkLanguage(String? language) {
    setState(() {
      _bulkLanguage = language;
      for (final row in _rows) {
        row.language =
            language != null &&
                row.languages.any(
                  (candidate) =>
                      candidate.toLowerCase() == language.toLowerCase(),
                )
            ? language
            : null;
      }
    });
  }

  /// Header season pick: sets each row's season and reselects only its
  /// matching episodes, so the batch really only keeps that season.
  void _applyBulkSeason(String? season) {
    setState(() {
      _bulkSeason = season;
      for (final row in _rows) {
        row.season = season;
        final visible = row.visibleIndices;
        row.selected = {...visible};
      }
    });
  }

  int get _totalSelected =>
      _rows.fold(0, (sum, row) => sum + row.selected.length);

  String? _selectedResolutionKey(_ResolvedVideo row) {
    final key = row.quality == null
        ? row.autoResolutionKey
        : resolutionKey(row.quality!);
    return key?.isEmpty == true ? null : key;
  }

  int? _selectedSizeBytes(_ResolvedVideo row) {
    final key = _selectedResolutionKey(row);
    return key == null ? null : row.sizeBytesByResolution[key];
  }

  int get _estimatedSelectedBytes => _rows.fold(0, (sum, row) {
    final perVideo = _selectedSizeBytes(row);
    return sum + (perVideo == null ? 0 : perVideo * row.selected.length);
  });

  int get _unestimatedSelectedVideos => _rows.fold(0, (sum, row) {
    return sum + (_selectedSizeBytes(row) == null ? row.selected.length : 0);
  });

  bool get _selectedSizesLoading => _rows.any((row) {
    final key = _selectedResolutionKey(row);
    return row.selected.isNotEmpty &&
        row.sizesLoading &&
        key != null &&
        !row.completedSizeResolutions.contains(key);
  });

  String _selectedSizeSummary(BuildContext context) {
    final l10n = context.l10n;
    final bytes = _estimatedSelectedBytes;
    final missing = _unestimatedSelectedVideos;
    final label = formatVideoBytes(bytes);
    if (_selectedSizesLoading) {
      return label == null
          ? l10n.media_weight_calculating
          : l10n.media_weight_known(label);
    }
    if (label == null) return l10n.media_weight_unavailable;
    if (missing > 0) return l10n.media_weight_partial(label);
    return l10n.media_weight_total(label);
  }

  void _confirm() {
    // Stop paginating: the plan only carries rows that are already resolved.
    _drain?.stop();
    final items = <BulkDownloadItem>[];
    for (final row in _rows) {
      if (row.detail == null) continue;
      final chapters = [
        for (var i = 0; i < row.chapters.length; i++)
          if (row.selected.contains(i)) row.chapters[i],
      ];
      if (chapters.isEmpty) continue;
      items.add(
        BulkDownloadItem(
          item: row.item,
          detail: row.detail!,
          chapters: chapters,
          quality: row.quality,
          language: row.language,
          estimatedBytesPerVideo: _selectedSizeBytes(row),
          fallback: _bulkFallback,
        ),
      );
    }
    if (items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.media_no_video_selected)),
      );
      return;
    }
    Navigator.of(context).pop(BulkDownloadPlan(items: items));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final height = MediaQuery.of(context).size.height * 0.86;
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: Column(
        children: [
          _header(cs),
          Expanded(
            child: _rows.isEmpty
                ? Center(
                    child: Text(
                      context.l10n.media_no_video_selected,
                      style: TextStyle(color: cs.onSurfaceVariant),
                    ),
                  )
                : ReorderableListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                    // The card itself is the long-press handle: the queue order
                    // is the download order, so moving an entry up starts it
                    // sooner.
                    buildDefaultDragHandles: false,
                    itemCount: _rows.length,
                    onReorderItem: _reorderRows,
                    itemBuilder: (context, i) {
                      final row = _rows[i];
                      return ReorderableDelayedDragStartListener(
                        key: ObjectKey(row),
                        index: i,
                        child: _swipeableRowCard(row, cs),
                      );
                    },
                  ),
          ),
          _footer(cs),
        ],
      ),
    );
  }

  Widget _header(ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      context.l10n.media_bulk_sheet_title,
                      style: TextStyle(
                        color: cs.onSurface,
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.2,
                      ),
                    ),
                    Text(
                      context.l10n.media_download_n_items(
                        _rows.length,
                        catalogEntryUnitLabel(
                          context.l10n,
                          widget.source.itemType,
                          _rows.length,
                        ),
                      ),
                      style: TextStyle(
                        color: cs.onSurfaceVariant,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: Icon(Icons.close_rounded, color: cs.onSurfaceVariant),
              ),
            ],
          ),
          if (_draining) _catalogueLoadingBanner(cs),
          // Manga chapters carry neither a quality, a fallback language nor a
          // season; the four boxes only add noise. Everything is already
          // selected, so the sheet opens straight on the chapter list.
          if (!_isMangaLike) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: _BulkDropdown<String?>(
                    label: context.l10n.media_quality_all,
                    value: _bulkQuality,
                    items: [
                      DropdownMenuItem<String?>(
                        value: null,
                        child: Text(context.l10n.media_auto_best),
                      ),
                      for (final q in _formats)
                        DropdownMenuItem<String?>(value: q, child: Text(q)),
                    ],
                    onChanged: _applyBulkQuality,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _BulkDropdown<QualityFallback>(
                    label: context.l10n.media_if_missing,
                    value: _bulkFallback,
                    items: [
                      DropdownMenuItem(
                        value: QualityFallback.higher,
                        child: Text(context.l10n.media_higher),
                      ),
                      DropdownMenuItem(
                        value: QualityFallback.lower,
                        child: Text(context.l10n.media_lower),
                      ),
                      DropdownMenuItem(
                        value: QualityFallback.exact,
                        child: Text(context.l10n.media_exact),
                      ),
                    ],
                    onChanged: (v) => _applyBulkFallback(v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _BulkDropdown<String?>(
                    label: context.l10n.media_language_all,
                    value: _bulkLanguage,
                    items: [
                      DropdownMenuItem<String?>(
                        value: null,
                        child: Text(context.l10n.media_all_languages),
                      ),
                      for (final l in _headerLanguages)
                        DropdownMenuItem<String?>(value: l, child: Text(l)),
                    ],
                    onChanged: _applyBulkLanguage,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _BulkDropdown<String?>(
                    label: 'Saison (toutes)',
                    value: _bulkSeason,
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Toutes'),
                      ),
                      for (final s in _headerSeasons)
                        DropdownMenuItem<String?>(value: s, child: Text(s)),
                    ],
                    onChanged: _applyBulkSeason,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// Live line for the remaining catalogue pages, so the sheet itself says why
  /// rows keep appearing (and the download button already works meanwhile).
  Widget _catalogueLoadingBanner(ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 13,
                height: 13,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: cs.primary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  context.l10n.media_catalogue_loading(_rows.length),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: cs.onSurfaceVariant,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              minHeight: 2.5,
              backgroundColor: cs.surfaceContainerHighest,
              color: cs.primary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _skeletonRow(ColorScheme cs) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const SizedBox(
            width: 48,
            height: 68,
            child: AppShimmerBlock(radius: 8),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(
                  height: 14,
                  width: double.infinity,
                  child: AppShimmerBlock(radius: 5),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 11,
                  width: MediaQuery.sizeOf(context).width * 0.36,
                  child: const AppShimmerBlock(radius: 5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          const SizedBox(
            width: 70,
            height: 34,
            child: AppShimmerBlock(radius: 9),
          ),
        ],
      ),
    );
  }

  /// Moves a row up or down. The order is the enqueue order, so it is also the
  /// order the downloads start in. `onReorderItem` already accounts for the
  /// removed item, so [newIndex] is used as is.
  void _reorderRows(int oldIndex, int newIndex) {
    setState(() {
      final row = _rows.removeAt(oldIndex);
      _rows.insert(newIndex, row);
    });
  }

  /// Swipe on a row: right drops the entry from this batch, left selects every
  /// episode of the entry (or clears them when all were selected). Both act
  /// without opening the card, which is what makes a long batch editable.
  Widget _swipeableRowCard(_ResolvedVideo row, ColorScheme cs) {
    return Dismissible(
      key: ObjectKey(row),
      direction: DismissDirection.horizontal,
      dismissThresholds: const {
        DismissDirection.startToEnd: 0.28,
        DismissDirection.endToStart: 0.28,
      },
      background: _rowSwipeBackground(cs, remove: true),
      secondaryBackground: _rowSwipeBackground(cs, remove: false),
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          // Removing the row from the plan is the whole point: the drain never
          // re-emits an entry it already handed over.
          setState(() => _rows.remove(row));
          return true;
        }
        _toggleRowSelection(row);
        return false;
      },
      child: _rowCard(row, cs),
    );
  }

  void _toggleRowSelection(_ResolvedVideo row) {
    setState(() {
      final visible = row.visibleIndices;
      if (visible.every(row.selected.contains)) {
        row.selected.removeAll(visible);
      } else {
        row.selected.addAll(visible);
      }
    });
  }

  Widget _rowSwipeBackground(ColorScheme cs, {required bool remove}) {
    final l10n = context.l10n;
    final color = remove ? mbRed : _kSheetGradient.colors.first;
    final label = remove
        ? l10n.media_remove_from_list
        : l10n.media_check_all;
    final icon = remove
        ? Icons.delete_outline_rounded
        : Icons.checklist_rounded;
    final children = [
      Icon(icon, color: color, size: 20),
      const SizedBox(width: 8),
      Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    ];
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 18),
      alignment: remove ? Alignment.centerLeft : Alignment.centerRight,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: remove ? children : children.reversed.toList(),
      ),
    );
  }

  Widget _rowCard(_ResolvedVideo row, ColorScheme cs) {
    if (row.loading) return _skeletonRow(cs);
    final isSeries = row.chapters.length > 1;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.22)),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.fromLTRB(10, 2, 14, 2),
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          onExpansionChanged: (value) => setState(() => row.expanded = value),
          leading: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: _cover(row.item),
          ),
          title: Text(
            row.item.name?.trim().isNotEmpty == true
                ? row.item.name!.trim()
                : 'Vidéo',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: cs.onSurface,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          subtitle: Row(
            children: [
              // Discoverability for the two gestures the card answers to:
              // long-press moves it (queue order = download order), swipes
              // remove it or toggle its episodes.
              Icon(
                Icons.drag_indicator_rounded,
                size: 13,
                color: cs.onSurfaceVariant.withValues(alpha: 0.6),
              ),
              const SizedBox(width: 3),
              Expanded(
                child: Text(
                  row.loading || row.formatsLoading
                      ? context.l10n.media_formats_loading
                      : row.error != null
                      ? context.l10n.media_format_unavailable
                      : _rowSubtitle(context, row, isSeries),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: row.error != null ? mbRed : cs.onSurfaceVariant,
                    fontSize: 11.5,
                  ),
                ),
              ),
            ],
          ),
          trailing: _qualityBox(
            row,
            isSeries: isSeries,
            showQuality: !_isMangaLike,
          ),
          children: [
            if (row.error != null)
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  row.error!,
                  style: const TextStyle(color: mbRed, fontSize: 11.5),
                ),
              )
            else if (isSeries) ...[
              if (!_isMangaLike) ...[
                Row(
                  children: [
                    Expanded(
                      child: _BulkDropdown<String?>(
                        label: context.l10n.media_language,
                        value: row.language,
                        items: [
                          DropdownMenuItem<String?>(
                            value: null,
                            child: Text(context.l10n.media_all_fem),
                          ),
                          for (final l in row.languages)
                            DropdownMenuItem<String?>(value: l, child: Text(l)),
                        ],
                        onChanged: (v) => setState(() => row.language = v),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _BulkDropdown<String?>(
                        label: context.l10n.media_season,
                        value: row.season,
                        items: [
                          DropdownMenuItem<String?>(
                            value: null,
                            child: Text(context.l10n.media_all_fem),
                          ),
                          for (final s in row.seasons)
                            DropdownMenuItem<String?>(value: s, child: Text(s)),
                        ],
                        onChanged: (v) => setState(() {
                          row.season = v;
                          row.selected = {...row.visibleIndices};
                        }),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
              ],
              Row(
                children: [
                  Text(
                    _capitalize(
                      queuedUnitLabel(
                        context.l10n,
                        widget.source.itemType,
                        row.chapters.length,
                      ),
                    ),
                    style: TextStyle(
                      color: cs.onSurface,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => setState(() {
                      final visible = row.visibleIndices;
                      if (visible.every(row.selected.contains)) {
                        row.selected.removeAll(visible);
                      } else {
                        row.selected.addAll(visible);
                      }
                    }),
                    child: Text(
                      row.visibleIndices.every(row.selected.contains)
                          ? context.l10n.media_uncheck_all
                          : context.l10n.media_check_all,
                    ),
                  ),
                ],
              ),
              for (final i in row.visibleIndices)
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: row.selected.contains(i),
                  title: Text(
                    row.chapters[i].name?.trim().isNotEmpty == true
                        ? row.chapters[i].name!.trim()
                        : context.l10n.media_episode_n(i + 1),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: cs.onSurface, fontSize: 12.5),
                  ),
                  onChanged: (v) => setState(() {
                    if (v == true) {
                      row.selected.add(i);
                    } else {
                      row.selected.remove(i);
                    }
                  }),
                ),
            ],
          ],
        ),
      ),
    );
  }

  /// Row subtitle: episode count for a series, `1 vidéo` for a film, plus the
  /// size of the chosen quality (and a note when some resolutions are already
  /// downloaded and therefore hidden from the picker).
  String _rowSubtitle(BuildContext context, _ResolvedVideo row, bool isSeries) {
    final l10n = context.l10n;
    final unit = queuedUnitLabel(
      l10n,
      widget.source.itemType,
      row.chapters.length,
    );
    // One item is a single chapter/episode/track: naming the count would just
    // repeat "1 vidéo", so the unit word alone reads better. Several items show
    // "selected/total" so a partial selection is visible at a glance.
    final base = isSeries
        ? l10n.media_n_items_ratio(row.selected.length, row.chapters.length, unit)
        : unit;
    final parts = <String>[base];
    final perVideo = _selectedSizeBytes(row);
    // Exact weight of the measured stream; a row whose stream could not be
    // weighed simply shows no number.
    final size = perVideo == null
        ? null
        : formatVideoBytes(perVideo * row.selected.length);
    if (size != null) parts.add(size);
    if (row.downloadedKeys.isNotEmpty) {
      parts.add(context.l10n.media_already_downloaded_hidden);
    }
    return parts.join(' · ');
  }

  Widget _cover(MManga item) {
    final url = normalizeCoverUrl(item.imageUrl);
    if (url == null || url.isEmpty) {
      return Container(
        width: 44,
        height: 60,
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: const Icon(Icons.movie_outlined, size: 18),
      );
    }
    return cachedNetworkImage(
      imageUrl: url,
      width: 44,
      height: 60,
      fit: BoxFit.cover,
      headers: ExtensionImageHeaders.of(context),
      sourceId: ExtensionImageHeaders.sourceIdOf(context),
      errorWidget: const Icon(Icons.movie_outlined, size: 18),
    );
  }

  /// Label of one quality option: the resolution plus its file size when the
  /// concurrent probe has already measured it (`720p · 259.9MB`).
  String _qualityOptionLabel(_ResolvedVideo row, String? quality) {
    final label = quality ?? 'Auto';
    final key = quality == null
        ? row.autoResolutionKey
        : resolutionKey(quality);
    final bytes = key == null ? null : row.sizeBytesByResolution[key];
    final size = formatVideoBytes(bytes);
    return size == null ? label : '$label · $size';
  }

  /// Per-video quality box, pinned at the right end of the row, followed by the
  /// chevron that unfolds the episode picker (series only).
  Widget _qualityBox(
    _ResolvedVideo row, {
    required bool isSeries,
    bool showQuality = true,
  }) {
    final cs = Theme.of(context).colorScheme;
    if (row.loading || row.error != null) {
      return isSeries
          ? Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant)
          : const SizedBox.shrink();
    }
    final options = <String?>[null, ..._qualitiesFor(row)];
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showQuality)
            Container(
              width: 104,
              height: 34,
              padding: const EdgeInsets.symmetric(horizontal: 7),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest.withValues(alpha: 0.82),
                borderRadius: BorderRadius.circular(11),
                border: Border.all(
                  color: cs.outlineVariant.withValues(alpha: 0.32),
                ),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String?>(
                  isExpanded: true,
                  isDense: true,
                  icon: Icon(
                    Icons.expand_more_rounded,
                    color: cs.onSurfaceVariant,
                    size: 18,
                  ),
                  value: options.contains(row.quality) ? row.quality : null,
                  style: TextStyle(color: cs.onSurface, fontSize: 12),
                  items: [
                    for (final q in options)
                      DropdownMenuItem<String?>(
                        value: q,
                        child: Text(
                          _qualityOptionLabel(row, q),
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                  ],
                  onChanged: (v) {
                    setState(() => row.quality = v);
                    unawaited(_ensureRowSize(row));
                  },
                ),
              ),
            ),
          if (isSeries) ...[
            const SizedBox(width: 1),
            AnimatedRotation(
              turns: row.expanded ? 0.25 : 0,
              duration: const Duration(milliseconds: 180),
              child: Icon(
                Icons.chevron_right_rounded,
                color: cs.onSurfaceVariant,
                size: 19,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _footer(ColorScheme cs) {
    // The drain keeps appending rows for minutes, so the button follows what is
    // ready instead of staying greyed out: confirming stops the drain and
    // queues the rows already resolved.
    final enabled = _totalSelected > 0;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
        child: SizedBox(
          width: double.infinity,
          height: 56,
          child: FilledButton(
            onPressed: enabled ? _confirm : null,
            style: FilledButton.styleFrom(
              padding: EdgeInsets.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: Ink(
              decoration: BoxDecoration(
                gradient: enabled ? _kSheetGradient : null,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      context.l10n.catalog_bulk_enqueue,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _totalSelected == 0
                          ? (kIsWeb
                                ? context.l10n.media_fetching(_rows.length)
                                : context.l10n.media_fetching_parallel(
                                    _rows.length,
                                  ))
                          : _isMangaLike
                          // Manga pages have no measurable size up front.
                          ? context.l10n.media_download_count(
                              _totalSelected,
                              queuedUnitLabel(
                                context.l10n,
                                widget.source.itemType,
                                _totalSelected,
                              ),
                            )
                          : context.l10n.media_n_items_size(
                              _totalSelected,
                              _selectedSizeSummary(context),
                              queuedUnitLabel(
                                context.l10n,
                                widget.source.itemType,
                                _totalSelected,
                              ),
                            ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Labelled dropdown used by the batch header.
class _BulkDropdown<T> extends StatelessWidget {
  const _BulkDropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final String label;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: cs.onSurfaceVariant,
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(9),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<T>(
              isExpanded: true,
              value: value,
              items: items,
              onChanged: (v) => onChanged(v as T),
              style: TextStyle(color: cs.onSurface, fontSize: 12.5),
            ),
          ),
        ),
      ],
    );
  }
}

/// Resolves [target] against the [available] resolutions using [fallback].
///
/// Resolutions whose [resolutionKey] is in [exclude] are already downloaded and
/// are dropped before matching, so the resolver never hands back a quality the
/// user already has (the engine would refuse the duplicate anyway).
String? _resolveQuality(
  List<String> available,
  String target,
  QualityFallback fallback, {
  Set<String> exclude = const {},
}) {
  final usable = [
    for (final quality in available)
      if (!exclude.contains(resolutionKey(quality))) quality,
  ];
  if (usable.isEmpty) return exclude.isEmpty ? target : null;
  final targetRank = _resRank(target);
  final ranked = [for (final q in usable) (label: q, rank: _resRank(q))]
    ..sort((a, b) => a.rank.compareTo(b.rank));
  for (final q in ranked) {
    if (q.rank == targetRank) return q.label;
  }
  switch (fallback) {
    case QualityFallback.exact:
      return target;
    case QualityFallback.higher:
      for (final q in ranked) {
        if (q.rank > targetRank) return q.label;
      }
      return ranked.last.label;
    case QualityFallback.lower:
      for (final q in ranked.reversed) {
        if (q.rank < targetRank) return q.label;
      }
      return ranked.first.label;
  }
}

String _capitalize(String value) =>
    value.isEmpty ? value : value[0].toUpperCase() + value.substring(1);

String _normQuality(String raw) {
  if (raw.trim().isEmpty) return 'Auto';
  final s = raw.toLowerCase();
  if (s.contains('8k') || s.contains('4320')) return '8K';
  if (s.contains('4k') || s.contains('2160')) return '4K';
  final resolution = RegExp(
    r'(1440|1080|720|540|480|360|240)\s*p?',
    caseSensitive: false,
  ).firstMatch(raw);
  if (resolution != null) return '${resolution.group(1)}p';
  return raw.trim();
}

int _resRank(String label) {
  final m = RegExp(r'(\d{3,4})').firstMatch(label);
  if (m == null) return 0;
  return int.tryParse(m.group(1)!) ?? 0;
}
