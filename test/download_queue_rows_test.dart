import 'package:flutter_test/flutter_test.dart';
import 'package:watchtower/models/chapter.dart';
import 'package:watchtower/models/download.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/modules/more/download_queue/download_queue_rows.dart';

Manga _manga(int id, {required String source, String? name}) {
  return Manga(
    id: id,
    source: source,
    author: '',
    artist: '',
    genre: const [],
    imageUrl: '',
    lang: 'en',
    link: '',
    name: name ?? 'Series $id',
    status: Status.ongoing,
    description: '',
    sourceId: 0,
  );
}

Download _download({
  required int id,
  required int mangaId,
  required String source,
  bool complete = false,
  String status = 'downloading',
}) {
  final chapter = Chapter(id: id, mangaId: mangaId, name: 'Chapter $id');
  chapter.manga.value = _manga(mangaId, source: source);
  final download = Download(
    id: id,
    succeeded: complete ? 1 : 0,
    failed: 0,
    total: 1,
    isDownload: complete,
    isStartDownload: true,
    status: status,
  );
  download.chapter.value = chapter;
  return download;
}

void main() {
  group('flattenDownloadQueue', () {
    test('flattens source → series → chapter into lazy rows', () {
      final rows = flattenDownloadQueue(
        entries: [
          _download(id: 1, mangaId: 10, source: 'alpha'),
          _download(id: 2, mangaId: 10, source: 'alpha'),
          _download(id: 3, mangaId: 20, source: 'beta'),
        ],
      );

      expect(rows.whereType<DownloadSourceHeaderRow>().map((r) => r.source), [
        'alpha',
        'beta',
      ]);
      // One series header for manga 10, and the lone manga 20 stays flat.
      expect(rows.whereType<DownloadSeriesHeaderRow>().length, 1);
      expect(rows.whereType<DownloadEntryRow>().length, 3);
      expect(rows.first, isA<DownloadSourceHeaderRow>());
    });

    test('handles 250+ downloads without nesting every row in one parent', () {
      final entries = <Download>[
        for (var i = 0; i < 250; i++)
          _download(id: i + 1, mangaId: 1, source: 'bulk'),
      ];

      final rows = flattenDownloadQueue(entries: entries);

      // 1 source header + 1 series header + 250 chapter rows.
      expect(rows.length, 252);
      expect(rows.whereType<DownloadEntryRow>().length, 250);
    });

    test('collapsing a source hides its series and chapters', () {
      final rows = flattenDownloadQueue(
        entries: [
          _download(id: 1, mangaId: 10, source: 'alpha'),
          _download(id: 2, mangaId: 10, source: 'alpha'),
        ],
        collapsedSources: {'alpha'},
      );

      expect(rows.length, 1);
      expect(rows.single, isA<DownloadSourceHeaderRow>());
    });

    test('collapsing a series hides only its chapters', () {
      final rows = flattenDownloadQueue(
        entries: [
          _download(id: 1, mangaId: 10, source: 'alpha'),
          _download(id: 2, mangaId: 10, source: 'alpha'),
        ],
        collapsedSeries: {'manga:10'},
      );

      expect(rows.whereType<DownloadEntryRow>(), isEmpty);
      expect(rows.whereType<DownloadSeriesHeaderRow>().length, 1);
    });

    test('finished downloads never keep an empty source section', () {
      final rows = flattenDownloadQueue(
        entries: [
          _download(id: 1, mangaId: 10, source: 'alpha', complete: true),
          _download(id: 2, mangaId: 20, source: 'beta'),
        ],
      );

      expect(rows.whereType<DownloadSourceHeaderRow>().map((r) => r.source), [
        'beta',
      ]);
    });

    test('preferred source order is honoured, new sources appended', () {
      final rows = flattenDownloadQueue(
        entries: [
          _download(id: 1, mangaId: 10, source: 'alpha'),
          _download(id: 2, mangaId: 20, source: 'beta'),
          _download(id: 3, mangaId: 30, source: 'gamma'),
        ],
        preferredSourceOrder: ['gamma', 'alpha'],
      );

      expect(rows.whereType<DownloadSourceHeaderRow>().map((r) => r.source), [
        'gamma',
        'alpha',
        'beta',
      ]);
    });

    test('a chapter with an unloaded manga link stays under its series', () {
      final resolved = _download(id: 1, mangaId: 10, source: 'harimanga');
      // Same series, but the IsarLink was never loaded (or was lost): without
      // the mangaId fallback this row landed in the "autre" section.
      final unresolved = Download(
        id: 2,
        succeeded: 0,
        failed: 0,
        total: 1,
        isDownload: false,
        isStartDownload: true,
        status: 'downloading',
      );
      unresolved.chapter.value = Chapter(
        id: 2,
        mangaId: 10,
        name: 'Chapter 2',
      );

      final rows = flattenDownloadQueue(entries: [resolved, unresolved]);

      expect(rows.whereType<DownloadSourceHeaderRow>().map((r) => r.source), [
        'harimanga',
      ]);
      expect(rows.whereType<DownloadSeriesHeaderRow>().length, 1);
    });

    test('a series deleted from the library keeps its snapshot source', () {
      // The Manga and Chapter rows are gone; only the download snapshot knows
      // the series. One chapter still carries the extension name, the others
      // only the id, and every row must stay under the same source instead of
      // splitting the series between "harimanga" and "autre".
      Download snapshot(int id, {required bool withSource}) {
        final download = Download(
          id: id,
          succeeded: 0,
          failed: 0,
          total: 1,
          isDownload: false,
          isStartDownload: true,
          status: 'queued',
        )
          ..seriesId = 10
          ..seriesName = 'I Married the Dragon'
          ..sourceId = 46
          ..sourceLang = 'en';
        if (withSource) download.sourceName = 'harimanga';
        return download;
      }

      final rows = flattenDownloadQueue(
        entries: [
          snapshot(1, withSource: true),
          snapshot(2, withSource: false),
          snapshot(3, withSource: false),
        ],
      );

      expect(rows.whereType<DownloadSourceHeaderRow>().map((r) => r.source), [
        'harimanga',
      ]);
      expect(rows.whereType<DownloadSeriesHeaderRow>().length, 1);
    });

    test('children are listed from chapter 1 down, matching the scheduler', () {
      final rows = flattenDownloadQueue(
        entries: [
          _download(id: 23, mangaId: 10, source: 'alpha'),
          _download(id: 2, mangaId: 10, source: 'alpha'),
          _download(id: 1, mangaId: 10, source: 'alpha'),
          _download(id: 10, mangaId: 10, source: 'alpha'),
        ],
      );

      final children = rows
          .whereType<DownloadEntryRow>()
          .map((row) => row.download.chapter.value?.name)
          .toList();
      expect(children, [
        'Chapter 1',
        'Chapter 2',
        'Chapter 10',
        'Chapter 23',
      ]);
    });
  });

  group('flattenDownloadGroups', () {
    test('produces the same rows as flattenDownloadQueue', () {
      final entries = [
        _download(id: 1, mangaId: 10, source: 'alpha'),
        _download(id: 2, mangaId: 10, source: 'alpha'),
        _download(id: 3, mangaId: 20, source: 'beta'),
      ];

      final viaEntries = flattenDownloadQueue(
        entries: entries,
        collapsedSeries: const {'manga:10'},
        preferredSourceOrder: const ['beta'],
      );
      final viaGroups = flattenDownloadGroups(
        groups: groupDownloadsBySource(entries),
        collapsedSeries: const {'manga:10'},
        preferredSourceOrder: const ['beta'],
      );

      expect(
        viaGroups.map((row) => row.runtimeType).toList(),
        viaEntries.map((row) => row.runtimeType).toList(),
      );
      expect(
        viaGroups.whereType<DownloadSourceHeaderRow>().map((r) => r.source),
        ['beta', 'alpha'],
      );
    });
  });

  group('orderDownloadSources', () {
    test('preferred sources come first, the rest keep first-seen order', () {
      expect(
        orderDownloadSources(
          ['alpha', 'beta', 'gamma'],
          preferredOrder: ['gamma', 'beta'],
        ),
        ['gamma', 'beta', 'alpha'],
      );
    });

    test('ignores preferred names that are not present and repeats', () {
      expect(
        orderDownloadSources(
          ['alpha', 'beta'],
          preferredOrder: ['missing', 'beta', 'beta'],
        ),
        ['beta', 'alpha'],
      );
    });

    test('keeps a large source list intact', () {
      final sources = [for (var i = 0; i < 500; i++) 'src$i'];
      final ordered = orderDownloadSources(sources);
      expect(ordered, sources);
      expect(ordered.length, 500);
    });
  });

  group('reorderDownloadSources', () {
    test('moving the first source below the second swaps them', () {
      // rows: [src a (0)], [child], [child], [src b (3)]
      final order = reorderDownloadSources(
        sources: ['a', 'b'],
        headerRows: [0, 3],
        draggedRow: 0,
        dropRow: 3,
      );
      expect(order, ['b', 'a']);
    });

    test('moving a source back to the top is honoured', () {
      final order = reorderDownloadSources(
        sources: ['a', 'b', 'c'],
        headerRows: [0, 4, 9],
        draggedRow: 9,
        dropRow: 0,
      );
      expect(order, ['c', 'a', 'b']);
    });

    test('dropping a source onto itself keeps the order', () {
      final order = reorderDownloadSources(
        sources: ['a', 'b'],
        headerRows: [0, 3],
        draggedRow: 0,
        dropRow: 1,
      );
      expect(order, ['a', 'b']);
    });

    test('a non-header drag row leaves the order untouched', () {
      final order = reorderDownloadSources(
        sources: ['a', 'b'],
        headerRows: [0, 3],
        draggedRow: 1,
        dropRow: 4,
      );
      expect(order, ['a', 'b']);
    });
  });

  group('QueueRowFilter', () {
    Download entry({
      required int id,
      bool complete = false,
      String status = 'downloading',
      int failed = 0,
    }) => _download(id: id, mangaId: 10, source: 'alpha', complete: complete)
      ..status = status
      ..failed = failed;

    test('all keeps every row, finished included', () {
      final rows = [
        entry(id: 1),
        entry(id: 2, status: 'paused'),
        entry(id: 3, complete: true),
      ];
      expect(QueueRowFilter.all.apply(rows), hasLength(3));
    });

    test('active hides finished, paused and failed rows', () {
      final rows = [
        entry(id: 1),
        entry(id: 2, status: 'paused'),
        entry(id: 3, failed: 2),
        entry(id: 4, complete: true),
      ];
      expect(QueueRowFilter.active.apply(rows).map((d) => d.id), [1]);
    });

    test('paused matches the live engine state, not just the status', () {
      final rows = [entry(id: 1), entry(id: 2)];
      final paused = QueueRowFilter.paused.apply(rows, pausedIds: {2});
      expect(paused.map((d) => d.id), [2]);
    });

    test('failed matches a retry counter left above zero', () {
      final rows = [entry(id: 1), entry(id: 2, failed: 1)];
      expect(QueueRowFilter.failed.apply(rows).map((d) => d.id), [2]);
    });

    test('an entry with no id is not treated as paused', () {
      final orphan = Download(
        total: 1,
        succeeded: 0,
        failed: 0,
        isDownload: false,
        isStartDownload: false,
      )..status = 'downloading';
      expect(QueueRowFilter.paused.matches(orphan), isFalse);
      expect(QueueRowFilter.active.matches(orphan), isTrue);
    });
  });
}
