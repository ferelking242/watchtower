import 'package:watchtower/eval/model/m_chapter.dart';
import 'package:watchtower/eval/model/m_manga.dart';
import 'package:watchtower/utils/cover_url.dart';

/// Artwork of a catalogue entry, in the order the app can actually use it.
///
/// Extensions are inconsistent: a video entry publishes `imageUrl`, a manga
/// entry often publishes nothing there and only carries the picture on its
/// `previewUrl`, on the detail record, or on its first chapter thumbnail — and
/// half of them answer a protocol-relative or root-relative path, which a
/// network image cannot fetch. Returning null (rather than a broken URL) lets
/// the row draw its placeholder instead of a grey box.
String? bulkCoverUrl(MManga item, {MManga? detail}) {
  final candidates = <String?>[
    item.imageUrl,
    item.previewUrl,
    detail?.imageUrl,
    detail?.previewUrl,
    for (final chapter in [...?detail?.chapters, ...?item.chapters])
      chapter.thumbnailUrl,
  ];
  for (final candidate in candidates) {
    final url = absoluteCoverUrl(candidate, base: item.link ?? detail?.link);
    if (url != null) return normalizeCoverUrl(url);
  }
  return null;
}

/// Makes [candidate] fetchable: trims it, repairs the `&amp;` an extension can
/// leave in a scraped attribute, and resolves protocol- or root-relative paths
/// against [base]. Returns null when nothing usable is left.
String? absoluteCoverUrl(String? candidate, {String? base}) {
  var url = candidate?.trim();
  if (url == null || url.isEmpty) return null;
  url = url.replaceAll('&amp;', '&').replaceAll(RegExp(r'\s+'), '');
  if (url.isEmpty) return null;
  if (url.startsWith('//')) return 'https:$url';
  final parsed = Uri.tryParse(url);
  if (parsed == null) return null;
  if (parsed.hasScheme) {
    return parsed.scheme == 'http' || parsed.scheme == 'https' ? url : null;
  }
  final host = Uri.tryParse(base?.trim() ?? '');
  if (host == null || !host.hasScheme || host.host.isEmpty) return null;
  return host.resolveUri(parsed).toString();
}

/// Thumbnail of one chapter, or null when it publishes none.
String? chapterThumbnail(MChapter chapter) =>
    absoluteCoverUrl(chapter.thumbnailUrl);
