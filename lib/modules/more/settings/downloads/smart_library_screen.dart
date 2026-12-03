import 'dart:async';
import 'dart:io'
    if (dart.library.js_interop) 'package:watchtower/utils/io_stub.dart';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:simple_icons/simple_icons.dart';
import 'package:watchtower/core/icon_fonts/broken_icons.dart';
import 'package:watchtower/local_indexer/engine/pipeline/discovery_stage.dart';
import 'package:watchtower/local_indexer/engine/watcher/android_media_store.dart';
import 'package:watchtower/local_indexer/engine/watcher/ios_media_library.dart';
import 'package:watchtower/local_indexer/export/local_library_exporter.dart';
import 'package:watchtower/local_indexer/metadata/local_media_metadata.dart';
import 'package:watchtower/local_indexer/models/local_indexed_item.dart';
import 'package:watchtower/local_indexer/models/local_work.dart';
import 'package:watchtower/local_indexer/normalizer/social_source.dart';
import 'package:watchtower/local_indexer/providers/local_indexer_provider.dart';
import 'package:watchtower/models/manga.dart' show ItemType;
import 'package:watchtower/modules/library/widgets/search_text_form_field.dart';
import 'package:watchtower/modules/plugin/nfile/ui/screens/audio_player/audio_player_screen.dart';
import 'package:watchtower/modules/plugin/nfile/ui/screens/video_player/video_player_screen.dart';
import 'package:watchtower/modules/more/settings/downloads/local_folder_screen.dart';
import 'package:watchtower/modules/more/settings/downloads/local_series_detail_screen.dart';
import 'package:watchtower/modules/more/settings/downloads/local_work_detail_sheet.dart';
import 'package:watchtower/modules/more/settings/downloads/social_folder_screen.dart';
import 'package:watchtower/modules/more/settings/downloads/video_cover_thumb.dart';
import 'package:watchtower/modules/widgets/animated_empty_state.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:watchtower/providers/storage_provider.dart';
import 'package:watchtower/utils/adaptive_overlay_menu.dart';

/// The global, non-destructive media index.
///
/// Local Source remains the explicit Watchtower/local reader. Smart Library
/// only indexes accessible media and keeps the original paths untouched.
class SmartLibraryScreen extends ConsumerStatefulWidget {
  final ItemType? itemType;

  const SmartLibraryScreen({this.itemType, super.key});

  @override
  ConsumerState<SmartLibraryScreen> createState() => _SmartLibraryScreenState();
}

/// Filter applied to the library grid.
enum _SmartLibraryFilter { all, movies, series, social, adult, folders, review }

/// One physical folder that contains indexed media.
class _LocalFolder {
  final String path;
  final String name;
  final List<LocalIndexedItem> files;

  const _LocalFolder({
    required this.path,
    required this.name,
    required this.files,
  });
}

bool _isVideoKind(LocalMediaKind kind) =>
    kind == LocalMediaKind.movie ||
    kind == LocalMediaKind.series ||
    kind == LocalMediaKind.anime ||
    kind == LocalMediaKind.social ||
    kind == LocalMediaKind.adult;

/// Well-known shared-storage folders that hold media. Used as a fallback when
/// the storage root itself cannot be listed.
const _androidMediaDirectories = [
  'Movies',
  'Download',
  'Downloads',
  'DCIM',
  'Pictures',
  'Videos',
  'watchtower',
  'Watchtower',
];

/// Music-specific fallback folders. Kept separate so the Watch scan does not
/// pick up ringtones or notification sounds under /Audio.
const _androidMusicDirectories = [
  'Music',
  'Podcasts',
  'Recordings',
  'Download',
  'Downloads',
  'watchtower',
  'Watchtower',
];

