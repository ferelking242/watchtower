import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:watchtower/services/video_cover_extractor.dart';

/// Local video frame used when a work has no catalogue poster.
///
/// FFmpeg is comparatively expensive, so extractions run one at a time and the
/// result is kept separately from the pending future. The synchronous result
/// cache is what stops a card from flashing its placeholder every time the
/// library provider rebuilds while a cover is already available.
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

  static const _maxCached = 160;
  static final Map<String, Future<Uint8List?>> _pending = {};
  static final Map<String, Uint8List?> _resolved = {};
  static final List<String> _order = [];
  static Future<void> _queue = Future<void>.value();

  static void _remember(String path, Uint8List? bytes) {
    _resolved[path] = bytes;
    if (!_order.contains(path)) _order.add(path);
    while (_order.length > _maxCached) {
      final evicted = _order.removeAt(0);
      _resolved.remove(evicted);
      _pending.remove(evicted);
    }
  }

  static Future<Uint8List?> _load(String path) {
    if (_resolved.containsKey(path)) {
      return Future<Uint8List?>.value(_resolved[path]);
    }
    final cached = _pending[path];
    if (cached != null) return cached;

    final completer = Completer<Uint8List?>();
    _pending[path] = completer.future;
    _queue = _queue.then((_) async {
      Uint8List? bytes;
      try {
        bytes = await extractVideoCover(path);
      } catch (_) {
        bytes = null;
      }
      _remember(path, bytes);
      if (!completer.isCompleted) completer.complete(bytes);
    });
    return completer.future;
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
      cacheWidth: 360,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, _, _) => fallback,
    );
  }
}
