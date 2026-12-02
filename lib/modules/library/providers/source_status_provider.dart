import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:isar_community/isar.dart';
import 'package:watchtower/main.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/models/source.dart';

/// Keys of the extensions that can actually serve requests right now.
///
/// A library row is "dead" when its provider is not in this set: the
/// extension was uninstalled, disabled, or marked obsolete. The library uses
/// it to show a badge instead of silently failing every update.
final installedSourceKeysProvider = StreamProvider<Set<String>>((ref) {
  return isar.sources.where().watch(fireImmediately: true).map((sources) {
    return {
      for (final source in sources)
        if ((source.isActive ?? false) &&
            (source.isAdded ?? false) &&
            !(source.isObsolete ?? false)) ...[
          if (source.id != null) 'id:${source.id}',
          sourceNameKey(source.lang, source.name),
        ],
    };
  });
});

String sourceNameKey(String? lang, String? name) =>
    'name:${(lang ?? '').toLowerCase()}|${(name ?? '').toLowerCase()}';

Iterable<String> mangaSourceKeys(Manga manga) sync* {
  if (manga.sourceId != null) yield 'id:${manga.sourceId}';
  yield sourceNameKey(manga.lang, manga.source);
}

bool isDeadSource(Manga manga, Set<String>? installedKeys) {
  if (!manga.hasRealProvider || installedKeys == null) return false;
  return !mangaSourceKeys(manga).any(installedKeys.contains);
}