/// Well-known media folders inside the user's home directory, used on desktop
/// (Windows/macOS/Linux) and iOS so a scan covers the whole device and not just
/// the app's own documents folder.
class _SmartLibraryScreenState extends ConsumerState<SmartLibraryScreen>
    with WidgetsBindingObserver {
  _SmartLibraryFilter _filter = _SmartLibraryFilter.all;
  bool _folderGrid = true;
  bool _starting = false;
  Timer? _foregroundSync;
  List<String>? _rootsCache;

  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();
  bool _isSearch = false;
  String _searchQuery = '';
  bool _exporting = false;

  /// Which scanner this screen drives. The route may pin it (opened from the
  /// Music tab), otherwise the user picks between Watch, Manga and Music here
  /// — previously the screen was always in Watch mode, so music and manga
  /// could never be scanned from the Smart Library entry point.
  late ItemType _itemType;

  @override
  void initState() {
    super.initState();
    _itemType = widget.itemType ?? ItemType.anime;
    WidgetsBinding.instance.addObserver(this);
    // First open uses the platform media index when the library already has
    // rows; the full walk is only for an empty/new library. This is what stops
    // the "refresh every time I open the page" behaviour.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_initialRefresh());
    });
    _startForegroundSync();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _foregroundSync?.cancel();
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _foregroundSync?.cancel();
      _foregroundSync = null;
      unawaited(ref.read(localIndexerScanProvider.notifier).pause());
    } else if (state == AppLifecycleState.resumed) {
      _startForegroundSync();
      unawaited(_resumeAfterBackground());
    }
  }

  /// Polls the platform index while the screen is visible. A camera video is
  /// in MediaStore as soon as the capture finishes, so this shows it without
  /// waiting for a manual refresh; the query is cheap and only new rows are
  /// analysed.
  void _startForegroundSync() {
    _foregroundSync?.cancel();
    _foregroundSync = Timer.periodic(const Duration(seconds: 20), (_) {
      unawaited(_quickSync());
    });
  }

  Future<void> _initialRefresh() async {
    final count = await ref.read(localIndexedCountProvider.future);
    if (!mounted) return;
    final platformIndex =
        AndroidMediaStore.isAvailable || IosMediaLibrary.isAvailable;
    if (count > 0 && platformIndex && !_isManga) {
      await _quickSync();
    } else {
      await _scan(fullRescan: false);
    }
  }

  Future<void> _resumeAfterBackground() async {
    await ref.read(localIndexerScanProvider.notifier).resume();
  }

  Future<void> _quickSync() async {
    // MediaStore/Photos do not index manga archives, so a delta would find
    // nothing; manga keeps the normal incremental scan.
    if (_isManga || _starting || !mounted) return;
    final scanMode = _isMusic
        ? LocalScanMode.music
        : _isManga
        ? LocalScanMode.manga
        : LocalScanMode.videos;
    final locale = Localizations.localeOf(context);
    try {
      final roots = _rootsCache ?? await _scanRoots();
      if (roots.isEmpty) return;
      _rootsCache = roots;
      await ref
          .read(localIndexerScanProvider.notifier)
          .quickSync(roots, mode: scanMode, locale: locale);
    } catch (_) {
      // A foreground delta must never surface an error dialog; the explicit
      // refresh button still reports failures.
    }
  }

  bool get _isManga => _itemType == ItemType.manga;
  bool get _isMusic => _itemType == ItemType.music;

  /// Directories that are worth walking for media.
  ///
  /// The scan must not depend on "all files" access: on Android 13+ the app can
  /// read every video with READ_MEDIA_VIDEO alone, and MediaStore already knows
  /// where they are. Requesting the video permission and walking the shared
  /// storage root (plus the well-known media folders) finds the library even
  /// when MANAGE_EXTERNAL_STORAGE was never granted — the previous code only
  /// ever added `/storage/emulated/0` in that one case, so without it the scan
  /// saw just the app's own folder and reported nothing.
  Future<List<String>> _scanRoots() async {
    final storage = StorageProvider();
    final roots = <String>[];

    if (!kIsWeb && Platform.isAndroid) {
      // Ask for "All files access" first: that is what lets the scan behave
      // like a media player and walk every folder, including the ones Android's
      // media scanner ignores. The per-type media permission is still requested
      // as the fallback path (MediaStore rows) when the user declines it.
      await storage.requestAllFilesAccess();
      if (_isMusic) {
        await storage.requestAudioPermission();
      } else if (_isManga) {
        await storage.requestMediaPermission();
      } else {
        await storage.requestVideoPermission();
      }
      // Every mounted volume, not just the internal shared storage: a library
      // kept on an SD card or a USB stick is exactly what a media player is
      // expected to find. MediaStore reports those files too, so the walk must
      // cover the same ground.
      final volumes = await AndroidMediaStore.storageVolumes();
      final androidRoots = volumes.isEmpty
          ? const ['/storage/emulated/0']
          : volumes;
      for (final volume in androidRoots) {
        if (Directory(volume).existsSync()) roots.add(volume);
      }
      if (roots.isEmpty) {
        final fallback = _isMusic
            ? _androidMusicDirectories
            : _androidMediaDirectories;
        for (final name in fallback) {
          final path = '/storage/emulated/0/$name';
          if (Directory(path).existsSync()) roots.add(path);
        }
      }
    }

    // iOS has no walkable media tree: videos live in Photos and tracks in the
    // iPod library, both behind their own permission. Asking here means the
    // scan can read them through [IosMediaLibrary] instead of only finding the
    // files the user copied into the app's Documents folder.
    if (!kIsWeb && Platform.isIOS) {
      if (_isMusic) {
        await storage.requestAudioPermission();
      } else if (!_isManga) {
        await IosMediaLibrary.requestPhotoAccess();
      }
    }

    final base = await storage.getDefaultDirectory();
    if (base != null && !roots.contains(base.path)) roots.add(base.path);

    // On desktop there is no MediaStore: the user's library lives somewhere
    // under their home folder, so walking it is what makes the scan cover "the
    // whole device". Secondary drives are walked too — a film collection on
    // D:\ or /mnt/data is exactly what a media player is expected to find.
    if (!kIsWeb && !Platform.isAndroid && !Platform.isIOS) {
      for (final root in _desktopScanRoots()) {
        if (!roots.contains(root)) roots.add(root);
      }
    }

    return roots;
  }

  /// Home folder plus the mounted volumes that can hold media on desktop.
  ///
  /// The home folder always comes first: it is where a personal library almost
  /// always lives, and the ignored-directory list keeps caches and
  /// `node_modules` out of the walk.
  List<String> _desktopScanRoots() {
    final roots = <String>[];
    final home = _userHomeDirectory();
    if (home != null) roots.add(home);

    if (Platform.isWindows) {
      for (final drive in 'CDEFGHIJKLMNOPQRSTUVWXYZ'.split('')) {
        final path = '$drive:\\';
        if (Directory(path).existsSync()) roots.add(path);
      }
    } else {
      for (final path in const ['/mnt', '/media', '/run/media']) {
        if (Directory(path).existsSync()) roots.add(path);
      }
    }
    return roots;
  }

  /// The current user's home directory, or null when it cannot be determined.
  String? _userHomeDirectory() {
    final env = Platform.environment;
    final home = env['HOME'] ?? env['USERPROFILE'];
    if (home != null && home.isNotEmpty && Directory(home).existsSync()) {
      return home;
    }
    return null;
  }

  /// Starts a scan through the keep-alive scan provider.
  ///
  /// The actual work runs in [LocalIndexerScan], not in this widget, so it
  /// survives the user leaving the page and so nothing touches `ref`/`context`
  /// after the widget is unmounted (which used to throw
  /// `Bad state: Using "ref" when a widget is about to or has been unmounted`).
  Future<void> _scan({required bool fullRescan}) async {
    if (_starting) return;
    setState(() => _starting = true);
    final scanMode = _isMusic
        ? LocalScanMode.music
        : _isManga
        ? LocalScanMode.manga
        : LocalScanMode.videos;
    final locale = Localizations.localeOf(context);
    final noStorageRoot = context.l10n.smart_no_storage_root;
    try {
      final roots = await _scanRoots();
      if (roots.isEmpty) {
        throw StateError(noStorageRoot);
      }
      _rootsCache = roots;
      final scan = ref.read(localIndexerScanProvider.notifier);
      if (fullRescan) {
        await scan.fullRescan(roots, mode: scanMode, locale: locale);
      } else {
        await scan.refresh(roots, mode: scanMode, locale: locale);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.smart_scan_failed('$error'))),
        );
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  /// Switches the scanner and rescans with the new mode.
  Future<void> _switchType(ItemType type) async {
    if (type == _itemType) return;
    setState(() {
      _itemType = type;
      _filter = _SmartLibraryFilter.all;
    });
    await _scan(fullRescan: false);
  }

  bool _kindAllowed(LocalMediaKind kind) {
    if (kind == LocalMediaKind.novel) return false;
    if (_isMusic) {
      return kind == LocalMediaKind.music || kind == LocalMediaKind.unknown;
    }
    if (_isManga) {
      return kind == LocalMediaKind.manga || kind == LocalMediaKind.unknown;
    }
    return kind == LocalMediaKind.anime ||
        kind == LocalMediaKind.series ||
        kind == LocalMediaKind.movie ||
        kind == LocalMediaKind.social ||
        kind == LocalMediaKind.adult ||
        kind == LocalMediaKind.unknown;
  }

  List<LocalWork> _filterWorks(List<LocalWork> works) {
    return works.where((work) {
      if (!_kindAllowed(work.kind)) return false;
      switch (_filter) {
        case _SmartLibraryFilter.all:
          // Social/camera clips and adult titles are set aside in their own
          // tabs, not mixed with the movies and series grid.
          return !work.isSocial && !work.isAdult;
        case _SmartLibraryFilter.movies:
          // Music reuses this slot for "Albums": a multi-track release.
          if (_isMusic) return work.fileCount > 1;
          return !work.isSocial && work.kind == LocalMediaKind.movie;
        case _SmartLibraryFilter.series:
          // Music reuses this slot for "Singles": a lone track.
          if (_isMusic) return work.fileCount == 1;
          return !work.isSocial && work.isSeries;
        case _SmartLibraryFilter.social:
          return work.isSocial;
        case _SmartLibraryFilter.adult:
          return work.isAdult;
        case _SmartLibraryFilter.folders:
          // Folder mode renders [LocalFolder] entries, not works.
          return false;
        case _SmartLibraryFilter.review:
          return !work.isSocial &&
              !work.isAdult &&
              (work.kind == LocalMediaKind.unknown ||
                  work.missingEpisodes.isNotEmpty);
      }
    }).toList();
  }

  /// Applies the text filter on top of the segmented filter.
  ///
  /// Searching matches the work title, the canonical key and any file name,
  /// artist or album, so an episode whose display title differs from the card
  /// still surfaces the right work.
  List<LocalWork> _searchWorks(List<LocalWork> works) {
    final query = _searchQuery.trim().toLowerCase();
    if (query.isEmpty) return works;
    return works.where((work) {
      if (work.title.toLowerCase().contains(query) ||
          work.canonicalKey.contains(query)) {
        return true;
      }
      for (final file in work.files) {
        if (file.title.toLowerCase().contains(query) ||
            file.rawFilename.toLowerCase().contains(query) ||
            (file.artist?.toLowerCase().contains(query) ?? false) ||
            (file.album?.toLowerCase().contains(query) ?? false)) {
          return true;
        }
      }
      return false;
    }).toList();
  }

  List<_LocalFolder> _foldersFor(List<LocalWork> works) {
    final byPath = <String, List<LocalIndexedItem>>{};
    for (final work in works) {
      for (final file in work.files) {
        if (!_kindAllowed(file.kind)) continue;
        byPath.putIfAbsent(p.dirname(file.filePath), () => []).add(file);
      }
    }
    final folders = [
      for (final entry in byPath.entries)
        _LocalFolder(
          path: entry.key,
          name: p.basename(entry.key).isEmpty
              ? entry.key
              : p.basename(entry.key),
          files: entry.value
            ..sort((a, b) => a.title.toLowerCase().compareTo(
                  b.title.toLowerCase(),
                )),
        ),
    ];
    folders.sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    return folders;
  }

  List<_LocalFolder> _searchFolders(List<_LocalFolder> folders) {
    final query = _searchQuery.trim().toLowerCase();
    if (query.isEmpty) return folders;
    return folders.where((folder) {
      if (folder.name.toLowerCase().contains(query) ||
          folder.path.toLowerCase().contains(query)) {
        return true;
      }
      return folder.files.any(
        (file) =>
            file.title.toLowerCase().contains(query) ||
            file.rawFilename.toLowerCase().contains(query),
      );
    }).toList();
  }

  void _openFolder(_LocalFolder folder) {
    if (folder.files.isEmpty) return;
    final work = LocalWork(
      canonicalKey: folder.path,
      title: folder.name,
      kind: folder.files.first.kind,
      files: folder.files,
    );
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => LocalFolderScreen(
          folder: folder.name,
          files: folder.files,
          onPlay: (item) => unawaited(_playWork(work, file: item)),
        ),
      ),
    );
  }

  void _openSearch() {
    setState(() {
      _isSearch = true;
      _searchQuery = '';
    });
  }

  void _closeSearch() {
    _searchFocus.unfocus();
    _searchController.clear();
    setState(() {
      _isSearch = false;
      _searchQuery = '';
    });
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() => _searchQuery = '');
  }

  /// One "Export" entry, with the formats as sub-options.
  Future<void> _showExportOptions() async {
    final formats = await showModalBottomSheet<Set<LocalExportFormat>>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        final l10n = sheetContext.l10n;
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Text(
                  l10n.export_metadata,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              for (final format in LocalExportFormat.values)
                ListTile(
                  leading: const Icon(Broken.document_text),
                  title: Text(format.label),
                  subtitle: Text('.${format.extension}'),
                  onTap: () => Navigator.pop(sheetContext, {format}),
                ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Broken.folder_open),
                title: Text(l10n.home_tab_all),
                onTap: () => Navigator.pop(
                  sheetContext,
                  LocalExportFormat.values.toSet(),
                ),
              ),
            ],
          ),
        );
      },
    );
    if (formats != null && mounted) await _export(formats);
  }

  /// Writes the current scanner's works to the app's backup folder.
  Future<void> _export(Set<LocalExportFormat> formats) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    final l10n = context.l10n;
    try {
      final all = await ref.read(localWorksProvider.future);
      // Export the whole scanner, not just the chip currently selected: the
      // action is meant to hand the complete library to another tool.
      final works = all.where((work) => _kindAllowed(work.kind)).toList();
      if (works.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l10n.smart_no_media_indexed)),
          );
        }
        return;
      }
      final base = await StorageProvider().getDefaultDirectory();
      if (base == null) throw StateError(l10n.smart_no_storage_root);
      final directory = Directory(p.join(base.path, 'backup'));
      final prefix = switch (_itemType) {
        ItemType.manga => 'smart-library-manga',
        ItemType.music => 'smart-library-music',
        _ => 'smart-library-watch',
      };
      final files = await LocalLibraryExporter.export(
        works: works,
        formats: formats,
        directory: directory,
        prefix: prefix,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${l10n.exported} · ${files.map((f) => p.basename(f.path)).join(', ')}',
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$error')));
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  String get _libraryTitle {
    if (_isMusic) return context.l10n.smart_library_music_title;
    if (_isManga) return context.l10n.smart_library_manga_title;
    return context.l10n.smart_library_watch_title;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final status = ref.watch(indexerStatusProvider).asData?.value;
    final scan = ref.watch(localIndexerScanProvider);
    final isScanning = _starting || scan.isBusy || (status?.isScanning ?? false);
    final works = ref.watch(localWorksProvider);

    // Surface enrichment notices that used to be shown from the widget's async
    // callback (which could fire after unmount).
    ref.listen(localIndexerScanProvider, (previous, next) {
      if (next.phase == SmartLibraryScanPhase.error &&
          previous?.phase != SmartLibraryScanPhase.error &&
          next.error != null &&
          mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.smart_scan_failed(next.error!))),
        );
      }
      if (next.tmdbUnavailable &&
          previous?.tmdbUnavailable != true &&
          mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.smart_tmdb_unavailable)),
        );
      }
    });

    return Scaffold(
      backgroundColor: cs.surface,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _Header(
              title: _libraryTitle,
              isManga: _isManga,
              isMusic: _isMusic,
              isScanning: isScanning,
              isExporting: _exporting,
              discovered: scan.discovered > 0
                  ? scan.discovered
                  : (status?.discovered ?? 0),
              progress: scan.progress,
              isSearch: _isSearch,
              searchController: _searchController,
              searchFocus: _searchFocus,
              onSearchOpen: _openSearch,
              onSearchClose: _closeSearch,
              onSearchChanged: (value) =>
                  setState(() => _searchQuery = value),
              onSearchClear: _clearSearch,
              onScan: () => _scan(fullRescan: false),
              onFullRescan: () => _scan(fullRescan: true),
              onExport: _showExportOptions,
            ),
            if (widget.itemType == null)
              _TypeSelector(
                selected: _itemType,
                onChanged: _switchType,
              ),
            if (scan.isBusy)
              _ScanProgressBar(
                phase: scan.phase,
                progress: scan.progress,
                processed: scan.processed,
                total: scan.total,
                discovered: scan.discovered,
              ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () => _scan(fullRescan: false),
                child: works.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (error, _) => ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      const SizedBox(height: 80),
                      AnimatedEmptyState(
                        message: context.l10n.smart_index_unreadable('$error'),
                        icon: Broken.danger,
                      ),
                    ],
                  ),
                  data: (allWorks) {
                    final isFolders = _filter == _SmartLibraryFilter.folders;
                    final folders = isFolders
                        ? _searchFolders(_foldersFor(allWorks))
                        : const <_LocalFolder>[];
                    final visible = isFolders
                        ? const <LocalWork>[]
                        : _searchWorks(_filterWorks(allWorks));
                    final isEmpty = isFolders
                        ? folders.isEmpty
                        : visible.isEmpty;
                    return CustomScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        SliverToBoxAdapter(
                          child: _FilterBar(
                            isManga: _isManga,
                            isMusic: _isMusic,
                            selected: _filter,
                            onChanged: (f) => setState(() => _filter = f),
                          ),
                        ),
                        if (isFolders)
                          SliverToBoxAdapter(
                            child: _FolderToolbar(
                              count: folders.length,
                              isGrid: _folderGrid,
                              onChanged: (isGrid) =>
                                  setState(() => _folderGrid = isGrid),
                            ),
                          ),
                        if (isEmpty)
                          SliverFillRemaining(
                            hasScrollBody: false,
                            child: AnimatedEmptyState(
                              message: isScanning
                                  ? context.l10n.smart_scanning_storage
                                  : context.l10n.smart_no_media_indexed,
                              icon: isScanning
                                  ? Broken.refresh_2
                                  : Broken.folder_open,
                            ),
                          )
                        else if (isFolders && _folderGrid)
                          _FolderSliverGrid(
                            folders: folders,
                            onOpen: _openFolder,
                          )
                        else if (isFolders)
                          _FolderSliverList(
                            folders: folders,
                            onOpen: _openFolder,
                          )
                        else
                          _WorkSliverGrid(
                            works: visible,
                            onOpen: _openWork,
                            onDetails: _openWorkDetails,
                            onPlay: _playWork,
                          ),
                        const SliverToBoxAdapter(child: SizedBox(height: 120)),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openWork(LocalWork work) {
    if (work.isSocial) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => SocialFolderScreen(
            work: work,
            onPlay: (work, item) => unawaited(_playWork(work, file: item)),
          ),
        ),
      );
      return;
    }
    if (work.isSeries || work.isMovie || work.isAdult) {
      unawaited(
        LocalSeriesDetailScreen.open(
          context,
          work,
          onPlay: (work, item) => unawaited(_playWork(work, file: item)),
        ),
      );
      return;
    }
    _openWorkDetails(work);
  }

  void _openWorkDetails(LocalWork work) {
    LocalWorkDetailSheet.show(
      context,
      work,
      onPlay: (work, item) => unawaited(_playWork(work, file: item)),
    );
  }

  /// Plays a work straight from its card, the way a media player behaves: a
  /// track opens the audio player, a film or episode the video player.
  ///
  /// The title shown by the player is resolved from the same catalogue match
  /// the card uses, so the overlay never falls back to the raw filename while
  /// the card shows a nice title. For a series, each playlist entry carries its
  /// own "Title · S01E03" label so skipping to the next episode keeps the two
  /// views in sync.
  Future<void> _playWork(LocalWork work, {LocalIndexedItem? file}) async {
    final item = file ?? (work.files.isEmpty ? null : work.files.first);
    if (item == null) return;
    // The player title must match the card and the detail page for the same
    // work; the catalogue title used to make the three screens disagree.
    final baseTitle = work.isSocial ? item.title : work.title;

    if (work.isMusic) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => AudioPlayerScreen(
            audioPath: item.filePath,
            title: item.title,
            artist: item.artist ?? work.title,
          ),
        ),
      );
      return;
    }

    final titles = [
      for (final entry in work.files) _episodeTitle(baseTitle, entry, work),
    ];
    final index = work.files.indexOf(item);
    final selected = index >= 0 ? index : 0;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => VideoPlayerScreen(
          videoPath: item.filePath,
          playlist: [for (final entry in work.files) entry.filePath],
          playlistTitles: titles,
          initialIndex: selected,
          title: titles[selected],
        ),
      ),
    );
  }

  String _episodeTitle(String base, LocalIndexedItem item, LocalWork work) {
    if (work.isSocial) return item.title;
    if (!work.isSeries) return base;
    final key = item.episodeKey;
    // Rows written with an older Isar layout can carry a chapter/part made of
    // shifted bytes. Do not put that in the player title while the repair
    // scan is still running.
    if (key.isEmpty || RegExp(r'\d{10,}').hasMatch(key)) return base;
    return '$base · $key';
  }
}

