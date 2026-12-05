import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/plugin/nfile/ui/screens/audio_player/audio_player_screen.dart';
import 'package:watchtower/modules/plugin/nfile/ui/screens/video_player/video_player_screen.dart';
import 'package:watchtower/services/download_manager/link_download_service.dart';
import 'package:watchtower/services/telegram/telegram_client.dart';
import 'package:watchtower/services/watchtower_folder_service.dart';

String tgFormatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return '${value.toStringAsFixed(unit == 0 ? 0 : 1)} ${units[unit]}';
}

String tgFormatDuration(int seconds) {
  if (seconds <= 0) return '';
  final d = Duration(seconds: seconds);
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(h > 0 ? 2 : 1, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}

String tgSafeName(String name) {
  final trimmed = name.trim().replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
  return trimmed.isEmpty ? 'telegram_file' : trimmed;
}

/// The line under a media bubble: "Video • 12:03 • 240 MB".
String tgMediaSubtitle(TelegramMedia media) {
  final parts = <String>[
    switch (media.kind) {
      TelegramMediaKind.video => 'Video',
      TelegramMediaKind.audio => 'Audio',
      TelegramMediaKind.photo => 'Photo',
      TelegramMediaKind.document => 'File',
      TelegramMediaKind.other => 'Media',
    },
    if (media.duration > 0) tgFormatDuration(media.duration),
    if (media.size > 0) tgFormatBytes(media.size),
  ];
  return parts.join(' • ');
}

IconData tgMediaIcon(TelegramMedia media) => switch (media.kind) {
  TelegramMediaKind.video => Broken.video,
  TelegramMediaKind.audio => Broken.musicnote,
  TelegramMediaKind.photo => Broken.gallery,
  _ => Broken.document,
};

Uri? tgThumbUrl(
  TelegramClient client,
  TelegramChannel channel,
  TelegramMedia media,
) => media.hasThumb ? client.thumbUrl(channel, media) : null;

/// Plays or shows [media] without downloading it: the bridge streams the file
/// with HTTP ranges, so the player starts on the first bytes.
Future<void> tgOpenMedia(
  BuildContext context,
  TelegramClient client,
  TelegramChannel channel,
  TelegramMedia media,
) async {
  final url = client.streamUrl(channel, media).toString();
  switch (media.kind) {
    case TelegramMediaKind.photo:
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TgPhotoView(url: url, title: media.name),
        ),
      );
    case TelegramMediaKind.audio:
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AudioPlayerScreen(audioPath: url, title: media.name),
        ),
      );
    case TelegramMediaKind.video:
    case TelegramMediaKind.document:
    case TelegramMediaKind.other:
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => VideoPlayerScreen(videoPath: url),
        ),
      );
  }
}

/// Saves [media] to the Telegram download folder, showing real progress.
Future<void> tgDownloadMedia(
  BuildContext context,
  TelegramClient client,
  TelegramChannel channel,
  TelegramMedia media,
) async {
  final url = client.streamUrl(channel, media).toString();
  final dir =
      await WatchtowerFolderService.instance.getDownloadDir('telegram') ??
      (await getApplicationSupportDirectory()).path;
  final outputPath = p.join(dir, 'telegram', tgSafeName(media.name));
  if (!context.mounted) return;
  final message = await showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) =>
        TgDownloadDialog(url: url, outputPath: outputPath, title: media.name),
  );
  if (message != null && context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}

/// A rounded thumbnail with the media icon behind it, so a missing preview
/// still reads as "photo" or "video".
class TgThumb extends StatelessWidget {
  const TgThumb({
    super.key,
    required this.url,
    required this.size,
    this.height,
    this.radius = 12,
    this.icon,
    this.overlay,
  });

  final Uri? url;
  final double size;
  final double? height;
  final double radius;
  final IconData? icon;
  final Widget? overlay;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final h = height ?? size;
    final placeholder = Container(
      width: size,
      height: h,
      color: scheme.surfaceContainerHighest,
      child: Icon(
        icon ?? Broken.gallery,
        color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
        size: (size < h ? size : h) * 0.32,
      ),
    );
    final source = url;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: size,
        height: h,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (source == null)
              placeholder
            else
              Image.network(
                source.toString(),
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => placeholder,
                loadingBuilder: (context, child, progress) =>
                    progress == null ? child : placeholder,
              ),
            ?overlay,
          ],
        ),
      ),
    );
  }
}

/// Full-screen photo, pinch to zoom.
class TgPhotoView extends StatelessWidget {
  const TgPhotoView({super.key, required this.url, required this.title});

  final String url;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: InteractiveViewer(
        maxScale: 5,
        child: Center(
          child: Image.network(
            url,
            fit: BoxFit.contain,
            loadingBuilder: (context, child, progress) => progress == null
                ? child
                : const SizedBox(
                    width: 32,
                    height: 32,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
          ),
        ),
      ),
    );
  }
}

/// Runs one download and reports progress, then closes with a message.
class TgDownloadDialog extends StatefulWidget {
  const TgDownloadDialog({
    super.key,
    required this.url,
    required this.outputPath,
    required this.title,
  });

  final String url;
  final String outputPath;
  final String title;

  @override
  State<TgDownloadDialog> createState() => _TgDownloadDialogState();
}

class _TgDownloadDialogState extends State<TgDownloadDialog> {
  int _received = 0;
  int _total = 0;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    final result = await const LinkDownloadService().download(
      url: widget.url,
      outputPath: widget.outputPath,
      onProgress: (received, total) {
        if (!mounted) return;
        setState(() {
          _received = received;
          _total = total;
        });
      },
    );
    if (!mounted) return;
    final message = switch (result.status) {
      LinkDownloadStatus.completed => 'Saved to ${widget.outputPath}',
      LinkDownloadStatus.delegatedToZeus => 'Handed to the external downloader',
      LinkDownloadStatus.failed =>
        'Download failed (${result.failure?.name ?? 'unknown'})'
            '${result.detail == null ? '' : ': ${result.detail}'}',
    };
    Navigator.of(context).pop(message);
  }

  @override
  Widget build(BuildContext context) {
    final progress = _total > 0 ? (_received / _total).clamp(0.0, 1.0) : null;
    return AlertDialog(
      title: Text(widget.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LinearProgressIndicator(value: progress),
          const SizedBox(height: 12),
          Text(
            _total > 0
                ? '${tgFormatBytes(_received)} / ${tgFormatBytes(_total)}'
                : tgFormatBytes(_received),
          ),
        ],
      ),
    );
  }
}
