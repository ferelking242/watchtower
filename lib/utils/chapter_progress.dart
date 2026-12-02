import 'package:watchtower/models/manga.dart';

/// Where the reader left a chapter, decoded from `Chapter.lastPageRead`.
///
/// The field holds a page number for manga, a fraction of the text for novels
/// and a position in milliseconds for anime. It is written on every page change
/// and kept after the chapter is marked read, so the detail row can always show
/// the way back. `"1"` is the only ambiguous value: it is page 1, but "mark as
/// read" writes it too, with no position behind it, so it is dropped.
sealed class ChapterProgress {
  const ChapterProgress();

  static ChapterProgress? parse(String? raw, ItemType? itemType) {
    final value = double.tryParse(raw?.trim() ?? '');
    if (value == null) return null;
    return switch (itemType) {
      ItemType.anime || ItemType.short => value <= 0
          ? null
          : ChapterPositionProgress(
              Duration(milliseconds: value.toInt()),
            ),
      ItemType.manga => value <= 1 ? null : ChapterPageProgress(value.toInt()),
      _ => value <= 0 || value >= 1
          ? null
          : ChapterFractionProgress(value),
    };
  }
}

class ChapterPageProgress extends ChapterProgress {
  const ChapterPageProgress(this.page);

  final int page;
}

class ChapterFractionProgress extends ChapterProgress {
  const ChapterFractionProgress(this.fraction);

  final double fraction;
}

class ChapterPositionProgress extends ChapterProgress {
  const ChapterPositionProgress(this.position);

  final Duration position;
}