// ── Header ────────────────────────────────────────────────────────────────────

/// Segmented Watch / Manga / Music selector.
///
/// Without it the Smart Library entry point was hard-wired to Watch, so music
/// and manga were unreachable from the plugin page.
class _TypeSelector extends StatelessWidget {
  final ItemType selected;
  final ValueChanged<ItemType> onChanged;

  const _TypeSelector({required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      child: SegmentedButton<ItemType>(
        showSelectedIcon: false,
        style: const ButtonStyle(
          visualDensity: VisualDensity.compact,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        segments: [
          ButtonSegment(
            value: ItemType.anime,
            icon: const Icon(Broken.video_play, size: 16),
            label: Text(l10n.watch),
          ),
          ButtonSegment(
            value: ItemType.manga,
            icon: const Icon(Broken.book, size: 16),
            label: Text(l10n.manga),
          ),
          ButtonSegment(
            value: ItemType.music,
            icon: const Icon(Broken.musicnote, size: 16),
            label: Text(l10n.catalog_tab_music),
          ),
        ],
        selected: {selected},
        onSelectionChanged: (selection) => onChanged(selection.first),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final String title;
  final bool isManga;
  final bool isMusic;
  final bool isScanning;
  final bool isExporting;
  final int discovered;
  final double? progress;
  final bool isSearch;
  final TextEditingController searchController;
  final FocusNode searchFocus;
  final VoidCallback onSearchOpen;
  final VoidCallback onSearchClose;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onSearchClear;
  final VoidCallback onScan;
  final VoidCallback onFullRescan;
  final VoidCallback onExport;

  const _Header({
    required this.title,
    required this.isManga,
    required this.isMusic,
    required this.isScanning,
    required this.isExporting,
    required this.discovered,
    required this.progress,
    required this.isSearch,
    required this.searchController,
    required this.searchFocus,
    required this.onSearchOpen,
    required this.onSearchClose,
    required this.onSearchChanged,
    required this.onSearchClear,
    required this.onScan,
    required this.onFullRescan,
    required this.onExport,
  });

  Widget _menuRow(IconData icon, String label) => Row(
    children: [
      Icon(icon, size: 18),
      const SizedBox(width: 10),
      Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
    ],
  );

  Widget _titleBlock(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      key: const ValueKey('smart-library-title'),
      children: [
        Icon(
          isMusic
              ? Broken.musicnote
              : isManga
              ? Broken.book
              : Broken.video_play,
          size: 22,
          color: cs.primary,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                  color: cs.onSurface,
                ),
              ),
              if (isScanning)
                Text(
                  progress != null
                      ? context.l10n.smart_scanning_storage_percent(
                          (progress! * 100).clamp(0, 100).floor(),
                        )
                      : context.l10n.smart_scanning_storage_count(discovered),
                  style: TextStyle(
                    fontSize: 12,
                    color: cs.onSurface.withValues(alpha: 0.6),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 6),
      child: Row(
        children: [
          // Search opens with the same fade + horizontal reveal the Library
          // app bar uses, and the same glyph, so both surfaces feel identical.
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SizeTransition(
                  sizeFactor: animation,
                  axis: Axis.horizontal,
                  alignment: Alignment.centerLeft,
                  child: child,
                ),
              ),
              child: isSearch
                  ? SeachFormTextField(
                      key: const ValueKey('smart-library-search-field'),
                      controller: searchController,
                      focusNode: searchFocus,
                      autofocus: true,
                      onChanged: onSearchChanged,
                      onPressed: onSearchClose,
                      onSuffixPressed: onSearchClear,
                    )
                  : _titleBlock(context),
            ),
          ),
          if (isScanning)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2.4),
              ),
            )
          else if (!isSearch)
            IconButton(
              tooltip: l10n.search,
              onPressed: onSearchOpen,
              icon: const Icon(Broken.search_normal_1),
            ),
          AdaptiveOverlayMenu<int>(
            tooltip: l10n.more,
            icon: const Icon(Broken.more_2),
            menuWidth: 270,
            itemBuilder: (context) => [
              PopupMenuItem<int>(
                value: 0,
                enabled: !isScanning,
                child: _menuRow(
                  Broken.refresh_left_square,
                  l10n.refresh,
                ),
              ),
              PopupMenuItem<int>(
                value: 1,
                enabled: !isScanning,
                child: _menuRow(
                  Broken.search_zoom_in,
                  l10n.smart_verify_storage,
                ),
              ),
              const PopupMenuDivider(),
              PopupMenuItem<int>(
                value: 2,
                enabled: !isExporting && !isScanning,
                child: _menuRow(
                  Broken.document_text,
                  l10n.export_metadata,
                ),
              ),
            ],
            onSelected: (value) {
              if (value == 0) {
                onScan();
              } else if (value == 1) {
                onFullRescan();
              } else if (value == 2) {
                onExport();
              }
            },
          ),
        ],
      ),
    );
  }
}

