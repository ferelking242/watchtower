import 'package:flutter/material.dart';
import 'package:watchtower/main.dart';
import 'package:watchtower/models/chapter.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/models/settings.dart';
import 'package:watchtower/modules/manga/detail/providers/state_providers.dart';
import 'package:watchtower/modules/manga/reader/providers/reader_controller_provider.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:watchtower/utils/constant.dart';
import 'package:watchtower/utils/isar_batch.dart';
part 'library_state_provider.g.dart';

@riverpod
class LibraryDisplayTypeState extends _$LibraryDisplayTypeState {
  @override
  DisplayType build({required ItemType itemType, required Settings settings}) {
    switch (itemType) {
      case ItemType.manga:
        return settings.displayType;
      case ItemType.anime:
      case ItemType.short:
        return settings.animeDisplayType;
      default:
        return settings.novelDisplayType;
    }
  }

  String getLibraryDisplayTypeName(
    DisplayType displayType,
    BuildContext context,
  ) {
    final l10n = context.l10n;
    return switch (displayType) {
      DisplayType.compactGrid => l10n.compact_grid,
      DisplayType.comfortableGrid => l10n.comfortable_grid,
      DisplayType.coverOnlyGrid => l10n.cover_only_grid,
      _ => l10n.list,
    };
  }

  void setLibraryDisplayType(DisplayType displayType) {
    Settings appSettings = Settings();

    state = displayType;

    switch (itemType) {
      case ItemType.manga:
        appSettings = settings..displayType = displayType;
        break;
      case ItemType.anime:
      case ItemType.short:
        appSettings = settings..animeDisplayType = displayType;
        break;
      default:
        appSettings = settings..novelDisplayType = displayType;
    }

    isar.writeTxnSync(() {
      isar.settings.putSync(
        appSettings..updatedAt = DateTime.now().millisecondsSinceEpoch,
      );
    });
  }
}

@riverpod
class LibraryGridSizeState extends _$LibraryGridSizeState {
  @override
  int? build({required ItemType itemType}) {
    switch (itemType) {
      case ItemType.manga:
        return settings.mangaGridSize;
      case ItemType.anime:
      case ItemType.short:
        return settings.animeGridSize;
      default:
        return settings.novelGridSize;
    }
  }

  Settings get settings {
    return (isar.settings.getSync(kSettingsId) ?? Settings());
  }

  void set(int? value, {bool end = false}) {
    Settings appSettings = Settings();

    state = value;
    if (end) {
      switch (itemType) {
        case ItemType.manga:
          appSettings = settings..mangaGridSize = value;
          break;
        case ItemType.anime:
        case ItemType.short:
          appSettings = settings..animeGridSize = value;
          break;
        default:
          appSettings = settings..novelGridSize = value;
      }

      isar.writeTxnSync(() {
        isar.settings.putSync(
          appSettings..updatedAt = DateTime.now().millisecondsSinceEpoch,
        );
      });
    }
  }
}

@riverpod
class MangaFilterDownloadedState extends _$MangaFilterDownloadedState {
  @override
  int build({
    required List<Manga> mangaList,
    required ItemType itemType,
    required Settings settings,
  }) {
    state = getType();
    return getType();
  }

  int getType() {
    switch (itemType) {
      case ItemType.manga:
        return settings.libraryFilterMangasDownloadType!;
      case ItemType.anime:
      case ItemType.short:
        return settings.libraryFilterAnimeDownloadType!;
      default:
        return settings.libraryFilterNovelDownloadType ?? 0;
    }
  }

  void setType(int type) {
    Settings appSettings = Settings();
    switch (itemType) {
      case ItemType.manga:
        appSettings = settings..libraryFilterMangasDownloadType = type;
        break;
      case ItemType.anime:
      case ItemType.short:
        appSettings = settings..libraryFilterAnimeDownloadType = type;
        break;
      default:
        appSettings = settings..libraryFilterNovelDownloadType = type;
    }
    isar.writeTxnSync(() {
      isar.settings.putSync(
        appSettings..updatedAt = DateTime.now().millisecondsSinceEpoch,
      );
    });
    state = type;
  }

  void update() {
    if (state == 0) {
      setType(1);
    } else if (state == 1) {
      setType(2);
    } else {
      setType(0);
    }
  }
}

@riverpod
class MangaFilterUnreadState extends _$MangaFilterUnreadState {
  @override
  int build({
    required List<Manga> mangaList,
    required ItemType itemType,
    required Settings settings,
  }) {
    state = getType();
    return getType();
  }

