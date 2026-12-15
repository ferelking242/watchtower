import 'package:isar_community/isar.dart';
import 'package:watchtower/models/download.dart';
import 'package:watchtower/utils/log/logger.dart';

/// Safe, self-healing reads of the `Download` collection.
///
/// ── Why this file exists ──────────────────────────────────────────────────
/// `isar.downloads.where().findAllSync()` deserializes every row. When one row
/// was written by an interrupted `writeTxnSync` (process killed mid-write) its
/// size prefixes no longer match the bytes that made it to disk, and Isar
/// throws while building the record:
///
///   RangeError (end): Invalid value: Not in inclusive range 122..251: 3240615
///
/// That exception is raised inside Isar, before any application code sees the
/// row, and it is thrown by *every* reader of the collection. The queue stays
/// empty, `processDownloads` retries the same failing tick forever, the page
/// cache cannot resolve its protected chapters and chapter downloads abort
/// with "UNCAUGHT ERROR". The broken row is unreadable, so it cannot be fixed
/// in place: dropping it is the only way back to a usable database. The
/// chapter row and the files on disk are untouched, so the library still shows
/// the chapter as downloaded.
///
/// Reads of individual ids go through the id index, which survives a corrupt
/// record, so healthy rows are kept instead of clearing the whole collection.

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
    return readAll();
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
    return readOne(id);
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