// ── Scan progress bar ───────────────────────────────────────────────────────

/// Thin determinate/indeterminate bar shown under the header during a scan.
///
/// Discovery has no denominator yet, so it animates; the analysis and
/// enrichment phases have a real total and show a percentage.
class _ScanProgressBar extends StatelessWidget {
  final SmartLibraryScanPhase phase;
  final double? progress;
  final int processed;
  final int total;
  final int discovered;

  const _ScanProgressBar({
    required this.phase,
    required this.progress,
    required this.processed,
    required this.total,
    required this.discovered,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    final label = switch (phase) {
      SmartLibraryScanPhase.discovering => l10n.smart_scan_notif_discovering(
        discovered,
      ),
      SmartLibraryScanPhase.analyzing => l10n.smart_scan_notif_progress_percent(
        ((progress ?? 0) * 100).clamp(0, 100).floor(),
        processed,
        total,
      ),
      // Enrichment runs a small concurrent pool with rate-limit pauses between
      // calls, so a fixed label looks frozen. Show the real counter.
      SmartLibraryScanPhase.enriching =>
        total > 0
            ? l10n.smart_scan_notif_progress_percent(
                ((progress ?? 0) * 100).clamp(0, 100).floor(),
                processed,
                total,
              )
            : l10n.smart_scanning_storage,
      _ => l10n.smart_scan_notif_starting,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (progress != null)
          LinearProgressIndicator(value: progress, minHeight: 3)
        else
          const LinearProgressIndicator(minHeight: 3),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 2),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: cs.onSurface.withValues(alpha: 0.7),
            ),
          ),
        ),
      ],
    );
  }
}