  int getType() {
    switch (itemType) {
      case ItemType.manga:
        return settings.libraryFilterMangasUnreadType!;
      case ItemType.anime:
      case ItemType.short:
        return settings.libraryFilterAnimeUnreadType!;
      default:
        return settings.libraryFilterNovelUnreadType ?? 0;
    }
  }

  void setType(int type) {
    Settings appSettings = Settings();
    switch (itemType) {
      case ItemType.manga:
        appSettings = settings..libraryFilterMangasUnreadType = type;
        break;
      case ItemType.anime:
      case ItemType.short:
        appSettings = settings..libraryFilterAnimeUnreadType = type;
        break;
      default:
        appSettings = settings..libraryFilterNovelUnreadType = type;
    }
    isar.writeTxnSync(() {
      isar.settings.putSync(
        appSettings..updatedAt = DateTime.now().millisecondsSinceEpoch,
      );
    });
    state = type;
  }

  List<Manga> getData() => _filterByRead(getType());

  /// Applies the tri-state isRead filter to the whole library.
  ///
  /// Chapters come from one batched query instead of `element.chapters`: that
  /// backlink is lazy, so reading it per entry ran one synchronous Isar query
  /// per library item on the UI isolate — the multi-second freeze felt after
  /// tapping a filter button.
  List<Manga> _filterByRead(int type) {
    if (type == 0) return mangaList;
    final chaptersByManga = loadChaptersByMangaIds(mangaList.map((e) => e.id));
    return mangaList.where((element) {
      final chapters = element.id == null
          ? const <Chapter>[]
          : (chaptersByManga[element.id] ?? const <Chapter>[]);
      if (type == 1) return chapters.any((chap) => !(chap.isRead ?? false));
      return chapters.every((chap) => chap.isRead ?? false);
    }).toList();
  }

  List<Manga> update() {
    final next = state == 0
        ? 1
        : state == 1
        ? 2
        : 0;
    final data = _filterByRead(next);
    setType(next);
    return data;
  }
}

@riverpod
class MangaFilterStartedState extends _$MangaFilterStartedState {
  @override
  int build({
    required List<Manga> mangaList,
    required ItemType itemType,
    required Settings settings,
  }) {
    state = getType();
    return getType();
  }

  int getType() {
    switch (itemType) {
      case ItemType.manga:
        return settings.libraryFilterMangasStartedType!;
      case ItemType.anime:
      case ItemType.short:
        return settings.libraryFilterAnimeStartedType!;
      default:
        return settings.libraryFilterNovelStartedType ?? 0;
    }
  }

  void setType(int type) {
    Settings appSettings = Settings();
    switch (itemType) {
      case ItemType.manga:
        appSettings = settings..libraryFilterMangasStartedType = type;
        break;
      case ItemType.anime:
      case ItemType.short:
        appSettings = settings..libraryFilterAnimeStartedType = type;
        break;
      default:
        appSettings = settings..libraryFilterNovelStartedType = type;
    }
    isar.writeTxnSync(() {
      isar.settings.putSync(
        appSettings..updatedAt = DateTime.now().millisecondsSinceEpoch,
      );
    });
    state = type;
  }

  List<Manga> getData() => _filterByRead(getType());

  /// Applies the tri-state isRead filter to the whole library.
  ///
  /// Chapters come from one batched query instead of `element.chapters`: that
  /// backlink is lazy, so reading it per entry ran one synchronous Isar query
  /// per library item on the UI isolate — the multi-second freeze felt after
  /// tapping a filter button.
  List<Manga> _filterByRead(int type) {
    if (type == 0) return mangaList;
    final chaptersByManga = loadChaptersByMangaIds(mangaList.map((e) => e.id));
    return mangaList.where((element) {
      final chapters = element.id == null
          ? const <Chapter>[]
          : (chaptersByManga[element.id] ?? const <Chapter>[]);
      if (type == 1) return chapters.any((chap) => !(chap.isRead ?? false));
      return chapters.every((chap) => chap.isRead ?? false);
    }).toList();
  }

  List<Manga> update() {
    final next = state == 0
        ? 1
        : state == 1
        ? 2
        : 0;
    final data = _filterByRead(next);
    setType(next);
    return data;
  }
}

@riverpod
class MangaFilterBookmarkedState extends _$MangaFilterBookmarkedState {
  @override
  int build({
    required List<Manga> mangaList,
    required ItemType itemType,
    required Settings settings,
  }) {
    state = getType();
    return getType();
  }

