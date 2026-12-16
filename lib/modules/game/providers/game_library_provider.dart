import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/modules/library/providers/isar_providers.dart';

/// All game rows, derived from the single library watcher so the Game hub and
/// the Game library tab do not open a second Isar stream.
final gameLibraryProvider = Provider.autoDispose<AsyncValue<List<Manga>>>((ref) {
  return ref.watch(libraryMangaRootProvider).whenData(
    (mangas) => mangas
        .where((manga) => manga.itemType == ItemType.game)
        .toList(growable: false),
  );
});
