import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:watchtower/eval/model/m_chapter.dart';
import 'package:watchtower/eval/model/m_manga.dart';
import 'package:watchtower/modules/manga/download/providers/download_provider.dart'
    show QualityFallback;
import 'package:watchtower/modules/media/widgets/bulk_download_formats.dart';
import 'package:watchtower/modules/watch/home/extension_collection_route.dart';
import 'package:watchtower/services/isolate_service.dart';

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
  const BulkDownloadPlan({required this.items, this.tail});

  final List<BulkDownloadItem> items;

  /// The part of the batch that was still being analysed when the user
  /// confirmed. Null when everything was resolved: the caller then has nothing
  /// left to watch.
  final BulkTailRequest? tail;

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


/// What a batch still has to analyse after the sheet closed.
///
/// Confirming a 300-entry batch after 12 rows were analysed used to drop the
/// other 288 on the floor: the sheet stopped its drain and its resolution loop
/// with it. The request carries both halves — the entries already known but
/// unresolved, and the drain still paginating — so a background runner can
/// finish the batch and enqueue it while the downloads already started.
class BulkTailRequest {
  BulkTailRequest({
    required this.pending,
    this.drain,
    this.quality,
    this.language,
    this.fallback = QualityFallback.exact,
    this.enqueue,
  });

  /// Entries known but never resolved when the sheet closed. The drain keeps
  /// appending to this list after the hand-off.
  final List<MManga> pending;

  /// Still paginating when the sheet closed.
  final CatalogueDrain? drain;

  /// Batch choices the user made, applied to every late entry.
  final String? quality;
  final String? language;
  final QualityFallback fallback;

  /// Set by the caller: how one resolved entry joins the download queue.
  /// Injected instead of imported so this file stays free of the queue.
  Future<({int queued, int failed})> Function(BulkDownloadItem item)? enqueue;

  bool get isEmpty => pending.isEmpty && drain == null;
}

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

  /// Where each fresh page goes. Swapped when the sheet hands the drain over to
  /// a [BulkTailRequest], so the pages keep flowing to the background runner.
  void Function(List<MManga> fresh, int pages)? onPage;

  /// Row cap for the "Télécharger N" entries; null means every entry.
  final int? limit;
  final int maxStalls;

  /// Downloadable entries collected so far, deduplicated by link.
  final List<MManga> items = [];

  /// Pages fetched so far, including the ones that added nothing.
  int pages = 0;

  bool _stopped = false;
  bool _finished = false;

  bool get stopped => _stopped;

  /// True once [run] returned: the catalogue has no more pages for us.
  bool get finished => _finished;

  void stop() => _stopped = true;

  Future<void> run() async {
    try {
      await _drainPages();
    } finally {
      _finished = true;
    }
  }

  Future<void> _drainPages() async {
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
