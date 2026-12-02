import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/modules/plugin/nfile/ui/screens/audio_player/audio_player_screen.dart';
import 'package:watchtower/modules/plugin/nfile/ui/screens/video_player/video_player_screen.dart';
import 'package:watchtower/modules/telegram/widgets/tg_shimmer.dart';
import 'package:watchtower/services/download_manager/link_download_service.dart';
import 'package:watchtower/services/telegram/telegram_client.dart';
import 'package:watchtower/services/watchtower_folder_service.dart';

/// The files of one Telegram channel, playable without downloading.
///
/// Playback goes through the local bridge URL, so the player issues HTTP range
/// requests and Telegram streams the parts it needs. The download button pulls
/// the same URL to a real file for offline use.
class TelegramChannelScreen extends StatefulWidget {
  const TelegramChannelScreen({
    super.key,
    required this.client,
    required this.channel,
  });

  final TelegramClient client;
  final TelegramChannel channel;

  @override
  State<TelegramChannelScreen> createState() => _TelegramChannelScreenState();
}

class _TelegramChannelScreenState extends State<TelegramChannelScreen> {
  static const _pageSize = 60;

  final _items = <TelegramMedia>[];
  bool _busy = true;
  bool _loadingMore = false;
  bool _endReached = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = null;
      _endReached = false;
    });
    try {
      final items = await widget.client.files(
        widget.channel,
        limit: _pageSize,
      );
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(items);
        _endReached = items.length < _pageSize;
        _busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _describe(e);
        _busy = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _endReached || _items.isEmpty) return;
    setState(() => _loadingMore = true);
    try {
      final items = await widget.client.files(
        widget.channel,
        limit: _pageSize,
        offsetId: _items.last.messageId,
      );
      if (!mounted) return;
      setState(() {
        _items.addAll(items);
        _endReached = items.length < _pageSize;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(_describe(e))));
    }
  }

  void _play(TelegramMedia media) {
    final url = widget.client.streamUrl(widget.channel, media).toString();
    if (media.kind == TelegramMediaKind.photo) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _PhotoView(url: url, title: media.name),
        ),
      );
      return;
    }
    final route = media.kind == TelegramMediaKind.audio
        ? MaterialPageRoute<void>(
            builder: (_) => AudioPlayerScreen(audioPath: url, title: media.name),
          )
        : MaterialPageRoute<void>(
            builder: (_) => VideoPlayerScreen(videoPath: url),
          );
    Navigator.of(context).push(route);
  }

  Future<void> _download(TelegramMedia media) async {
    final url = widget.client.streamUrl(widget.channel, media).toString();
    final dir =
        await WatchtowerFolderService.instance.getDownloadDir('telegram') ??
        (await getApplicationSupportDirectory()).path;
    final outputPath = p.join(dir, 'telegram', _safeName(media.name));
    if (!mounted) return;
    final message = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DownloadDialog(
        url: url,
        outputPath: outputPath,
        title: media.name,
      ),
    );
    if (message != null && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.channel.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _busy ? null : _load,
            icon: const Icon(Broken.refresh),
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_busy) {
      return const TgMediaSkeleton();
    }
    final error = _error;
    if (error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Broken.warning_2,
                size: 48,
                color: Theme.of(context).colorScheme.error,
              ),
              const SizedBox(height: 16),
              Text(error, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(onPressed: _load, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }
    if (_items.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text(
            'No video, audio or photo in this channel yet.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        itemCount: _items.length + 1,
        separatorBuilder: (_, _) => const Divider(height: 1, indent: 88),
        itemBuilder: (context, index) {
          if (index == _items.length) return _buildFooter();
          final media = _items[index];
          return _MediaTile(
            media: media,
            thumbUrl: media.hasThumb
                ? widget.client.thumbUrl(widget.channel, media).toString()
                : null,
            onPlay: media.playable ? () => _play(media) : null,
            onDownload: () => _download(media),
          );
        },
      ),
    );
  }

  Widget _buildFooter() {
    if (_endReached) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Center(child: Text('End of the channel')),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: _loadingMore
            ? const TgShimmer(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 48, vertical: 10),
                  child: TgBar(height: 12),
                ),
              )
            : OutlinedButton(
                onPressed: _loadMore,
                child: const Text('Load more'),
              ),
      ),
    );
  }
}

