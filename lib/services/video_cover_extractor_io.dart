import 'dart:io';
import 'dart:typed_data';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:watchtower/utils/log/logger.dart';

/// Grabs one frame with the bundled FFmpeg. Two seek points are tried because
/// very short clips can fail at one second, and a completely black first frame
/// is common on some encoders.
Future<Uint8List?> extractVideoCover(String videoPath) async {
  final path = videoPath.trim();
  if (path.isEmpty) return null;
  try {
    if (!await File(path).exists()) return null;
    final temp = await getTemporaryDirectory();
    final stamp = DateTime.now().microsecondsSinceEpoch;
    for (final seek in const ['1', '0']) {
      final output = File(p.join(temp.path, 'wt_cover_$stamp.jpg'));
      try {
        final session = await FFmpegKit.executeWithArguments([
          '-y',
          '-loglevel',
          'error',
          '-nostdin',
          '-ss',
          seek,
          '-i',
          path,
          '-frames:v',
          '1',
          '-vf',
          'scale=320:-2',
          '-q:v',
          '5',
          output.path,
        ]);
        final code = await session.getReturnCode();
        if (ReturnCode.isSuccess(code) && await output.exists()) {
          final bytes = await output.readAsBytes();
          if (bytes.length > 32) return bytes;
        }
      } finally {
        try {
          if (await output.exists()) await output.delete();
        } catch (_) {}
      }
    }
  } catch (error) {
    AppLogger.log(
      'video cover extraction failed',
      logLevel: LogLevel.debug,
      tag: LogTag.image,
      error: error,
    );
  }
  return null;
}
