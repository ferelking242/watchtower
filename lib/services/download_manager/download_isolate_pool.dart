import 'dart:collection';
import 'dart:convert';
import 'dart:isolate';
import 'dart:async';
import 'dart:math' as math;
import 'dart:io'
    if (dart.library.js_interop) 'package:watchtower/utils/io_stub.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/models/page.dart';
import 'package:watchtower/services/download_manager/download_size.dart';
import 'package:watchtower/services/anti_bot/browser_bridge.dart';
import 'package:watchtower/services/anti_bot/browser_capture.dart';
import 'package:watchtower/services/anti_bot/browser_fetch.dart';
import 'package:watchtower/services/http/m_client.dart';
import 'package:watchtower/services/http/rhttp/src/model/settings.dart';
import 'package:watchtower/services/download_manager/m3u8/models/download.dart';
import 'package:watchtower/services/download_manager/m3u8/models/ts_info.dart';
import 'package:watchtower/src/rust/frb_generated.dart';
import 'package:watchtower/utils/extensions/string_extensions.dart';
import 'package:watchtower/utils/log/logger.dart';
import 'package:path/path.dart' as path;
import 'package:encrypt/encrypt.dart' as encrypt;

/// Cancellation flags visible from the *main* isolate. Used to short-circuit
/// the receivePort listener and to ignore late progress messages from a
/// cancelled task.
final downloadTaskCancellation = <String, bool>{};

/// Monotonically increasing version counter per taskId.
/// When a new submission is made for the same taskId (e.g. after a resume),
/// the old listener's version no longer matches and it drops all messages
/// it receives, preventing stale terminal events from corrupting the new download.
final _listenerVersion = <String, int>{};

/// Task IDs currently handed to a worker (or waiting in the pool queue).
///
/// The registry uses this to tell a live worker from a ghost entry: a paused
/// task whose worker never drained must not block the chapter forever.
final _liveTaskIds = <String>{};

/// Shared Isolate pool to optimize performance
/// Instead of creating a new Isolate for each download,
/// we use a limited pool of workers that process tasks in queue.
class DownloadIsolatePool {
  static DownloadIsolatePool? _instance;
  final List<_PoolWorker> _workers = [];
  final Queue<_DownloadTask> _taskQueue = Queue();
  final Set<int> _availableWorkers = {}; // Track available workers by index
  final DownloadPoolInitializationGate _initializationGate =
      DownloadPoolInitializationGate();
  final int poolSize;
  bool _initialized = false;

  DownloadIsolatePool._({this.poolSize = 3});

  /// Get the singleton instance of the pool
  static DownloadIsolatePool get instance {
    _instance ??= DownloadIsolatePool._();
    return _instance!;
  }

  /// Configure the pool size (call before initialize)
  static void configure({int poolSize = 3}) {
    if (_instance != null && _instance!._initialized) {
      AppLogger.log(
        'Cannot reconfigure after initialization',
        logLevel: LogLevel.warning,
        tag: LogTag.download,
      );
      return;
    }
    _instance = DownloadIsolatePool._(poolSize: poolSize);
  }

  /// Initialize the Isolate pool
  Future<void> initialize() async {
    if (_initialized) return;

    await _initializationGate.initialize(_initializeWorkers);
  }

