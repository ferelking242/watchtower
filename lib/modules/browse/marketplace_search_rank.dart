import 'package:watchtower/utils/intelligent_search.dart';

/// Relevance of one catalogue entry for a marketplace query, or -1 when the
/// entry does not match at all.
///
/// The index arrives in repository order, so filtering alone leaves whatever
/// the repository listed first at the top of the results: searching "xvideo"
/// put Éporner (an earlier entry, matched on its language or site URL) above
/// the extension actually named Xvideos. The score ranks by *where* the query
/// hits, so a name hit always outranks a metadata hit.
///
/// Both sides are folded with [normalizeTitle], which lower-cases and strips
/// diacritics: "eporner" now finds "Éporner".
int extensionSearchScore({
  required String normalizedQuery,
  required String name,
  String? lang,
  String? siteUrl,
}) {
  if (normalizedQuery.isEmpty) return -1;
  final foldedName = normalizeTitle(name);
  if (foldedName == normalizedQuery) return 0;
  if (foldedName.startsWith(normalizedQuery)) return 1;
  if (foldedName.contains(' $normalizedQuery')) return 2;
  if (foldedName.contains(normalizedQuery)) return 3;
  if (normalizeTitle(lang ?? '').contains(normalizedQuery)) return 4;
  if ((siteUrl ?? '').toLowerCase().contains(normalizedQuery)) return 5;
  return -1;
}
