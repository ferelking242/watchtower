import 'package:watchtower/models/chapter.dart';

/// Chapter labels: the number shown on a queue row and the natural order used
/// to sort and dispatch a series.
///
/// Lives outside the download-queue module because the storage layer needs the
/// same fallback: a chapter with a blank name must be written under the label
/// the queue displays (`Chapter 25`), never under an opaque id.

/// Natural (human) ordering of two chapter/episode labels.
///
/// Compares the first number found in each label numerically so `Chapitre 2`
/// sorts before `Chapitre 10`, and falls back to a case-insensitive string
/// comparison when a label carries no number. Downloads are dispatched in
/// ascending order, so a freshly queued manga starts at chapter 1 instead of
/// whichever row Isar happens to return first.
///
/// The pattern is a top-level `final`: this is the comparator of a sort, so it
/// runs O(n log n) times and used to recompile the RegExp on every comparison.
final _chapterNumberPattern = RegExp(r'\d+(?:[.,]\d+)?');

int compareChapterLabels(String? a, String? b) {
  final left = (a ?? '').trim();
  final right = (b ?? '').trim();
  if (left.isEmpty && right.isEmpty) return 0;
  if (left.isEmpty) return 1;
  if (right.isEmpty) return -1;
  final leftNumber = double.tryParse(
    _chapterNumberPattern.firstMatch(left)?.group(0)?.replaceAll(',', '.') ??
        '',
  );
  final rightNumber = double.tryParse(
    _chapterNumberPattern.firstMatch(right)?.group(0)?.replaceAll(',', '.') ??
        '',
  );
  if (leftNumber != null && rightNumber != null) {
    final byNumber = leftNumber.compareTo(rightNumber);
    if (byNumber != 0) return byNumber;
  } else if (leftNumber != null) {
    return -1;
  } else if (rightNumber != null) {
    return 1;
  }
  return left.toLowerCase().compareTo(right.toLowerCase());
}

/// Extracts a chapter number from a URL such as `/manga/slug/chapter-25`.
final _chapterNumberInUrl = RegExp(
  r'(?:^|[/_-])(?:chapter|chapitre|chap|episode|ep)[-_ ]?(\d+(?:[.,]\d+)?)',
  caseSensitive: false,
);
final _bareNumberSegment = RegExp(r'^(\d+(?:[.,]\d+)?)(?:\.[a-z]{2,5})?$');

/// Human label for a chapter row.
///
/// Legacy rows can carry a blank name (Harimanga chapters stored before its
/// 2026 migration), which left the queue showing a generic "Chapitre" with no
/// number. The chapter URL still ends in `chapter-25`, so derive the number
/// from it instead of dropping the label.
String? chapterDisplayName(Chapter? chapter) {
  final name = chapter?.name?.trim();
  if (name != null && name.isNotEmpty) return name;
  final url = chapter?.url?.trim();
  if (url != null && url.isNotEmpty) {
    final match = _chapterNumberInUrl.firstMatch(url);
    // Only a bare numeric last segment (`/manga/slug/25`) is safe as a
    // fallback: an opaque id that merely ends in digits is not a chapter
    // number, and guessing one would label the row with a wrong value.
    final segments = Uri.tryParse(url)?.pathSegments ?? const <String>[];
    final segment = segments.isEmpty ? '' : segments.last;
    final number =
        match?.group(1) ?? _bareNumberSegment.firstMatch(segment)?.group(1);
    if (number != null && number.isNotEmpty) {
      return 'Chapter ${number.replaceAll(',', '.')}';
    }
  }
  return null;
}

/// Ascending chapter order, stable for equal labels.
///
/// The queue renders its children in this order and the scheduler dispatches
/// them in the same order, so a batch always starts at the row the user sees at
/// the top instead of an arbitrary storage position.
List<T> sortedByChapterOrder<T>(List<T> items, String? Function(T) labelOf) {
  final indexed = <(int, T)>[
    for (var i = 0; i < items.length; i++) (i, items[i]),
  ];
  indexed.sort((a, b) {
    final byLabel = compareChapterLabels(labelOf(a.$2), labelOf(b.$2));
    return byLabel != 0 ? byLabel : a.$1.compareTo(b.$1);
  });
  return [for (final entry in indexed) entry.$2];
}