// ── Filter bar ────────────────────────────────────────────────────────────────

class _FilterBar extends StatelessWidget {
  final bool isManga;
  final bool isMusic;
  final _SmartLibraryFilter selected;
  final ValueChanged<_SmartLibraryFilter> onChanged;

  const _FilterBar({
    required this.isManga,
    required this.isMusic,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final segments = <(_SmartLibraryFilter, String, IconData)>[
      (_SmartLibraryFilter.all, l10n.home_tab_all, Broken.element_3),
      if (!isManga && !isMusic) ...[
        (_SmartLibraryFilter.movies, l10n.home_movies, Broken.video),
        (_SmartLibraryFilter.series, l10n.home_series, Broken.monitor),
        (_SmartLibraryFilter.social, l10n.smart_filter_social, Broken.instagram),
        (
          _SmartLibraryFilter.adult,
          l10n.discover_adult,
          Broken.eye_slash,
        ),
      ],
      if (isMusic) ...[
        (_SmartLibraryFilter.movies, l10n.smart_filter_albums, Broken.music),
        (
          _SmartLibraryFilter.series,
          l10n.smart_filter_singles,
          Broken.musicnote,
        ),
      ],
      (_SmartLibraryFilter.folders, l10n.local_folder, Broken.folder_open),
      (_SmartLibraryFilter.review, l10n.smart_to_review, Broken.warning_2),
    ];
    final cs = Theme.of(context).colorScheme;

    return SizedBox(
      height: 46,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        itemCount: segments.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final (value, label, icon) = segments[i];
          final isSelected = value == selected;
          return GestureDetector(
            onTap: () => onChanged(value),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: isSelected
                    ? cs.primary.withValues(alpha: 0.16)
                    : cs.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isSelected ? cs.primary : Colors.transparent,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    icon,
                    size: 15,
                    color: isSelected
                        ? cs.primary
                        : cs.onSurface.withValues(alpha: 0.6),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: isSelected
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: isSelected ? cs.primary : cs.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
// ── Folder section ────────────────────────────────────────────────────────────

class _FolderToolbar extends StatelessWidget {
  final int count;
  final bool isGrid;
  final ValueChanged<bool> onChanged;

  const _FolderToolbar({
    required this.count,
    required this.isGrid,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 8, 2),
      child: Row(
        children: [
          Icon(
            Broken.folder_open,
            size: 16,
            color: cs.onSurface.withValues(alpha: .65),
          ),
          const SizedBox(width: 7),
          Text(
            '$count ${context.l10n.local_folder}',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: cs.onSurface.withValues(alpha: .7),
            ),
          ),
          const Spacer(),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: context.l10n.grid_size,
            onPressed: () => onChanged(true),
            icon: Icon(
              Broken.grid_2,
              size: 18,
              color: isGrid ? cs.primary : cs.onSurface.withValues(alpha: .55),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: context.l10n.library,
            onPressed: () => onChanged(false),
            icon: Icon(
              Broken.menu_1,
              size: 18,
              color: !isGrid ? cs.primary : cs.onSurface.withValues(alpha: .55),
            ),
          ),
        ],
      ),
    );
  }
}

class _FolderSliverGrid extends StatelessWidget {
  final List<_LocalFolder> folders;
  final void Function(_LocalFolder) onOpen;

  const _FolderSliverGrid({required this.folders, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final columns = width >= 1200
        ? 6
        : width >= 900
        ? 5
        : width >= 700
        ? 4
        : 3;
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      sliver: SliverGrid(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          childAspectRatio: 0.88,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, i) => _FolderCard(
            folder: folders[i],
            onTap: () => onOpen(folders[i]),
          ),
          childCount: folders.length,
        ),
      ),
    );
  }
}

class _FolderSliverList extends StatelessWidget {
  final List<_LocalFolder> folders;
  final void Function(_LocalFolder) onOpen;

