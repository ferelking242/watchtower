import 'package:watchtower/modules/manga/reader/tv/tv_reader_prefs.dart';

/// A webtoon split into hundreds of small images still has portrait pages.
/// Aspect ratio alone cannot separate it from a manga scan, so a long chapter
/// that is consistently portrait is treated as a strip.
const int kTvWebtoonMinPages = 32;

/// Picks [TvReaderMode.cinema] for long portrait chapters and
/// [TvReaderMode.spread] otherwise. Kept pure so the TV auto-layout rule can
/// be tested without decoding images.
TvReaderMode detectTvReaderMode({
  required int pageCount,
  required Iterable<double> pageAspects,
}) {
  final aspects = pageAspects
      .where((aspect) => aspect.isFinite && aspect > 0)
      .toList(growable: false);
  if (aspects.isEmpty) return TvReaderMode.spread;
  if (aspects.length == 1) {
    return pageCount >= kTvWebtoonMinPages && aspects.single > 2.0
        ? TvReaderMode.cinema
        : TvReaderMode.spread;
  }

  final portrait = aspects.where((aspect) => aspect > 1.08).length;
  final outliers = aspects.length - portrait;
  // A wide first page is often a cover/banner even on a webtoon; a second
  // landscape page means the chapter is genuinely page-shaped.
  final mostlyPortrait = outliers == 0 || (outliers == 1 && aspects.first <= 1.08);
  if (!mostlyPortrait) return TvReaderMode.spread;

  final average = aspects.reduce((a, b) => a + b) / aspects.length;
  final longChapter = pageCount >= kTvWebtoonMinPages;
  return longChapter || average > 2.2
      ? TvReaderMode.cinema
      : TvReaderMode.spread;
}