  int getType() {
    switch (itemType) {
      case ItemType.manga:
        return settings.libraryFilterMangasBookMarkedType!;
      case ItemType.anime:
      case ItemType.short:
        return settings.libraryFilterAnimeBookMarkedType!;
      default:
        return settings.libraryFilterNovelBookMarkedType ?? 0;
    }
  }

  void setType(int type) {
    Settings appSettings = Settings();
    switch (itemType) {
      case ItemType.manga:
        appSettings = settings..libraryFilterMangasBookMarkedType = type;
        break;
      case ItemType.anime:
      case ItemType.short:
        appSettings = settings..libraryFilterAnimeBookMarkedType = type;
        break;
      default:
        appSettings = settings..libraryFilterNovelBookMarkedType = type;
    }
    isar.writeTxnSync(() {
      isar.settings.putSync(
        appSettings..updatedAt = DateTime.now().millisecondsSinceEpoch,
      );
    });
    state = type;
  }

  List<Manga> getData() => _filterByBookmarked(getType());

  /// Applies the tri-state isBookmarked filter to the whole library.
  ///
  /// Chapters come from one batched query instead of `element.chapters`: that
  /// backlink is lazy, so reading it per entry ran one synchronous Isar query
  /// per library item on the UI isolate — the multi-second freeze felt after
  /// tapping a filter button.
  List<Manga> _filterByBookmarked(int type) {
    if (type == 0) return mangaList;
    final chaptersByManga = loadChaptersByMangaIds(mangaList.map((e) => e.id));
    return mangaList.where((element) {
      final chapters = element.id == null
          ? const <Chapter>[]
          : (chaptersByManga[element.id] ?? const <Chapter>[]);
      if (type == 1) return chapters.any((chap) => chap.isBookmarked ?? false);
      return chapters.every((chap) => !(chap.isBookmarked ?? false));
    }).toList();
  }

  List<Manga> update() {
    final next = state == 0
        ? 1
        : state == 1
        ? 2
        : 0;
    final data = _filterByBookmarked(next);
    setType(next);
    return data;
  }
}

// ── Completed filter ──────────────────────────────────────────────────────────

@riverpod
class MangaFilterCompletedState extends _$MangaFilterCompletedState {
  @override
  int build({
    required List<Manga> mangaList,
    required ItemType itemType,
    required Settings settings,
  }) {
    state = getType();
    return getType();
  }

  int getType() {
    switch (itemType) {
      case ItemType.manga:
        return settings.libraryFilterMangasCompletedType ?? 0;
      case ItemType.anime:
      case ItemType.short:
        return settings.libraryFilterAnimeCompletedType ?? 0;
      default:
        return settings.libraryFilterNovelCompletedType ?? 0;
    }
  }

  void setType(int type) {
    Settings appSettings = Settings();
    switch (itemType) {
      case ItemType.manga:
        appSettings = settings..libraryFilterMangasCompletedType = type;
        break;
      case ItemType.anime:
      case ItemType.short:
        appSettings = settings..libraryFilterAnimeCompletedType = type;
        break;
      default:
        appSettings = settings..libraryFilterNovelCompletedType = type;
    }
    isar.writeTxnSync(() {
      isar.settings.putSync(
        appSettings..updatedAt = DateTime.now().millisecondsSinceEpoch,
      );
    });
    state = type;
  }

  void update() {
    if (state == 0) {
      setType(1);
    } else if (state == 1) {
      setType(2);
    } else {
      setType(0);
    }
  }
}

// ── Tracking filter ───────────────────────────────────────────────────────────

@riverpod
class MangaFilterTrackingState extends _$MangaFilterTrackingState {
  @override
  int build({
    required List<Manga> mangaList,
    required ItemType itemType,
    required Settings settings,
  }) {
    state = getType();
    return getType();
  }

  int getType() {
    switch (itemType) {
      case ItemType.manga:
        return settings.libraryFilterMangasTrackingType ?? 0;
      case ItemType.anime:
      case ItemType.short:
        return settings.libraryFilterAnimeTrackingType ?? 0;
      default:
        return settings.libraryFilterNovelTrackingType ?? 0;
    }
  }