  const _FolderSliverList({required this.folders, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate(
          (context, i) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _FolderTile(
              folder: folders[i],
              onTap: () => onOpen(folders[i]),
            ),
          ),
          childCount: folders.length,
        ),
      ),
    );
  }
}

class _FolderCard extends StatelessWidget {
  final _LocalFolder folder;
  final VoidCallback onTap;

  const _FolderCard({required this.folder, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final first = folder.files.first;
    return InkWell(
      onTap: onTap,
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
                    videoPath: first.filePath,
                    enabled: _isVideoKind(first.kind),
                    fallback: ColoredBox(
                      color: cs.surfaceContainerHighest,
                      child: Center(
                        child: Icon(
                          Broken.folder_open,
                          size: 34,
                          color: cs.onSurface.withValues(alpha: .45),
                        ),
                      ),
                    ),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Color(0xCC000000)],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 8,
                    right: 8,
                    bottom: 7,
                    child: Row(
                      children: [
                        const Icon(
                          Broken.folder_open,
                          size: 13,
                          color: Colors.white70,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${folder.files.length}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 7),
          Text(
            folder.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: cs.onSurface,
            ),
          ),
          Text(
            '${folder.files.length} ${context.l10n.media_unit_videos}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              color: cs.onSurface.withValues(alpha: .55),
            ),
          ),
        ],
      ),
    );
  }
}

