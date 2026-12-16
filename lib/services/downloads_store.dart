import 'package:isar_community/isar.dart';
import 'package:watchtower/models/download.dart';
import 'package:watchtower/utils/log/logger.dart';

/// Safe, self-healing reads of the `Download` collection.
///
/// ── Why this file exists ──────────────────────────────────────────────────
/// `isar.downloads.where().findAllSync()` deserializes every row. One bad row
/// takes the whole collection down, and the exception is raised inside Isar
/// before any application code sees the row:
///
///   RangeError (end): Invalid value: Not in inclusive range 122..251: 3240615
///
/// That killed the queue: every read threw, so the queue looked empty, the
/// download button did nothing, `processDownloads` retried the same failing
/// tick forever and chapter downloads aborted with "UNCAUGHT ERROR".
///
/// The rows were not torn by an interrupted write — the schema itself was
/// wrong. `download.g.dart` assigned property ids in insertion order while the
/// Isar core lays properties out in the order of their names, so every write
/// landed on the wrong slot and every read decoded a permutation of the record
/// (`succeeded` came back as `downloadedBytes`, `title` as another field). The
/// schema is fixed now; these helpers keep a damaged database from bricking the
/// feature while old rows are still on disk.
///
/// Reads of individual ids go through the id index, which survives a corrupt
/// record, so healthy rows are kept instead of clearing the whole collection.
/// The chapter row and the files on disk are untouched either way.

/// Low-level operations used by [readDownloadsSafelyWith]; injectable so the
/// repair can be tested without a real database.
typedef DownloadsReader = List<Download> Function();
typedef DownloadIdsReader = List<int> Function();
typedef DownloadRowReader = Download? Function(int id);
typedef DownloadsDeleter = void Function(List<int> ids);
typedef DownloadsClearer = void Function();
typedef DownloadRowDeleter = void Function(int id);

/// True for the errors Isar raises while *deserializing* a torn record.
///
/// A record left half-written by an interrupted transaction no longer matches
/// its own size prefixes, so the reader walks past the buffer: `RangeError` for
/// a string offset, `FormatException` for invalid UTF-8, `TypeError` /
/// `ArgumentError` when a length lands on the wrong type. Anything else is a
/// real failure and must keep propagating.
bool isUnreadableDownloadError(Object error) =>
    error is RangeError ||
    error is FormatException ||
    error is TypeError ||
    error is ArgumentError;

/// Every status the download manager writes.
const knownDownloadStatuses = {
  'queued',
  'waiting_wifi',
  'waiting_network',
  'fetching_metadata',
  'initializing',
  'rate_limited',
  'downloading',
  'paused',
  'failed',
  'cancelled',
  'completed',
};

/// True when a decoded row can only be the product of the old, broken layout.
///
/// `download.g.dart` used to assign property ids in insertion order instead of
/// the alphabetical order the Isar core expects. The core returns offsets sorted
/// by name, so every write landed on the wrong slot: a stored row decoded to a
/// permutation of its own fields instead of throwing. Such a row still has to be
/// dropped, otherwise it survives as a queue entry nothing can download.
bool isPlausibleDownloadRow(Download row) {
  final status = row.status;
  if (status != null && !knownDownloadStatuses.contains(status)) return false;
  for (final counter in [
    row.succeeded,
    row.failed,
    row.total,
    row.downloadedBytes,
    row.totalBytes,
  ]) {
    if (counter != null && counter < 0) return false;
  }
  return true;
}


/// Reads every download, dropping the rows Isar can no longer deserialize.
///
/// [readAll] is the normal collection read. If it throws a corruption error,
/// the collection is walked id by id and only the unreadable rows are deleted.
/// When even the id index cannot be read, the collection is cleared.
List<Download> readDownloadsSafelyWith({
  required DownloadsReader readAll,
  required DownloadIdsReader readIds,
  required DownloadRowReader readOne,
  required DownloadsDeleter deleteRows,
  required DownloadsClearer clearAll,
  bool repairOnCorrupt = true,
}) {
  try {
    final rows = readAll();
    final broken = <int>[
      for (final row in rows)
        if (!isPlausibleDownloadRow(row) && row.id != null) row.id!,
    ];
    if (broken.isEmpty) return rows;
    AppLogger.log(
      'Dropped ${broken.length} download row(s) written by the old broken '
      'schema: $broken',
      logLevel: LogLevel.warning,
    );
    if (repairOnCorrupt) {
      try {
        deleteRows(broken);
      } catch (e, st) {
        AppLogger.log(
          'Deleting rows from the old broken schema failed',
          logLevel: LogLevel.error,
          error: e,
          stackTrace: st,
        );
      }
    }
    return [for (final row in rows) if (isPlausibleDownloadRow(row)) row];
  } catch (error) {
    if (!isUnreadableDownloadError(error)) rethrow;
    return _handleCorruption(error, readAll, readIds, readOne, deleteRows,
        clearAll, repairOnCorrupt);
  }
}