  void setType(int type) {
    Settings appSettings = Settings();
    switch (itemType) {
      case ItemType.manga:
        appSettings = settings..libraryFilterMangasTrackingType = type;
        break;
      case ItemType.anime:
      case ItemType.short:
        appSettings = settings..libraryFilterAnimeTrackingType = type;
        break;
      default:
        appSettings = settings..libraryFilterNovelTrackingType = type;
    }
    isar.writeTxnSync(() {
      isar.settings.putSync(
        appSettings..updatedAt = DateTime.now().millisecondsSinceEpoch,
      );
    });
    state = type;
  }

  void update() {
    if (state == 0) {
      setType(1);
    } else if (state == 1) {
      setType(2);
    } else {
      setType(0);
    }
  }
}

@riverpod
class MangasFilterResultState extends _$MangasFilterResultState {
  @override
  bool build({
    required List<Manga> mangaList,
    required ItemType itemType,
    required Settings settings,
  }) {
    final downloadFilterType = ref.watch(
      mangaFilterDownloadedStateProvider(
        mangaList: mangaList,
        itemType: itemType,
        settings: settings,
      ),
    );
    final unreadFilterType = ref.watch(
      mangaFilterUnreadStateProvider(
        mangaList: mangaList,
        itemType: itemType,
        settings: settings,
      ),
    );
    final startedFilterType = ref.watch(
      mangaFilterStartedStateProvider(
        mangaList: mangaList,
        itemType: itemType,
        settings: settings,
      ),
    );
    final bookmarkedFilterType = ref.watch(
      mangaFilterBookmarkedStateProvider(
        mangaList: mangaList,
        itemType: itemType,
        settings: settings,
      ),
    );
    final completedFilterType = ref.watch(
      mangaFilterCompletedStateProvider(
        mangaList: mangaList,
        itemType: itemType,
        settings: settings,
      ),
    );
    final trackingFilterType = ref.watch(
      mangaFilterTrackingStateProvider(
        mangaList: mangaList,
        itemType: itemType,
        settings: settings,
      ),
    );
    return downloadFilterType == 0 &&
        unreadFilterType == 0 &&
        startedFilterType == 0 &&
        bookmarkedFilterType == 0 &&
        completedFilterType == 0 &&
        trackingFilterType == 0;
  }
}

@riverpod
class LibraryShowCategoryTabsState extends _$LibraryShowCategoryTabsState {
  @override
  bool build({required ItemType itemType, required Settings settings}) {
    switch (itemType) {
      case ItemType.manga:
        return settings.libraryShowCategoryTabs ?? true;
      case ItemType.anime:
      case ItemType.short:
        return settings.animeLibraryShowCategoryTabs ?? true;
      default:
        return settings.novelLibraryShowCategoryTabs ?? true;
    }
  }

  void set(bool value) {
    Settings appSettings = Settings();
    switch (itemType) {
      case ItemType.manga:
        appSettings = settings..libraryShowCategoryTabs = value;
        break;
      case ItemType.anime:
      case ItemType.short:
        appSettings = settings..animeLibraryShowCategoryTabs = value;
        break;
      default:
        appSettings = settings..novelLibraryShowCategoryTabs = value;
    }
    state = value;
    isar.writeTxnSync(() {
      isar.settings.putSync(
        appSettings..updatedAt = DateTime.now().millisecondsSinceEpoch,
      );
    });
  }
}

@riverpod
class LibraryDownloadedChaptersState extends _$LibraryDownloadedChaptersState {
  @override
  bool build({required ItemType itemType, required Settings settings}) {
    switch (itemType) {
      case ItemType.manga:
        return settings.libraryDownloadedChapters!;
      case ItemType.anime:
      case ItemType.short:
        return settings.animeLibraryDownloadedChapters!;
      default:
        return settings.novelLibraryDownloadedChapters ?? false;
    }
  }

  void set(bool value) {
    Settings appSettings = Settings();
    switch (itemType) {
      case ItemType.manga:
        appSettings = settings..libraryDownloadedChapters = value;
        break;
      case ItemType.anime:
      case ItemType.short:
        appSettings = settings..animeLibraryDownloadedChapters = value;
        break;
      default:
        appSettings = settings..novelLibraryDownloadedChapters = value;
    }
    state = value;
    isar.writeTxnSync(() {
      isar.settings.putSync(
        appSettings..updatedAt = DateTime.now().millisecondsSinceEpoch,
      );
    });
  }
}

@riverpod
class LibraryLanguageState extends _$LibraryLanguageState {
  @override
  bool build({required ItemType itemType, required Settings settings}) {
    switch (itemType) {
      case ItemType.manga:
        return settings.libraryShowLanguage!;
      case ItemType.anime:
      case ItemType.short:
        return settings.animeLibraryShowLanguage!;
      default:
        return settings.novelLibraryShowLanguage ?? false;
    }
  }