class _FolderTile extends StatelessWidget {
  final _LocalFolder folder;
  final VoidCallback onTap;

  const _FolderTile({required this.folder, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surfaceContainerHighest.withValues(alpha: .55),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 78,
                  height: 54,
                  child: VideoCoverThumb(
                    videoPath: folder.files.first.filePath,
                    enabled: _isVideoKind(folder.files.first.kind),
                    fallback: ColoredBox(
                      color: cs.surface,
                      child: Icon(
                        Broken.folder_open,
                        size: 24,
                        color: cs.onSurface.withValues(alpha: .45),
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
                      folder.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      folder.path,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        color: cs.onSurface.withValues(alpha: .55),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${folder.files.length} ${context.l10n.media_unit_videos}',
                      style: TextStyle(
                        fontSize: 10,
                        color: cs.onSurface.withValues(alpha: .65),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Broken.arrow_right_3,
                size: 17,
                color: cs.onSurface.withValues(alpha: .45),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Work grid ─────────────────────────────────────────────────────────────────

/// Grid of indexed works. Each card is one movie or one series,
/// with its poster (from the metadata sidecar when available), the episode
/// count and, when the season is incomplete, the numbers that are missing.
class _WorkSliverGrid extends StatelessWidget {
  final List<LocalWork> works;
  final void Function(LocalWork) onOpen;
  final void Function(LocalWork) onDetails;
  final void Function(LocalWork) onPlay;

  const _WorkSliverGrid({
    required this.works,
    required this.onOpen,
    required this.onDetails,
    required this.onPlay,
  });

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final columns = width >= 1200
        ? 6
        : width >= 900
        ? 5
        : width >= 700
        ? 4
        : 3;

    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      sliver: SliverGrid(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          childAspectRatio: 0.62,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, i) => _WorkCard(
            work: works[i],
            // A series has many files: tapping it must open the episode list
            // instead of silently playing episode 1. A social card stands for
            // a whole app folder, so it opens its clip list too.
            onTap: () => works[i].isSeries || works[i].isSocial
                ? onOpen(works[i])
                : onPlay(works[i]),
            onLongPress: () => works[i].isSeries || works[i].isSocial
                ? onOpen(works[i])
                : onDetails(works[i]),
          ),
          childCount: works.length,
        ),
      ),
    );
  }
}

class _WorkCard extends StatelessWidget {
  final LocalWork work;
  final VoidCallback onTap;

  /// Opens the detail sheet. For a series this is also the tap action, because
  /// the card stands for a whole season and the user must pick an episode. The
  /// sheet is where a wrong entry is fixed too.
  final VoidCallback onLongPress;

  const _WorkCard({
    required this.work,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return FutureBuilder<LocalMediaMetadata?>(
      future: LocalMediaMetadataStore.instance.get(work.files.first),
      builder: (context, snapshot) {
        final metadata = snapshot.data;
        final poster = metadata?.posterUrl;
        // A music work is an album, so its card title is the album name, not
        // the first track's title the metadata record carries.
        final catalogue = work.isMusic
            ? metadata?.album?.trim()
            : metadata?.title.trim();
        final displayTitle = catalogue != null && catalogue.isNotEmpty
            ? catalogue
            : work.title;
        return InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          borderRadius: BorderRadius.circular(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Container(
                        color: cs.surfaceContainerHighest,
                        child: _cover(cs, poster),
                      ),
                      if (work.isSocial)
                        Positioned(
                          right: 6,
                          bottom: 6,
                          child: _SocialBadge(work: work),
                        ),
                      if (work.isSeries)
                        Positioned(
                          top: 6,
                          left: 6,
                          child: _Pill(
                            label: context.l10n.media_ep_short(
                              work.episodeLabel,
                            ),
                            color: cs.primary,
                          ),
                        ),
                      if (work.missingEpisodes.isNotEmpty)
                        Positioned(
                          top: 6,
                          right: 6,
                          child: _Pill(
                            label: context.l10n.smart_missing_episodes(
                              work.missingEpisodes.length,
                            ),
                            color: cs.error,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                displayTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: cs.onSurface,
                ),
              ),
              Text(
                _subtitle(context, metadata),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: cs.onSurface.withValues(alpha: 0.55),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  String _subtitle(BuildContext context, LocalMediaMetadata? metadata) {
    if (work.isSocial) {
      final count = work.fileCount;
      return '$count ${context.l10n.media_unit_videos}';
    }
    if (work.isMusic) {
      final artist = work.files.first.artist;
      final parts = <String>[
        if (artist != null && artist.isNotEmpty) artist,
        context.l10n.smart_track_count(work.fileCount),
      ];
      return parts.join(' · ');
    }
    final parts = <String>[
      if (work.isSeries && work.seasons.length > 1) work.seasonLabel,
      if (work.isSeries && work.seasons.length == 1 && (work.season ?? 1) > 1)
        context.l10n.media_season_n(work.season!),
      if (metadata?.year != null) '${metadata!.year}',
      if (work.isSeries &&
          work.seasons.length == 1 &&
          work.episodes.isNotEmpty)
        'S${work.season ?? 1}E${work.episodes.first}'
            '${work.episodes.length > 1 ? '-E${work.episodes.last}' : ''}',
      if (!work.isSeries && work.kind == LocalMediaKind.movie)
        context.l10n.media_movie,
    ];
    if (parts.isEmpty) return p.basename(work.files.first.filePath);
    return parts.join(' · ');
  }

  Widget _cover(ColorScheme cs, String? poster) {
    if (poster != null) {
      return Image.network(
        poster,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _videoOrFallback(cs),
      );
    }
    return _videoOrFallback(cs);
  }

  /// No usable catalogue poster: a frame from the first file is still a real
  /// cover. This is what keeps camera clips and social folders from showing a
  /// wall of generic placeholders.
  Widget _videoOrFallback(ColorScheme cs) {
    if (work.files.isNotEmpty &&
        (work.isSocial ||
            work.isSeries ||
            work.isAdult ||
            work.kind == LocalMediaKind.movie ||
            work.kind == LocalMediaKind.anime)) {
      return VideoCoverThumb(
        videoPath: work.files.first.filePath,
        fallback: _fallback(cs),
      );
    }
    return _fallback(cs);
  }

  Widget _fallback(ColorScheme cs) {
    if (work.isSocial) {
      final style = _SocialStyle.of(work.canonicalKey, cs);
      return Center(
        child: Icon(style.icon, size: 48, color: style.color),
      );
    }
    return Center(
      child: Icon(
        switch (work.kind) {
          LocalMediaKind.movie => Broken.video,
          LocalMediaKind.series || LocalMediaKind.anime => Broken.monitor,
          LocalMediaKind.manga => Broken.book,
          LocalMediaKind.music => Broken.music,
          LocalMediaKind.novel => Broken.document_text,
          LocalMediaKind.adult => Broken.eye_slash,
          LocalMediaKind.social || LocalMediaKind.unknown => Broken.warning_2,
        },
        size: 30,
        color: cs.onSurface.withValues(alpha: 0.35),
      ),
    );
  }
}

/// Small app badge over the extracted video frame.
class _SocialBadge extends StatelessWidget {
  final LocalWork work;

  const _SocialBadge({required this.work});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final style = _SocialStyle.of(work.canonicalKey, cs);
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: const BoxDecoration(
        color: Colors.black54,
        shape: BoxShape.circle,
      ),
      child: Icon(
        style.icon,
        size: 15,
        color: style.color == cs.onSurface ? Colors.white : style.color,
      ),
    );
  }
}

/// Brand icon and accent for a social source card.
class _SocialStyle {
  final IconData icon;
  final Color color;

  const _SocialStyle(this.icon, this.color);

  static _SocialStyle of(String canonicalKey, ColorScheme cs) {
    return switch (SocialSource.fromKey(canonicalKey)?.id) {
      'tiktok' => _SocialStyle(SimpleIcons.tiktok, cs.onSurface),
      'instagram' => const _SocialStyle(SimpleIcons.instagram, Color(0xFFE4405F)),
      'facebook' => const _SocialStyle(SimpleIcons.facebook, Color(0xFF1877F2)),
      'reels' => const _SocialStyle(SimpleIcons.instagram, Color(0xFFE4405F)),
      'snapchat' => const _SocialStyle(SimpleIcons.snapchat, Color(0xFFFFC400)),
      'youtube' => const _SocialStyle(SimpleIcons.youtube, Color(0xFFFF0000)),
      'twitter' => _SocialStyle(SimpleIcons.x, cs.onSurface),
      'threads' => _SocialStyle(SimpleIcons.threads, cs.onSurface),
      'pinterest' => const _SocialStyle(SimpleIcons.pinterest, Color(0xFFBD081C)),
      'reddit' => const _SocialStyle(SimpleIcons.reddit, Color(0xFFFF4500)),
      'likee' => _SocialStyle(Broken.video_play, const Color(0xFF1D1D1D)),
      'kwai' => _SocialStyle(Broken.video_play, const Color(0xFFFF7300)),
      'vimeo' => const _SocialStyle(SimpleIcons.vimeo, Color(0xFF1AB7EA)),
      'dailymotion' => const _SocialStyle(
        SimpleIcons.dailymotion,
        Color(0xFF0066DC),
      ),
      'whatsapp' => const _SocialStyle(SimpleIcons.whatsapp, Color(0xFF25D366)),
      'telegram' => const _SocialStyle(SimpleIcons.telegram, Color(0xFF26A5E4)),
      'camera' => _SocialStyle(Broken.camera, cs.onSurface),
      _ => _SocialStyle(Broken.video_play, cs.onSurface),
    };
  }
}

class _Pill extends StatelessWidget {
  final String label;
  final Color color;

  const _Pill({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
}
