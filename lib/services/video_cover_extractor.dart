import 'dart:typed_data';

import 'video_cover_extractor_stub.dart'
    if (dart.library.io) 'video_cover_extractor_io.dart'
    as impl;

/// Extracts a single frame from a local video, used as a last-resort cover
/// when neither the download row nor the sidecar has a poster.
Future<Uint8List?> extractVideoCover(String videoPath) =>
    impl.extractVideoCover(videoPath);
