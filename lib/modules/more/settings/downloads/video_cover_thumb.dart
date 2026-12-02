import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:watchtower/services/video_cover_extractor.dart';

/// Local video frame used when a work has no catalogue poster.
///
/// FFmpeg is comparatively expensive, so the future is shared by path. The
/// cache is bounded: a library with thousands of clips must not keep every
/// decoded JPEG in memory for the life of the process.
class VideoCoverThumb extends StatelessWidget {
  final String videoPath;
  final Widget fallback;
  final BoxFit fit;

  const VideoCoverThumb({
    required this.videoPath,
    required this.fallback,
    this.fit = BoxFit.cover,
    super.key,
  });

  static const _maxCached = 160;
  static final Map<String, Future<Uint8List?>> _cache = {};
  static final List<String> _order = [];

  static Future<Uint8List?> _load(String path) {
    final cached = _cache[path];
    if (cached != null) return cached;
    if (_cache.length >= _maxCached && _order.isNotEmpty) {
      _cache.remove(_order.removeAt(0));
    }
    final future = extractVideoCover(path);
    _cache[path] = future;
    _order.add(path);
    return future;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List?>(
      future: _load(videoPath),
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        if (bytes != null && bytes.isNotEmpty) {
          return Image.memory(
            bytes,
            fit: fit,
            gaplessPlayback: true,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, _, _) => fallback,
          );
        }
        return fallback;
      },
    );
  }
}