  void set(bool value) {
    Settings appSettings = Settings();
    switch (itemType) {
      case ItemType.manga:
        appSettings = settings..libraryShowLanguage = value;
        break;
      case ItemType.anime:
      case ItemType.short:
        appSettings = settings..animeLibraryShowLanguage = value;
        break;
      default:
        appSettings = settings..novelLibraryShowLanguage = value;
    }
    state = value;
    isar.writeTxnSync(() {
      isar.settings.putSync(
        appSettings..updatedAt = DateTime.now().millisecondsSinceEpoch,
      );
    });
  }
}

@riverpod
class LibraryLocalSourceState extends _$LibraryLocalSourceState {
  @override
  bool build({required ItemType itemType, required Settings settings}) {
    switch (itemType) {
      case ItemType.manga:
        return settings.libraryLocalSource ?? false;
      case ItemType.anime:
      case ItemType.short:
        return settings.animeLibraryLocalSource ?? false;
      default:
        return settings.novelLibraryLocalSource ?? false;
    }
  }

  void set(bool value) {
    Settings appSettings = Settings();
    switch (itemType) {
      case ItemType.manga:
        appSettings = settings..libraryLocalSource = value;
        break;
      case ItemType.anime:
      case ItemType.short:
        appSettings = settings..animeLibraryLocalSource = value;
        break;
      default:
        appSettings = settings..novelLibraryLocalSource = value;
    }
    state = value;
    isar.writeTxnSync(() {
      isar.settings.putSync(
        appSettings..updatedAt = DateTime.now().millisecondsSinceEpoch,
      );
    });
  }
}

@riverpod
class LibraryShowNumbersOfItemsState extends _$LibraryShowNumbersOfItemsState {
  @override
  bool build({required ItemType itemType, required Settings settings}) {
    switch (itemType) {
      case ItemType.manga:
        return settings.libraryShowNumbersOfItems ?? true;
      case ItemType.anime:
      case ItemType.short:
        return settings.animeLibraryShowNumbersOfItems ?? true;
      default:
        return settings.novelLibraryShowNumbersOfItems ?? true;
    }
  }

  void set(bool value) {
    Settings appSettings = Settings();
    switch (itemType) {
      case ItemType.manga:
        appSettings = settings..libraryShowNumbersOfItems = value;
        break;
      case ItemType.anime:
      case ItemType.short:
        appSettings = settings..animeLibraryShowNumbersOfItems = value;
        break;
      default:
        appSettings = settings..novelLibraryShowNumbersOfItems = value;
    }
    state = value;
    isar.writeTxnSync(() {
      isar.settings.putSync(
        appSettings..updatedAt = DateTime.now().millisecondsSinceEpoch,
      );
    });
  }
}

@riverpod
class LibraryShowContinueReadingButtonState
    extends _$LibraryShowContinueReadingButtonState {
  @override
  bool build({required ItemType itemType, required Settings settings}) {
    switch (itemType) {
      case ItemType.manga:
        return settings.libraryShowContinueReadingButton!;
      case ItemType.anime:
      case ItemType.short:
        return settings.animeLibraryShowContinueReadingButton!;
      default:
        return settings.novelLibraryShowContinueReadingButton ?? false;
    }
  }

  void set(bool value) {
    Settings appSettings = Settings();
    switch (itemType) {
      case ItemType.manga:
        appSettings = settings..libraryShowContinueReadingButton = value;
        break;
      case ItemType.anime:
      case ItemType.short:
        appSettings = settings..animeLibraryShowContinueReadingButton = value;
        break;
      default:
        appSettings = settings..novelLibraryShowContinueReadingButton = value;
    }
    state = value;
    isar.writeTxnSync(() {
      isar.settings.putSync(
        appSettings..updatedAt = DateTime.now().millisecondsSinceEpoch,
      );
    });
  }
}

@riverpod
class SortLibraryMangaState extends _$SortLibraryMangaState {
  @override
  SortLibraryManga build({
    required ItemType itemType,
    required Settings settings,
  }) {
    switch (itemType) {
      case ItemType.manga:
        return settings.sortLibraryManga ?? SortLibraryManga();
      case ItemType.anime:
      case ItemType.short:
        return settings.sortLibraryAnime ?? SortLibraryManga();
      default:
        return settings.sortLibraryNovel ?? SortLibraryManga();
    }
  }