/// Reads one download row, dropping it when Isar cannot deserialize it.
///
/// The collection reads go through [readDownloadsSafely], but the queue path
/// also reads rows one by one (`addDownloadToQueue`, the poster sidecar, the
/// progress writer). Those reads had no guard, so a single torn row made
/// queueing the chapter throw
///
///   RangeError (end): Invalid value: Not in inclusive range 122..245: 2975719
///
/// and the download button stayed dead until the next launch healed the
/// collection. Deleting the row is the only repair: it cannot be
/// deserialized, and the delete has to run in its own transaction — an
/// in-place `put` over the torn record leaves it unreadable.
Download? readDownloadSafelyWith({
  required int id,
  required DownloadRowReader readOne,
  required DownloadRowDeleter deleteRow,
  bool repairOnCorrupt = true,
}) {
  try {
    final row = readOne(id);
    if (row == null || isPlausibleDownloadRow(row)) return row;
    AppLogger.log(
      'Download record $id was written by the old broken schema — dropping it',
      logLevel: LogLevel.warning,
    );
    if (repairOnCorrupt) {
      try {
        deleteRow(id);
      } catch (e, st) {
        AppLogger.log(
          'Deleting the row written by the old broken schema failed',
          logLevel: LogLevel.error,
          error: e,
          stackTrace: st,
        );
      }
    }
    return null;
  } catch (error, stackTrace) {
    if (!isUnreadableDownloadError(error)) rethrow;
    AppLogger.log(
      'Download record $id unreadable (corrupt Isar record) — '
      '${repairOnCorrupt ? 'dropping it' : 'repair disabled'}',
      logLevel: LogLevel.error,
      error: error,
      stackTrace: stackTrace,
    );
    if (!repairOnCorrupt) return null;
    try {
      deleteRow(id);
    } catch (e, st) {
      AppLogger.log(
        'Deleting unreadable download row $id failed',
        logLevel: LogLevel.error,
        error: e,
        stackTrace: st,
      );
    }
    return null;
  }
}

List<Download> _handleCorruption(
  Object error,
  DownloadsReader readAll,
  DownloadIdsReader readIds,
  DownloadRowReader readOne,
  DownloadsDeleter deleteRows,
  DownloadsClearer clearAll,
  bool repairOnCorrupt,
) {
  AppLogger.log(
    'Download record unreadable (corrupt Isar record) — '
    '${repairOnCorrupt ? 'repairing' : 'repair disabled'}',
    logLevel: LogLevel.error,
    error: error,
  );
  if (!repairOnCorrupt) return const [];

  final List<int> ids;
  try {
    ids = readIds();
  } catch (e, st) {
    // The id index is unreadable too: nothing can be salvaged.
    AppLogger.log(
      'Download id index unreadable — clearing the queue collection',
      logLevel: LogLevel.error,
      error: e,
      stackTrace: st,
    );
    try {
      clearAll();
    } catch (clearError, clearStack) {
      AppLogger.log(
        'Clearing the download collection failed — queue left empty',
        logLevel: LogLevel.error,
        error: clearError,
        stackTrace: clearStack,
      );
    }
    return const [];
  }

  final healthy = <Download>[];
  final broken = <int>[];
  for (final id in ids) {
    try {
      final row = readOne(id);
      if (row != null) healthy.add(row);
    } catch (_) {
      broken.add(id);
    }
  }
  if (broken.isNotEmpty) {
    try {
      deleteRows(broken);
    } catch (e, st) {
      AppLogger.log(
        'Deleting unreadable download rows failed',
        logLevel: LogLevel.error,
        error: e,
        stackTrace: st,
      );
    }
    AppLogger.log(
      'Dropped ${broken.length} unreadable download row(s): $broken',
      logLevel: LogLevel.warning,
    );
  }
  return healthy;
}

/// Production variant: reads (and repairs) the `Download` collection.
List<Download> readDownloadsSafely(Isar isar, {bool repairOnCorrupt = true}) {
  return readDownloadsSafelyWith(
    readAll: () => isar.downloads.where().findAllSync(),
    readIds: () => isar.downloads.where().idProperty().findAllSync(),
    readOne: (id) => isar.downloads.getSync(id),
    deleteRows: (ids) => deleteDownloadRows(isar, ids),
    clearAll: () => isar.writeTxnSync(() => isar.downloads.clearSync()),
    repairOnCorrupt: repairOnCorrupt,
  );
}

/// Production variant: reads one row, dropping it when it cannot be decoded.
Download? readDownloadSafely(
  Isar isar,
  int id, {
  bool repairOnCorrupt = true,
}) {
  return readDownloadSafelyWith(
    id: id,
    readOne: (id) => isar.downloads.getSync(id),
    deleteRow: (id) => deleteDownloadRows(isar, [id]),
    repairOnCorrupt: repairOnCorrupt,
  );
}

/// Deletes download rows in their own transaction.
///
/// Kept separate from the write that follows: an in-place `put` over a torn
/// record keeps the unreadable bytes, so the row has to be removed first.
void deleteDownloadRows(Isar isar, List<int> ids) {
  if (ids.isEmpty) return;
  isar.writeTxnSync(() {
    for (final id in ids) {
      isar.downloads.deleteSync(id);
    }
  });
}

/// Startup self-heal: forces one read so a corrupt row is dropped before the
/// queue, the scheduler or the library scans touch the collection.
///
/// Never throws: a failure here must not delay the launch.
void healDownloadsCollection({required Isar isar}) {
  try {
    readDownloadsSafely(isar);
  } catch (e, st) {
    AppLogger.log(
      'healDownloadsCollection: unexpected error while checking the download '
      'collection (ignored, the app continues)',
      logLevel: LogLevel.error,
      error: e,
      stackTrace: st,
    );
  }
}

/// `isar.downloads.where().watch(...)` that repairs a corrupt row instead of
/// closing the stream with an error the queue screen can only show as
/// "could not load".
Stream<List<Download>> watchDownloadsSafely(
  Isar isar, {
  bool fireImmediately = true,
}) async* {
  try {
    yield* isar.downloads.where().watch(fireImmediately: fireImmediately);
  } on RangeError {
    readDownloadsSafely(isar);
    yield* isar.downloads.where().watch(fireImmediately: fireImmediately);
  } on FormatException {
    readDownloadsSafely(isar);
    yield* isar.downloads.where().watch(fireImmediately: fireImmediately);
  }
}
