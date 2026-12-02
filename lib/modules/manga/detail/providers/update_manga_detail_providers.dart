import 'package:isar_community/isar.dart';
import 'package:watchtower/eval/model/m_bridge.dart';
import 'package:watchtower/main.dart';
import 'package:watchtower/models/chapter.dart';
import 'package:watchtower/models/update.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/services/connectivity_service.dart';
import 'package:watchtower/services/get_detail.dart';
import 'package:watchtower/utils/chapter_recognition.dart';
import 'package:watchtower/utils/extensions/string_extensions.dart';
import 'package:watchtower/utils/fetch_interval.dart';
import 'package:watchtower/modules/more/settings/library/providers/library_settings_provider.dart';
import 'package:watchtower/utils/utils.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
part 'update_manga_detail_providers.g.dart';

@riverpod
Future<dynamic> updateMangaDetail(
  Ref ref, {
  required int? mangaId,
  required bool isInit,
  bool showToast = true,
}) async {
  try {
    final manga = isar.mangas.getSync(mangaId!);
    if (manga == null) return;

    // An empty blob from an import must not shadow the cover URL: the library
    // checks `hasCustomCover`, so clearing it also lets the next cover write
    // land instead of being skipped forever.
    if (manga.customCoverImage != null && manga.customCoverImage!.isEmpty) {
      manga.customCoverImage = null;
    }

    // Library update preferences (Mihon "Mises à jour" section). They only
    // apply to background/library refreshes — opening a title always shows
    // fresh data.
    final autoRefreshMetadata = !isInit
        ? ref.read(libraryAutoRefreshMetadataProvider)
        : true;
    final checkNewCover = !isInit
        ? ref.read(libraryCheckNewCoverProvider)
        : true;
    final markDuplicateRead =
        !isInit && ref.read(libraryMarkDuplicateReadProvider) == 1;

    // Local archives have no remote source to refresh from; bail out before
    // the synchronous backlink load below, which is only needed to reconcile
    // remote chapter lists.
    if (manga.isLocalArchive ?? false) {
      return;
    }

    // Opening a cached title while offline must not fire an extension request
    // that can only time out. The detail page already has everything it needs
    // from Isar; a refresh happens on the next online open.
    if (ConnectivityService.instance.isOffline) {
      return;
    }

    // Read existing chapters through the denormalized `mangaId` index instead
    // of `manga.chapters.loadSync()`. The lazy IsarLinks backlink forces a full
    // synchronous chapter load on the UI isolate (same reason
    // `getChaptersStream` uses `mangaIdEqualTo`); the index query is faster and
    // cannot come back empty when the link was persisted from an unloaded state.
    final existingChapters = isar.chapters
        .where()
        .mangaIdEqualTo(mangaId)
        .findAllSync();

    final source = getSource(
      manga.lang!,
      manga.source!,
      manga.sourceId,
      installedOnly: true,
    );
    if (source == null) return;

    final getManga = await ref.read(
      getDetailProvider(url: manga.link!, source: source).future,
    );

    final genre =
        getManga.genre
            ?.map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList()
            .toSet()
            .toList() ??
        [];

    final imgUrl = getManga.imageUrl.trimmedOrDefault(manga.imageUrl);
    final now = DateTime.now().millisecondsSinceEpoch;

    // Cover/synopsis are only rewritten when the user asked for it, but an
    // entry with no cover at all (common after a Mihon import whose backup had
    // no thumbnail) must still get one: waiting for a setting the user may
    // never enable left the library full of blank cards.
    final hasAnyCover =
        (manga.imageUrl ?? '').trim().isNotEmpty ||
        manga.hasCustomCover ||
        (manga.customCoverFromTracker ?? '').trim().isNotEmpty;
    final needsCover = !hasAnyCover;
    if (checkNewCover || needsCover) {
      manga
        ..imageUrl = imgUrl == null
            ? null
            : imgUrl.startsWith('http')
            ? imgUrl
            : '${source.baseUrl ?? ''}/${imgUrl.getUrlWithoutDomain}'
        ..description =
            getManga.description.trimmedOrDefault(manga.description) ?? "";
    }
    if (autoRefreshMetadata) {
      manga
        ..name = getManga.name.trimmedOrDefault(manga.name)
        ..genre = (genre.isEmpty ? null : genre) ?? manga.genre ?? []
        ..author = getManga.author.trimmedOrDefault(manga.author) ?? ""
        ..artist = getManga.artist.trimmedOrDefault(manga.artist) ?? ""
        ..status = getManga.status == Status.unknown
            ? manga.status
            : getManga.status ?? Status.unknown;
    }
    manga
      ..link = getManga.link.trimmedOrDefault(manga.link)
      ..source = manga.source
      ..lang = manga.lang
      ..itemType = source.itemType
      ..lastUpdate = now
      ..updatedAt = now;

    final chaps = getManga.chapters;

    await isar.writeTxn(() async {
      // Persist updated manga metadata.
      final savedMangaId = await isar.mangas.put(manga);

      if (chaps == null || chaps.isEmpty) return;

      // Reuse the index-backed read from before the transaction; the rows were
      // not touched yet, so it is still valid here.
      final existingByUrl = <String, Chapter>{
        for (final c in existingChapters)
          if (c.url?.isNotEmpty == true) c.url!.trim(): c,
      };

      // Build a chapterNumber -> isRead map so that when a new scanlator covers
      // a chapter the user has already read, the new entry is pre-marked read.
      final recognition = ChapterRecognition();
      final readByNumber = <int, bool>{};
      final existingByNumber = <int>{};
      for (final c in existingChapters) {
        if (c.name == null) continue;
        final num = recognition.parseChapterNumber(manga.name ?? '', c.name!);
        if (num > 0) {
          existingByNumber.add(num);
          readByNumber[num] =
              (readByNumber[num] ?? false) || (c.isRead ?? false);
        }
      }

      final newChapters = <Chapter>[];
      final updatedChapters = <Chapter>[];

      // Iterate ALL chapters from the extension — URL-based deduplication.
      // This is the correct approach: count-based diff breaks when the extension
      // returns chapters in a different order or when the stored count doesn't
      // match (e.g. after a partial save). URL dedup handles all cases correctly.
      for (final chap in chaps) {
        final url = chap.url?.trim();
        if (url == null || url.isEmpty) continue;
        final existing = existingByUrl[url];

        if (existing == null) {
          // New chapter — determine if already read under a different scanlator.
          final chapNum = chap.name != null
              ? recognition.parseChapterNumber(manga.name!, chap.name!)
              : 0;
          final alreadyRead =
              chapNum > 0 &&
              ((readByNumber[chapNum] ?? false) ||
                  // "Marquer un chapitre dupliqué comme lu": a chapter number
                  // already present under another scanlator counts as duplicate.
                  (markDuplicateRead && existingByNumber.contains(chapNum)));

          final newChapter = Chapter(
            name: chap.name!,
            url: url,
            dateUpload: chap.dateUpload == null
                ? now.toString()
                : chap.dateUpload.toString(),
            scanlator: chap.scanlator ?? '',
            mangaId: savedMangaId,
            updatedAt: now,
            isFiller: chap.isFiller,
            thumbnailUrl: chap.thumbnailUrl,
            description: chap.description,
            downloadSize: chap.downloadSize,
            duration: chap.duration,
          )..manga.value = manga;

          if (alreadyRead) {
            newChapter.isRead = alreadyRead;
            newChapter.lastPageRead = "1";
          }

          newChapters.add(newChapter);
        } else {
          // Existing chapter — refresh metadata only.
          // Do NOT call existing.manga.save() — the IsarLink is already stored
          // from the original insertion. Calling save() on an unloaded link
          // would clear the relationship.
          existing
            ..name = chap.name
            ..scanlator = chap.scanlator
            ..updatedAt = now
            ..isFiller = chap.isFiller
            ..thumbnailUrl = chap.thumbnailUrl
            ..description = chap.description
            ..downloadSize = chap.downloadSize
            ..duration = chap.duration;
          updatedChapters.add(existing);
        }
      }

      // Refresh existing rows in one batched write. This used to `await
      // isar.chapters.put(existing)` per chapter inside the transaction: a title
      // with hundreds of chapters issued hundreds of awaited round-trips and
      // was felt as a multi-second freeze on every open.
      if (updatedChapters.isNotEmpty) {
        await isar.chapters.putAll(updatedChapters);
      }

      // Insert new chapters oldest-first (extensions typically return newest-first).
      if (newChapters.isNotEmpty) {
        final hasExisting = existingChapters.isNotEmpty;
        final ordered = newChapters.reversed.toList();

        // Batched write (links included) instead of an awaited
        // `put` + `manga.save()` per chapter: a title that adds thousands of
        // chapters used to issue thousands of round-trips inside this
        // transaction, which is felt as a freeze while opening the detail page.
        //
        // `putAll` and not `putAllSync`: this callback runs inside
        // `await isar.writeTxn()`, whose transaction only lives in the async
        // zone. `putAllSync` needs a synchronous write transaction and threw
        // "Write operations require an explicit transaction", which aborted
        // the whole transaction and left the title with zero chapters (so the
        // watch player had no episode to play).
        await isar.chapters.putAll(ordered);

        // Only create Update entries for genuinely new (unread) chapters, so
        // that pre-read cross-scanlator chapters don't spam the updates feed.
        if (hasExisting) {
          final newUpdates = <Update>[
            for (final chap in ordered)
              if (!(chap.isRead ?? false))
                Update(
                  mangaId: savedMangaId,
                  chapterName: chap.name,
                  date: now.toString(),
                  updatedAt: now,
                )..chapter.value = chap,
          ];
          if (newUpdates.isNotEmpty) {
            await isar.updates.putAll(newUpdates);
          }
        }
      }

      // Calculate fetch interval:
      // median of gaps between recent distinct chapter dates, clamped [1, 28].
      final allChapters = newChapters.isEmpty
          ? existingChapters
          : [...existingChapters, ...newChapters];
      if (allChapters.isNotEmpty) {
        final interval = FetchInterval.calculateInterval(allChapters);
        manga
          ..id = savedMangaId
          ..smartUpdateDays = interval;
        await isar.mangas.put(manga);
      }
    });
  } catch (e, s) {
    if (showToast) {
      botToast('$e\n$s');
    } else {
      rethrow;
    }
  }
}

extension DefaultValueExtension on String? {
  String? trimmedOrDefault(String? defaultValue) {
    if (this?.trim().isNotEmpty ?? false) {
      return this!.trim();
    }
    return defaultValue;
  }
}
