import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:watchtower/eval/model/m_manga.dart';
import 'package:watchtower/eval/model/m_chapter.dart';
import 'package:watchtower/models/chapter.dart' as db_chapter;
import 'package:watchtower/models/manga.dart' as db_manga;
import 'package:watchtower/models/source.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/library/widgets/search_text_form_field.dart';
import 'package:watchtower/modules/manga/download/providers/download_provider.dart'
    show QualityFallback;
import 'package:watchtower/modules/media/extension_image_headers.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:watchtower/modules/media/bulk_cover.dart';
import 'package:watchtower/modules/media/bulk_download_plan.dart';
import 'package:watchtower/modules/media/bulk_download_tail.dart';

export 'package:watchtower/modules/media/bulk_download_plan.dart';
import 'package:watchtower/modules/media/widgets/bulk_download_formats.dart';
import 'package:watchtower/modules/media/widgets/catalog_bulk_filter_menu.dart';
import 'package:watchtower/modules/media/widgets/download_unit.dart';
import 'package:watchtower/modules/more/download_queue/moviebox_card_widgets.dart';
import 'package:watchtower/services/get_detail.dart';
import 'package:watchtower/services/get_video_list.dart';
import 'package:watchtower/services/isolate_service.dart';
import 'package:watchtower/services/update_notification_service.dart';
import 'package:watchtower/models/video.dart';
import 'package:watchtower/utils/cached_network.dart';
import 'package:watchtower/utils/adaptive_overlay_menu.dart';
import 'package:watchtower/utils/concurrency.dart';

