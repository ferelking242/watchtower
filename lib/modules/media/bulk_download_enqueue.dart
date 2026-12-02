import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:isar_community/isar.dart';
import 'package:watchtower/eval/model/m_chapter.dart';
import 'package:watchtower/main.dart' show isar;
import 'package:watchtower/models/chapter.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/models/source.dart';
import 'package:watchtower/modules/more/settings/downloads/providers/downloads_state_provider.dart';
import 'package:watchtower/modules/manga/download/providers/download_provider.dart';
import 'package:watchtower/modules/media/bulk_download_plan.dart';

/// Récupère les vidéos d'un item (getDetail), crée l'entrée Isar
/// (même chemin que la route « personnes ») et met chaque chapitre en file.
///
/// [plan] porte la qualité/langue choisies dans le sheet et le sous-ensemble
/// d'épisodes retenus ; une qualité sélectionnée est mémorisée via
/// [chapterPreferredQuality] pour que le moteur télécharge réellement la
/// bonne résolution (avec repli supérieure/inférieure si demandé).
Future<({int queued, int failed})> enqueueBulkItem(
ProviderContainer container,
Source source,
BulkDownloadItem plan,
) async {
  final item = plan.item;
  final url = item.link!.trim();
  final detail = plan.detail;
  // Point lookup instead of scanning every manga of the source: a bulk run
  // can enqueue hundreds of items back to back.
  Manga? existing;
  try {
    existing = isar.mangas
        .filter()
        .sourceIdEqualTo(source.id)
        .and()
        .linkEqualTo(url)
        .findFirstSync();
  } catch (_) {
    // A corrupt row must not abort the whole batch.
    existing = null;
  }
  final name = item.name?.trim().isNotEmpty == true
      ? item.name!.trim()
      : (detail.name ?? url);
  final loaded =
      existing ??
      Manga(
        source: source.name ?? '',
        author: detail.author ?? '',
        artist: detail.artist ?? '',
        genre: detail.genre ?? item.genre,
        imageUrl: detail.imageUrl ?? item.imageUrl,
        lang: source.lang ?? '',
        link: url,
        name: name,
        status: Status.unknown,
        description: detail.description ?? '',
        sourceId: source.id,
        itemType: source.itemType,
        isManga: source.itemType == ItemType.manga,
      );
  final existingChapters = loaded.id == Isar.autoIncrement
      ? <Chapter>[]
      : isar.chapters.where().mangaIdEqualTo(loaded.id).findAllSync();
  final chaptersByUrl = <String, Chapter>{
    for (final chapter in existingChapters)
      if (chapter.url?.trim().isNotEmpty == true)
        chapter.url!.trim(): chapter,
  };
  final selectedUrls = {
    for (final video in plan.chapters)
      if (video.url?.trim().isNotEmpty == true) video.url!.trim(),
  };
  final resolvedUrls = <String>{};
  final queue = <Chapter>[];
  isar.writeTxnSync(() {
    loaded.id = isar.mangas.putSync(loaded);
    for (final video in detail.chapters ?? const <MChapter>[]) {
      final videoUrl = video.url?.trim();
      if (videoUrl == null || videoUrl.isEmpty) continue;
      if (selectedUrls.isNotEmpty && !selectedUrls.contains(videoUrl)) {
        continue;
      }
      if (!resolvedUrls.add(videoUrl)) continue;
      final chapter =
          chaptersByUrl[videoUrl] ??
          Chapter(
            mangaId: loaded.id,
            name: video.name?.trim().isNotEmpty == true
                ? video.name!.trim()
                : videoUrl,
            url: videoUrl,
            thumbnailUrl: video.thumbnailUrl ?? loaded.imageUrl,
            dateUpload: video.dateUpload,
            scanlator: video.scanlator,
          );
      chapter.manga.value = loaded;
      chapter.id = isar.chapters.putSync(chapter);
      queue.add(chapter);
    }
  });
  final notResolved = (plan.chapters.length - queue.length)
      .clamp(0, plan.chapters.length)
      .toInt();
  if (queue.isEmpty) return (queued: 0, failed: plan.chapters.length);
  final quality = plan.quality;
  final language = plan.language;
  final fallback = plan.fallback;
  var queued = 0;
  var failed = notResolved;
  for (final chapter in queue) {
    if (chapter.id != null) {
      if (quality != null) {
        chapterPreferredQuality[chapter.id!] = quality;
        chapterPreferredQualityFallback[chapter.id!] = fallback;
      }
      if (language != null) {
        chapterPreferredLang[chapter.id!] = language;
      }
    }
    try {
      await container.read(addDownloadToQueueProvider(chapter: chapter).future);
      if (chapter.id != null) {
        container
            .read(downloadQueueStateProvider.notifier)
            .setPaused(chapter.id!, false);
      }
      queued++;
    } catch (_) {
      failed++;
    }
  }
  return (queued: queued, failed: failed);
}