  Future<void> _initializeWorkers() async {
    final poolStopwatch = Stopwatch()..start();
    final startingWorkers = <_PoolWorker>[];
    AppLogger.log(
      'Download pool initialization started workers=$poolSize',
      logLevel: LogLevel.info,
      tag: LogTag.download,
    );

    try {
      for (int i = 0; i < poolSize; i++) {
        final workerStopwatch = Stopwatch()..start();
        AppLogger.log(
          'Download worker $i startup started',
          logLevel: LogLevel.debug,
          tag: LogTag.download,
        );
        final worker = await _PoolWorker.create(i);
        startingWorkers.add(worker);
        AppLogger.log(
          'Download worker $i ready in ${workerStopwatch.elapsedMilliseconds}ms',
          logLevel: LogLevel.info,
          tag: LogTag.download,
        );
      }

      _workers
        ..clear()
        ..addAll(startingWorkers);
      _availableWorkers
        ..clear()
        ..addAll(List<int>.generate(poolSize, (index) => index));
      _initialized = true;
      AppLogger.log(
        'Download pool ready workers=$poolSize '
        'in ${poolStopwatch.elapsedMilliseconds}ms',
        logLevel: LogLevel.info,
        tag: LogTag.download,
      );
    } catch (error, stackTrace) {
      for (final worker in startingWorkers) {
        worker.dispose();
      }
      _workers.clear();
      _availableWorkers.clear();
      _initialized = false;
      AppLogger.log(
        'Download pool startup failed after ${poolStopwatch.elapsedMilliseconds}ms; '
        'partial workers were stopped',
        logLevel: LogLevel.warning,
        tag: LogTag.download,
        error: error,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Submit a file download task (manga/anime)
  Future<void> submitFileDownload({
    required String taskId,
    required List<PageUrl> pageUrls,
    required int concurrentDownloads,
    required ItemType itemType,
    int writeMode = 0,
    int speedLimitKBs = 0,
    required void Function(DownloadProgress) onProgress,
    required FutureOr<void> Function() onComplete,
    required void Function(Exception) onError,
    void Function()? onCancelled,
    bool Function()? shouldCancel,
    int? chapterTotal,
  }) async {
    if (!_initialized) await initialize();

    // A pause may arrive while the pool is still initializing. Do not clear
    // that cancellation marker and start a task the user has already paused.
    if (shouldCancel?.call() ?? false) {
      onCancelled?.call();
      return;
    }

    AppLogger.log(
      '[ch:$taskId] pool submit pages=${pageUrls.length} '
      'pageConcurrency=$concurrentDownloads active=$activeWorkers '
      'queued=$pendingTasks',
      logLevel: LogLevel.info,
      tag: LogTag.download,
    );

    // Mark the task as active (not cancelled) and stamp a new listener version.
    downloadTaskCancellation[taskId] = false;
    final myVersion = (_listenerVersion[taskId] ?? 0) + 1;
    _listenerVersion[taskId] = myVersion;

    final receivePort = ReceivePort();
    final task = _DownloadTask(
      taskId: taskId,
      type: _TaskType.fileDownload,
      params: FileDownloadParams(
        pageUrls: pageUrls,
        concurrentDownloads: concurrentDownloads,
        itemType: itemType,
        chapterTotal: chapterTotal,
        writeMode: writeMode,
        speedLimitKBs: speedLimitKBs,
      ),
      sendPort: receivePort.sendPort,
    );

    // Listen for progress messages.
    // Key invariants:
    //  - We NEVER close early on cancellation; doing so would prevent the
    //    terminal DownloadPoolException from being processed, leaking the
    //    completer in _downloadFilesWithProgress forever.
    //  - On terminal messages (DownloadComplete / Exception) we check whether
    //    the task was cancelled at that moment and route to onCancelled instead
    //    of onComplete / onError so the download() function can exit cleanly
    //    without marking the chapter as failed.
    //  - We also check the listener version to discard messages that arrived
    //    after a newer submission (resume) claimed the same taskId.
    receivePort.listen((message) {
      if (message is _DownloadPoolLog) {
        AppLogger.log(
          '[ch:${message.taskId}] ${message.message}',
          logLevel: message.level,
          tag: LogTag.download,
        );
        return;
      }

      final isCurrent = _listenerVersion[taskId] == myVersion;

      if (message is DownloadProgress) {
        // Drop progress updates when cancelled or if superseded by a newer submission.
        if (downloadTaskCancellation[taskId] != true && isCurrent) {
          onProgress(message);
        }
        return;
      }

      // Terminal message — always process so the completer is resolved.
      final wasCancelled = downloadTaskCancellation[taskId] == true;
      if (isCurrent) {
        downloadTaskCancellation.remove(taskId);
      }
      if (isCurrent && _listenerVersion[taskId] == myVersion) {
        _listenerVersion.remove(taskId);
      }
      receivePort.close();

      if (!isCurrent) return; // Stale listener from before a resume — ignore.

      if (message is DownloadComplete) {
        if (wasCancelled) {
          onCancelled?.call();
        } else {
          Future.sync(onComplete).catchError((error, stack) {
            final exception = error is Exception
                ? error
                : Exception(error.toString());
            onError(exception);
          });
        }
      } else if (message is Exception) {
        if (wasCancelled) {
          onCancelled?.call();
        } else {
          onError(message);
        }
      }
    });

    _enqueueTask(task);
  }

  /// Submit an M3U8 segment download task
  Future<void> submitM3u8Download({
    required String taskId,
    required List<TsInfo> segments,
    required String tempDir,
    required Uint8List? key,
    required Uint8List? iv,
    required int? mediaSequence,
    int totalSegments = 0,
    int initialCompletedSegments = 0,
    int initialDownloadedBytes = 0,
    required int concurrentDownloads,
    required Map<String, String>? headers,
    required ItemType itemType,
    int? sourceId,
    int writeMode = 0,
    int speedLimitKBs = 0,
    required void Function(DownloadProgress) onProgress,
    required FutureOr<void> Function() onComplete,
    required void Function(Exception) onError,
    void Function()? onCancelled,
  }) async {
    if (!_initialized) await initialize();

    AppLogger.log(
      '[ch:$taskId] pool submit segments=${segments.length} '
      'active=$activeWorkers queued=$pendingTasks',
      logLevel: LogLevel.info,
      tag: LogTag.download,
    );

    downloadTaskCancellation[taskId] = false;
    final myVersion = (_listenerVersion[taskId] ?? 0) + 1;
    _listenerVersion[taskId] = myVersion;

    final receivePort = ReceivePort();
    final task = _DownloadTask(
      taskId: taskId,
      type: _TaskType.m3u8Download,
      params: M3u8DownloadParams(
        segments: segments,
        tempDir: tempDir,
        key: key,
        iv: iv,
        mediaSequence: mediaSequence,
        totalSegments: totalSegments > 0 ? totalSegments : segments.length,
        initialCompletedSegments: initialCompletedSegments,
        initialDownloadedBytes: initialDownloadedBytes,
        concurrentDownloads: concurrentDownloads,
        headers: headers,
        itemType: itemType,
        sourceId: sourceId,
        writeMode: writeMode,
        speedLimitKBs: speedLimitKBs,
      ),
      sendPort: receivePort.sendPort,
    );

    receivePort.listen((message) {
      final isCurrent = _listenerVersion[taskId] == myVersion;

      if (message is DownloadProgress) {
        if (downloadTaskCancellation[taskId] != true && isCurrent) {
          onProgress(message);
        }
        return;
      }

      final wasCancelled = downloadTaskCancellation[taskId] == true;
      if (isCurrent) {
        downloadTaskCancellation.remove(taskId);
      }
      if (isCurrent && _listenerVersion[taskId] == myVersion) {
        _listenerVersion.remove(taskId);
      }
      receivePort.close();

      if (!isCurrent) return;

      if (message is DownloadComplete) {
        if (wasCancelled) {
          onCancelled?.call();
        } else {
          Future.sync(onComplete).catchError((error, stack) {
            final exception = error is Exception
                ? error
                : Exception(error.toString());
            onError(exception);
          });
        }
      } else if (message is Exception) {
        if (wasCancelled) {
          onCancelled?.call();
        } else {
          onError(message);
        }
      }
    });

    _enqueueTask(task);
  }

  /// Cancel a download task. Sets the main-isolate cancel flag *and*
  /// broadcasts a cancellation message to every worker so the in-flight
  /// download loop exits at its next checkpoint instead of running to
  /// completion.
  void cancelTask(String taskId) {
    downloadTaskCancellation[taskId] = true;
    for (final worker in _workers) {
      worker.cancel(taskId);
    }
  }

  /// Add a task to the queue and try to process it
  void _enqueueTask(_DownloadTask task) {
    _taskQueue.add(task);
    AppLogger.log(
      '[ch:${task.taskId}] pool queued pending=$pendingTasks '
      'active=$activeWorkers',
      logLevel: LogLevel.debug,
      tag: LogTag.download,
    );
    _processQueue();
  }

  /// Process the task queue
  void _processQueue() {
    while (_taskQueue.isNotEmpty && _availableWorkers.isNotEmpty) {
      final task = _taskQueue.removeFirst();
      final workerIndex = _availableWorkers.first;
      _availableWorkers.remove(workerIndex);
      final worker = _workers[workerIndex];

      _liveTaskIds.add(task.taskId);
      AppLogger.log(
        '[ch:${task.taskId}] pool dispatch worker=$workerIndex '
        'active=$activeWorkers pending=$pendingTasks',
        logLevel: LogLevel.info,
        tag: LogTag.download,
      );

      worker
          .executeTask(task)
          .then<void>(
            (_) {
              _liveTaskIds.remove(task.taskId);
              _availableWorkers.add(workerIndex); // Worker is free again
              AppLogger.log(
                '[ch:${task.taskId}] pool worker=$workerIndex finished '
                'available=${_availableWorkers.length}',
                logLevel: LogLevel.info,
                tag: LogTag.download,
              );
              _processQueue(); // Process the next task
            },
            onError: (Object error, StackTrace stackTrace) {
              _liveTaskIds.remove(task.taskId);
              _availableWorkers.add(workerIndex);
              AppLogger.log(
                '[ch:${task.taskId}] pool worker=$workerIndex failed while '
                'running the task',
                logLevel: LogLevel.warning,
                tag: LogTag.download,
                error: error,
                stackTrace: stackTrace,
              );
              _processQueue();
            },
          );
    }
  }

  /// Whether [taskId] is still running on a worker or waiting in the pool.
  ///
  /// Returns false for a task that was cancelled and whose worker has already
  /// drained, which is what lets the scheduler retry it immediately instead of
  /// waiting for a staleness timeout.
  bool isTaskActive(String taskId) => _liveTaskIds.contains(taskId);

  /// Number of pending tasks
  int get pendingTasks => _taskQueue.length;

  /// Number of active workers
  int get activeWorkers => poolSize - _availableWorkers.length;

  /// Close the pool
  void dispose() {
    for (final worker in _workers) {
      worker.dispose();
    }
    _workers.clear();
    _taskQueue.clear();
    _availableWorkers.clear();
    downloadTaskCancellation.clear();
    _liveTaskIds.clear();
    _initialized = false;
    _initializationGate.reset();
  }
}

/// Coalesces concurrent first-use requests into a single worker-pool startup.
///
/// This small gate is isolated from isolate creation so its concurrency and
/// retry behavior can be covered by unit tests without starting native workers.
@visibleForTesting
class DownloadPoolInitializationGate {
  bool _initialized = false;
  Future<void>? _initializing;

  bool get isInitialized => _initialized;

  Future<void> initialize(Future<void> Function() createWorkers) {
    if (_initialized) return Future<void>.value();
    final current = _initializing;
    if (current != null) return current;

    final attempt = _runInitialization(createWorkers);
    _initializing = attempt;
    return attempt;
  }

  Future<void> _runInitialization(Future<void> Function() createWorkers) async {
    try {
      await createWorkers();
      _initialized = true;
    } finally {
      _initializing = null;
    }
  }

  void reset() {
    _initialized = false;
    _initializing = null;
  }
}

/// Supported task types
enum _TaskType { fileDownload, m3u8Download }

/// Download task
class _DownloadTask {
  final String taskId;
  final _TaskType type;
  final dynamic params;
  final SendPort sendPort;

  _DownloadTask({
    required this.taskId,
    required this.type,
    required this.params,
    required this.sendPort,
  });
}

/// Lightweight diagnostic event forwarded from a download isolate.
class _DownloadPoolLog {
  final String taskId;
  final String message;
  final LogLevel level;

  const _DownloadPoolLog(this.taskId, this.message, this.level);
}

/// Parameters for file download
class FileDownloadParams {
  final List<PageUrl> pageUrls;
  final int concurrentDownloads;
  final ItemType itemType;

  /// Size of the whole chapter, including the pages already on disk.
  ///
  /// [pageUrls] only holds the pages still missing, so a resumed chapter can
  /// pass a single page. Judging the transfer against that subset made
  /// "1 of 1 pending page failed" look like "the whole chapter failed", which
  /// discarded a chapter that was already 16/17 complete and failed again on
  /// every relaunch. The outcome is decided against this denominator instead.
  final int? _chapterTotal;
  int get chapterTotal => _chapterTotal ?? pageUrls.length;

  /// Mode d'écriture disque :
  /// 0 = .part + rename atomique (défaut, reprise Range possible)
  /// 1 = pré-allocation de l'espace puis écriture
  /// 2 = direct au chemin final (legacy, risqué sur interruption)
  final int writeMode;

  /// Limite de débit globale en KB/s (0 = illimité) — Speed Master.
  final int speedLimitKBs;

  FileDownloadParams({
    required this.pageUrls,
    required this.concurrentDownloads,
    required this.itemType,
    int? chapterTotal,
    this.writeMode = 0,
    this.speedLimitKBs = 0,
  }) : _chapterTotal = chapterTotal == null || chapterTotal < pageUrls.length
           ? null
           : chapterTotal;
}

/// Parameters for M3U8 download
class M3u8DownloadParams {
  final List<TsInfo> segments;
  final String tempDir;
  final Uint8List? key;
  final Uint8List? iv;
  final int? mediaSequence;

  /// Total segments in the original playlist, including segments already on
  /// disk when this task is resumed.
  final int totalSegments;
  final int initialCompletedSegments;
  final int initialDownloadedBytes;
  final int concurrentDownloads;
  final Map<String, String>? headers;
  final ItemType itemType;

  /// Extension (source) id — used when a blocked segment must be replayed in
  /// the browser session of its host.
  final int? sourceId;

  /// Voir [FileDownloadParams.writeMode] — appliqué au fichier fusionné final.
  final int writeMode;

  /// Limite de débit globale en KB/s (0 = illimité) — Speed Master.
  final int speedLimitKBs;

  M3u8DownloadParams({
    required this.segments,
    required this.tempDir,
    required this.key,
    required this.iv,
    required this.mediaSequence,
    this.totalSegments = 0,
    this.initialCompletedSegments = 0,
    this.initialDownloadedBytes = 0,
    required this.concurrentDownloads,
    required this.headers,
    required this.itemType,
    this.sourceId,
    this.writeMode = 0,
    this.speedLimitKBs = 0,
  });
}

/// Converts the Speed Master setting (KB/s, 0 = unlimited) into bytes per
/// second, the unit the token bucket counts in.
///
/// The setting is stored in kilobytes; passing it to the bucket unchanged
/// capped a "500 KB/s" limit at 500 B/s, so every page ran past the 30 s image
/// timeout and the chapter died after the first page, on every retry.
@visibleForTesting
double throttleBytesPerSecond(int kiloBytesPerSec) =>
    kiloBytesPerSec > 0 ? kiloBytesPerSec * 1024.0 : 0;

/// Token-bucket partagé entre tous les slots d'une même tâche — implémente la
/// limite de débit du Speed Master sans bloquer les autres téléchargements.
///
/// Public so the accounting can be regression tested: the earlier version slept
/// for the deficit and never charged it, which silently doubled the limit.
class DownloadThrottle {
  final double bytesPerSec;
  double _tokens;
  DateTime _lastRefill;

  DownloadThrottle(this.bytesPerSec)
    : _tokens = bytesPerSec, // burst initial = 1 s de budget
      _lastRefill = DateTime.now();

  factory DownloadThrottle.fromKiloBytesPerSecond(int kiloBytesPerSec) =>
      DownloadThrottle(throttleBytesPerSecond(kiloBytesPerSec));

  /// Tokens currently available, without refilling. Test hook.
  @visibleForTesting
  double get remainingTokens => _tokens;

  /// Refills and charges [n] without waiting. Returns false when the bucket is
  /// short, so a test can assert the accounting without real delays.
  @visibleForTesting
  bool tryTake(int n) {
    if (bytesPerSec <= 0 || n <= 0) return true;
    _refill();
    if (_tokens < n) return false;
    _tokens -= n;
    return true;
  }

  void _refill() {
    final now = DateTime.now();
    final secs = now.difference(_lastRefill).inMicroseconds / 1e6;
    if (secs <= 0) return;
    // Burst cap à 2 s de budget pour rester réactif sans écraser la limite.
    _tokens = math.min(bytesPerSec * 2, _tokens + bytesPerSec * secs);
    _lastRefill = now;
  }

  /// Waits until [n] bytes may be sent, then charges them to the bucket.
  ///
  /// The previous version slept for the deficit and returned without charging,
  /// so every caller got its bytes for free after the first sleep — the limit
  /// leaked to roughly double the configured rate.
  Future<void> acquire(int n) async {
    if (bytesPerSec <= 0 || n <= 0) return;
    while (true) {
      _refill();
      if (_tokens >= n) {
        _tokens -= n;
        return;
      }
      final deficit = n - _tokens;
      await Future<void>.delayed(
        Duration(milliseconds: (deficit / bytesPerSec * 1000).ceil()),
      );
    }
  }
}

/// Pool worker that executes tasks in a persistent Isolate
class _PoolWorker {
  final int id;
  Isolate? _isolate;
  late SendPort _sendPort;
  late ReceivePort _receivePort;
  SendPort? _cancelPort;
  final Completer<void> _ready = Completer();

  _PoolWorker._(this.id);

  static Future<_PoolWorker> create(int id) async {
    final worker = _PoolWorker._(id);
    await worker._spawn();
    return worker;
  }

  Future<void> _spawn() async {
    _receivePort = ReceivePort();
    final taskPortCompleter = Completer<SendPort>();
    final cancelPortCompleter = Completer<SendPort>();

    try {
      _isolate = await Isolate.spawn(
        _workerEntryPoint,
        _WorkerInit(id, _receivePort.sendPort, BrowserBridge.startServer()),
      );

      // The worker first sends back its task SendPort, then its cancel
      // SendPort. Bound this wait: Rust initialization can fail inside the
      // isolate before it reaches the handshake, otherwise the queue hangs.
      _receivePort.listen((message) {
        if (message is _WorkerHandshake) {
          if (!taskPortCompleter.isCompleted) {
            taskPortCompleter.complete(message.taskPort);
          }
          if (!cancelPortCompleter.isCompleted) {
            cancelPortCompleter.complete(message.cancelPort);
          }
        } else if (message is SendPort && !taskPortCompleter.isCompleted) {
          // Backwards-compatible path for workers that only send a task port.
          taskPortCompleter.complete(message);
          if (!cancelPortCompleter.isCompleted) {
            cancelPortCompleter.completeError(
              StateError('Worker $id did not provide a cancellation port'),
            );
          }
        }
      });

      final ports =
          await Future.wait<SendPort>([
            taskPortCompleter.future,
            cancelPortCompleter.future,
          ]).timeout(
            const Duration(seconds: 20),
            onTimeout: () => throw TimeoutException(
              'Download worker $id did not complete its startup handshake '
              'within 20 seconds',
            ),
          );

      _sendPort = ports[0];
      _cancelPort = ports[1];
      _ready.complete();
    } catch (error, stackTrace) {
      _receivePort.close();
      _isolate?.kill();
      AppLogger.log(
        'Download worker $id failed to start',
        logLevel: LogLevel.warning,
        tag: LogTag.download,
        error: error,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Execute a task in this worker
  Future<void> executeTask(_DownloadTask task) async {
    await _ready.future;

    final completer = Completer<void>();

    // Create a port to receive messages from this worker
    final taskPort = ReceivePort();

    taskPort.listen((message) {
      // Forward the message to the original task port
      task.sendPort.send(message);

      if (message is DownloadComplete || message is Exception) {
        taskPort.close();
        if (!completer.isCompleted) completer.complete();
      }
    });

    // Send the task to the worker
    _sendPort.send(
      _WorkerTask(
        taskId: task.taskId,
        type: task.type,
        params: task.params,
        replyPort: taskPort.sendPort,
      ),
    );

    return completer.future;
  }

  /// Tell the worker isolate to abort the named task at its next checkpoint.
  void cancel(String taskId) {
    final port = _cancelPort;
    if (port != null) {
      port.send(_CancelMessage(taskId));
    }
  }

  void dispose() {
    _isolate?.kill();
    _receivePort.close();
  }
}

/// Worker initialization message
class _WorkerInit {
  final int workerId;
  final SendPort mainPort;

  /// Root-isolate port that serves browser requests for blocked hosts.
  final SendPort? browserPort;
  _WorkerInit(this.workerId, this.mainPort, [this.browserPort]);
}

/// Sent from the worker back to the main isolate once both SendPorts
/// are ready. Replaces the old "send raw SendPort" pattern so cancellation
/// can be wired up before any task is dispatched.
class _WorkerHandshake {
  final SendPort taskPort;
  final SendPort cancelPort;
  _WorkerHandshake(this.taskPort, this.cancelPort);
}

/// Sent from the main isolate to a worker over its dedicated cancel port.
class _CancelMessage {
  final String taskId;
  _CancelMessage(this.taskId);
}

/// Task sent to the worker
class _WorkerTask {
  final String taskId;
  final _TaskType type;
  final dynamic params;
  final SendPort replyPort;

  _WorkerTask({
    required this.taskId,
    required this.type,
    required this.params,
    required this.replyPort,
  });
}

/// Bounds how many segments are fetched through the browser at once.
///
/// The whole point of the browser path is that one WebView session serves a
/// host, and every payload crosses the bridge as base64. Letting 32 slots
/// stream through it at once would hold tens of megabytes in the engine for no
/// extra speed, so the browser path runs at most this many segments in flight.
const int _kBrowserSegmentConcurrency = 3;

/// Counting semaphore for the browser segment path.
class _BrowserSegmentGate {
  int _available = _kBrowserSegmentConcurrency;
  final List<Completer<void>> _waiters = [];

  Future<void> acquire() async {
    if (_available > 0) {
      _available--;
      return;
    }
    final waiter = Completer<void>();
    _waiters.add(waiter);
    await waiter.future;
  }

  void release() {
    if (_waiters.isNotEmpty) {
      _waiters.removeAt(0).complete();
      return;
    }
    _available++;
  }
}

final _BrowserSegmentGate _browserSegmentGate = _BrowserSegmentGate();

/// Hosts whose CDN refuses this app's native client: once the browser has
/// served one segment of a host, later segments go straight to the browser
/// instead of paying a doomed native request first.
final Set<String> _browserRequiredHosts = <String>{};

/// Per-isolate set of cancelled task IDs. Updated by the cancellation
/// listener (non-blocking) and consulted by the download loops between
/// segments/files so they can short-circuit cleanly.
final Set<String> _workerCancelledTasks = <String>{};

/// Converts any exception to a sendable form so it can cross isolate
/// boundaries via [SendPort].
///
/// [RhttpClient] (and other flutter_rust_bridge objects) hold a [RustArc]
/// which is NOT sendable between Dart isolates. Forwarding a raw
/// [RhttpWrappedClientException] / [DownloadPoolException] that wraps one
/// causes: "Illegal argument in isolate message: object is unsendable".
///
/// A [DownloadPoolException] is converted to [DownloadPoolFailure], which
/// keeps the structured fields (partial counts, `Retry-After`) that the main
/// isolate needs to tell "3 of 40 pages missing" from "the whole chapter
/// failed", while dropping the unsendable wrapped error.
Exception _toSendable(Object e) {
  if (e is DownloadPoolException) {
    return DownloadPoolFailure(
      e.message,
      retryable: e.retryable,
      retryAfter: e.retryAfter,
      failedCount: e.failedCount,
      totalCount: e.totalCount,
    );
  }
  return Exception(e.toString());
}

/// Sendable snapshot of a [DownloadPoolException] for the isolate boundary.
class DownloadPoolFailure implements Exception {
  final String message;
  final bool retryable;
  final Duration? retryAfter;
  final int failedCount;
  final int totalCount;

  const DownloadPoolFailure(
    this.message, {
    this.retryable = true,
    this.retryAfter,
    this.failedCount = 0,
    this.totalCount = 0,
  });

  bool get isPartial => failedCount > 0 && failedCount < totalCount;

  @override
  String toString() => 'DownloadPoolException: $message';
}

/// Isolate worker entry point
void _workerEntryPoint(_WorkerInit init) async {
  // Initialize dependencies in the Isolate
  await RustLib.init();

  // Let this worker replay a CDN request that Cloudflare refuses to the native
  // client inside the root isolate's browser session (same mechanism the
  // extension workers use). `browserPort` is the browser server port — NOT the
  // task port, whose listener only knows the startup handshake. A `null` port
  // simply means no browser is available and the native path stands alone.
  final browserPort = init.browserPort;
  if (browserPort != null) BrowserBridge.connect(browserPort);

  final httpClient = MClient.httpClient(
    settings: const ClientSettings(
      throwOnStatusCode: false,
      tlsSettings: TlsSettings(verifyCertificates: true),
    ),
  );
  // Surrit (MissAV) segments are refused by the Rust client's TLS fingerprint
  // and served to Dart's `HttpClient`. Selecting per segment keeps the pooled
  // Rust client for every other host.
  final dartHttpClient = MClient.httpClient(
    reqcopyWith: const {'useDartHttpClient': true},
  );

  // Create the receive ports for this worker: one for tasks, one for
  // cancel messages. The cancel port uses listen() so it processes
  // messages even while the task port's await-for is busy.
  final receivePort = ReceivePort();
  final cancelPort = ReceivePort();
  cancelPort.listen((message) {
    if (message is _CancelMessage) {
      _workerCancelledTasks.add(message.taskId);
    }
  });

  // Send both SendPorts back to the main isolate via a single handshake.
  init.mainPort.send(
    _WorkerHandshake(receivePort.sendPort, cancelPort.sendPort),
  );

  if (kDebugMode) {
    if (kDebugMode) print('[Worker ${init.workerId}] Ready');
  }

  // Listen for tasks
  await for (final message in receivePort) {
    if (message is _WorkerTask) {
      // Reset cancellation state for this taskId in case it was reused.
      _workerCancelledTasks.remove(message.taskId);
      try {
        if (message.type == _TaskType.fileDownload) {
          await _processFileDownload(
            message.taskId,
            message.params as FileDownloadParams,
            message.replyPort,
            httpClient,
          );
        } else if (message.type == _TaskType.m3u8Download) {
          await _processM3u8Download(
            message.taskId,
            message.params as M3u8DownloadParams,
            message.replyPort,
            httpClient,
            dartHttpClient,
          );
        }
      } catch (e) {
        // Keep the cause in the message: the main isolate recognises a rate
        // limit by reading the failure text, and a bare "Task failed" made a
        // 429 look like a broken chapter, so the host was never cooled down
        // and the next chapter hit the same wall.
        final cause = _failureCause(e);
        message.replyPort.send(
          _toSendable(
            DownloadPoolException(
              'Task failed${cause == null ? '' : ' ($cause)'}',
              e,
            ),
          ),
        );
      } finally {
        _workerCancelledTasks.remove(message.taskId);
      }
    }
  }
}

bool _isCancelled(String taskId) => _workerCancelledTasks.contains(taskId);

/// Passes over the page list: the first one, then a retry for the pages it
/// left behind.
///
/// A page already retries internally with backoff; these passes exist for the
/// failures that outlive that, typically a connection reset or a short burst
/// limit. Three passes bound the extra work to a few seconds while still
/// turning "one page, then the chapter fails" into a completed chapter.
const int _kPageRetryPasses = 3;

/// Pause between two passes, so a host that just refused us gets a breath
/// instead of the same burst that failed a moment ago.
const Duration _kPageRetryPassDelay = Duration(seconds: 2);

/// Whether the pass that just ran gets another one.
@visibleForTesting
bool shouldRetryPagePass({required int passIndex}) =>
    passIndex + 1 < _kPageRetryPasses;

/// Process a file download
///
/// Uses a sliding-window (circular slot buffer) so a slow file never
/// blocks other slots from starting — every freed slot is immediately
/// filled from the queue.
Future<void> _processFileDownload(
  String taskId,
  FileDownloadParams params,
  SendPort replyPort,
  Client client,
) async {
  int completed = 0;
  final total = params.pageUrls.length;
  final attemptToken =
      '${DateTime.now().microsecondsSinceEpoch}-${Isolate.current.hashCode}';

  if (total == 0) {
    replyPort.send(
      _DownloadPoolLog(
        taskId,
        'transfer skipped because there are no pending pages',
        LogLevel.warning,
      ),
    );
    replyPort.send(DownloadComplete());
    return;
  }

  final int concurrency = params.concurrentDownloads.clamp(1, 32);
  final slots = List<Future<void>>.filled(concurrency, Future<void>.value());

  try {
    final throttle = DownloadThrottle.fromKiloBytesPerSecond(
      params.speedLimitKBs,
    );
    replyPort.send(
      _DownloadPoolLog(
        taskId,
        'transfer started pages=$total pageConcurrency=$concurrency',
        LogLevel.info,
      ),
    );
    // Circular slot buffer: slot i is awaited before launching item i,
    // guaranteeing at most `concurrency` downloads in flight at once.
    //
    // A page that keeps failing after its own retries must not abort the
    // chapter: a 40-page chapter used to be thrown away because page 31 got a
    // 429, and the next attempt re-downloaded the first 30 pages for nothing.
    // Pages are attempted in order, failures are collected, and the task only
    // fails when nothing usable came back at all — otherwise the chapter is
    // reported as partially complete so the user sees which pages are missing
    // instead of a generic failure.
    Object? firstError;
    StackTrace? firstStackTrace;
    var failedPages = <PageUrl>[];

    // One pass over [queue]: page i is launched into slot i % concurrency,
    // which keeps at most `concurrency` requests in flight. Every future is
    // drained before the pass returns, so a later pass can never race with
    // writes from this one on the same temporary file.
    Future<void> runPass(List<PageUrl> queue, int passIndex) async {
      for (var i = 0; i < queue.length; i++) {
        if (_isCancelled(taskId)) break;

        final slotIdx = i % concurrency;
        await slots[slotIdx];
        if (_isCancelled(taskId)) break;

        final pageUrl = queue[i];
        slots[slotIdx] =
            _downloadFile(
                  taskId,
                  pageUrl,
                  client,
                  params.itemType,
                  replyPort,
                  writeMode: params.writeMode,
                  throttle: throttle,
                  stagingSuffix: '$attemptToken-$passIndex-$i',
                  onImageProgress: params.itemType == ItemType.manga
                      ? (downloadedBytes, totalBytes) {
                          replyPort.send(
                            DownloadProgress(
                              completed,
                              total,
                              params.itemType,
                              pageUrl: pageUrl,
                              downloadedBytes: downloadedBytes,
                              totalBytes: totalBytes,
                            ),
                          );
                        }
                      : null,
                )
                .then((_) {
                  if (params.itemType != ItemType.anime) {
                    completed++;
                    replyPort.send(
                      DownloadProgress(
                        pageUrl: pageUrl,
                        completed,
                        total,
                        params.itemType,
                      ),
                    );
                  }
                })
                .catchError((Object error, StackTrace stackTrace) {
                  firstError ??= DownloadPoolException(
                    'Error downloading ${pageUrl.fileName}',
                    error,
                  );
                  firstStackTrace ??= stackTrace;
                  failedPages.add(pageUrl);
                  replyPort.send(
                    _DownloadPoolLog(
                      taskId,
                      'page failed '
                      'file=${path.basename(pageUrl.fileName ?? "?")} '
                      'error=$error',
                      LogLevel.warning,
                    ),
                  );
                });
      }
      await Future.wait(slots, eagerError: false);
    }

    // A single transient failure used to end the whole chapter: one page hit a
    // reset or a 429 after its own retries and the run stopped there, so the
    // user saw "one page downloaded, then it fails" and every relaunch died at
    // the same place. Pages left behind are retried in their own pass, which
    // also keeps the pages that do work instead of throwing them away.
    var queue = params.pageUrls;
    for (var pass = 0; pass < _kPageRetryPasses; pass++) {
      failedPages = <PageUrl>[];
      firstError = null;
      firstStackTrace = null;
      await runPass(queue, pass);

      if (_isCancelled(taskId)) {
        replyPort.send(
          _toSendable(
            DownloadPoolException('Task $taskId cancelled by user', null),
          ),
        );
        return;
      }
      if (failedPages.isEmpty) break;

      queue = List<PageUrl>.of(failedPages);
      if (shouldRetryPagePass(passIndex: pass)) {
        replyPort.send(
          _DownloadPoolLog(
            taskId,
            'retrying ${queue.length}/$total failed page(s) '
            '(pass ${pass + 2}/$_kPageRetryPasses)',
            LogLevel.info,
          ),
        );
        await Future<void>.delayed(_kPageRetryPassDelay);
      }
    }

    if (_isCancelled(taskId)) {
      replyPort.send(
        _toSendable(
          DownloadPoolException('Task $taskId cancelled by user', null),
        ),
      );
      return;
    }

    final outcome = resolvePageTransferOutcome(
      failedCount: failedPages.length,
      // The chapter denominator, not the pending subset: when a resume leaves
      // one page to fetch, that page failing means a partial chapter (16/17 on
      // disk), not a failed one. Using `total` here marked the chapter failed,
      // dropped the 16 verified pages and failed again on every relaunch.
      total: params.chapterTotal,
    );
    switch (outcome) {
      case PageTransferOutcome.failed:
        Error.throwWithStackTrace(firstError!, firstStackTrace!);
      case PageTransferOutcome.partial:
        replyPort.send(
          _DownloadPoolLog(
            taskId,
            'transfer finished with ${failedPages.length}/'
            '${params.chapterTotal} pages failed',
            LogLevel.warning,
          ),
        );
        // Keep the underlying cause in the message: the caller needs it to
        // recognise a rate limit (and cool the host down) rather than treat a
        // throttled host like a broken one.
        final cause = _failureCause(firstError);
        replyPort.send(
          _toSendable(
            DownloadPoolException.partial(
              '${failedPages.length} page(s) sur ${params.chapterTotal} '
              'n’ont pas pu être téléchargées'
              '${cause == null ? "" : " ($cause)"}',
              firstError,
              failedPages.length,
              params.chapterTotal,
            ),
          ),
        );
        return;
      case PageTransferOutcome.complete:
        break;
    }

    replyPort.send(
      _DownloadPoolLog(taskId, 'all $total pages transferred', LogLevel.info),
    );
    replyPort.send(DownloadComplete());
  } catch (e) {
    // A slot awaited while scheduling can fail before the final wait. Drain
    // every other slot before sending the terminal event so no page can keep
    // writing after the scheduler releases this chapter.
    await Future.wait(slots, eagerError: false).catchError((_) => <void>[]);
    replyPort.send(_toSendable(DownloadPoolException('Download failed', e)));
  }
}

/// Download an individual file.
///
/// Disk-write safety ([writeMode]):
///  0 = `.part` + atomic rename (default). A partially-written file stays
///      as `<name>.part` and is **resumed** via HTTP Range on retry/restart,
///      and remains playable if the user pauses (partial file readable).
///  1 = Pre-allocation: reserve the full Content-Length up front (no resume).
///  2 = Legacy direct write to final path (risky on interruption).
///
/// [throttle] implements the Speed Master per-task bandwidth cap.
class _ParsedContentRange {
  final int start;
  final int end;
  final int? total;

  const _ParsedContentRange(this.start, this.end, this.total);
}

String? _responseHeader(StreamedResponse response, String name) {
  final lower = name.toLowerCase();
  for (final entry in response.headers.entries) {
    if (entry.key.toLowerCase() == lower) return entry.value;
  }
  return null;
}

_ParsedContentRange? _parseContentRange(String? value) {
  if (value == null) return null;
  final trimmed = value.trim();
  final unsatisfied = RegExp(r'^bytes\s+\*/(\d+)$').firstMatch(trimmed);
  if (unsatisfied != null) {
    final total = int.tryParse(unsatisfied.group(1)!);
    return total == null ? null : _ParsedContentRange(0, -1, total);
  }
  final match = RegExp(r'^bytes\s+(\d+)-(\d+)/(\d+|\*)$').firstMatch(trimmed);
  if (match == null) return null;
  final start = int.tryParse(match.group(1)!);
  final end = int.tryParse(match.group(2)!);
  final total = match.group(3) == '*' ? null : int.tryParse(match.group(3)!);
  if (start == null ||
      end == null ||
      start > end ||
      (match.group(3) != '*' && total == null) ||
      (total != null && total <= end)) {
    return null;
  }
  return _ParsedContentRange(start, end, total);
}

Future<Map<String, dynamic>> _readPartMetadata(File metadataFile) async {
  for (final candidate in <File>[
    metadataFile,
    File('${metadataFile.path}.tmp'),
  ]) {
    try {
      if (!await candidate.exists()) continue;
      final decoded = jsonDecode(await candidate.readAsString());
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {
      // Try the atomic-write staging file if the primary sidecar was cut off.
    }
  }
  return <String, dynamic>{};
}

Future<void> _deletePartMetadata(File metadataFile) async {
  for (final candidate in <File>[
    metadataFile,
    File('${metadataFile.path}.tmp'),
  ]) {
    try {
      if (await candidate.exists()) await candidate.delete();
    } catch (_) {
      // Cleanup must not hide the transfer result.
    }
  }
}

Future<int?> _probeContentLength(
  Client client,
  Uri uri,
  Map<String, String> headers,
) async {
  try {
    final head = Request('HEAD', uri);
    head.headers.addAll(headers);
    final headResponse = await client
        .send(head)
        .timeout(const Duration(seconds: 15));
    await headResponse.stream.drain();
    final headLength = trustedDownloadByteCount(headResponse.contentLength);
    if (headLength != null) return headLength;
  } catch (_) {
    // Some CDNs reject HEAD. Fall through to the one-byte range probe.
  }

  // A number of video CDNs omit Content-Length on HEAD but expose the real
  // representation size in Content-Range for a one-byte range request. The
  // response body is cancelled immediately; no media is downloaded to disk.
  try {
    final probe = Request('GET', uri);
    probe.headers.addAll(headers);
    probe.headers['Range'] = 'bytes=0-0';
    final response = await client
        .send(probe)
        .timeout(const Duration(seconds: 15));
    try {
      final parsed = _parseContentRange(
        _responseHeader(response, 'content-range'),
      );
      if ((response.statusCode == 206 || response.statusCode == 416) &&
          trustedDownloadByteCount(parsed?.total) != null) {
        return trustedDownloadByteCount(parsed?.total);
      }
      // A server may ignore Range but still provide the full size in 200.
      if (response.statusCode == 200 &&
          trustedDownloadByteCount(response.contentLength) != null) {
        return trustedDownloadByteCount(response.contentLength);
      }
    } finally {
      await response.stream.listen((_) {}).cancel();
    }
  } catch (_) {
    // Total size is genuinely unavailable; the streaming GET still works.
  }
  return null;
}

@visibleForTesting
String? imageDownloadResponseError({
  required int statusCode,
  required Map<String, String> headers,
  required List<int> bodyBytes,
  int? receivedBytes,
  int? expectedBytes,
  List<int>? tailBytes,
}) {
  if (statusCode != 200 && statusCode != 206) return 'HTTP $statusCode';
  final actualLength = receivedBytes ?? bodyBytes.length;
  if (actualLength <= 0 || bodyBytes.isEmpty) return 'empty response body';

  String? header(String name) {
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == name) return entry.value;
    }
    return null;
  }

  final declaredLength =
      expectedBytes ?? int.tryParse(header('content-length') ?? '');
  if (declaredLength != null &&
      declaredLength > 0 &&
      declaredLength != actualLength) {
    return 'incomplete response body ($actualLength/$declaredLength bytes)';
  }

  final contentType =
      header('content-type')?.split(';').first.trim().toLowerCase() ?? '';
  if (contentType.startsWith('text/') ||
      contentType.startsWith('application/xhtml+xml') ||
      contentType.startsWith('application/json') ||
      contentType.endsWith('+json')) {
    return 'unexpected $contentType response';
  }

  final prefix = utf8
      .decode(bodyBytes.take(512).toList(), allowMalformed: true)
      .trimLeft()
      .toLowerCase();
  if (prefix.startsWith('<!doctype html') ||
      prefix.startsWith('<html') ||
      prefix.startsWith('<head')) {
    return 'server returned an HTML page instead of an image';
  }
  if (!isReusableImagePayload(
    length: actualLength,
    prefix: bodyBytes,
    tail:
        tailBytes ??
        bodyBytes
            .skip(bodyBytes.length > 32 ? bodyBytes.length - 32 : 0)
            .toList(),
  )) {
    return 'image payload is incomplete or invalid';
  }
  return null;
}

/// Lightweight image integrity check used before reusing cached page files.
///
/// It checks common image signatures and their terminal markers without
/// decoding the whole image. Unknown image formats remain reusable when they
/// have a plausible size and do not look like an error page.
@visibleForTesting
bool isRetryableImageHttpStatus(int statusCode) =>
    statusCode == 408 ||
    statusCode == 425 ||
    statusCode == 429 ||
    statusCode >= 500;

@visibleForTesting
bool isReusableImagePayload({
  required int length,
  required List<int> prefix,
  required List<int> tail,
}) {
  if (length < 16 || prefix.isEmpty) return false;

  final text = utf8
      .decode(prefix.take(512).toList(), allowMalformed: true)
      .trimLeft()
      .toLowerCase();
  if (text.startsWith('<!doctype html') ||
      text.startsWith('<html') ||
      text.startsWith('<head') ||
      text.startsWith('{"error"') ||
      text.startsWith('{"message"') ||
      text.startsWith('access denied') ||
      text.startsWith('not found')) {
    return false;
  }

  bool startsWith(List<int> signature) {
    if (prefix.length < signature.length) return false;
    for (var index = 0; index < signature.length; index++) {
      if (prefix[index] != signature[index]) return false;
    }
    return true;
  }

  bool endsWith(List<int> signature) {
    if (tail.length < signature.length) return false;
    final offset = tail.length - signature.length;
    for (var index = 0; index < signature.length; index++) {
      if (tail[offset + index] != signature[index]) return false;
    }
    return true;
  }

  const jpegSignature = [0xff, 0xd8, 0xff];
  if (startsWith(jpegSignature)) {
    return length >= 4 && endsWith(const [0xff, 0xd9]);
  }

  const pngSignature = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];
  if (startsWith(pngSignature)) {
    return length >= 45 &&
        endsWith(const [
          0x00,
          0x00,
          0x00,
          0x00,
          0x49,
          0x45,
          0x4e,
          0x44,
          0xae,
          0x42,
          0x60,
          0x82,
        ]);
  }

  if (startsWith(const [0x47, 0x49, 0x46, 0x38])) {
    return length >= 14 && endsWith(const [0x3b]);
  }

  if (startsWith(const [0x52, 0x49, 0x46, 0x46]) &&
      prefix.length >= 12 &&
      prefix[8] == 0x57 &&
      prefix[9] == 0x45 &&
      prefix[10] == 0x42 &&
      prefix[11] == 0x50) {
    final declaredLength =
        prefix[4] | (prefix[5] << 8) | (prefix[6] << 16) | (prefix[7] << 24);
    return length >= 16 && declaredLength + 8 <= length;
  }

  if (startsWith(const [0x42, 0x4d]) && prefix.length >= 6) {
    final declaredLength =
        prefix[2] | (prefix[3] << 8) | (prefix[4] << 16) | (prefix[5] << 24);
    return length >= 16 && (declaredLength == 0 || declaredLength <= length);
  }

  if (text.startsWith('<?xml') || text.startsWith('<svg')) {
    final tailText = utf8.decode(tail, allowMalformed: true).toLowerCase();
    return tailText.contains('</svg>');
  }

  return true;
}

/// Reads only the beginning and end of a cached image, not the entire file.
Future<bool> isReusableDownloadedImage(File file) async {
  try {
    final length = await file.length();
    if (length < 16) return false;
    final handle = await file.open();
    try {
      final prefix = await handle.read(512);
      await handle.setPosition(length > 32 ? length - 32 : 0);
      final tail = await handle.read(32);
      return isReusableImagePayload(length: length, prefix: prefix, tail: tail);
    } finally {
      await handle.close();
    }
  } catch (_) {
    return false;
  }
}

Future<(List<int>, List<int>)> _readImageEdges(File file) async {
  final handle = await file.open();
  try {
    final length = await handle.length();
    final prefix = await handle.read(512);
    await handle.setPosition(length > 32 ? length - 32 : 0);
    return (prefix, await handle.read(32));
  } finally {
    await handle.close();
  }
}

Future<void> _installStagedImage({
  required File part,
  required File output,
  required File backup,
}) async {
  try {
    await part.rename(output.path);
    return;
  } catch (_) {
    if (!await output.exists()) rethrow;
  }

  if (await backup.exists()) await backup.delete();
  await output.rename(backup.path);
  try {
    await part.rename(output.path);
  } catch (_) {
    if (await backup.exists()) await backup.rename(output.path);
    rethrow;
  }
  try {
    if (await backup.exists()) await backup.delete();
  } catch (_) {
    // Keep the verified new image even if removing the old backup fails.
  }
}

Future<void> _downloadResumableImage({
  required String taskId,
  required String outputPath,
  required PageUrl pageUrl,
  required Client client,
  required String backupSuffix,
  DownloadThrottle? throttle,
  void Function(int downloadedBytes, int? totalBytes)? onProgress,
}) async {
  const imageTimeout = Duration(seconds: 30);
  final part = File('$outputPath.part');
  final metadataFile = File('$outputPath.part.meta');
  final output = File(outputPath);
  final backup = File('$outputPath.backup.$backupSuffix');

  final receivedBytes = await _withRetry<int>(() async {
    final metadata = await _readPartMetadata(metadataFile);
    var offset = await part.exists() ? await part.length() : 0;
    if (offset > 0 && metadata['url'] != pageUrl.url) {
      if (await part.exists()) await part.delete();
      await _deletePartMetadata(metadataFile);
      metadata.clear();
      offset = 0;
    }
    if (offset == 0 && await part.exists() && await part.length() == 0) {
      await part.delete();
    }

    final request = Request('GET', Uri.parse(pageUrl.url));
    request.headers.addAll(pageUrl.headers ?? const {});
    request.headers.removeWhere(
      (key, _) =>
          key.toLowerCase() == 'accept-encoding' ||
          key.toLowerCase() == 'range' ||
          key.toLowerCase() == 'if-range',
    );
    request.headers['Accept-Encoding'] = 'identity';

    var savedEtag = metadata['etag'] is String
        ? metadata['etag'] as String
        : null;
    var savedLastModified = metadata['lastModified'] is String
        ? metadata['lastModified'] as String
        : null;
    if (offset > 0) {
      request.headers['Range'] = 'bytes=$offset-';
      if (savedEtag?.isNotEmpty == true) {
        request.headers['If-Range'] = savedEtag!;
      } else if (savedLastModified?.isNotEmpty == true) {
        request.headers['If-Range'] = savedLastModified!;
      }
    }

    final response = await client
        .send(request)
        .timeout(
          imageTimeout,
          onTimeout: () => throw DownloadPoolException(
            'Image timeout after ${imageTimeout.inSeconds}s',
          ),
        );
    final range = _parseContentRange(
      _responseHeader(response, 'content-range'),
    );
    if (response.statusCode == 416) {
      await response.stream.listen((_) {}).cancel();
      final remoteTotal = trustedDownloadByteCount(range?.total);
      if (offset > 0 &&
          remoteTotal == offset &&
          await isReusableDownloadedImage(part)) {
        onProgress?.call(offset, remoteTotal);
        return offset;
      }
      if (await part.exists()) await part.delete();
      await _deletePartMetadata(metadataFile);
      throw DownloadPoolException(
        'HTTP 416 while resuming ${path.basename(outputPath)}',
      );
    }

    if (response.statusCode != 200 && response.statusCode != 206) {
      await response.stream.listen((_) {}).cancel();
      throw DownloadPoolException.policy(
        'Invalid image response for ${path.basename(outputPath)}: '
        'HTTP ${response.statusCode}',
        retryable: isRetryableImageHttpStatus(response.statusCode),
        retryAfter: response.statusCode == 429 || response.statusCode == 503
            ? parseRetryAfter(_responseHeader(response, 'retry-after'))
            : null,
      );
    }

    final resumed = response.statusCode == 206;
    if (resumed &&
        (offset <= 0 || range == null || range.start != offset)) {
      await response.stream.listen((_) {}).cancel();
      if (await part.exists()) await part.delete();
      await _deletePartMetadata(metadataFile);
      throw DownloadPoolException(
        'Invalid Content-Range while resuming ${path.basename(outputPath)}',
      );
    }

    final responseEtag = _responseHeader(response, 'etag');
    final responseLastModified = _responseHeader(response, 'last-modified');
    final validatorsChanged =
        resumed &&
        ((savedEtag != null &&
                responseEtag != null &&
                savedEtag != responseEtag) ||
            (savedLastModified != null &&
                responseLastModified != null &&
                savedLastModified != responseLastModified));
    if (validatorsChanged) {
      await response.stream.listen((_) {}).cancel();
      if (await part.exists()) await part.delete();
      await _deletePartMetadata(metadataFile);
      throw DownloadPoolException(
        'Image changed while resuming ${path.basename(outputPath)}',
      );
    }

    if (!resumed && offset > 0) {
      // The server ignored Range or If-Range no longer matched; start cleanly
      // from the complete 200 response rather than appending duplicate bytes.
      offset = 0;
      metadata.clear();
      savedEtag = null;
      savedLastModified = null;
    }

    final bodyLength = trustedDownloadByteCount(response.contentLength);
    final responseTotal =
        trustedDownloadByteCount(range?.total) ??
        (bodyLength == null ? null : bodyLength + (resumed ? offset : 0));
    final rawKnownTotal = metadata['totalBytes'];
    final knownTotal = trustedDownloadByteCount(
      rawKnownTotal is num ? rawKnownTotal.toInt() : null,
    );
    final progressTotal = responseTotal ?? knownTotal;
    final persistedEtag =
        responseEtag?.isNotEmpty == true ? responseEtag : savedEtag;
    final persistedLastModified =
        responseLastModified?.isNotEmpty == true
        ? responseLastModified
        : savedLastModified;
    final temporaryMetadataFile = File('${metadataFile.path}.tmp');
    await temporaryMetadataFile.writeAsString(
      jsonEncode(<String, dynamic>{
        'url': pageUrl.url,
        if (progressTotal != null) 'totalBytes': progressTotal,
        if (persistedEtag?.isNotEmpty == true) 'etag': persistedEtag,
        if (persistedLastModified?.isNotEmpty == true)
          'lastModified': persistedLastModified,
      }),
      flush: true,
    );
    try {
      await temporaryMetadataFile.rename(metadataFile.path);
    } catch (_) {
      if (!await metadataFile.exists()) rethrow;
      await metadataFile.delete();
      await temporaryMetadataFile.rename(metadataFile.path);
    }

    if (_isCancelled(taskId)) {
      await response.stream.listen((_) {}).cancel();
      throw DownloadPoolException.notRetryable(
        'Task $taskId paused/cancelled',
      );
    }

    var received = offset;
    final sink = part.openWrite(
      mode: offset > 0 ? FileMode.append : FileMode.write,
    );
    var cancelled = false;
    var lastProgressAt = DateTime.fromMillisecondsSinceEpoch(0);
    try {
      await for (final chunk in response.stream.timeout(imageTimeout)) {
        if (_isCancelled(taskId)) {
          cancelled = true;
          break;
        }
        if (throttle != null) await throttle.acquire(chunk.length);
        if (_isCancelled(taskId)) {
          cancelled = true;
          break;
        }
        sink.add(chunk);
        received += chunk.length;
        final now = DateTime.now();
        if (now.difference(lastProgressAt) >=
            const Duration(milliseconds: 150)) {
          lastProgressAt = now;
          onProgress?.call(received, progressTotal);
        }
      }
    } finally {
      await sink.flush();
      await sink.close();
    }

    if (cancelled || _isCancelled(taskId)) {
      throw DownloadPoolException.notRetryable(
        'Task $taskId paused/cancelled',
      );
    }

    final written = await part.length();
    if (responseTotal != null && written != responseTotal) {
      throw DownloadPoolException(
        'Incomplete image: $written/$responseTotal bytes '
        '(${path.basename(outputPath)})',
      );
    }

    final (prefix, tail) = await _readImageEdges(part);
    final responseError = imageDownloadResponseError(
      statusCode: response.statusCode,
      headers: response.headers,
      bodyBytes: prefix,
      receivedBytes: written,
      expectedBytes: responseTotal,
      tailBytes: tail,
    );
    if (responseError != null) {
      final retryable =
          responseError.contains('incomplete response body') ||
          responseError.contains('empty response body');
      if (!retryable) {
        if (await part.exists()) await part.delete();
        await _deletePartMetadata(metadataFile);
      }
      throw DownloadPoolException.policy(
        'Invalid image response for ${path.basename(outputPath)}: '
        '$responseError',
        retryable: retryable,
      );
    }

    return written;
  }, 3);

  if (_isCancelled(taskId)) {
    throw DownloadPoolException.notRetryable(
      'Task $taskId paused/cancelled',
    );
  }

  if (!await isReusableDownloadedImage(part)) {
    if (await part.exists()) await part.delete();
    await _deletePartMetadata(metadataFile);
    throw DownloadPoolException.notRetryable(
      'Invalid image payload for ${path.basename(outputPath)}',
    );
  }
  final stagedBytes = await part.length();
  if (stagedBytes != receivedBytes) {
    throw DownloadPoolException(
      'Incomplete staged image: $stagedBytes/$receivedBytes bytes',
    );
  }

  await _installStagedImage(part: part, output: output, backup: backup);
  await _deletePartMetadata(metadataFile);
  onProgress?.call(stagedBytes, stagedBytes);
}

/// Download an individual file with durable HTTP Range resume support.
///
/// Images and video are written to `<target>.part` and renamed only after the
/// response is complete. Sidecars allow safe HTTP Range resume across pauses
/// and process restarts.
Future<void> _downloadFile(
  String taskId,
  PageUrl pageUrl,
  Client client,
  ItemType itemType,
  SendPort replyPort, {
  int writeMode = 0,
  DownloadThrottle? throttle,
  required String stagingSuffix,
  void Function(int downloadedBytes, int? totalBytes)? onImageProgress,
}) async {
  final fileLabel = path.basename(pageUrl.fileName ?? 'download');
  final host = Uri.tryParse(pageUrl.url)?.host ?? 'unknown';
  replyPort.send(
    _DownloadPoolLog(
      taskId,
      'page request started file=$fileLabel host=$host',
      LogLevel.debug,
    ),
  );

  final outputPath = pageUrl.fileName;
  if (outputPath == null || outputPath.trim().isEmpty) {
    throw DownloadPoolException('Download output path is missing');
  }

  try {
    if (itemType != ItemType.anime) {
      await _downloadResumableImage(
        taskId: taskId,
        outputPath: outputPath,
        pageUrl: pageUrl,
        client: client,
        backupSuffix: stagingSuffix,
        throttle: throttle,
        onProgress: onImageProgress,
      );
    } else {
      await _withRetry(() async {
        final finalPath = outputPath;
        final partFile = File('$finalPath.part');
        final metadataFile = File('$finalPath.part.meta');
        final uri = Uri.parse(pageUrl.url);
        final requestHeaders = <String, String>{
          ...?pageUrl.headers,
          // Do not let transparent gzip change the byte offsets.
          'Accept-Encoding': 'identity',
        };
        final metadata = await _readPartMetadata(metadataFile);
        final metadataUrl = metadata['url'];
        if (metadataUrl is String && metadataUrl != pageUrl.url) {
          if (await partFile.exists()) await partFile.delete();
          if (await metadataFile.exists()) await metadataFile.delete();
          metadata.clear();
        }

        int startFrom = await partFile.exists() ? await partFile.length() : 0;
        final rawKnownTotal = (metadata['totalBytes'] as num?)?.toInt();
        int? knownTotal = trustedDownloadByteCount(rawKnownTotal);

        if (knownTotal == null) {
          // HEAD is not reliable across video CDNs. The fallback range probe
          // also works after a paused download has already created .part.
          knownTotal = await _probeContentLength(client, uri, requestHeaders);
        }

        final request = Request('GET', uri);
        request.headers.addAll(requestHeaders);
        final requestedOffset = startFrom;
        if (requestedOffset > 0) {
          request.headers['Range'] = 'bytes=$requestedOffset-';
          final etag = metadata['etag'];
          final modified = metadata['lastModified'];
          if (etag is String && etag.isNotEmpty) {
            request.headers['If-Range'] = etag;
          } else if (modified is String && modified.isNotEmpty) {
            request.headers['If-Range'] = modified;
          }
        }

        final response = await client.send(request);
        final contentRangeHeader = _responseHeader(response, 'content-range');
        final parsedRange = _parseContentRange(contentRangeHeader);

        if (response.statusCode == 416) {
          // A complete .part can be finalized without downloading again.
          final remoteTotal = trustedDownloadByteCount(parsedRange?.total);
          if (requestedOffset > 0 &&
              remoteTotal != null &&
              remoteTotal == requestedOffset) {
            final out = File(finalPath);
            if (await out.exists()) await out.delete();
            await partFile.rename(finalPath);
            if (await metadataFile.exists()) await metadataFile.delete();
            replyPort.send(
              DownloadProgress(
                requestedOffset,
                requestedOffset,
                itemType,
                pageUrl: pageUrl,
                downloadedBytes: requestedOffset,
                totalBytes: requestedOffset,
              ),
            );
            return;
          }
          // The remote representation changed or the local part is invalid.
          // Remove only the partial state; the retry then starts from zero.
          if (await partFile.exists()) await partFile.delete();
          if (await metadataFile.exists()) await metadataFile.delete();
          throw DownloadPoolException(
            'HTTP 416 while resuming ${path.basename(finalPath)}',
          );
        }

        if (response.statusCode != 200 && response.statusCode != 206) {
          throw DownloadPoolException(
            'Failed to download file: $finalPath (HTTP ${response.statusCode})',
          );
        }

        final resumed = response.statusCode == 206;
        if (resumed) {
          // Never append an unverified partial response. This prevents a
          // server/CDN redirect or expired signed URL from corrupting a file.
          if (requestedOffset <= 0 ||
              parsedRange == null ||
              parsedRange.start != requestedOffset) {
            if (await partFile.exists()) await partFile.delete();
            if (await metadataFile.exists()) await metadataFile.delete();
            throw DownloadPoolException(
              'Invalid Content-Range while resuming ${path.basename(finalPath)}',
            );
          }
          startFrom = requestedOffset;
        } else if (requestedOffset > 0) {
          // The server ignored Range (or If-Range failed): overwrite the
          // partial file with the complete 200 representation.
          startFrom = 0;
          if (await partFile.exists()) await partFile.delete();
        }

        final responseLength = response.contentLength;
        final parsedTotal = trustedDownloadByteCount(parsedRange?.total);
        final rangedResponseLength =
            responseLength == null ||
                responseLength >
                    maxTrustedDownloadBytes - (resumed ? startFrom : 0)
            ? null
            : responseLength + (resumed ? startFrom : 0);
        final responseReportedTotal =
            parsedTotal ??
            (parsedRange?.total == null
                ? trustedDownloadByteCount(rangedResponseLength)
                : null);
        int? totalBytes = responseReportedTotal;
        totalBytes ??= knownTotal;

        final etag = _responseHeader(response, 'etag');
        final lastModified = _responseHeader(response, 'last-modified');
        await metadataFile.writeAsString(
          jsonEncode(<String, dynamic>{
            'url': pageUrl.url,
            if (totalBytes != null) 'totalBytes': totalBytes,
            if (etag != null && etag.isNotEmpty) 'etag': etag,
            if (lastModified != null && lastModified.isNotEmpty)
              'lastModified': lastModified,
          }),
          flush: true,
        );

        var received = startFrom;
        final sink = partFile.openWrite(
          mode: startFrom > 0 ? FileMode.append : FileMode.write,
        );
        var cancelled = false;
        try {
          await for (final chunk in response.stream) {
            if (_isCancelled(taskId)) {
              cancelled = true;
              break;
            }
            if (throttle != null) await throttle.acquire(chunk.length);
            if (_isCancelled(taskId)) {
              cancelled = true;
              break;
            }
            sink.add(chunk);
            received += chunk.length;
            try {
              replyPort.send(
                DownloadProgress.directFile(
                  downloadedBytes: received,
                  totalBytes: totalBytes,
                  itemType: itemType,
                  pageUrl: pageUrl,
                ),
              );
            } catch (_) {}
          }
        } finally {
          await sink.flush();
          await sink.close();
        }

        if (cancelled || _isCancelled(taskId)) {
          throw DownloadPoolException('Task $taskId paused/cancelled', null);
        }

        final written = await partFile.length();
        // Only enforce lengths declared by this GET response. A HEAD/range
        // probe is advisory and can be stale on signed/CDN URLs; treating it
        // as authoritative used to leave valid completed files stuck as
        // "incomplete" forever.
        if (responseReportedTotal != null && written != responseReportedTotal) {
          throw DownloadPoolException(
            'Incomplete download: $written/$responseReportedTotal bytes ($finalPath)',
          );
        }
        if (written == 0) {
          throw DownloadPoolException('Downloaded file is empty: $finalPath');
        }

        final out = File(finalPath);
        if (await out.exists()) await out.delete();
        await partFile.rename(finalPath);
        if (await metadataFile.exists()) await metadataFile.delete();

        // If the server used chunked transfer, completion is the first moment
        // at which the exact final size is knowable. Publish it as real data.
        final finalBytes = await out.length();
        replyPort.send(
          DownloadProgress(
            finalBytes,
            finalBytes,
            itemType,
            pageUrl: pageUrl,
            downloadedBytes: finalBytes,
            totalBytes: finalBytes,
          ),
        );
      }, 3);
    }
    final output = File(outputPath);
    final writtenBytes = await output.length();
    replyPort.send(
      _DownloadPoolLog(
        taskId,
        'page saved file=$fileLabel bytes=$writtenBytes',
        LogLevel.debug,
      ),
    );
  } catch (e) {
    replyPort.send(
      _DownloadPoolLog(
        taskId,
        'page request failed file=$fileLabel host=$host',
        LogLevel.warning,
      ),
    );
    throw DownloadPoolException('Failed to process file: $outputPath', e);
  }
}

/// Process an M3U8 download
///
/// Uses a sliding-window (circular slot buffer) identical to
/// [_processFileDownload] so that a stalled segment never holds back the
/// other concurrency slots — as soon as one slot is free the next segment
/// starts immediately.
///
/// Byte-level progress: after each segment is written to disk we read its
/// actual size and accumulate it. HLS playlists do not carry the final MP4
/// size, so this worker intentionally does not manufacture a denominator.
/// The exact total is emitted by the merge step after the final file exists.
@visibleForTesting
DownloadProgress m3u8ProgressForTesting({
  required TsInfo? segment,
  required int completed,
  required int total,
  required ItemType itemType,
  required int downloadedBytes,
}) => DownloadProgress(
  completed,
  total,
  itemType,
  segment: segment,
  downloadedBytes: downloadedBytes,
  totalBytes: null,
);

Future<void> _processM3u8Download(
  String taskId,
  M3u8DownloadParams params,
  SendPort replyPort,
  Client client,
  Client dartClient,
) async {
  int completed = params.initialCompletedSegments;
  final total = params.totalSegments > 0
      ? params.totalSegments
      : params.segments.length + params.initialCompletedSegments;

  if (total == 0) {
    replyPort.send(DownloadComplete());
    return;
  }

  // Byte accumulators — updated by completed segments AND in-flight chunks.
  // completedBytes: sum of all fully-downloaded segment sizes.
  // slotBytes: per-slot running total of in-flight (mid-download) bytes.
  int completedBytes = params.initialDownloadedBytes;
  final slotBytes = List<int>.filled(
    params.concurrentDownloads.clamp(1, 32),
    0,
  );

  // Throttle: only send a real-time progress update when at least this many
  // bytes of new data have arrived since the last send. 256 KB keeps the UI
  // smooth without flooding the main isolate with tiny messages.
  const int kProgressThrottleBytes = 256 * 1024;
  int _lastReportedBytes = 0;

  void _sendProgress(TsInfo? segment) {
    final inFlight = slotBytes.fold<int>(0, (a, b) => a + b);
    final totalDownloaded = completedBytes + inFlight;
    if (totalDownloaded - _lastReportedBytes >= kProgressThrottleBytes ||
        segment != null) {
      _lastReportedBytes = totalDownloaded;
      replyPort.send(
        m3u8ProgressForTesting(
          segment: segment,
          completed: completed,
          total: total,
          itemType: params.itemType,
          downloadedBytes: totalDownloaded,
        ),
      );
    }
  }

  try {
    final throttle = DownloadThrottle.fromKiloBytesPerSecond(
      params.speedLimitKBs,
    );
    final int concurrency = params.concurrentDownloads.clamp(1, 32);
    final slots = List<Future<void>>.filled(concurrency, Future.value());

    for (int i = 0; i < params.segments.length; i++) {
      if (_isCancelled(taskId)) {
        await Future.wait(slots, eagerError: false).catchError((_) => <void>[]);
        replyPort.send(
          _toSendable(
            DownloadPoolException('M3U8 task $taskId cancelled by user', null),
          ),
        );
        return;
      }

      final slotIdx = i % concurrency;
      await slots[slotIdx];

      // Reset this slot's in-flight counter for the new segment.
      slotBytes[slotIdx] = 0;

      final segment = params.segments[i];
      final capturedSlotIdx = slotIdx;
      // Picks the transport per segment: Surrit only serves the Dart client.
      final segmentClient = BrowserFetchService.isMissAvMediaUrl(segment.url)
          ? dartClient
          : client;
      slots[slotIdx] =
          _downloadSegment(
                segment,
                params,
                segmentClient,
                throttle: throttle,
                onChunk: (bytes) {
                  slotBytes[capturedSlotIdx] += bytes;
                  _sendProgress(null); // throttled real-time update
                },
              )
              .then((_) {
                completed++;

                // Commit this slot's bytes to the completed accumulator.
                try {
                  final tsFile = File(
                    path.join(params.tempDir, '${segment.name}.ts'),
                  );
                  if (tsFile.existsSync()) {
                    completedBytes += tsFile.lengthSync();
                  } else {
                    completedBytes += slotBytes[capturedSlotIdx];
                  }
                } catch (_) {
                  completedBytes += slotBytes[capturedSlotIdx];
                }
                slotBytes[capturedSlotIdx] = 0;

                // Always send an update on segment completion (threshold bypassed).
                _lastReportedBytes = 0;
                _sendProgress(segment);
              })
              .catchError((error) {
                replyPort.send(
                  _toSendable(
                    DownloadPoolException(
                      'Error downloading segment ${segment.name}',
                      error,
                    ),
                  ),
                );
                throw error;
              });
    }

    // Drain remaining in-flight slots.
    await Future.wait(slots, eagerError: true);

    if (_isCancelled(taskId)) {
      replyPort.send(
        _toSendable(
          DownloadPoolException('M3U8 task $taskId cancelled by user', null),
        ),
      );
      return;
    }

    replyPort.send(DownloadComplete());
  } catch (e) {
    replyPort.send(
      _toSendable(DownloadPoolException('M3U8 download failed', e)),
    );
  }
}

/// `scheme://host/` of [url], or `null` when it cannot be parsed.
String? _mediaOriginOf(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.host.isEmpty) return null;
  return '${uri.scheme}://${uri.host}/';
}

/// Replays one segment inside the browser session of its host.
///
/// Cloudflare answers this app's native client (Rust TLS stack, non-browser
/// header order) with a 403 on hosts where the very same URL loads in the
/// WebView — the managed challenge is plain JavaScript. The session owns the
/// clearance, so the segment is fetched from inside the accepted page and the
/// raw bytes are returned. Best-effort: any failure returns `false` and the
/// native error stands.
Future<bool> _segmentViaBrowser(
  TsInfo ts,
  M3u8DownloadParams params,
  File partFile,
  void Function(int bytes)? onChunk,
) async {
  if (!BrowserBridge.isConnected) return false;
  final headers = params.headers ?? const <String, String>{};
  await _browserSegmentGate.acquire();
  try {
    final result = await BrowserBridge.request(
      BrowserCaptureRequest(
        url: ts.url,
        sourceId: params.sourceId,
        headers: headers,
        // The session must land on an HTML page to clear the challenge: a
        // WebView opened straight on a segment never resolves it. The media
        // host's own origin is the default. MissAV's Surrit media uses its
        // source page as the browser origin so the CDN receives the expected
        // cross-site request context.
        pageUrl:
            BrowserFetchService.pageUrlForMissAvMediaRequest(
              ts.url,
              headers,
            ) ??
            _mediaOriginOf(ts.url),
        binary: true,
        // Surrit serves `Access-Control-Allow-Origin: https://missav.ws` with
        // no `Access-Control-Allow-Credentials`, so the in-page fetch must run
        // without credentials; it also needs the MissAV referrer, which the
        // page's `Referrer-Policy: same-origin` would otherwise strip.
        omitCredentials: BrowserFetchService.isMissAvMediaUrl(ts.url),
        referrer: BrowserFetchService.missAvMediaReferrer(ts.url, headers),
        referrerPolicy: BrowserFetchService.isMissAvMediaUrl(ts.url)
            ? 'unsafe-url'
            : null,
        timeout: const Duration(seconds: 60),
        solveTimeout: const Duration(seconds: 20),
      ),
    );
    final bytes = result?.bytes;
    if (result == null ||
        result.statusCode != 200 ||
        bytes == null ||
        bytes.isEmpty) {
      return false;
    }
    await partFile.writeAsBytes(bytes, flush: true);
    onChunk?.call(bytes.length);
    final host = Uri.tryParse(ts.url)?.host.toLowerCase() ?? '';
    if (host.isNotEmpty) _browserRequiredHosts.add(host);
    return true;
  } catch (_) {
    return false;
  } finally {
    _browserSegmentGate.release();
  }
}

/// Download a TS segment.
///
/// The retry wrapper is placed *around the whole operation* (connection +
/// stream read + file write) so that errors thrown mid-stream — e.g. the
/// `AnyhowException` rhttp surfaces when the CDN closes the connection
/// after a few hundred KB — actually trigger a retry. Previously only
/// `client.send()` (the headers handshake) was retried, so any failure
/// after that point would kill the whole HLS download with a misleading
/// "Failed to process segment" error and leave 5 other in-flight segments
/// orphaned.
///
/// A per-segment timeout of 45 seconds prevents the downloader from
/// hanging silently when a CDN stalls mid-stream (the "stuck at 0%"
/// symptom seen with Hydra on some providers).
Future<void> _downloadSegment(
  TsInfo ts,
  M3u8DownloadParams params,
  Client client, {
  void Function(int bytes)? onChunk,
  DownloadThrottle? throttle,
}) async {
  const segmentTimeout = Duration(seconds: 45);
  final file = File(path.join(params.tempDir, '${ts.name}.ts'));
  final partFile = File('${file.path}.part');
  final doneFile = File('${file.path}.done');
  final decryptFile = File('${file.path}.decrypt.part');
  var browserTried = false;
  // A host that already needed the browser this session: skip the native
  // attempt, which would only burn a round-trip on another 403.
  final host = Uri.tryParse(ts.url)?.host.toLowerCase() ?? '';
  final browserFirst =
      host.isNotEmpty && _browserRequiredHosts.contains(host);

  try {
    await _withRetry(() async {
      // A segment is committed in three steps:
      //   1. stream into .part,
      //   2. verify it is non-empty and atomically rename it to .ts,
      //   3. create .done only after the final file is durable.
      // This prevents an interrupted stream from becoming a valid-looking
      // zero-byte segment that later gets merged into an unreadable video.
      for (final stale in [partFile, decryptFile, file, doneFile]) {
        if (await stale.exists()) {
          try {
            await stale.delete();
          } catch (_) {}
        }
      }

      if (browserFirst && !browserTried) {
        browserTried = true;
        if (await _segmentViaBrowser(ts, params, partFile, onChunk)) {
          await partFile.rename(file.path);
          return;
        }
      }

      // Streaming keeps memory low even for 4K segments.
      final request = Request('GET', Uri.parse(ts.url));
      if (params.headers != null) {
        request.headers.addAll(params.headers!);
      }

      // Wrap the entire send+stream in a timeout so a stalled CDN
      // does not block the isolate indefinitely.
      final response = await client
          .send(request)
          .timeout(
            segmentTimeout,
            onTimeout: () => throw DownloadPoolException(
              'Segment ${ts.name}: connection timeout after ${segmentTimeout.inSeconds}s',
            ),
          );

      if (response.statusCode != 200) {
        // 403/429/5xx is how Cloudflare refuses a client it does not trust;
        // a 404 will not be fixed by the browser. Replay the segment in the
        // browser session once before the retry loop gives up.
        final refused = response.statusCode == 403 ||
            response.statusCode == 429 ||
            response.statusCode >= 500;
        // A Surrit refusal is a verdict on the transport, not a challenge to
        // solve: the browser session has no clearance to offer and would just
        // replay the same 403. The Dart client above already carries the fix.
        if (refused &&
            !browserTried &&
            !BrowserFetchService.isMissAvMediaUrl(ts.url)) {
          browserTried = true;
          if (await _segmentViaBrowser(ts, params, partFile, onChunk)) {
            await partFile.rename(file.path);
            return;
          }
        }
        throw DownloadPoolException.policy(
          'Failed to download segment: ${ts.name} (HTTP ${response.statusCode})',
          retryable: true,
          retryAfter: response.statusCode == 429 || response.statusCode == 503
              ? parseRetryAfter(_responseHeader(response, 'retry-after'))
              : null,
        );
      }

      final sink = partFile.openWrite();
      try {
        // Per-chunk inactivity watchdog — if no bytes arrive for
        // segmentTimeout the stream is considered stalled.
        await for (final chunk in response.stream.timeout(
          segmentTimeout,
          onTimeout: (_) {
            throw DownloadPoolException(
              'Segment ${ts.name}: stream stalled for ${segmentTimeout.inSeconds}s',
            );
          },
        )) {
          if (throttle != null) await throttle.acquire(chunk.length);
          sink.add(chunk);
          onChunk?.call(chunk.length);
        }
      } finally {
        await sink.flush();
        await sink.close();
      }

      final partLength = await partFile.length();
      if (partLength <= 0) {
        throw DownloadPoolException(
          'Segment ${ts.name}: server returned an empty body',
        );
      }

      await partFile.rename(file.path);
    }, 5);

    // Decrypt if necessary (outside the retry: a successful download
    // followed by an AES failure is not transient and shouldn't be
    // re-downloaded).
    if (params.key != null && !ts.isInitialization) {
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        throw DownloadPoolException(
          'Segment ${ts.name}: downloaded file is empty before decrypt',
        );
      }
      final index = int.parse(ts.name.substringAfter("TS_"));
      // HLS: when #EXT-X-KEY carries no IV, the IV is the segment's media
      // sequence number, and the default media sequence is 0 — not 1. Using 1
      // shifted every derived IV by one segment, so encrypted playlists that
      // omit an explicit IV decrypted to garbage (blocky/artefact playback).
      final decrypted = _aesDecrypt(
        (params.mediaSequence ?? 0) + (index - 1),
        bytes,
        params.key!,
        iv: params.iv,
      );
      if (decrypted.isEmpty) {
        throw DownloadPoolException(
          'Segment ${ts.name}: decryption produced an empty file',
        );
      }
      await decryptFile.writeAsBytes(decrypted, flush: true);
      await file.delete();
      await decryptFile.rename(file.path);
    }

    if (await file.length() <= 0) {
      throw DownloadPoolException('Segment ${ts.name}: final file is empty');
    }

    // The marker is deleted together with the temp directory after merging.
    await doneFile.writeAsBytes(const [], flush: true);
  } catch (e) {
    for (final stale in [partFile, decryptFile, doneFile]) {
      try {
        if (await stale.exists()) await stale.delete();
      } catch (_) {}
    }
    throw DownloadPoolException('Failed to process segment: ${ts.name}', e);
  }
}

/// AES decryption
Uint8List _aesDecrypt(
  int sequence,
  Uint8List encrypted,
  Uint8List key, {
  Uint8List? iv,
}) {
  try {
    if (iv == null) {
      iv = Uint8List(16);
      ByteData.view(iv.buffer).setUint64(8, sequence);
    }
    final encrypter = encrypt.Encrypter(
      encrypt.AES(encrypt.Key(key), mode: encrypt.AESMode.cbc),
    );
    return Uint8List.fromList(
      encrypter.decryptBytes(encrypt.Encrypted(encrypted), iv: encrypt.IV(iv)),
    );
  } catch (e) {
    throw DownloadPoolException('Decryption failed', e);
  }
}

/// Longest `Retry-After` worth waiting for inside a single worker. Anything
/// longer is handed to the host cooldown instead of pinning a concurrency slot.
const _maxInlineRetryAfter = Duration(seconds: 30);

/// Helper for retry with bounded exponential backoff (200ms, 400ms, 800ms…),
/// so transient network blips don't immediately fail a download and we don't
/// hot-loop when a server is briefly unhappy.
///
/// When the failure carries an HTTP `Retry-After`, that wait wins: a 429 means
/// the host wants us gone, and a 200 ms retry only earns another 429. This is
/// what made a 173-chapter batch die around chapter 20 and recover 20 minutes
/// later — the pages kept hammering a throttled host inside a ~6 s retry
/// window, so every remaining chapter failed until the host's own window
/// expired.
Future<T> _withRetry<T>(Future<T> Function() operation, int maxRetries) async {
  int attempts = 0;
  Object? lastError;
  while (attempts < maxRetries) {
    attempts++;
    try {
      return await operation();
    } catch (e) {
      lastError = e;
      if (e is DownloadPoolException && !e.retryable) rethrow;
      if (attempts >= maxRetries) break;
      final requested = e is DownloadPoolException ? e.retryAfter : null;
      // A long Retry-After must not pin this worker: waiting minutes here
      // blocks a concurrency slot that another chapter could use. Hand the
      // hint up instead — the caller cools the host down and the queue moves
      // on, which is what the server is asking for anyway.
      if (requested != null && requested > _maxInlineRetryAfter) rethrow;
      if (requested != null) {
        await Future.delayed(requested);
      } else {
        final backoffMs = 200 * (1 << (attempts - 1)); // 200, 400, 800, …
        await Future.delayed(
          Duration(milliseconds: backoffMs.clamp(200, 2000)),
        );
      }
    }
  }
  throw DownloadPoolException(
    'Operation failed after $maxRetries attempts',
    lastError,
  );
}

/// Condenses a failure to a short, log-safe cause such as `HTTP 429`.
String? _failureCause(Object? error) {
  if (error == null) return null;
  final text = error.toString();
  final status = RegExp(r'\b(?:401|403|404|408|429|5\d\d)\b').firstMatch(text);
  if (status != null) return 'HTTP ${status.group(0)}';
  final firstLine = text.split('\n').first.trim();
  if (firstLine.isEmpty) return null;
  return firstLine.length > 80 ? '${firstLine.substring(0, 80)}…' : firstLine;
}

/// Outcome of a page transfer, decided from how many pages failed.
enum PageTransferOutcome {
  /// Every page landed.
  complete,

  /// Some pages landed: keep the chapter and report the gap.
  partial,

  /// Nothing landed: a real failure worth surfacing as such.
  failed,
}

/// Decides what a page transfer means from its failure count.
///
/// Kept as a pure function because the rule is the whole point of the fix and
/// the surrounding loop needs isolates and Rust to run: a single bad page used
/// to throw away an otherwise complete chapter, so a 40-page chapter was lost
/// because page 31 hit a 429.
@visibleForTesting
PageTransferOutcome resolvePageTransferOutcome({
  required int failedCount,
  required int total,
}) {
  if (failedCount <= 0) return PageTransferOutcome.complete;
  if (total > 0 && failedCount >= total) return PageTransferOutcome.failed;
  return PageTransferOutcome.partial;
}

/// Pool exception
class DownloadPoolException implements Exception {
  final String message;
  final dynamic originalError;
  final bool retryable;

  /// How long the server asked us to wait (HTTP `Retry-After`), when it said
  /// so. A 429 from a manga host is a real "slow down", not a blip: retrying
  /// 200 ms later just re-triggers it, and the whole batch then fails.
  final Duration? retryAfter;

  DownloadPoolException(this.message, [this.originalError])
    : retryable = true,
      retryAfter = null,
      failedCount = 0,
      totalCount = 0;

  DownloadPoolException.policy(
    this.message, {
    this.originalError,
    required this.retryable,
    this.retryAfter,
  }) : failedCount = 0,
       totalCount = 0;

  DownloadPoolException.notRetryable(this.message, [this.originalError])
    : retryable = false,
      retryAfter = null,
      failedCount = 0,
      totalCount = 0;

  /// Some pages were written and some were not. Not retryable at this level:
  /// re-running the whole chapter would re-fetch the pages that already
  /// succeeded, and the caller decides whether to keep or requeue it.
  DownloadPoolException.partial(
    this.message, [
    this.originalError,
    this.failedCount = 0,
    this.totalCount = 0,
  ]) : retryable = false,
       retryAfter = null;

  /// How many pages of the chapter failed, and the chapter size. Both are 0
  /// unless this came from [DownloadPoolException.partial].
  final int failedCount;
  final int totalCount;

  /// True when the chapter is incomplete but usable.
  bool get isPartial => failedCount > 0 && failedCount < totalCount;

  @override
  String toString() =>
      'DownloadPoolException: $message${originalError != null ? ' ($originalError)' : ''}';
}

/// Parses an HTTP `Retry-After` header into a delay.
///
/// The header is normally a number of seconds ("120"); an HTTP date is also
/// legal, so ISO-ish dates are accepted too. Values are clamped so a hostile
/// or broken server cannot park a download for hours, and a missing or
/// unparseable header yields null (the caller falls back to plain backoff).
/// Deliberately avoids `HttpDate` (dart:io) so this stays web-safe.
@visibleForTesting
Duration? parseRetryAfter(String? raw, {DateTime? now}) {
  final value = raw?.trim();
  if (value == null || value.isEmpty) return null;
  Duration? delay;
  final seconds = int.tryParse(value);
  if (seconds != null) {
    delay = Duration(seconds: seconds);
  } else {
    final at = DateTime.tryParse(value);
    if (at == null) return null;
    delay = at.difference(now ?? DateTime.now().toUtc());
  }
  if (delay.isNegative) return Duration.zero;
  const maxWait = Duration(minutes: 5);
  return delay > maxWait ? maxWait : delay;
}