class _MediaTile extends StatelessWidget {
  const _MediaTile({
    required this.media,
    required this.thumbUrl,
    required this.onPlay,
    required this.onDownload,
  });

  final TelegramMedia media;
  final String? thumbUrl;
  final VoidCallback? onPlay;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      onTap: onPlay,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      leading: SizedBox(
        width: 56,
        height: 56,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: thumbUrl == null
              ? _placeholder(scheme)
              : Image.network(
                  thumbUrl!,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => _placeholder(scheme),
                  loadingBuilder: (context, child, progress) =>
                      progress == null ? child : _placeholder(scheme),
                ),
        ),
      ),
      title: Text(
        media.name,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.bodyMedium,
      ),
      subtitle: Text(
        _subtitle(media),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.bodySmall,
      ),
      trailing: IconButton(
        tooltip: 'Download',
        onPressed: onDownload,
        icon: const Icon(Broken.document_download),
      ),
    );
  }

  Widget _placeholder(ColorScheme scheme) => Container(
    color: scheme.surfaceContainerHighest,
    child: Icon(
      switch (media.kind) {
        TelegramMediaKind.video => Broken.video_play,
        TelegramMediaKind.audio => Broken.musicnote,
        TelegramMediaKind.photo => Broken.gallery,
        _ => Broken.document,
      },
      color: scheme.primary,
    ),
  );
}

/// A photo shown full screen, served by the local bridge.
class _PhotoView extends StatelessWidget {
  const _PhotoView({required this.url, required this.title});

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
        maxScale: 4,
        child: Center(
          child: Image.network(
            url,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const Icon(
              Broken.gallery_slash,
              color: Colors.white54,
              size: 64,
            ),
            loadingBuilder: (context, child, progress) => progress == null
                ? child
                : const Center(
                    child: TgShimmer(
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: 80),
                        child: TgBar(height: 10),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// Runs one download and reports progress, then closes with a message.
class _DownloadDialog extends StatefulWidget {
  const _DownloadDialog({
    required this.url,
    required this.outputPath,
    required this.title,
  });

  final String url;
  final String outputPath;
  final String title;

  @override
  State<_DownloadDialog> createState() => _DownloadDialogState();
}

class _DownloadDialogState extends State<_DownloadDialog> {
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
                ? '${_formatBytes(_received)} / ${_formatBytes(_total)}'
                : _formatBytes(_received),
          ),
        ],
      ),
    );
  }
}

String _safeName(String name) {
  final trimmed = name.trim().replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
  return trimmed.isEmpty ? 'telegram_file' : trimmed;
}

String _formatBytes(int bytes) {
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

String _subtitle(TelegramMedia media) {
  final parts = <String>[
    switch (media.kind) {
      TelegramMediaKind.video => 'Video',
      TelegramMediaKind.audio => 'Audio',
      TelegramMediaKind.photo => 'Photo',
      TelegramMediaKind.document => 'File',
      TelegramMediaKind.other => 'Media',
    },
    if (media.width > 0 && media.height > 0)
      '${media.width}x${media.height}',
    if (media.duration > 0) _formatDuration(media.duration),
    if (media.size > 0) _formatBytes(media.size),
  ];
  return parts.join(' • ');
}

String _formatDuration(int seconds) {
  final d = Duration(seconds: seconds);
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(h > 0 ? 2 : 1, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}

String _describe(Object error) =>
    error is TelegramException ? error.message : error.toString();
