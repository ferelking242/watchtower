import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/eval/model/m_chapter.dart';
import 'package:watchtower/eval/model/m_manga.dart';
import 'package:watchtower/modules/media/widgets/catalog_bulk_filter_menu.dart';


BulkFilterFacts _facts(
  String name, {
  int? seconds,
  int? bytes,
  Set<String> qualities = const {},
  int chapters = 1,
  int selected = 1,
  bool failed = false,
  bool downloaded = false,
}) => BulkFilterFacts(
  name: name,
  duration: seconds == null ? null : Duration(seconds: seconds),
  perVideoBytes: bytes,
  qualities: qualities,
  chapters: chapters,
  selected: selected,
  failed: failed,
  downloaded: downloaded,
);

void main() {
  group('parseBulkDuration', () {
    test('reads the duration an extension puts in the description', () {
      expect(parseBulkDuration('Duration: 9:50'), const Duration(minutes: 9, seconds: 50));
      expect(parseBulkDuration('12:03'), const Duration(minutes: 12, seconds: 3));
      expect(
        parseBulkDuration('1:02:33'),
        const Duration(hours: 1, minutes: 2, seconds: 33),
      );
    });

    test('reads the written forms', () {
      expect(parseBulkDuration('12 min'), const Duration(minutes: 12));
      expect(parseBulkDuration('1 h 5 min'), const Duration(hours: 1, minutes: 5));
      expect(parseBulkDuration('45 sec'), const Duration(seconds: 45));
      expect(parseBulkDuration('1h05'), const Duration(hours: 1, minutes: 5));
    });

    test('returns null when nothing can be read', () {
      expect(parseBulkDuration(null), isNull);
      expect(parseBulkDuration('  '), isNull);
      expect(parseBulkDuration('Big bubble butt gets fucked'), isNull);
    });

    test('bulkDurationOf reads a catalogue entry without any request', () {
      final fromDescription = MManga(
        name: 'Clip',
        description: 'Duration: 9:50',
      );
      expect(bulkDurationOf(fromDescription), const Duration(minutes: 9, seconds: 50));

      // The listing can ship its episodes outright: the first one carries the
      // duration and the description is then empty.
      final withEpisodes = MManga(
        name: 'Clip',
        description: 'Duration: 1:00',
        chapters: [MChapter(name: 'E1', url: '/v', duration: '7:41')],
      );
      expect(bulkDurationOf(withEpisodes), const Duration(minutes: 7, seconds: 41));

      expect(bulkDurationOf(MChapter(name: 'E', duration: '3:00')),
          const Duration(minutes: 3));
    });
  });

  group('foldForSearch', () {
    test('ignores case and accents', () {
      expect(foldForSearch('  Café CRÈME '), 'cafe creme');
      expect(foldForSearch('Cul'), foldForSearch('cúl'));
    });
  });

  group('applyCatalogBulkFilter', () {
    final rows = <String, BulkFilterFacts Function()>{
      'a1': () => _facts('a1', seconds: 30, bytes: 20 * 1024 * 1024),
      'b2': () => _facts('b2', seconds: 300, bytes: 120 * 1024 * 1024),
      'c3': () => _facts('c3', seconds: 900, bytes: 800 * 1024 * 1024),
      'd4': () => _facts('d4'),
    };
    BulkFilterFacts facts(String key) => rows[key]!();
    final order = ['c3', 'a1', 'd4', 'b2'];

    List<String> run(CatalogBulkFilter filter) => applyCatalogBulkFilter(
      order,
      facts,
      filter,
    );

    test('keeps the catalogue order when nothing is asked', () {
      expect(run(const CatalogBulkFilter()), order);
    });

    test('search narrows on the name', () {
      expect(run(const CatalogBulkFilter(query: 'B')), ['b2']);
      expect(run(const CatalogBulkFilter(query: ' zz ')), isEmpty);
    });

    test('duration buckets include the unknown-duration bucket', () {
      expect(run(const CatalogBulkFilter(durations: {BulkDurationFilter.under1})), ['a1']);
      expect(run(const CatalogBulkFilter(durations: {BulkDurationFilter.over20})), isEmpty);
      expect(run(const CatalogBulkFilter(durations: {BulkDurationFilter.unknown})), ['d4']);
      expect(
        run(const CatalogBulkFilter(durations: {
          BulkDurationFilter.oneTo5,
          BulkDurationFilter.fiveTo20,
        })),
        ['c3', 'b2'],
      );
    });

    test('weight buckets work on one video', () {
      expect(run(const CatalogBulkFilter(sizes: {BulkSizeFilter.under50})), ['a1']);
      expect(
        run(const CatalogBulkFilter(sizes: {BulkSizeFilter.twoHundredTo1G})),
        ['c3'],
      );
      expect(run(const CatalogBulkFilter(sizes: {BulkSizeFilter.unknown})), ['d4']);
    });

    test('format filter keeps the entries publishing that format', () {
      final withQuality = <String, BulkFilterFacts>{
        'x': _facts('x', qualities: {'360p', 'MP4 SD'}),
        'y': _facts('y', qualities: {'1080p'}),
      };
      expect(
        applyCatalogBulkFilter(['x', 'y'], (k) => withQuality[k]!,
            const CatalogBulkFilter(formats: {'MP4 SD'})),
        ['x'],
      );
      expect(
        applyCatalogBulkFilter(['x', 'y'], (k) => withQuality[k]!,
            const CatalogBulkFilter(formats: {'1080p', '360p'})),
        ['x', 'y'],
      );
    });

    test('flag filters', () {
      final flagged = <String, BulkFilterFacts>{
        'broken': _facts('broken', failed: true),
        'saved': _facts('saved', downloaded: true),
        'empty': _facts('empty', selected: 0),
      };
      BulkFilterFacts read(String key) => flagged[key]!;
      expect(
        applyCatalogBulkFilter(['broken', 'saved', 'empty'], read,
            const CatalogBulkFilter(onlyFailed: true)),
        ['broken'],
      );
      expect(
        applyCatalogBulkFilter(['broken', 'saved', 'empty'], read,
            const CatalogBulkFilter(onlyDownloaded: true)),
        ['saved'],
      );
      expect(
        applyCatalogBulkFilter(['broken', 'saved', 'empty'], read,
            const CatalogBulkFilter(onlyUnselected: true)),
        ['empty'],
      );
    });

    test('sorts by name, duration and weight, unknown values last', () {
      expect(
        run(const CatalogBulkFilter(sort: BulkSort.nameAsc)),
        ['a1', 'b2', 'c3', 'd4'],
      );
      expect(
        run(const CatalogBulkFilter(sort: BulkSort.nameDesc)),
        ['d4', 'c3', 'b2', 'a1'],
      );
      expect(
        run(const CatalogBulkFilter(sort: BulkSort.durationAsc)),
        ['a1', 'b2', 'c3', 'd4'],
      );
      expect(
        run(const CatalogBulkFilter(sort: BulkSort.durationDesc)),
        ['c3', 'b2', 'a1', 'd4'],
      );
      expect(
        run(const CatalogBulkFilter(sort: BulkSort.sizeDesc)),
        ['c3', 'b2', 'a1', 'd4'],
      );
      expect(
        run(const CatalogBulkFilter(sort: BulkSort.sizeAsc)),
        ['a1', 'b2', 'c3', 'd4'],
      );
    });

    test('sorts by episode count and selection size', () {
      final list = ['one', 'many'];
      final factsOf = <String, BulkFilterFacts>{
        'one': _facts('one', chapters: 1, selected: 1),
        'many': _facts('many', chapters: 12, selected: 3),
      };
      expect(
        applyCatalogBulkFilter(list, (k) => factsOf[k]!,
            const CatalogBulkFilter(sort: BulkSort.episodesDesc)),
        ['many', 'one'],
      );
      expect(
        applyCatalogBulkFilter(list, (k) => factsOf[k]!,
            const CatalogBulkFilter(sort: BulkSort.selectedDesc)),
        ['many', 'one'],
      );
    });
  });

  group('CatalogBulkFilter', () {
    test('counts its active rules', () {
      const filter = CatalogBulkFilter(
        query: 'a',
        durations: {BulkDurationFilter.unknown},
        sizes: {BulkSizeFilter.under50},
        onlyFailed: true,
      );
      expect(filter.activeCount, 4);
      expect(filter.hasFilters, isTrue);
      expect(const CatalogBulkFilter().hasFilters, isFalse);
    });

    test('withoutFilters keeps the order and the search', () {
      const filter = CatalogBulkFilter(
        query: 'cul',
        sort: BulkSort.sizeDesc,
        durations: {BulkDurationFilter.over20},
        formats: {'720p'},
        onlyDownloaded: true,
      );
      final cleared = filter.withoutFilters();
      expect(cleared.query, 'cul');
      expect(cleared.sort, BulkSort.sizeDesc);
      expect(cleared.hasFilters, isTrue); // the search still counts
      expect(cleared.durations, isEmpty);
      expect(cleared.formats, isEmpty);
      expect(cleared.onlyDownloaded, isFalse);
    });

    test('toggles are reversible', () {
      var filter = const CatalogBulkFilter();
      filter = filter.toggleDuration(BulkDurationFilter.oneTo5);
      filter = filter.toggleSize(BulkSizeFilter.over1G);
      filter = filter.toggleFormat('360p');
      expect(filter.durations, {BulkDurationFilter.oneTo5});
      expect(filter.sizes, {BulkSizeFilter.over1G});
      expect(filter.formats, {'360p'});
      filter = filter
          .toggleDuration(BulkDurationFilter.oneTo5)
          .toggleSize(BulkSizeFilter.over1G)
          .toggleFormat('360p');
      expect(filter.hasFilters, isFalse);
    });
  });

  group('bulk buckets', () {
    test('duration bounds', () {
      expect(BulkDurationFilter.under1.matches(const Duration(seconds: 59)), isTrue);
      expect(BulkDurationFilter.under1.matches(const Duration(minutes: 1)), isFalse);
      expect(BulkDurationFilter.oneTo5.matches(const Duration(minutes: 5)), isTrue);
      expect(BulkDurationFilter.fiveTo20.matches(const Duration(minutes: 5)), isFalse);
      expect(BulkDurationFilter.fiveTo20.matches(const Duration(minutes: 20)), isTrue);
      expect(BulkDurationFilter.over20.matches(const Duration(minutes: 21)), isTrue);
      expect(BulkDurationFilter.over20.matches(null), isFalse);
      expect(BulkDurationFilter.unknown.matches(null), isTrue);
    });

    test('weight bounds', () {
      const mb = 1024 * 1024;
      expect(BulkSizeFilter.under50.matches(49 * mb), isTrue);
      expect(BulkSizeFilter.under50.matches(50 * mb), isFalse);
      expect(BulkSizeFilter.fiftyTo200.matches(200 * mb), isTrue);
      expect(BulkSizeFilter.twoHundredTo1G.matches(1024 * mb), isTrue);
      expect(BulkSizeFilter.over1G.matches(1025 * mb), isTrue);
      expect(BulkSizeFilter.unknown.matches(null), isTrue);
    });
  });
}
