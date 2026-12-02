import 'package:watchtower/services/download_manager/download_size.dart';

class MangaChapterProgress {
  const MangaChapterProgress({
    required this.completedPages,
    required this.totalPages,
    required this.value,
    required this.isDeterminate,
  });

  final int completedPages;
  final int totalPages;
  final double value;
  final bool isDeterminate;
}

MangaChapterProgress mangaChapterProgress({
  required int? storedCompleted,
  required int? storedTotal,
  required bool isComplete,
  int? liveCompleted,
  int? liveTotal,
}) {
  // A byte count or a stale counter can leak into the persisted page counters
  // (an old manga row stored `succeeded/total` in bytes), which surfaced as an
  // impossible "1/1048576 pages" — a million. Drop anything that cannot be a
  // real page count before it reaches the UI.
  final trustedStoredTotal = trustedMangaPageCount(storedTotal);
  final trustedLiveTotal = trustedMangaPageCount(liveTotal);
  // Never let the denominator shrink: the page scan and the persisted counter
  // can disagree by a page between ticks, and switching between them made the
  // bar jump backwards. Keep the largest trusted total.
  final storedOrZero = trustedStoredTotal ?? 0;
  final liveOrZero = trustedLiveTotal ?? 0;
  final rawTotal = liveOrZero > storedOrZero ? liveOrZero : storedOrZero;
  final total = rawTotal > 0 ? rawTotal : 1;

  if (isComplete) {
    return MangaChapterProgress(
      completedPages: total,
      totalPages: total,
      value: 1,
      isDeterminate: total > 1,
    );
  }

  if (total <= 1) {
    return MangaChapterProgress(
      completedPages: 0,
      totalPages: total,
      value: 0,
      isDeterminate: false,
    );
  }

  // Same rule for the numerator: the live counter is fresher, but a persisted
  // counter can already be ahead of it after a resume. Taking the maximum keeps
  // the bar from stepping back when the two sources alternate.
  final liveCandidate = liveCompleted ?? -1;
  final storedCandidate = storedCompleted ?? -1;
  final candidate = liveCandidate > storedCandidate
      ? liveCandidate
      : storedCandidate;
  final completed = candidate >= 0 && candidate <= total ? candidate : 0;

  return MangaChapterProgress(
    completedPages: completed,
    totalPages: total,
    value: completed / total,
    isDeterminate: true,
  );
}

/// Mean of [fractions] where every item counts equally.
///
/// This is the fallback used when a page/byte denominator is still missing for
/// some items (a chapter queued behind the active one has no page count yet).
/// Returning `null` in that case made the series header sweep left→right for
/// the whole batch, so a batch of 30 chapters never showed progress. Counting
/// items equally is coarser than page weighting but always honest: 0 finished
/// chapters *is* 0% of the series.
double? equalWeightedProgress(Iterable<double> fractions) {
  final values = fractions.toList(growable: false);
  if (values.isEmpty) return null;
  final sum = values.fold<double>(
    0,
    (total, value) => total + value.clamp(0.0, 1.0),
  );
  return (sum / values.length).clamp(0.0, 1.0).toDouble();
}

double? mangaSeriesProgress(Iterable<MangaChapterProgress> chapters) {
  final values = chapters.toList(growable: false);
  if (values.isEmpty) return null;

  // Equal chapter weighting is the only formula that never steps backwards.
  // Page weighting divides by a denominator that grows the moment a queued
  // chapter finally reports its page count, which made the header jump from
  // 50% to 9% mid-batch. Every chapter's own fraction only grows, so their mean
  // only grows too.
  if (!values.any((chapter) => chapter.isDeterminate)) return null;
  return equalWeightedProgress(values.map((chapter) => chapter.value));
}

/// Whether a queue row must animate an indeterminate bar.
///
/// A known denominator always wins. A row that is still preparing (page scan,
/// metadata fetch) but already knows its page or byte total keeps showing that
/// percentage instead of sweeping — otherwise a resumed chapter, whose stored
/// counters are restored before the scan, would animate left→right for the
/// whole scan and look stuck.
bool queueProgressIsIndeterminate({
  required bool hasDeterminateFraction,
  required bool isRetrievingMetadata,
  required bool isPreparing,
  required bool isMangaTransferWithoutTotal,
  required bool isByteTransferWithoutTotal,
}) {
  if (hasDeterminateFraction) return false;
  return isRetrievingMetadata ||
      isPreparing ||
      isMangaTransferWithoutTotal ||
      isByteTransferWithoutTotal;
}
