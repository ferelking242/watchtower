import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:watchtower/services/video_cover_extractor.dart';

/// Local video frame used when a work has no catalogue poster.
///
/// FFmpeg is comparatively expensive, so extraction runs through a small
/// bounded worker pool instead of one global chain. A single chain made covers
/// appear one by one (each card waited for the previous FFmpeg process); a few
/// workers fill the visible grid in parallel without saturating a low-end
/// phone. The pool also pauses when the app leaves the foreground.
class VideoCoverThumb extends StatelessWidget {
  final String videoPath;
  final Widget fallback;
  final BoxFit fit;

  /// Set to false for audio, manga and novel files: FFmpeg cannot produce a
  /// useful frame and would only queue work ahead of real video covers.
  final bool enabled;

  const VideoCoverThumb({
    required this.videoPath,
    required this.fallback,
    this.fit = BoxFit.cover,
    this.enabled = true,
    super.key,
  });

  static const _maxCached = 200;
  static const _maxConcurrent = 3;
  static final Map<String, Future<Uint8List?>> _pending = {};
  static final Map<String, Uint8List?> _resolved = {};
  static final List<String> _order = [];
  static final ListQueue<_CoverTask> _tasks = ListQueue<_CoverTask>();
  static int _running = 0;
  static bool _observerInstalled = false;

  static void _remember(String path, Uint8List? bytes) {
    _resolved[path] = bytes;
    if (!_order.contains(path)) _order.add(path);
    while (_order.length > _maxCached) {
      final evicted = _order.removeAt(0);
      _resolved.remove(evicted);
      _pending.remove(evicted);
    }
  }

  static void _installObserver() {
    if (_observerInstalled) return;
    _observerInstalled = true;
    WidgetsBinding.instance.addObserver(_CoverLifecycleObserver());
  }

  static bool get _canRun {
    final state = WidgetsBinding.instance.lifecycleState;
    return state == null || state == AppLifecycleState.resumed;
  }

  static Future<Uint8List?> _load(String path) {
    if (_resolved.containsKey(path)) {
      return Future<Uint8List?>.value(_resolved[path]);
    }
    final cached = _pending[path];
    if (cached != null) return cached;

    final completer = Completer<Uint8List?>();
    _pending[path] = completer.future;
    _tasks.add(_CoverTask(path, completer));
    _pump();
    return completer.future;
  }

  static void _pump() {
    _installObserver();
    if (!_canRun) return;
    while (_running < _maxConcurrent && _tasks.isNotEmpty) {
      final task = _tasks.removeFirst();
      _running++;
      unawaited(_run(task));
    }
  }

  static Future<void> _run(_CoverTask task) async {
    Uint8List? bytes;
    try {
      bytes = await extractVideoCover(task.path);
    } catch (_) {
      bytes = null;
    }
    _remember(task.path, bytes);
    if (!task.completer.isCompleted) task.completer.complete(bytes);
    _running--;
    _pump();
  }

  @override
  Widget build(BuildContext context) {
    if (!enabled) return fallback;
    final resolved = _resolved[videoPath];
    if (_resolved.containsKey(videoPath)) {
      return _image(resolved);
    }
    return FutureBuilder<Uint8List?>(
      future: _load(videoPath),
      builder: (context, snapshot) => _image(snapshot.data),
    );
  }

  Widget _image(Uint8List? bytes) {
    if (bytes == null || bytes.isEmpty) return fallback;
    return Image.memory(
      bytes,
      fit: fit,
      cacheWidth: 320,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, _, _) => fallback,
    );
  }
}

class _CoverTask {
  final String path;
  final Completer<Uint8List?> completer;

  const _CoverTask(this.path, this.completer);
}

class _CoverLifecycleObserver extends WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) VideoCoverThumb._pump();
  }
}