const LinearGradient _kSheetGradient = LinearGradient(
  begin: Alignment.centerLeft,
  end: Alignment.centerRight,
  colors: [Color(0xFF1EA7EF), Color(0xFF36E07D)],
);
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
  // The sheet is built in the navigator overlay, outside the screen that
  // installed [ExtensionImageHeaders], so the scope is invisible from there.
  // Reading it here — from the caller's context, before the modal opens — is
  // what gives the rows the extension's Referer/User-Agent; without it a
  // hotlink-protected CDN (most manga ones) answers nothing and every cover
  // stays a placeholder.
  final headers = ExtensionImageHeaders.of(context);
  final sourceId = ExtensionImageHeaders.sourceIdOf(context);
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
      imageHeaders: headers,
      imageSourceId: sourceId,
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

  /// Duration read from the catalogue entry (no request spent on it).
  Duration? duration;
  String? error;

  /// Set once the formats of the entry were asked for, so the resolve loop can
  /// tell a row that was just appended from one already handled.
  bool resolved = false;

  /// Whether the row's episode list is unfolded (drives the chevron).
  bool expanded = false;

  /// Episodes rendered at once. A 300-chapter manga would otherwise build 300
  /// tiles inside a list that is already scrollable.
  int chapterLimit = 60;

  bool get hasHiddenChapters => chapters.length > chapterLimit;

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
    this.imageHeaders,
    this.imageSourceId,
  });

  final WidgetRef ref;
  final Source source;
  final List<MManga> items;

  /// Extension headers of the screen that opened the box. The modal lives in
  /// the navigator overlay, where the [ExtensionImageHeaders] scope installed
  /// by that screen is out of reach.
  final Map<String, String>? imageHeaders;
  final int? imageSourceId;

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

  /// Set when the batch was confirmed with work still running: the drain then
  /// belongs to the background runner and must survive this State.
  bool _handedOff = false;

  /// One resolution pass at a time: the drain calls [_resolveAll] again after
  /// every page, and the refresh action calls it too.
  bool _resolving = false;

  /// Height of the box, as a fraction of the screen. The grabber and the
  /// three-dots menu move it between the normal and the full-screen height.
  double _heightFactor = 0.86;

  /// Search text and narrowing rules of the visible rows.
  final TextEditingController _searchCtl = TextEditingController();
  bool _searching = false;
  CatalogBulkFilter _filter = const CatalogBulkFilter();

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

  /// Whether a catalogue entry is its own playable episode (the video
  /// pipelines). A gallery, an album, a novel or a game lists children first, so
  /// its entry has no stream of its own: those still need `getDetail`.
  bool get _isSingleVideoEntry => switch (widget.source.itemType) {
    db_manga.ItemType.manga ||
    db_manga.ItemType.novel ||
    db_manga.ItemType.music ||
    db_manga.ItemType.game => false,
    _ => true,
  };

  @override
  void initState() {
    super.initState();
    _rows = [for (final item in widget.items) _newRow(item)];
    unawaited(_resolveAll());
    if (widget.loadMore != null) unawaited(_drainCatalogue());
  }

  @override
  void dispose() {
    if (!_handedOff) {
      _drain?.stop();
      unawaited(
        WatchtowerNotificationService.instance.showCatalogueLoadingProgress(
          items: _rows.length,
          pages: _drainedPages,
          finished: true,
        ),
      );
    }
    _searchCtl.dispose();
    super.dispose();
  }

  /// Keeps resolving rows until the drain is over, so pages appended while the
  /// sheet is open are resolved as they arrive instead of waiting for a second
  /// pass at the end.
  /// What filtering and sorting look at, for one row.
  BulkFilterFacts _factsFor(_ResolvedVideo row) => BulkFilterFacts(
    name: row.item.name ?? '',
    duration: row.duration,
    perVideoBytes: _selectedSizeBytes(row),
    chapters: row.chapters.length,
    selected: row.selected.length,
    qualities: {...row.qualities, ..._qualitiesFor(row)},
    downloaded: row.downloadedKeys.isNotEmpty,
    failed: row.error != null,
  );

  /// Rows the list shows, after the search text and the filters.
  List<_ResolvedVideo> get _visibleRows =>
      applyCatalogBulkFilter(_rows, _factsFor, _filter);

  void _selectAllRows() {
    setState(() {
      for (final row in _visibleRows) {
        row.selected = {...row.visibleIndices};
      }
    });
  }

  void _clearSelection() {
    setState(() {
      for (final row in _visibleRows) {
        row.selected = {};
      }
    });
  }

  Future<void> _resolveAll() async {
    if (_resolving) return;
    _resolving = true;
    try {
      await _resolvePending();
    } finally {
      _resolving = false;
    }
  }

  Future<void> _resolvePending() async {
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
          setState(() => _rows.addAll(fresh.map(_newRow)));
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
      if (_handedOff) {
        // The runner owns the catalogue now: tell it there is nothing left to
        // wait for once the rows it was given are resolved.
        BulkDownloadTail.drainFinished(drain);
      } else {
        unawaited(
          WatchtowerNotificationService.instance.showCatalogueLoadingProgress(
            items: _rows.length,
            pages: _drainedPages,
            finished: true,
          ),
        );
      }
      if (mounted) setState(() {});
    }
  }

  /// Builds a row from the catalogue data alone.
  ///
  /// Name, cover and duration are already in the page the drain fetched, so a
  /// row is complete before any request. A video entry is its own single
  /// episode (its page *is* the stream page); a manga entry has no chapter
  /// until `getDetail` answers, and a series announces itself by publishing no
  /// stream at all (see [_resolveOne]).
  _ResolvedVideo _newRow(MManga item) {
    final row = _ResolvedVideo(item);
    row.duration = bulkDurationOf(item);
    final listed = [
      for (final chapter in item.chapters ?? const <MChapter>[])
        if ((chapter.url ?? '').trim().isNotEmpty) chapter,
    ];
    final link = item.link?.trim() ?? '';
    if (listed.isNotEmpty) {
      row.chapters = listed;
    } else if (_isSingleVideoEntry && link.isNotEmpty) {
      row.chapters = [
        MChapter(
          name: item.name ?? link,
          url: link,
          duration: row.duration == null ? null : _durationText(row.duration!),
        ),
      ];
    }
    row.seasons = _seasonsOf(row.chapters);
    row.selected = {for (var i = 0; i < row.chapters.length; i++) i};
    return row;
  }

  /// Catalogue entry promoted to a detail record, for the rows that never
  /// needed `getDetail` (a single-video entry publishes its own stream page).
  MManga _catalogueDetail(_ResolvedVideo row) {
    final item = row.item;
    return MManga(
      name: item.name,
      link: item.link,
      imageUrl: item.imageUrl,
      previewUrl: item.previewUrl,
      description: item.description,
      author: item.author,
      artist: item.artist,
      collectionId: item.collectionId,
      genre: item.genre,
      badges: item.badges,
      status: item.status,
      chapters: row.chapters,
    );
  }

  static String _durationText(Duration duration) {
    final minutes = duration.inMinutes;
    final seconds = duration.inSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  Future<void> _publishCatalogueNotice() =>
      WatchtowerNotificationService.instance.showCatalogueLoadingProgress(
        items: _rows.length,
        pages: _drainedPages,
        finished: false,
      );

  /// Fills one row.
  ///
  /// The catalogue page the drain already fetched carries the name, the cover
  /// and, for most video sources, the duration, so a row is readable the
  /// instant the sheet opens — no request. The remaining cost is one extension
  /// call per entry for its format list, and a second one only for a series,
  /// whose episode list has to be read before its formats.
  Future<void> _resolveOne(_ResolvedVideo row) async {
    try {
      final url = row.item.link?.trim();
      if (url == null || url.isEmpty) {
        row.error = 'Lien manquant';
        return;
      }
      if (_isMangaLike) {
        // A manga entry is a gallery: its chapters only exist in getDetail.
        await _loadDetail(row, url);
        return;
      }
      if (!_isSingleVideoEntry) {
        // An album/novel/game entry lists its children first.
        await _loadDetail(row, url);
        await _loadFormats(row);
        return;
      }
      await _loadFormats(row);
      if (row.qualities.isNotEmpty || row.detail != null) return;
      // No stream published by this URL: it is a series page, so read its
      // episodes and ask the first one for formats.
      await _loadDetail(row, url);
      if (row.chapters.isEmpty) {
        row.error = 'Format indisponible';
        return;
      }
      await _loadFormats(row);
    } catch (e) {
      row.error = e.toString();
    } finally {
      row.resolved = true;
      row.formatsLoading = false;
      if (mounted) setState(() {});
    }
  }

  /// Season/episode list of one entry (one request). Only needed for manga
  /// (pages) and for series, whose catalogue page publishes no stream.
  Future<void> _loadDetail(_ResolvedVideo row, String url) async {
    try {
      final detail = await widget.ref.read(
        getDetailProvider(url: url, source: widget.source).future,
      );
      final chapters = [
        for (final c in detail.chapters ?? const <MChapter>[])
          if ((c.url ?? '').trim().isNotEmpty) c,
      ];
      row.detail = detail;
      if (chapters.isNotEmpty) {
        row.chapters = chapters;
        row.seasons = _seasonsOf(chapters);
        row.season = _bulkSeason;
        row.selected = {...row.visibleIndices};
        row.duration ??= bulkDurationOf(chapters.first);
      }
      if (mounted) setState(() {});
    } catch (e) {
      row.error ??= e.toString();
    }
  }

  /// One extension call per entry: the formats it publishes (plus their
  /// languages), then the weights in the background.
  Future<void> _loadFormats(_ResolvedVideo row) async {
    if (row.chapters.isEmpty) return;
    // A manga chapter resolves to page images at download time; probing a
    // "video list" would call the extension once per title for nothing, which
    // is what made "Tout télécharger" crawl on manga sources.
    if (_isMangaLike) return;
    row.formatsLoading = true;
    if (mounted) setState(() {});
    try {
      final first = row.chapters.first;
      final detail = row.detail ?? row.item;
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
      // A refused format list must not fail the row: the download itself
      // re-asks the extension, so the row stays downloadable as "Auto".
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
    final items = <BulkDownloadItem>[];
    final pending = <MManga>[];
    // Only the rows the user can see: with a search or a filter active, the
    // batch is what is on screen, not the whole catalogue.
    for (final row in _visibleRows) {
      final chapters = [
        for (var i = 0; i < row.chapters.length; i++)
          if (row.selected.contains(i)) row.chapters[i],
      ];
      if (chapters.isEmpty) continue;
      items.add(
        BulkDownloadItem(
          item: row.item,
          // A row the sheet never had to ask `getDetail` for (a single video)
          // carries its own episode, so the plan is built from the catalogue
          // entry. That is what keeps "Tout télécharger" to one request per
          // entry instead of one detail call plus one format call.
          detail: row.detail ?? _catalogueDetail(row),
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
    // Everything the user could not see yet — rows still resolving and pages
    // the drain has not fetched — keeps going in the background: the batch the
    // user asked for is the whole listing, not the part that fit in the first
    // seconds of analysis.
    for (final row in _visibleRows) {
      if (!row.resolved || row.error != null) pending.add(row.item);
    }
    // With a search or a filter the batch is what is on screen: handing the
    // drain over would queue the pages the user just filtered out.
    final drain = _draining && !_filter.hasFilters ? _drain : null;
    final tail = drain == null && pending.isEmpty
        ? null
        : BulkTailRequest(
            pending: pending,
            drain: drain,
            quality: _bulkQuality,
            language: _bulkLanguage,
            fallback: _bulkFallback,
          );
    if (tail != null) {
      // Ownership moves to the runner: keep the drain alive and route every
      // further page into the request instead of this (soon dead) State.
      _handedOff = true;
      // The catalogue card is replaced by the runner's own card.
      unawaited(
        WatchtowerNotificationService.instance.showCatalogueLoadingProgress(
          items: _rows.length,
          pages: _drainedPages,
          finished: true,
        ),
      );
      drain?.onPage = (fresh, pages) {
        tail.pending.addAll(fresh);
        BulkDownloadTail.wake();
      };
    }
    Navigator.of(context).pop(BulkDownloadPlan(items: items, tail: tail));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final screen = MediaQuery.of(context).size.height;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      height: screen * _heightFactor,
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        // A tinted gradient instead of the raw surface colour: on a dark theme
        // `surface` is almost black, and the box read as a hole in the screen.
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color.alphaBlend(
              cs.primary.withValues(alpha: 0.13),
              cs.surfaceContainerHigh,
            ),
            Color.alphaBlend(
              cs.primary.withValues(alpha: 0.03),
              cs.surfaceContainerLow,
            ),
          ],
        ),
        border: Border(
          top: BorderSide(color: cs.primary.withValues(alpha: 0.38), width: 1.2),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.32),
            blurRadius: 30,
            offset: const Offset(0, -8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: Column(
          children: [
            _grabber(cs),
            _header(cs),
            Expanded(child: _list(cs)),
            _footer(cs),
          ],
        ),
      ),
    );
  }

  /// Grab bar. Dragging it resizes the box between its normal height and the
  /// full-screen one; dragging it well down closes it. Tapping it flips
  /// between the two heights, which is what most people will do.
  Widget _grabber(ColorScheme cs) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _toggleFullscreen,
      onVerticalDragUpdate: (details) {
        final screen = MediaQuery.of(context).size.height;
        setState(() {
          _heightFactor = (_heightFactor - details.delta.dy / screen).clamp(
            0.55,
            0.99,
          );
        });
      },
      onVerticalDragEnd: (_) {
        if (_heightFactor < 0.68) {
          Navigator.of(context).maybePop();
          return;
        }
        setState(() => _heightFactor = _heightFactor > 0.92 ? 0.99 : 0.86);
      },
      child: SizedBox(
        height: 26,
        child: Center(
          child: Container(
            width: 46,
            height: 5,
            decoration: BoxDecoration(
              color: cs.onSurface.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ),
      ),
    );
  }

  bool get _fullscreen => _heightFactor > 0.92;

  void _toggleFullscreen() {
    setState(() => _heightFactor = _fullscreen ? 0.86 : 0.99);
  }

  Widget _titleBlock(ColorScheme cs) {
    final count = _rows.length;
    return Column(
      key: const ValueKey('bulk-title'),
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _wordmark(cs.onSurface, 'Watch'),
        _wordmark(cs.primary, 'Tower'),
        const SizedBox(height: 3),
        Text(
          _filter.hasFilters
              ? '${_visibleRows.length} sur $count'
              : context.l10n.media_download_n_items(
                  count,
                  catalogEntryUnitLabel(
                    context.l10n,
                    widget.source.itemType,
                    count,
                  ),
                ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: cs.onSurfaceVariant,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _wordmark(Color color, String text) => Text(
    text.toUpperCase(),
    style: TextStyle(
      color: color,
      fontSize: 13,
      height: 1,
      fontWeight: FontWeight.w900,
      letterSpacing: 2.6,
    ),
  );

  void _closeSearch() {
    _searchCtl.clear();
    setState(() {
      _searching = false;
      _filter = _filter.copyWith(query: '');
    });
  }

  /// Filter panel, same drill-down as the library's "Filter & Sort".
  Widget _filterButton(ColorScheme cs) {
    return AdaptiveOverlayMenuButton(
      menuWidth: 252,
      trigger: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Badge(
          isLabelVisible: _filter.activeCount > 0,
          label: Text('${_filter.activeCount}'),
          child: Icon(
            Broken.filter,
            size: 19,
            color: _filter.hasFilters
                ? cs.primary
                : cs.onSurface.withValues(alpha: 0.55),
          ),
        ),
      ),
      contentBuilder: (close) => CatalogBulkFilterMenu(
        filter: _filter,
        formats: _formats,
        itemType: widget.source.itemType,
        onChanged: (next) => setState(() => _filter = next),
        onSelectAll: _selectAllRows,
        onClearSelection: _clearSelection,
      ),
    );
  }

  Widget _kebab(ColorScheme cs) {
    final failed = _rows.where((row) => row.error != null).length;
    return AdaptiveOverlayMenu<int>(
      icon: Icon(Broken.more_2, color: cs.onSurfaceVariant),
      menuWidth: 250,
      itemBuilder: (context) => [
        _menuItem(0, Broken.tick_circle, context.l10n.select_all),
        _menuItem(1, Broken.close_circle, context.l10n.media_deselect_all),
        _menuItem(
          2,
          Broken.refresh,
          failed > 0 ? 'Réessayer les $failed en échec' : 'Rafraîchir les formats',
        ),
        _menuItem(
          3,
          _fullscreen ? Broken.maximize_2 : Broken.maximize,
          _fullscreen ? 'Réduire' : 'Plein écran',
        ),
        if (_filter.hasFilters)
          _menuItem(4, Broken.filter, 'Réinitialiser les filtres'),
      ],
      onSelected: (value) {
        switch (value) {
          case 0:
            _selectAllRows();
          case 1:
            _clearSelection();
          case 2:
            _refreshFormats(onlyFailed: failed > 0);
          case 3:
            _toggleFullscreen();
          case 4:
            setState(() => _filter = _filter.withoutFilters());
        }
      },
    );
  }

  PopupMenuItem<int> _menuItem(int value, IconData icon, String label) =>
      PopupMenuItem<int>(
        value: value,
        child: Row(
          children: [
            Icon(icon, size: 18),
            const SizedBox(width: 10),
            Expanded(child: Text(label, overflow: TextOverflow.ellipsis)),
          ],
        ),
      );

  /// Re-asks the extension for the formats of the rows that failed (or of
  /// every row, when nothing failed). Useful after a rate limit or a timeout:
  /// the row stays in the batch instead of having to be re-added.
  void _refreshFormats({required bool onlyFailed}) {
    final targets = onlyFailed
        ? [for (final row in _rows) if (row.error != null) row]
        : [..._rows];
    if (targets.isEmpty) return;
    setState(() {
      for (final row in targets) {
        row.error = null;
        row.resolved = false;
        row.formatsLoading = true;
      }
    });
    unawaited(_resolveAll());
  }

  Widget _header(ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // The box's own mark, at the same size the rest of the app uses
              // for the Watchtower logo.
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.asset(
                    'assets/app_icons/icon.png',
                    width: 40,
                    height: 40,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              // Search opens with the same fade-and-slide the library uses, so
              // the two surfaces answer the icon the same way.
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: SizeTransition(
                      sizeFactor: animation,
                      axis: Axis.horizontal,
                      alignment: Alignment.centerLeft,
                      child: child,
                    ),
                  ),
                  child: _searching
                      ? SeachFormTextField(
                          key: const ValueKey('bulk-search-field'),
                          controller: _searchCtl,
                          onChanged: (value) => setState(
                            () => _filter = _filter.copyWith(query: value),
                          ),
                          onPressed: _closeSearch,
                          onSuffixPressed: () {
                            _searchCtl.clear();
                            setState(() => _filter = _filter.copyWith(query: ''));
                          },
                          filterButton: _filterButton(cs),
                        )
                      : _titleBlock(cs),
                ),
              ),
              if (!_searching)
                IconButton(
                  key: const ValueKey('bulk-search-button'),
                  splashRadius: 20,
                  tooltip: context.l10n.search,
                  onPressed: () => setState(() => _searching = true),
                  icon: const Icon(Broken.search_normal_1),
                ),
              if (!_searching) _filterButton(cs),
              _kebab(cs),
            ],
          ),
          if (_searching)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '${_visibleRows.length} sur ${_rows.length}',
                  style: TextStyle(
                    color: cs.onSurfaceVariant,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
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
                    icon: Broken.medal,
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
                    icon: Broken.arrow_swap_horizontal,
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
                    icon: Broken.global,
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
                    icon: Broken.calendar,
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

  Widget _list(ColorScheme cs) {
    final visible = _visibleRows;
    if (visible.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _rows.isEmpty
                ? context.l10n.media_no_video_selected
                : 'Aucun résultat',
            textAlign: TextAlign.center,
            style: TextStyle(color: cs.onSurfaceVariant),
          ),
        ),
      );
    }
    return ReorderableListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      // The card itself is the long-press handle: the queue order is the
      // download order, so moving an entry up starts it sooner.
      buildDefaultDragHandles: false,
      itemCount: visible.length,
      onReorderItem: _reorderRows,
      itemBuilder: (context, i) {
        final row = visible[i];
        return ReorderableDelayedDragStartListener(
          key: ObjectKey(row),
          index: i,
          child: _swipeableRowCard(row, cs),
        );
      },
    );
  }

  /// Moves a row up or down among the rows currently shown. The order is the
  /// enqueue order, so it is also the order the downloads start in.
  ///
  /// The list may be filtered, so the move is expressed as "put this row where
  /// that one is" rather than as a raw index in [_rows]. `onReorderItem`
  /// already accounts for the removed item.
  void _reorderRows(int oldIndex, int newIndex) {
    final visible = _visibleRows;
    if (oldIndex < 0 || oldIndex >= visible.length) return;
    final row = visible[oldIndex];
    setState(() {
      _rows.remove(row);
      if (newIndex >= visible.length) {
        _rows.add(row);
        return;
      }
      final target = visible[newIndex];
      final at = _rows.indexOf(target);
      _rows.insert(at == -1 ? _rows.length : at, row);
    });
  }

  /// Swipe on a row: right drops the entry from this batch, left keeps that
  /// entry alone (every other row is unselected). Both act without opening the
  /// card, which is what makes a long batch editable.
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
        _soloRow(row);
        return false;
      },
      child: _rowCard(row, cs),
    );
  }

  /// Keeps [row] alone in the batch: the batch is about to be sent, and
  /// "only this one" is the question a long list actually asks. Toggling every
  /// episode of a row was useless — the rows are selected when they arrive.
  void _soloRow(_ResolvedVideo row) {
    setState(() {
      for (final other in _rows) {
        other.selected = other == row ? {...row.visibleIndices} : {};
      }
    });
  }

  Widget _rowSwipeBackground(ColorScheme cs, {required bool remove}) {
    final l10n = context.l10n;
    final color = remove ? mbRed : _kSheetGradient.colors.first;
    final label = remove
        ? l10n.media_remove_from_list
        : 'Seulement celle-ci';
    final icon = remove ? Broken.trash : Broken.star;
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
    final isSeries = row.chapters.length > 1;
    // A [Material] rather than a decorated [Container]: the tile paints its
    // ink on the nearest Material, and a sibling decoration would swallow it.
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: cs.surfaceContainerHigh,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.22)),
        ),
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
          tilePadding: const EdgeInsets.fromLTRB(10, 2, 14, 2),
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          onExpansionChanged: (value) => setState(() => row.expanded = value),
          leading: _cover(row),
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
                  row.formatsLoading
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
              _chapterToolbar(row, cs),
              for (final i in row.visibleIndices.take(row.chapterLimit))
                _chapterRow(row, i, cs),
              if (row.hasHiddenChapters)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => setState(
                      () => row.chapterLimit = row.chapters.length,
                    ),
                    icon: const Icon(Broken.arrow_down, size: 15),
                    label: Text(
                      'Voir les ${row.chapters.length - row.chapterLimit} '
                      'autres',
                    ),
                  ),
                ),
            ],
          ],
          ),
        ),
      ),
    );
  }

  /// Header of the unfolded episode list: how many are kept, plus the two
  /// actions a long list asks for (all/none and the order).
  Widget _chapterToolbar(_ResolvedVideo row, ColorScheme cs) {
    final visible = row.visibleIndices;
    final all = visible.every(row.selected.contains);
    final unit = queuedUnitLabel(
      context.l10n,
      widget.source.itemType,
      row.chapters.length,
    );
    return Row(
      children: [
        Expanded(
          child: Text(
            '${_capitalize(unit)} · '
            '${row.selected.length}/${row.chapters.length}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: cs.onSurface,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        _toolbarButton(
          cs,
          icon: Broken.arrow_swap_horizontal,
          tooltip: 'Inverser l’ordre',
          onTap: () => _reverseChapters(row),
        ),
        _toolbarButton(
          cs,
          icon: all ? Broken.stop : Broken.tick_square,
          tooltip: all ? context.l10n.media_uncheck_all : context.l10n.media_check_all,
          onTap: () => setState(() {
            if (all) {
              row.selected.removeAll(visible);
            } else {
              row.selected.addAll(visible);
            }
          }),
        ),
      ],
    );
  }

  Widget _toolbarButton(
    ColorScheme cs, {
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Icon(icon, size: 17, color: cs.primary),
        ),
      ),
    );
  }

  /// One episode of the unfolded list. Tapping the whole line toggles it: a
  /// 300-row list is read and tapped, not aimed at with a checkbox.
  Widget _chapterRow(_ResolvedVideo row, int index, ColorScheme cs) {
    final checked = row.selected.contains(index);
    final chapter = row.chapters[index];
    final name = chapter.name?.trim().isNotEmpty == true
        ? chapter.name!.trim()
        : context.l10n.media_episode_n(index + 1);
    final meta = [
      if (chapter.duration?.trim().isNotEmpty == true) chapter.duration!.trim(),
      if (chapter.scanlator?.trim().isNotEmpty == true)
        chapter.scanlator!.trim(),
    ].join(' · ');
    return Material(
      color: checked ? cs.primary.withValues(alpha: 0.08) : Colors.transparent,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: () => setState(() {
          if (checked) {
            row.selected.remove(index);
          } else {
            row.selected.add(index);
          }
        }),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(
            children: [
              Icon(
                checked ? Broken.tick_square : Broken.stop,
                size: 17,
                color: checked
                    ? cs.primary
                    : cs.onSurfaceVariant.withValues(alpha: 0.45),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: cs.onSurface,
                    fontSize: 12.5,
                    fontWeight: checked ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
              if (meta.isNotEmpty) ...[
                const SizedBox(width: 8),
                Text(
                  meta,
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 10.5),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Reverses the episode order, keeping the selection attached to the
  /// episodes rather than to their position (manga lists often arrive
  /// newest-first and are queued oldest-first).
  void _reverseChapters(_ResolvedVideo row) {
    setState(() {
      final selectedUrls = <String>{
        for (var i = 0; i < row.chapters.length; i++)
          if (row.selected.contains(i)) _chapterKey(row.chapters[i], i),
      };
      row.chapters = row.chapters.reversed.toList();
      row.seasons = _seasonsOf(row.chapters);
      row.selected = {
        for (var i = 0; i < row.chapters.length; i++)
          if (selectedUrls.contains(_chapterKey(row.chapters[i], i))) i,
      };
    });
  }

  static String _chapterKey(MChapter chapter, int index) =>
      (chapter.url ?? '').trim().isEmpty ? '#$index' : chapter.url!.trim();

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
    // Read from the catalogue page, so it is there before any request.
    final duration = row.duration;
    if (duration != null) {
      final minutes = duration.inMinutes;
      final seconds = duration.inSeconds % 60;
      parts.add(minutes > 0
          ? '$minutes min ${seconds.toString().padLeft(2, '0')}'
          : '${duration.inSeconds} s');
    }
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

  Widget _cover(_ResolvedVideo row) {
    final cs = Theme.of(context).colorScheme;
    final placeholder = Container(
      width: 44,
      height: 60,
      decoration: BoxDecoration(
        color: cs.surface.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Icon(
        _isMangaLike ? Broken.book_1 : Broken.video_play,
        size: 18,
        color: cs.onSurfaceVariant.withValues(alpha: 0.7),
      ),
    );
    final url = bulkCoverUrl(row.item, detail: row.detail);
    if (url == null) return placeholder;
    return ClipRRect(
      borderRadius: BorderRadius.circular(9),
      child: cachedNetworkImage(
        imageUrl: url,
        width: 44,
        height: 60,
        fit: BoxFit.cover,
        headers: widget.imageHeaders ?? ExtensionImageHeaders.of(context),
        sourceId: widget.imageSourceId ?? ExtensionImageHeaders.sourceIdOf(context),
        errorWidget: placeholder,
      ),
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
    if (row.error != null) {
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
    // ready instead of staying greyed out: confirming queues the rows already
    // resolved and hands the rest of the catalogue to the background runner.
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
    this.icon,
  });

  final String label;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T> onChanged;

  /// Marks what the box picks (quality, language, season…), so the four boxes
  /// of the header are told apart at a glance instead of by label only.
  final IconData? icon;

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
          height: 42,
          padding: const EdgeInsets.only(left: 9, right: 8),
          decoration: BoxDecoration(
            color: cs.surface.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.5)),
          ),
          child: Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 15, color: cs.primary),
                const SizedBox(width: 7),
              ],
              Expanded(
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
