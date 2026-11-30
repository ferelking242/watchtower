import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:watchtower/main.dart' as app;
import 'package:watchtower/models/chapter.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/models/settings.dart';
import 'package:watchtower/modules/manga/reader/providers/reader_controller_provider.dart';
import 'package:watchtower/utils/constant.dart';
import 'package:watchtower/utils/mock_isar.dart';

/// A chapter is finished only when its LAST page is reached.
///
/// The reader used to mark a chapter read two pages early (`index + 2`), and
/// when the cached page count was unknown (the page cache is bounded and an
/// evicted entry reads as 0) the comparison `(index + 2) >= 0` was true on the
/// very first scroll — so merely opening a chapter greyed it as fully read.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MockIsar testIsar;
  late ProviderContainer container;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    testIsar = MockIsar();
    app.isar = testIsar;
    testIsar.seed<Settings>(kSettingsId, Settings()..incognitoMode = false);
    container = ProviderContainer();
  });

  tearDown(() => container.dispose());

  Chapter seedChapter(int mangaId, {ReaderMode mode = ReaderMode.vertical}) {
    final manga = Manga(
      id: mangaId,
      source: 'MKissa',
      author: '',
      artist: '',
      genre: const [],
      imageUrl: '',
      lang: 'en',
      link: 'https://example.invalid/manga/$mangaId',
      name: 'Read state title',
      status: Status.ongoing,
      description: '',
      sourceId: 0,
    );
    testIsar.seed<Manga>(manga.id!, manga);
    testIsar.seed<Settings>(
      kSettingsId,
      Settings()
        ..incognitoMode = false
        ..personalReaderModeList = [
          PersonalReaderMode(mangaId: mangaId, readerMode: mode),
        ],
    );
    final chapter = Chapter(
      id: mangaId * 1000 + 1,
      mangaId: mangaId,
      name: 'Chapter 1',
      url: 'https://example.invalid/manga/$mangaId/1',
    );
    testIsar.seed<Chapter>(chapter.id!, chapter);
    return chapter;
  }

  ReaderController controllerFor(Chapter chapter) =>
      container.read(readerControllerProvider(chapter: chapter).notifier);

  bool isRead(Chapter chapter) => testIsar.chapters.getSync(chapter.id!)!.isRead!;

  test('an unknown page count never marks the chapter read', () {
    final chapter = seedChapter(8101);
    final controller = controllerFor(chapter);

    // No cached page URLs: `getPageLength` answers 0. The old code compared
    // `(0 + 2) >= 0` and greyed the chapter on the first scroll.
    controller.setPageIndex(0, false);

    expect(isRead(chapter), isFalse);
  });

  test('paged mode marks read only on the last page', () {
    final chapter = seedChapter(8102);
    final controller = controllerFor(chapter);

    controller.setPageIndex(21, false, totalPages: 24);
    expect(isRead(chapter), isFalse, reason: 'page 22/24 is not the end');

    controller.setPageIndex(22, false, totalPages: 24);
    expect(isRead(chapter), isFalse, reason: 'page 23/24 is not the end');

    controller.setPageIndex(23, false, totalPages: 24);
    expect(isRead(chapter), isTrue, reason: 'page 24/24 finishes the chapter');
  });

  test('continuous mode marks read when the last page is on screen', () {
    final chapter = seedChapter(
      8103,
      mode: ReaderMode.verticalContinuous,
    );
    final controller = controllerFor(chapter);

    controller.setPageIndex(20, false, totalPages: 24);
    expect(isRead(chapter), isFalse, reason: 'page 21/24 still has pages below');

    // The top of the viewport sits on the second-to-last page: the last page is
    // visible, so the chapter is finished.
    controller.setPageIndex(22, false, totalPages: 24);
    expect(isRead(chapter), isTrue);
  });

  test('a single-page chapter is finished on its only page', () {
    final chapter = seedChapter(8104);
    final controller = controllerFor(chapter);

    controller.setPageIndex(0, false, totalPages: 1);
    expect(isRead(chapter), isTrue);
  });
}
