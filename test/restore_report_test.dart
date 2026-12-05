import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/modules/more/data_and_storage/providers/restore_report.dart';

RestoreSourceReport _source({
  int mangaCount = 10,
  int migratedCount = 0,
  int unresolvedCount = 0,
  bool installed = true,
  bool installedNow = false,
  bool installable = false,
}) {
  return RestoreSourceReport(
    name: 'Harimanga',
    lang: 'en',
    mangaCount: mangaCount,
    chapterCount: mangaCount * 20,
    historyCount: mangaCount,
    readCount: mangaCount * 3,
    withCoverCount: mangaCount,
    installed: installed,
    installedNow: installedNow,
    installable: installable,
    migratedCount: migratedCount,
    unresolvedCount: unresolvedCount,
  );
}

void main() {
  group('RestoreSourceReport.status', () {
    test('a working provider is installed', () {
      expect(_source().status, RestoreSourceStatus.installed);
    });

    test('an extension installed by the restore is reported separately', () {
      expect(
        _source(installedNow: true).status,
        RestoreSourceStatus.installedNow,
      );
    });

    test('a fully migrated group is migrated', () {
      expect(
        _source(migratedCount: 10).status,
        RestoreSourceStatus.migrated,
      );
    });

    test('a partial migration still shows the working provider', () {
      expect(_source(migratedCount: 4).status, RestoreSourceStatus.installed);
    });

    test('one unmatched entry marks the group unresolved', () {
      expect(
        _source(migratedCount: 9, unresolvedCount: 1).status,
        RestoreSourceStatus.unresolved,
      );
    });
  });

  group('RestoreReport', () {
    test('counts providers that can serve requests after the restore', () {
      final report = RestoreReport(
        mangaCount: 20,
        chapterCount: 400,
        historyCount: 20,
        readCount: 60,
        bookmarkedCount: 2,
        withCoverCount: 18,
        sources: [
          _source(),
          _source(migratedCount: 10, installed: false),
        ],
      );
      expect(report.providerCount, 2);
      expect(report.installedProviderCount, 1);
      expect(report.hasRepairs, isFalse);
    });

    test('reports repairs when something was installed, moved or recovered', () {
      final report = RestoreReport(
        mangaCount: 10,
        chapterCount: 200,
        historyCount: 10,
        readCount: 30,
        bookmarkedCount: 0,
        withCoverCount: 10,
        sources: [_source(installedNow: true)],
        installedNowCount: 1,
        migratedCount: 2,
        repairedCoverCount: 3,
      );
      expect(report.installedProviderCount, 1);
      expect(report.hasRepairs, isTrue);
    });

    test('unresolved entries are exposed for the manual follow-up list', () {
      final report = RestoreReport(
        mangaCount: 1,
        chapterCount: 1,
        historyCount: 0,
        readCount: 0,
        bookmarkedCount: 0,
        withCoverCount: 0,
        sources: const [],
        unresolved: const [
          RestoreUnresolvedEntry(
            title: 'Lost title',
            sourceName: 'Dead Source',
            link: '/manga/1',
          ),
        ],
      );
      expect(report.unresolvedCount, 1);
      expect(report.unresolved.single.title, 'Lost title');
    });
  });
}
