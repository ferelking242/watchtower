import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/local_indexer/models/local_indexed_item.dart';
import 'package:watchtower/modules/more/settings/downloads/video_cover_thumb.dart';
import 'package:watchtower/providers/l10n_providers.dart';

bool _isVideoKind(LocalMediaKind kind) =>
    kind == LocalMediaKind.movie ||
    kind == LocalMediaKind.series ||
    kind == LocalMediaKind.anime ||
    kind == LocalMediaKind.social ||
    kind == LocalMediaKind.adult;

/// Every indexed video inside one physical folder, with the same grid/list
/// switch as the folder section of the Smart Library.
class LocalFolderScreen extends StatefulWidget {
  final String folder;
  final List<LocalIndexedItem> files;
  final ValueChanged<LocalIndexedItem> onPlay;

  const LocalFolderScreen({
    required this.folder,
    required this.files,
    required this.onPlay,
    super.key,
  });

  @override
  State<LocalFolderScreen> createState() => _LocalFolderScreenState();
}

class _LocalFolderScreenState extends State<LocalFolderScreen> {
  bool _grid = true;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(
        title: Text(
          widget.folder,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: context.l10n.grid_size,
            onPressed: () => setState(() => _grid = true),
            icon: Icon(
              Broken.grid_2,
              color: _grid ? cs.primary : cs.onSurface.withValues(alpha: .55),
            ),
          ),
          IconButton(
            tooltip: context.l10n.library,
            onPressed: () => setState(() => _grid = false),
            icon: Icon(
              Broken.menu_1,
              color: !_grid ? cs.primary : cs.onSurface.withValues(alpha: .55),
            ),
          ),
        ],
      ),
      body: widget.files.isEmpty
          ? Center(
              child: Text(
                context.l10n.smart_no_media_indexed,
                style: TextStyle(
                  color: cs.onSurface.withValues(alpha: .6),
                ),
              ),
            )
          : _grid
          ? _FolderGrid(files: widget.files, onPlay: widget.onPlay)
          : _FolderList(files: widget.files, onPlay: widget.onPlay),
    );
  }
}

class _FolderGrid extends StatelessWidget {
  final List<LocalIndexedItem> files;
  final ValueChanged<LocalIndexedItem> onPlay;

  const _FolderGrid({required this.files, required this.onPlay});

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final columns = width >= 1200
        ? 6
        : width >= 900
        ? 5
        : width >= 700
        ? 4
        : 2;
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        childAspectRatio: 0.78,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
      ),
      itemCount: files.length,
      itemBuilder: (context, i) {
        final file = files[i];
        return InkWell(
          onTap: () => onPlay(file),
          borderRadius: BorderRadius.circular(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      VideoCoverThumb(
                        videoPath: file.filePath,
                        enabled: _isVideoKind(file.kind),
                        fallback: const ColoredBox(
                          color: Color(0xFF272733),
                          child: Center(
                            child: Icon(
                              Broken.video,
                              color: Colors.white38,
                              size: 30,
                            ),
                          ),
                        ),
                      ),
                      const Align(
                        alignment: Alignment.center,
                        child: Icon(
                          Broken.play_circle,
                          color: Colors.white70,
                          size: 34,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 7),
              Text(
                file.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                file.episodeKey.isEmpty ? file.rawFilename : file.episodeKey,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  color: Theme.of(
                    context,
                  ).colorScheme.onSurface.withValues(alpha: .55),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _FolderList extends StatelessWidget {
  final List<LocalIndexedItem> files;
  final ValueChanged<LocalIndexedItem> onPlay;

  const _FolderList({required this.files, required this.onPlay});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
      itemCount: files.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, i) {
        final file = files[i];
        return Material(
          color: cs.surfaceContainerHighest.withValues(alpha: .55),
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: () => onPlay(file),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(
                      width: 92,
                      height: 58,
                      child: VideoCoverThumb(
                        videoPath: file.filePath,
                        enabled: _isVideoKind(file.kind),
                        fallback: const ColoredBox(
                          color: Color(0xFF272733),
                          child: Icon(
                            Broken.video,
                            color: Colors.white38,
                            size: 24,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          file.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          p.basename(file.filePath),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            color: cs.onSurface.withValues(alpha: .55),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          file.episodeKey.isEmpty
                              ? file.badge
                              : '${file.episodeKey} · ${file.badge}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            color: cs.onSurface.withValues(alpha: .65),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Broken.play_circle,
                    color: cs.primary,
                    size: 24,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
