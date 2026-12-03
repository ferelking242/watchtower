import 'package:isar_community/isar.dart';
import 'package:watchtower/main.dart';
import 'package:watchtower/models/catalog_taxonomy.dart';
import 'package:watchtower/models/history.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/services/marketplace_taste_profile.dart';

/// Rows read from the library and the history.
///
/// Both are bounded: the profile needs a taste, not a census, and the
/// Marketplace opens on every visit, so a full-library scan would be paid over
/// and over for a ranking that is identical past a few hundred rows.
const int kTasteLibraryRows = 400;
const int kTasteHistoryRows = 200;

/// Builds the "recommended for you" profile from what is already on the device.
///
/// Three signals, strongest last:
///  * library rows — what the user keeps, weighted up when favourited;
///  * history — what the user actually opened, which is a better signal than a
///    row added once and never read;
///  * installed sources — passed in by the caller, which already knows them.
///
/// Never throws: a closed database or a query error degrades to a profile built
/// from the installed sources alone, and an empty profile simply hides the
/// section. The Marketplace must not fail to open because a recommendation
/// could not be computed.
Future<MarketplaceTasteProfile> loadMarketplaceTasteProfile({
  List<TasteSeed> installedSeeds = const [],
}) async {
  final seeds = <TasteSeed>[...installedSeeds];
  try {
    if (!isar.isOpen) return MarketplaceTasteProfile.build(seeds);

    // Ids are auto-increment, so the highest ids are the newest rows; sorting
    // in Dart avoids needing an index on `dateAdded`.
    final library = (await isar.mangas
            .where()
            .idGreaterThan(0)
            .limit(kTasteLibraryRows)
            .findAll())
        .toList();
    final history = (await isar.historys
            .where()
            .idGreaterThan(0)
            .limit(kTasteHistoryRows)
            .findAll())
        .toList();

    final opened = <int>{
      for (final row in history)
        if (row.mangaId != null) row.mangaId!,
    };

    for (final row in library) {
      final weight =
          1 +
          (row.favorite == true ? 2 : 0) +
          (row.id != null && opened.contains(row.id) ? 2 : 0);
      seeds.add(
        TasteSeed(
          itemType: row.itemType.index,
          tags: tasteTagsForLibraryRow(row),
          language: row.lang,
          weight: weight,
        ),
      );
    }
  } catch (_) {
    // A recommendation is a nice-to-have; the page renders without it.
  }
  return MarketplaceTasteProfile.build(seeds);
}

/// Catalogue tags for a library row: its medium, plus every genre the
/// catalogue vocabulary recognises.
///
/// Sources spell genres freely ("Slice of Life", "Sci-Fi", "Webtoon "), so they
/// are normalised before matching: a genre the vocabulary does not know is
/// dropped rather than silently scoring nothing.
List<String> tasteTagsForLibraryRow(Manga row) {
  final tags = <String>[];
  final medium = CatalogTaxonomy.mediumFor(row.itemType.index);
  if (medium != null) tags.add(medium);
  for (final genre in row.genre ?? const <String>[]) {
    final tag = _normaliseGenre(genre);
    if (tag != null) tags.add(tag);
  }
  return tags;
}

String? _normaliseGenre(String genre) {
  final normalised = genre
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[\s_]+'), '-')
      .replaceAll(RegExp(r'[^a-z0-9-]'), '');
  if (normalised.isEmpty) return null;
  if (!CatalogTaxonomy.isKnownTag(normalised)) return null;
  return normalised;
}
