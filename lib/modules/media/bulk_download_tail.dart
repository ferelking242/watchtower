import 'dart:async';
import 'dart:collection';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:watchtower/eval/model/m_chapter.dart';
import 'package:watchtower/eval/model/m_manga.dart';
import 'package:watchtower/models/manga.dart' show ItemType;
import 'package:watchtower/models/source.dart';
import 'package:watchtower/modules/manga/download/providers/download_provider.dart'
    show processDownloadsProvider;
import 'package:watchtower/modules/media/bulk_download_reservations.dart';
import 'package:watchtower/modules/media/bulk_download_plan.dart';
import 'package:watchtower/services/extension_worker_count.dart';
import 'package:watchtower/services/get_detail.dart';
import 'package:watchtower/services/update_notification_service.dart';

/// Finishes a batch that was confirmed before its analysis ended.
///
/// The sheet only hands over the entries it had already resolved; the rest of
/// the catalogue keeps being paginated by its drain and every late entry is
/// resolved here, then queued with the batch choices the user made. It runs off
/// the widget tree, so closing the box (or the app bar) does not cancel it.
class BulkDownloadTail {
  BulkDownloadTail._(this._container, this._source, this._request);

  /// Runners still feeding the download queue. More than one batch can be in
  /// flight (a second sheet opened before the first tail drained).
  static final List<BulkDownloadTail> _runners = [];

  /// Starts (or restarts) the background half of a batch. Returns null when the
  /// batch was already complete.
  static BulkDownloadTail? start({
    required ProviderContainer container,
    required Source source,
    required BulkTailRequest request,
  }) {
    if (request.isEmpty) return null;
    final runner = BulkDownloadTail._(container, source, request);
    // Without a drain nothing else will ever be added: the entries already
    // known are the whole tail.
    if (request.drain == null) runner._drainDone = true;
    _runners.add(runner);
    unawaited(runner._run());
    return runner;
  }

  /// Wakes the running tails after the sheet appended entries to its request.
  static void wake() {
    for (final runner in _runners.toList()) {
      runner._wakeUp();
    }
  }

  /// Tells the runner owning [drain] that it reached the last page. A drain
  /// identifies its batch: two sheets can be draining at the same time.
  static void drainFinished([CatalogueDrain? drain]) {
    for (final runner in _runners.toList()) {
      if (drain == null || identical(runner._request.drain, drain)) {
        runner._markDrainFinished();
      }
    }
  }

  final ProviderContainer _container;
  final Source _source;
  final BulkTailRequest _request;

  final Queue<MManga> _pending = Queue<MManga>();
  Completer<void>? _wake;
  bool _drainDone = false;
  bool _finishedPublished = false;
  int _analysed = 0;
  int _queued = 0;
  int _failed = 0;

  /// Entries already announced in the download manager.
  final Set<String> _reserved = {};

  bool get running => !_drainDone || _pending.isNotEmpty;

  void add(Iterable<MManga> entries) => _absorb(entries);

  /// Queues [entries] for analysis and puts their rows in the download manager
  /// right away, so the batch is visible as a whole instead of growing one
  /// entry at a time as `getDetail` answers.
  void _absorb(Iterable<MManga> entries) {
    final fresh = <MManga>[];
    for (final entry in entries) {
      if (!isBulkDownloadTarget(entry)) continue;
      final link = entry.link?.trim();
      if (link == null || link.isEmpty) continue;
      _pending.add(entry);
      if (_reserved.add(link)) fresh.add(entry);
    }
    if (fresh.isEmpty) return;
    unawaited(reserveBulkRows(_source, fresh));
    _wakeUp();
  }

  void _markDrainFinished() {
    _drainDone = true;
    _wakeUp();
  }

  void _wakeUp() {
    final wake = _wake;
    _wake = null;
    if (wake != null && !wake.isCompleted) wake.complete();
  }

  /// Next entry to resolve, waiting for the drain (or for the sheet) when the
  /// known ones are exhausted. Null means the batch is over.
  Future<MManga?> _next() async {
    while (true) {
      // Pages the drain appended after the hand-off live on the request.
      if (_request.pending.isNotEmpty) {
        final fresh = _request.pending.toList();
        _request.pending.clear();
        _absorb(fresh);
      }
      if (_pending.isNotEmpty) return _pending.removeFirst();
      if (_drainDone) return null;
      // Shared by every idle worker: overwriting it would strand the others.
      _wake ??= Completer<void>();
      await _wake!.future;
    }
  }

  Future<void> _run() async {
    final lanes = getRecommendedExtensionWorkerCount().clamp(1, 4).toInt();
    await Future.wait([for (var i = 0; i < lanes; i++) _worker()]);
    await _publish(finished: true);
    _runners.remove(this);
  }

  Future<void> _worker() async {
    while (true) {
      final item = await _next();
      if (item == null) return;
      final plan = await _resolve(item);
      if (plan == null) {
        dropBulkReservation(_source, item);
        _analysed++;
        _failed++;
        unawaited(_publish());
        continue;
      }
      final enqueue = _request.enqueue;
      if (enqueue == null) return;
      try {
        final result = await enqueue(plan);
        _queued += result.queued;
        _failed += result.failed;
        // The downloads the sheet queued are already running; this starts the
        // late ones as they land instead of waiting for the batch to end.
        _container.read(processDownloadsProvider());
      } catch (_) {
        _failed += plan.chapters.length;
      }
      _analysed++;
      unawaited(_publish());
    }
  }

  /// One extension call at most: a series (or a manga) needs its episode list,
  /// a single-video entry already carries everything the queue needs.
  Future<BulkDownloadItem?> _resolve(MManga item) async {
    final url = item.link?.trim();
    if (url == null || url.isEmpty) return null;
    final fromCatalogue = [
      for (final chapter in item.chapters ?? const <MChapter>[])
        if ((chapter.url ?? '').trim().isNotEmpty) chapter,
    ];
    var detail = item;
    var chapters = fromCatalogue;
    if (chapters.isEmpty && _singleVideoEntry) {
      // A video entry is its own episode: no request at all.
      chapters = [MChapter(name: item.name ?? url, url: url)];
    } else if (chapters.isEmpty) {
      final fetched = await _container.read(
        getDetailProvider(url: url, source: _source).future,
      );
      detail = fetched;
      chapters = [
        for (final chapter in fetched.chapters ?? const <MChapter>[])
          if ((chapter.url ?? '').trim().isNotEmpty) chapter,
      ];
      if (chapters.isEmpty) return null;
    }
    return BulkDownloadItem(
      item: item,
      detail: detail,
      chapters: chapters,
      quality: _request.quality,
      language: _request.language,
      fallback: _request.fallback,
    );
  }

  /// A video (or an episode) page is the stream page itself; only manga,
  /// novels, music and games need their children listed first.
  bool get _singleVideoEntry => switch (_source.itemType) {
    ItemType.manga || ItemType.novel || ItemType.music || ItemType.game =>
      false,
    _ => true,
  };

  /// Keeps the queue card honest: it says how much of the batch is still being
  /// analysed, and stops once the last entry has been queued.
  Future<void> _publish({bool finished = false}) async {
    if (finished) {
      if (_finishedPublished) return;
      _finishedPublished = true;
    }
    await WatchtowerNotificationService.instance.showBulkAnalysisProgress(
      analysed: _analysed,
      queued: _queued,
      failed: _failed,
      total: _analysed + _pending.length,
      finished: finished,
    );
  }
}