  void update(bool reverse, int index) {
    Settings appSettings = Settings();
    var value = SortLibraryManga()
      ..index = index
      ..reverse = state.index == index ? !reverse : reverse;

    switch (itemType) {
      case ItemType.manga:
        appSettings = settings..sortLibraryManga = value;
        break;
      case ItemType.anime:
      case ItemType.short:
        appSettings = settings..sortLibraryAnime = value;
        break;
      default:
        appSettings = settings..sortLibraryNovel = value;
    }
    isar.writeTxnSync(() {
      isar.settings.putSync(
        appSettings..updatedAt = DateTime.now().millisecondsSinceEpoch,
      );
    });
    state = value;
  }

  void set(int index) {
    // A new criterion starts ascending; tapping the current one flips it.
    if (state.index != index) {
      update(false, index);
      return;
    }
    update(isReverse(), index);
  }

  /// Sets the direction explicitly instead of toggling it.
  ///
  /// [update] flips `reverse` when the tapped index is the current one, which
  /// is right for a sort row (tap twice = toggle) but wrong for the two
  /// "Croissant"/"Décroissant" rows: tapping the direction already selected
  /// toggled it, so choosing "Croissant" while descending kept descending and
  /// vice-versa. The direction rows call this instead.
  void setReverse(bool reverse) {
    Settings appSettings = Settings();
    var value = SortLibraryManga()
      ..index = state.index ?? 0
      ..reverse = reverse;

    switch (itemType) {
      case ItemType.manga:
        appSettings = settings..sortLibraryManga = value;
        break;
      case ItemType.anime:
      case ItemType.short:
        appSettings = settings..sortLibraryAnime = value;
        break;
      default:
        appSettings = settings..sortLibraryNovel = value;
    }
    isar.writeTxnSync(() {
      isar.settings.putSync(
        appSettings..updatedAt = DateTime.now().millisecondsSinceEpoch,
      );
    });
    state = value;
  }

  bool isReverse() {
    return state.reverse!;
  }
}

@riverpod
class MangasListState extends _$MangasListState {
  @override
  List<int> build() {
    return [];
  }

  void update(Manga value) {
    var newList = state.reversed.toList();
    if (newList.contains(value.id)) {
      newList.remove(value.id);
    } else {
      newList.add(value.id!);
    }
    if (newList.isEmpty) {
      ref.read(isLongPressedStateProvider.notifier).update(false);
    }
    state = newList;
  }

  void selectAll(Manga value) {
    var newList = state.reversed.toList();
    if (!newList.contains(value.id)) {
      newList.add(value.id!);
    }

    state = newList;
  }

  void selectSome(Manga value) {
    var newList = state.reversed.toList();
    if (newList.contains(value.id)) {
      newList.remove(value.id);
    } else {
      newList.add(value.id!);
    }
    state = newList;
  }

  void clear() {
    state = [];
  }
}

@riverpod
class MangasSetIsReadState extends _$MangasSetIsReadState {
  @override
  void build({required List<int> mangaIds, required bool markAsRead}) {}

  void set() {
    final allChapters = <Chapter>[];
    final allMangas = <Manga>[];
    final now = DateTime.now().millisecondsSinceEpoch;
    // Resolve every manga and its chapters in one query each: `manga.chapters`
    // is a lazy backlink, so reading it inside the loop used to run a
    // synchronous Isar query per selected title on the UI isolate.
    final mangasById = loadMangasByIds(mangaIds);
    final chaptersByManga = loadChaptersByMangaIds(mangaIds);
    for (var mangaid in mangaIds) {
      final manga = mangasById[mangaid];
      if (manga == null) continue;
      final chapters = chaptersByManga[mangaid] ?? const <Chapter>[];
      if (chapters.isEmpty) continue;
      if (markAsRead) chapters.last.updateTrackChapterRead(ref);
      for (var chapter in chapters) {
        chapter.isRead = markAsRead;
        if (markAsRead) chapter.lastPageRead = "1";
        chapter.updatedAt = now;
        chapter.manga.value = manga;
        allChapters.add(chapter);
      }
      allMangas.add(manga);
    }

    isar.writeTxnSync(() {
      isar.chapters.putAllSync(allChapters);
      isar.mangas.putAllSync(allMangas);
    });

    ref.read(isLongPressedStateProvider.notifier).update(false);
    ref.read(mangasListStateProvider.notifier).clear();
  }
}
