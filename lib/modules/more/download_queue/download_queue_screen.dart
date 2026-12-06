import 'dart:async';
import 'package:flutter/material.dart';

import 'package:watchtower/utils/mosaic_cover.dart';
import 'package:flutter/foundation.dart' show ValueListenable, listEquals;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:isar_community/isar.dart';
import 'package:watchtower/eval/model/m_bridge.dart' show botToast;
import 'package:watchtower/main.dart';
import 'package:watchtower/models/chapter.dart';
import 'package:watchtower/models/download.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/modules/manga/download/providers/download_provider.dart';
import 'package:watchtower/modules/media/bulk_download_reservations.dart'
    show kBulkReservationStatus;
import 'package:watchtower/modules/more/download_queue/download_queue_rows.dart';
import 'package:watchtower/modules/more/download_queue/download_queue_grouping.dart';
import 'package:watchtower/modules/music/modules/library/user_downloads/music_downloads_panel.dart';
import 'package:watchtower/modules/more/download_queue/download_queue_progress.dart';
import 'package:watchtower/l10n/generated/app_localizations.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:watchtower/services/download_manager/host_cooldown_registry.dart';
import 'package:watchtower/modules/more/settings/downloads/providers/downloads_state_provider.dart';
import 'package:watchtower/services/download_manager/archive_progress_store.dart';
import 'package:watchtower/services/download_manager/download_failure_store.dart';
import 'package:watchtower/services/download_manager/link_download_service.dart';
import 'package:watchtower/services/download_manager/social_url_detector.dart';
import 'package:watchtower/services/anti_bot/challenge_inbox.dart';
import 'package:watchtower/modules/anti_bot/cloudflare_bypass_panel.dart';
import 'package:watchtower/services/download_manager/download_settings_service.dart';
import 'package:watchtower/services/download_manager/download_size.dart';
import 'package:watchtower/services/update_notification_service.dart';
import 'package:watchtower/utils/cached_network.dart';
import 'package:watchtower/utils/log/log.dart';
import 'package:watchtower/utils/log/logger.dart';
import 'package:watchtower/utils/cover_url.dart';
import 'package:watchtower/services/downloads_store.dart';
import 'package:watchtower/utils/download_series.dart';
import 'package:watchtower/utils/adaptive_overlay_menu.dart';
import 'package:watchtower/utils/headers.dart';
import 'package:watchtower/utils/extensions/chapter.dart';
import 'package:watchtower/utils/utils.dart';
import 'package:watchtower/modules/more/download_queue/moviebox_card_widgets.dart';
import 'package:watchtower/modules/more/download_queue/download_queue_tree_connector.dart';
import 'package:watchtower/modules/transfer/transfer_screen.dart'
    show showTransferPanel;

/// Patterns used by the queue cards. They are top-level `final`s because the
/// cards run on every progress tick: compiling them per call showed up while
/// scrolling a long queue.
final _nonAlphanumeric = RegExp(r'[^a-zA-Z0-9]');
final _qualityMarker = RegExp(r'\b(8k|4k)\b', caseSensitive: false);
final _resolutionMarker = RegExp(
  r'(4320|2160|1440|1080|720|540|480|360|240)\s*p?',
  caseSensitive: false,
);

class DownloadQueueScreen extends ConsumerStatefulWidget {
  const DownloadQueueScreen({super.key});

  @override
  ConsumerState<DownloadQueueScreen> createState() =>
      _DownloadQueueScreenState();
}

class _DownloadQueueScreenState extends ConsumerState<DownloadQueueScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  /// The chapter the "Battre le challenge" notification asked to reveal. The
  /// matching tab expands its source/series and scrolls to that row, where the
  /// inline bypass panel is shown.
  int? _focusChapterId;

  /// Bumped on every challenge tap so re-tapping the same chapter re-scrolls.
  int _focusToken = 0;

  /// Rebuilds the rate-limit banners once a second so the remaining time counts
  /// down without the page having to poll the registry itself.
  ///
  /// It is a [ValueNotifier] the banners listen to, not a `setState`: a
  /// screen-wide rebuild every second re-grouped every download and re-laid out
  /// every visible row, which is what made the queue stutter while a batch ran.
  final _cooldownTick = ValueNotifier<int>(0);
  Timer? _cooldownTicker;

  /// Chapter id -> item type, filled the first time an entry is classified.
  ///
  /// The queue builder runs on every Isar emission, and resolving a type walks
  /// the chapter -> manga links (sync reads when they are not loaded yet). The
  /// mapping is immutable for a chapter, so resolving it once is enough.
  final _itemTypeCache = <int, ItemType>{};

  /// Rows the user swiped away, hidden until Isar stops returning them.
  ///
  /// `Dismissible` removes its child as soon as `confirmDismiss` says yes, but
  /// the queue rebuilds from Isar and a delete has to stop the engine and erase
  /// the files first. Without this the swiped card stayed in the list (and
  /// Flutter logged a dismissed widget that was still mounted). Ids are dropped
  /// as soon as the store no longer returns them, so a failed delete puts the
  /// row back.
  final _deletedIds = <int>{};
  final _resolvedDownloadIds = <int>{};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _cooldownTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      // Only notify when a source is actually cooling down: with no cooldown
      // the countdown has nothing to redraw.
      if (HostCooldownRegistry.instance.hasActiveCooldown) {
        _cooldownTick.value++;
      }
    });
    // A tapped challenge notification opens this screen *and* queues a focus;
    // pick it up whether it arrived before or after we mounted.
    ChallengeInbox.instance.target.addListener(_handleChallengeTarget);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_cleanupOrphanedDownloads());
      ref.read(processDownloadsProvider());
      _handleChallengeTarget();
    });
  }

  /// Reveals the download a challenge notification pointed at: switches to its
  /// tab and hands the row focus to the tab list.
  void _handleChallengeTarget() {
    final target = ChallengeInbox.instance.target.value;
    if (target == null || !mounted) return;
    ChallengeInbox.instance.clear();
    setState(() {
      _focusChapterId = target.chapterId;
      _focusToken++;
    });
    _tabController.animateTo(_tabIndexFor(_itemTypeOfChapter(target.chapterId)));
  }

  /// Hides the inline bypass panel (the row keeps its normal state).
  void _closeChallengePanel() {
    if (!mounted) return;
    setState(() => _focusChapterId = null);
  }

  ItemType? _itemTypeOfChapter(int chapterId) {
    try {
      return isar.downloads
          .getSync(chapterId)
          ?.chapter
          .value
          ?.manga
          .value
          ?.itemType;
    } catch (_) {
      return null;
    }
  }

  int _tabIndexFor(ItemType? type) {
    switch (type) {
      case ItemType.anime:
        return 0;
      case ItemType.novel:
        return 2;
      case ItemType.music:
        return 3;
      case ItemType.game:
        return 4;
      case ItemType.manga:
      default:
        return 1;
    }
  }

  @override
  void dispose() {
    ChallengeInbox.instance.target.removeListener(_handleChallengeTarget);
    _cooldownTicker?.cancel();
    _cooldownTick.dispose();
    _tabController.dispose();
    super.dispose();
  }

  /// Deletes download rows whose chapter no longer exists, and repairs a
  /// chapter -> manga link that a `put` dropped.
  ///
  /// Async and awaited per row on purpose: the previous synchronous version ran
  /// `findAllSync()` plus a `loadSync()` per row inside the first post-frame
  /// callback, so opening the queue on a large library froze the first frame for
  /// as long as the scan took. Yielding between rows lets frames render.
  Future<void> _cleanupOrphanedDownloads() async {
    // A download outlives the library on purpose: deleting a series removes its
    // Manga and Chapter rows while the files stay on disk. Rows whose chapter
    // is gone are therefore kept (they still hold the title, cover and
    // progress) and only get their snapshot backfilled; deleting them silently
    // emptied the manager every time the user cleaned up their library.
    final repaired = <Chapter>[];
    final repairedDownloads = <Download>[];
    List<Download> all;
    try {
      all = await isar.downloads.where().findAll();
    } catch (_) {
      return;
    }
    for (final download in all) {
      if (!mounted) return;
      Chapter? chapter;
      try {
        if (!download.chapter.isLoaded) await download.chapter.load();
        chapter = download.chapter.value;
      } catch (_) {
        chapter = null;
      }
      if (chapter == null) {
        // Keep the row readable without its chapter: a blank title is what
        // made the card show a bare progress counter with no name.
        if ((download.title ?? '').trim().isEmpty) {
          final fallback = (download.seriesName ?? '').trim();
          if (fallback.isNotEmpty) {
            download.title = fallback;
            repairedDownloads.add(download);
          }
        }
        continue;
      }
      // Répare la relation chapitre → manga quand elle a été perdue
      // (Isar efface un lien non chargé lors d'un `put`).
      if (!chapter.manga.isLoaded && chapter.mangaId != null) {
        try {
          await chapter.manga.load();
        } catch (_) {}
      }
      if (chapter.manga.value == null && chapter.mangaId != null) {
        final manga = await isar.mangas.get(chapter.mangaId!);
        if (manga != null) {
          chapter.manga.value = manga;
          repaired.add(chapter);
        }
      }
      // An earlier `put` of an unloaded chapter erased its manga link. The
      // snapshot taken at enqueue still names the series, so the source and the
      // cover can be recovered from it instead of leaving the row in "Autre".
      if (chapter.manga.value == null && download.seriesId != null) {
        final manga = await isar.mangas.get(download.seriesId!);
        if (manga != null) {
          chapter.manga.value = manga;
          if (!repaired.contains(chapter)) repaired.add(chapter);
        }
      }
      // Legacy rows were stored with a blank chapter name, which is what left
      // the queue showing a generic "Chapitre" with no number. Recover the
      // number from the URL once, then keep it.
      final displayName = chapterDisplayName(chapter);
      if ((chapter.name ?? '').trim().isEmpty && displayName != null) {
        chapter.name = displayName;
        if (!repaired.contains(chapter)) repaired.add(chapter);
      }
      var downloadChanged = false;
      if ((download.title ?? '').trim().isEmpty && displayName != null) {
        download.title = displayName;
        downloadChanged = true;
      }
      final before = [
        download.seriesId,
        download.seriesName,
        download.sourceName,
        download.sourceId,
        download.sourceLang,
        download.itemType,
        download.posterUrl,
      ];
      applySeriesSnapshot(download, chapter);
      final after = [
        download.seriesId,
        download.seriesName,
        download.sourceName,
        download.sourceId,
        download.sourceLang,
        download.itemType,
        download.posterUrl,
      ];
      if (!listEquals(before, after)) downloadChanged = true;
      // Do not rewrite a row a live worker may be updating: the display
      // fallback already covers active rows.
      final isLive =
          download.status == 'downloading' ||
          download.status == 'initializing' ||
          download.status == 'fetching_metadata';
      if (downloadChanged && !isLive) repairedDownloads.add(download);
    }
    if (repaired.isNotEmpty) {
      try {
        await isar.writeTxn(() async => isar.chapters.putAll(repaired));
      } catch (_) {}
    }
    if (repairedDownloads.isNotEmpty) {
      try {
        await isar.writeTxn(
          () async => isar.downloads.putAll(repairedDownloads),
        );
      } catch (_) {}
    }
  }
  void _goBack(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/WatchtowerHome');
    }
  }

  /// "Paste a link" flow: a direct URL (`.mp4`, `.m3u8`, …) or a social page
  /// (TikTok/Facebook) is downloaded into the Watch folder. Social pages are
  /// resolved with the light extractor first, then ZeusDL when installed.
  void _showPasteLinkSheet(BuildContext context) {
    final controller = TextEditingController();
    var busy = false;
    double? progress;
    String? statusText;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1C1C1C),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context2, setSheetState) {
          Future<void> submit() async {
            final url = controller.text.trim();
            if (url.isEmpty || busy) return;
            setSheetState(() {
              busy = true;
              progress = null;
              statusText = context2.l10n.download_resolving_link;
            });
            try {
              final service = const LinkDownloadService();
              final outputPath = await service.buildOutputPath(url: url);
              final result = await service.download(
                url: url,
                outputPath: outputPath,
                onProgress: (received, total) {
                  if (!context2.mounted) return;
                  setSheetState(() {
                    progress = total > 0 ? received / total : null;
                    statusText = total > 0
                        ? '${_fmtLinkBytes(received)} / ${_fmtLinkBytes(total)}'
                        : _fmtLinkBytes(received);
                  });
                },
              );
              if (!context2.mounted) return;
              if (result.status == LinkDownloadStatus.completed) {
                setSheetState(() {
                  busy = false;
                  progress = 1;
                  statusText = context2.l10n
                      .download_done_path(result.filePath ?? '');
                });
                ScaffoldMessenger.of(context2).showSnackBar(
                  SnackBar(content: Text(context2.l10n.download_finished)),
                );
              } else {
                final l10n = context2.l10n;
                setSheetState(() {
                  busy = false;
                  statusText = switch (result.failure) {
                    LinkDownloadFailure.emptyLink => l10n.download_link_empty,
                    LinkDownloadFailure.emptyFile =>
                      l10n.download_link_empty_file,
                    LinkDownloadFailure.httpStatus =>
                      l10n.download_link_http_error(result.detail ?? ''),
                    LinkDownloadFailure.unexpected =>
                      l10n.download_link_failed_detail(result.detail ?? ''),
                    null => l10n.download_failed,
                  };
                });
              }
            } catch (e) {
              if (!context2.mounted) return;
              setSheetState(() {
                busy = false;
                statusText = context2.l10n.error_generic('$e');
              });
            }
          }

          final platform = SocialUrlDetector.detect(controller.text);
          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              16,
              20,
              20 + MediaQuery.of(context2).viewInsets.bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  context2.l10n.download_paste_link,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  context2.l10n.download_paste_link_hint,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF9E9E9E),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: controller,
                  autofocus: true,
                  keyboardType: TextInputType.url,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  onChanged: (_) => setSheetState(() {}),
                  decoration: InputDecoration(
                    hintText: 'https://…',
                    hintStyle: const TextStyle(color: Color(0xFF616161)),
                    prefixIcon: const Icon(Icons.link_rounded, size: 18),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.content_paste_rounded, size: 18),
                      tooltip: context2.l10n.download_paste,
                      onPressed: () async {
                        final data = await Clipboard.getData('text/plain');
                        final text = data?.text;
                        if (text != null) {
                          controller.text = text;
                          setSheetState(() {});
                        }
                      },
                    ),
                    filled: true,
                    fillColor: const Color(0xFF242424),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                if (platform != null) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(Icons.auto_awesome_rounded,
                          size: 14, color: Color(0xFF1DB954)),
                      const SizedBox(width: 6),
                      Text(
                        context2.l10n
                            .download_platform_detected(platform.label),
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFF1DB954),
                        ),
                      ),
                    ],
                  ),
                ],
                if (busy || progress != null) ...[
                  const SizedBox(height: 12),
                  LinearProgressIndicator(
                    value: progress,
                    backgroundColor: const Color(0xFF2A2A2A),
                    color: const Color(0xFF1DB954),
                  ),
                ],
                if (statusText != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    statusText!,
                    style: const TextStyle(fontSize: 11, color: Color(0xFF9E9E9E)),
                  ),
                ],
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: busy ? null : submit,
                    icon: busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.download_rounded, size: 18),
                    label: Text(
                      busy
                          ? context2.l10n.download_downloading
                          : context2.l10n.download,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  String _fmtLinkBytes(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
    }
    if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '$bytes B';
  }

  @override
  Widget build(BuildContext context) {
    final swipeLeft = ref.watch(swipeLeftActionStateProvider);
    final swipeRight = ref.watch(swipeRightActionStateProvider);

    return StreamBuilder<List<Download>>(
      // Le gestionnaire reflète TOUT ce qui existe en base : en attente, en
      // cours, échoués et terminés. Avant, seules les entrées actives étaient
      // listées — un téléchargement qui échouait disparaissait aussitôt et
      // l'écran paraissait vide. isar_community refuse par ailleurs certains
      // filtres sur les collections : on filtre/trie en Dart.
      // A single unreadable row used to close this stream with an error and
      // blank the whole manager; the safe variant drops it and re-subscribes.
      stream: watchDownloadsSafely(isar),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            appBar: AppBar(
              leading: BackButton(
                onPressed: () => _goBack(context),
              ),
              title: Text(context.l10n.queue_title),
            ),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline_rounded, size: 48),
                    const SizedBox(height: 12),
                    Text(
                      context.l10n.queue_load_error,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${snapshot.error}',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        final allEntries = snapshot.data ?? const <Download>[];
        final live = {for (final d in allEntries) if (d.id != null) d.id!};
        if (_deletedIds.isNotEmpty) {
          _deletedIds.removeWhere((id) => !live.contains(id));
        }
        // The download → chapter → series chain does not change while the
        // queue is open, and an active transfer emits several times a second.
        // Rows already resolved are reused as-is; a row whose chapter or series
        // could not be read yet is retried on the next emission.
        _resolvedDownloadIds.removeWhere((id) => !live.contains(id));
        final entries = <Download>[];
        for (final d in allEntries) {
          if (d.id != null && _deletedIds.contains(d.id)) continue;
          if (d.id != null && _resolvedDownloadIds.contains(d.id)) {
            entries.add(d);
            continue;
          }
          if (!d.chapter.isLoaded) d.chapter.loadSync();
          final chapter = d.chapter.value;
          if (chapter == null) continue; // chapitre supprimé → entrée ignorée
          if (!chapter.manga.isLoaded && chapter.mangaId != null) {
            try {
              chapter.manga.loadSync();
            } catch (_) {}
          }
          if (chapter.manga.value == null && chapter.mangaId != null) {
            final manga = isar.mangas.getSync(chapter.mangaId!);
            if (manga != null) chapter.manga.value = manga;
          }
          if (d.id != null && chapter.manga.value != null) {
            _resolvedDownloadIds.add(d.id!);
          }
          // On conserve l'entrée même si le manga n'a pas pu être résolu :
          // l'utilisateur doit voir que son téléchargement existe.
          entries.add(d);
        }

        // Split into 3 tabs by ItemType (type inconnu → Manga, pour qu'aucune
        // entrée ne disparaisse silencieusement).
        //
        // The item type of a series never changes, but this loop runs on every
        // Isar emission — and an active transfer writes a row a few times a
        // second, which is what made the queue re-scan the whole library while
        // downloading. Cache the resolved types; unresolved entries are left
        // out of the cache so a later emission can still classify them.
        ItemType typeOf(Download d) {
          final chapter = d.chapter.value;
          final id = chapter?.id;
          if (id != null) {
            final cached = _itemTypeCache[id];
            if (cached != null) return cached;
          }
          final resolved = chapter?.manga.value?.itemType;
          if (resolved != null && id != null) _itemTypeCache[id] = resolved;
          return resolved ?? ItemType.manga;
        }
        // One pass buckets the entries instead of five `where` passes, and the
        // unfinished counts the tab bar needs fall out of the same loop. This
        // runs on every progress tick, so the extra traversals were visible.
        final buckets = <ItemType, List<Download>>{
          for (final type in ItemType.values) type: <Download>[],
        };
        final unfinishedCounts = <ItemType, int>{
          for (final type in ItemType.values) type: 0,
        };
        for (final download in entries) {
          final type = typeOf(download);
          buckets[type]!.add(download);
          if (download.isDownload != true) {
            unfinishedCounts[type] = unfinishedCounts[type]! + 1;
          }
        }
        final watchEntries = buckets[ItemType.anime]!;
        final mangaEntries = buckets[ItemType.manga]!;
        final novelEntries = buckets[ItemType.novel]!;
        final musicEntries = buckets[ItemType.music]!;
        final gameEntries = buckets[ItemType.game]!;

        final scheme = Theme.of(context).colorScheme;
        return Scaffold(
          appBar: AppBar(
            elevation: 0,
            automaticallyImplyLeading: false,
            leading: IconButton(
              icon: const Icon(Icons.chevron_left_rounded),
              onPressed: () => _goBack(context),
            ),
            titleSpacing: 16,
            title: Text(
              context.l10n.queue_title,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            actions: [
              // ── Coller un lien — direct/social download ────────────────
              IconButton(
                icon: const Icon(Icons.link_rounded),
                tooltip: context.l10n.download_paste_link,
                onPressed: () => _showPasteLinkSheet(context),
              ),
              // ── Transfert pill — solid gradient, MovieBox style ─────────
              GestureDetector(
                onTap: () => showTransferPanel(context),
                child: Container(
                  margin: const EdgeInsets.only(right: 12),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [mbTeal, mbGreen]),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.swap_horiz_rounded,
                        color: Colors.white,
                        size: 15,
                      ),
                      SizedBox(width: 5),
                      Text(
                        'Transfert',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Count + Gérer — MovieBox section row ──────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
                child: Row(
                  children: [
                    // The count and "Gérer" both describe the section the user
                    // is on, since the sheet acts only on that section.
                    AnimatedBuilder(
                      animation: _tabController,
                      builder: (context, _) {
                        final sectionCount = switch (_tabController.index) {
                          0 => watchEntries,
                          2 => novelEntries,
                          3 => musicEntries,
                          4 => gameEntries,
                          _ => mangaEntries,
                        }.where((download) => download.isDownload != true).length;
                        return Text(
                          context.l10n.queue_unfinished(sectionCount),
                          style: TextStyle(
                            color: scheme.onSurface,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        );
                      },
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: () => _showGererSheet(context, entries, ref),
                      child: Text(
                        context.l10n.queue_manage,
                        style: TextStyle(
                          color: mbTeal,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 2,
                ),
                child: Row(
                  children: [
                    Flexible(
                      child: _buildChipTabBar(
                        watchCount: unfinishedCounts[ItemType.anime]!,
                        mangaCount: unfinishedCounts[ItemType.manga]!,
                        novelCount: unfinishedCounts[ItemType.novel]!,
                        musicCount: unfinishedCounts[ItemType.music]!,
                        gameCount: unfinishedCounts[ItemType.game]!,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _GroupedDownloadTabList(
                      entries: watchEntries,
                      allEntries: entries,
                      emptyIcon: Icons.play_circle_outline,
                      emptyLabel: context.l10n.queue_empty_watch,
                      swipeLeft: swipeLeft,
                      swipeRight: swipeRight,
                      onPauseResume: (e) => _togglePause(e, ref),
                      onCancel: (e) => _cancelDownload(e, ref),
                      onDelete: (e) => _deleteDownload(e, ref),
                      onRetry: (e) => _retryDownload(e, ref, context),
                      onOpen: (e) => _openDownload(e, context),
                      cooldownTick: _cooldownTick,
                      focusChapterId: _focusChapterId,
                      focusToken: _focusToken,
                      onChallengeClosed: _closeChallengePanel,
                    ),
                    _GroupedDownloadTabList(
                      entries: mangaEntries,
                      allEntries: entries,
                      emptyIcon: Icons.menu_book_outlined,
                      emptyLabel: context.l10n.queue_empty_manga,
                      swipeLeft: swipeLeft,
                      swipeRight: swipeRight,
                      onPauseResume: (e) => _togglePause(e, ref),
                      onCancel: (e) => _cancelDownload(e, ref),
                      onDelete: (e) => _deleteDownload(e, ref),
                      onRetry: (e) => _retryDownload(e, ref, context),
                      onOpen: (e) => _openDownload(e, context),
                      cooldownTick: _cooldownTick,
                      focusChapterId: _focusChapterId,
                      focusToken: _focusToken,
                      onChallengeClosed: _closeChallengePanel,
                    ),
                    _GroupedDownloadTabList(
                      entries: novelEntries,
                      allEntries: entries,
                      emptyIcon: Icons.auto_stories_outlined,
                      emptyLabel: context.l10n.queue_empty_novel,
                      swipeLeft: swipeLeft,
                      swipeRight: swipeRight,
                      onPauseResume: (e) => _togglePause(e, ref),
                      onCancel: (e) => _cancelDownload(e, ref),
                      onDelete: (e) => _deleteDownload(e, ref),
                      onRetry: (e) => _retryDownload(e, ref, context),
                      onOpen: (e) => _openDownload(e, context),
                      cooldownTick: _cooldownTick,
                      focusChapterId: _focusChapterId,
                      focusToken: _focusToken,
                      onChallengeClosed: _closeChallengePanel,
                    ),
                    // The hub keeps its own queue (track downloads from the
                    // metadata plugin); it sits on top of the media entries
                    // that the rest of the app stores.
                    Column(
                      children: [
                        const MusicDownloadsPanel(),
                        Expanded(
                          child: _GroupedDownloadTabList(
                            entries: musicEntries,
                            allEntries: entries,
                            emptyIcon: Icons.music_note_outlined,
                            emptyLabel: context.l10n.queue_empty_music,
                            swipeLeft: swipeLeft,
                            swipeRight: swipeRight,
                            onPauseResume: (e) => _togglePause(e, ref),
                            onCancel: (e) => _cancelDownload(e, ref),
                            onDelete: (e) => _deleteDownload(e, ref),
                            onRetry: (e) => _retryDownload(e, ref, context),
                            onOpen: (e) => _openDownload(e, context),
                            cooldownTick: _cooldownTick,
                            focusChapterId: _focusChapterId,
                            focusToken: _focusToken,
                            onChallengeClosed: _closeChallengePanel,
                          ),
                        ),
                      ],
                    ),
                    _GroupedDownloadTabList(
                      entries: gameEntries,
                      allEntries: entries,
                      emptyIcon: Icons.sports_esports_outlined,
                      emptyLabel: context.l10n.queue_empty_game,
                      swipeLeft: swipeLeft,
                      swipeRight: swipeRight,
                      onPauseResume: (e) => _togglePause(e, ref),
                      onCancel: (e) => _cancelDownload(e, ref),
                      onDelete: (e) => _deleteDownload(e, ref),
                      onRetry: (e) => _retryDownload(e, ref, context),
                      onOpen: (e) => _openDownload(e, context),
                      cooldownTick: _cooldownTick,
                      focusChapterId: _focusChapterId,
                      focusToken: _focusToken,
                      onChallengeClosed: _closeChallengePanel,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _togglePause(Download element, WidgetRef ref) {
    final id = element.id ?? -1;
    if (id == -1) return;
    if (element.status == 'cancelled') {
      unawaited(
        handleMediaDownloadNotificationAction(
          ref,
          id,
          MediaDownloadNotificationAction.retry,
        ),
      );
      return;
    }
    // A failed or rate-limited row is not "playing", so the toggle must resume
    // it. Treating it as running sent `pause` instead, which wrote status
    // "paused" over the failure and left the row looking stuck forever.
    if (element.status == 'failed' || element.status == 'rate_limited') {
      unawaited(
        handleMediaDownloadNotificationAction(
          ref,
          id,
          MediaDownloadNotificationAction.resume,
        ),
      );
      return;
    }
    final wasPaused =
        ref.read(downloadQueueStateProvider).pausedIds.contains(id) ||
        element.status == 'paused';
    unawaited(
      handleMediaDownloadNotificationAction(
        ref,
        id,
        wasPaused
            ? MediaDownloadNotificationAction.resume
            : MediaDownloadNotificationAction.pause,
      ),
    );
  }

  void _handleGlobalAction(
    _GlobalAction action,
    List<Download> entries,
    WidgetRef ref,
    BuildContext context,
  ) {
    switch (action) {
      case _GlobalAction.pauseAll:
        final ids = entries
            .where(_isBulkActionable)
            .map((entry) => entry.id!)
            .toList();
        for (final id in ids.where((id) => id >= 0)) {
          unawaited(
            handleMediaDownloadNotificationAction(
              ref,
              id,
              MediaDownloadNotificationAction.pause,
            ),
          );
        }
        break;
      case _GlobalAction.resumeAll:
        final pausedIds = ref.read(downloadQueueStateProvider).pausedIds;
        final ids = entries
            .where(
              (entry) =>
                  _isBulkActionable(entry) &&
                  (entry.status == 'paused' || pausedIds.contains(entry.id)),
            )
            .map((entry) => entry.id!)
            .toList();
        for (final id in ids) {
          unawaited(
            handleMediaDownloadNotificationAction(
              ref,
              id,
              MediaDownloadNotificationAction.resume,
            ),
          );
        }
        break;
      case _GlobalAction.stopAll:
        final ids = entries
            .where(_isBulkActionable)
            .map((entry) => entry.id!)
            .toList();
        for (final id in ids) {
          unawaited(
            handleMediaDownloadNotificationAction(
              ref,
              id,
              MediaDownloadNotificationAction.cancel,
            ),
          );
        }
        break;
      case _GlobalAction.deleteCompleted:
        for (final download in entries.where(
          (download) => download.isDownload == true,
        )) {
          _deleteDownload(download, ref);
        }
        break;
      case _GlobalAction.retryFailed:
        for (final e in entries) {
          if ((e.failed ?? 0) > 0 && e.chapter.value != null) {
            final id = e.id;
            if (id != null) {
              unawaited(
                handleMediaDownloadNotificationAction(
                  ref,
                  id,
                  MediaDownloadNotificationAction.retry,
                ),
              );
            }
          }
        }
        break;
    }
  }

  /// Cancel: stop the download engine but KEEP the Isar record in queue
  void _cancelDownload(Download element, WidgetRef ref) {
    final id = element.id;
    if (id == null) return;
    unawaited(
      handleMediaDownloadNotificationAction(
        ref,
        id,
        MediaDownloadNotificationAction.cancel,
      ),
    );
    botToast(context.l10n.queue_download_canceled);
  }

  /// Delete: fully remove from Isar (no recovery)
  void _deleteDownload(Download element, WidgetRef ref) {
    final id = element.id;
    if (id == null) return;
    // The swipe already removed the card from the list, so the row must be gone
    // from the next build too — deleting the files takes a while.
    setState(() => _deletedIds.add(id));
    unawaited(
      deleteMediaDownload(ref, id).catchError((Object error, StackTrace st) {
        AppLogger.log(
          'Delete of download $id failed',
          logLevel: LogLevel.error,
          tag: LogTag.download,
          error: error,
          stackTrace: st,
        );
        if (!mounted) return;
        setState(() => _deletedIds.remove(id));
        botToast(context.l10n.download_failed);
      }),
    );
  }

  /// Open: launch the player/reader for this download.
  ///
  /// Video episodes go straight to `/animePlayerView`, which resolves the
  /// chapter from Isar and renders the single real player. That bypasses the
  /// "source active" gate in `pushToReaderView`: a downloaded episode must
  /// play from disk even after its source was removed, and a partially
  /// downloaded one plays the fragments already on disk.
  void _openDownload(Download element, BuildContext context) {
    final chapter = element.chapter.value;
    if (chapter == null) {
      botToast(context.l10n.queue_chapter_not_found);
      return;
    }
    if (chapter.manga.value?.itemType == ItemType.anime &&
        chapter.id != null) {
      context.push('/animePlayerView', extra: chapter.id!);
      return;
    }
    chapter.pushToReaderView(context, ignoreIsRead: true);
  }

  void _retryDownload(Download element, WidgetRef ref, BuildContext _) {
    final id = element.id;
    if (id == null) return;
    unawaited(
      handleMediaDownloadNotificationAction(
        ref,
        id,
        MediaDownloadNotificationAction.retry,
      ),
    );
  }

  Widget _buildChipTabBar({
    required int watchCount,
    required int mangaCount,
    required int novelCount,
    required int musicCount,
    required int gameCount,
  }) {
    return AnimatedBuilder(
      animation: _tabController,
      builder: (context, _) {
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _chipTab(0, Icons.play_circle_outline, 'Watch', watchCount),
              const SizedBox(width: 8),
              _chipTab(1, Icons.menu_book_outlined, 'Manga', mangaCount),
              const SizedBox(width: 8),
              _chipTab(2, Icons.auto_stories_outlined, 'Novel', novelCount),
              const SizedBox(width: 8),
              _chipTab(3, Icons.music_note_outlined, 'Music', musicCount),
              const SizedBox(width: 8),
              _chipTab(4, Icons.sports_esports_outlined, 'Game', gameCount),
            ],
          ),
        );
      },
    );
  }

  Widget _chipTab(int index, IconData icon, String label, int count) {
    return Builder(
      builder: (context) {
        final anim = _tabController.animation;
        final selected = anim != null
            ? anim.value.round() == index
            : _tabController.index == index;
        final scheme = Theme.of(context).colorScheme;
        return GestureDetector(
          onTap: () => setState(
            () => _tabController.animateTo(index, duration: Duration.zero),
          ),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: selected
                  ? scheme.onSurface.withValues(alpha: 0.12)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: selected
                    ? scheme.onSurface.withValues(alpha: 0.54)
                    : scheme.onSurface.withValues(alpha: 0.24),
                width: 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 14,
                  color: selected
                      ? scheme.onSurface
                      : scheme.onSurface.withValues(alpha: 0.38),
                ),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: TextStyle(
                    color: selected
                        ? scheme.onSurface
                        : scheme.onSurface.withValues(alpha: 0.38),
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
                  ),
                ),
                if (count > 0) ...[
                  const SizedBox(width: 5),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '$count',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  void _showGererSheet(
    BuildContext context,
    List<Download> entries,
    WidgetRef ref,
  ) {
    // The sheet acts on the section the user is currently looking at.
    const tabTypes = [
      ItemType.anime,
      ItemType.manga,
      ItemType.novel,
      ItemType.music,
      ItemType.game,
    ];
    final sectionType = tabTypes[_tabController.index.clamp(0, 4)];
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _GererSheet(
        entries: entries,
        parentRef: ref,
        sectionType: sectionType,
      ),
    );
  }
}

// ──────────────────────────────────────────────────────────────
// Gérer Sheet — rich settings bottom sheet
// ──────────────────────────────────────────────────────────────

class _GererSheet extends ConsumerStatefulWidget {
  final List<Download> entries;
  final WidgetRef parentRef;

  /// Section (tab) the queue was on when "Gérer" was tapped. Every action in
  /// this sheet is scoped to it: the quick actions only touch that section's
  /// downloads, and only that section's simultaneous controls are shown.
  final ItemType sectionType;

  const _GererSheet({
    required this.entries,
    required this.parentRef,
    required this.sectionType,
  });

  @override
  ConsumerState<_GererSheet> createState() => _GererSheetState();
}

class _GererSheetState extends ConsumerState<_GererSheet> {
  /// When set, the sheet shows that type's download settings in place instead
  /// of the queue overview — the user never leaves the "Gérer" box.
  ItemType? _openType;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    // Every control in this sheet is scoped to the section the user was on.
    final sectionType = widget.sectionType;
    final entries = widget.entries
        .where(
          (d) =>
              (d.chapter.value?.manga.value?.itemType ?? ItemType.manga) ==
              sectionType,
        )
        .toList(growable: false);

    final watchTotal = ref.watch(watchSimultaneousStateProvider);
    final mangaTotal = ref.watch(mangaSimultaneousStateProvider);
    final novelTotal = ref.watch(novelSimultaneousStateProvider);
    final musicTotal = ref.watch(musicSimultaneousStateProvider);
    final gameTotal = ref.watch(gameSimultaneousStateProvider);
    final watchPerSrc = ref.watch(watchSimultaneousPerSourceStateProvider);
    final mangaPerSrc = ref.watch(mangaSimultaneousPerSourceStateProvider);
    final novelPerSrc = ref.watch(novelSimultaneousPerSourceStateProvider);
    final musicPerSrc = ref.watch(musicSimultaneousPerSourceStateProvider);
    final gamePerSrc = ref.watch(gameSimultaneousPerSourceStateProvider);
    final layout = ref.watch(downloadCardLayoutStateProvider);

    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        minChildSize: 0.4,
        maxChildSize: 0.95,
        builder: (ctx, scrollCtrl) => Column(
          children: [
            // ── Drag handle ──
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(top: 10, bottom: 4),
              decoration: BoxDecoration(
                color: scheme.onSurfaceVariant.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                children: [
                  if (_openType != null)
                    IconButton(
                      icon: const Icon(Icons.arrow_back_rounded, size: 20),
                      tooltip: context.l10n.go_back,
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() => _openType = null),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Icon(
                        Icons.tune_rounded,
                        size: 18,
                        color: scheme.primary,
                      ),
                    ),
                  const SizedBox(width: 8),
                  Text(
                    _openType == null
                        ? l10n.queue_manage_downloads
                        : l10n.queue_settings_for(
                            _gererTypeLabel(l10n, _openType!),
                          ),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: scheme.outlineVariant),
            Expanded(
              child: _openType != null
                  ? _InlineTypeDownloadSettings(
                      type: _openType!,
                      scheme: scheme,
                    )
                  : ListView(
                controller: scrollCtrl,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  // ── Actions rapides ──────────────────────────────────────
                  _SheetSection(
                    label: l10n.queue_quick_actions,
                    scheme: scheme,
                    icon: Icons.bolt_rounded,
                    helpText: l10n.queue_act_on_all,
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      _ActionBtn(
                        icon: Icons.play_arrow_rounded,
                        label: l10n.queue_start,
                        color: scheme.primary,
                        onTap: () {
                          Navigator.pop(context);
                          final pausedIds = widget.parentRef
                              .read(downloadQueueStateProvider)
                              .pausedIds;
                          // Resume what is paused, and *relaunch* what is
                          // stopped (failed/cancelled): those rows used to be
                          // silently skipped by both this button and
                          // "Réessayer", so neither could restart them.
                          for (final entry in entries) {
                            final id = entry.id;
                            if (id == null || entry.isDownload == true) {
                              continue;
                            }
                            final isPaused =
                                entry.status == 'paused' ||
                                pausedIds.contains(id);
                            final isStopped =
                                entry.status == 'failed' ||
                                entry.status == 'cancelled' ||
                                (entry.failed ?? 0) > 0;
                            if (!isPaused && !isStopped) continue;
                            unawaited(
                              handleMediaDownloadNotificationAction(
                                widget.parentRef,
                                id,
                                isPaused
                                    ? MediaDownloadNotificationAction.resume
                                    : MediaDownloadNotificationAction.retry,
                              ),
                            );
                          }
                        },
                      ),
                      const SizedBox(width: 8),
                      _ActionBtn(
                        icon: Icons.pause_rounded,
                        label: l10n.pause,
                        color: Colors.orange,
                        onTap: () {
                          Navigator.pop(context);
                          final ids = entries
                              .where(_isBulkActionable)
                              .map((entry) => entry.id!)
                              .toList();
                          for (final id in ids) {
                            unawaited(
                              handleMediaDownloadNotificationAction(
                                widget.parentRef,
                                id,
                                MediaDownloadNotificationAction.pause,
                              ),
                            );
                          }
                        },
                      ),
                      const SizedBox(width: 8),
                      _ActionBtn(
                        icon: Icons.stop_rounded,
                        label: l10n.queue_stop,
                        color: Colors.redAccent,
                        onTap: () {
                          Navigator.pop(context);
                          final ids = entries
                              .where(_isBulkActionable)
                              .map((entry) => entry.id!)
                              .toList();
                          for (final id in ids) {
                            unawaited(
                              handleMediaDownloadNotificationAction(
                                widget.parentRef,
                                id,
                                MediaDownloadNotificationAction.cancel,
                              ),
                            );
                          }
                        },
                      ),
                      const SizedBox(width: 8),
                      _ActionBtn(
                        icon: Icons.replay_rounded,
                        label: l10n.queue_retry,
                        color: scheme.secondary,
                        onTap: () {
                          Navigator.pop(context);
                          for (final e in entries) {
                            final id = e.id;
                            if (id == null || e.isDownload == true) continue;
                            // Match on the durable status too: a row marked
                            // failed/cancelled must be retryable even when the
                            // `failed` counter was not incremented.
                            final isStopped =
                                e.status == 'failed' ||
                                e.status == 'cancelled' ||
                                (e.failed ?? 0) > 0;
                            if (!isStopped) continue;
                            unawaited(
                              handleMediaDownloadNotificationAction(
                                widget.parentRef,
                                id,
                                MediaDownloadNotificationAction.retry,
                              ),
                            );
                          }
                        },
                      ),
                    ],
                  ),

                  const SizedBox(height: 20),

                  // ── Simultanés de la section courante ────────────────────
                  _SheetSection(
                    label: l10n.queue_simultaneous,
                    scheme: scheme,
                    icon: Icons.download_for_offline_outlined,
                    helpText: l10n.queue_simultaneous_help,
                  ),
                  const SizedBox(height: 10),

                  // Only the section the user is on is shown: "Watch" controls
                  // watch, "Manga" controls manga, and so on.
                  _SimultaneousRow(
                    icon: switch (sectionType) {
                      ItemType.anime => Icons.play_circle_outline,
                      ItemType.novel => Icons.auto_stories_outlined,
                      ItemType.music => Icons.music_note_outlined,
                      ItemType.game => Icons.sports_esports_outlined,
                      _ => Icons.menu_book_outlined,
                    },
                    label: _gererTypeLabel(l10n, sectionType),
                    iconColor: sectionType == ItemType.manga
                        ? scheme.secondary
                        : sectionType == ItemType.novel
                        ? scheme.tertiary
                        : scheme.primary,
                    total: switch (sectionType) {
                      ItemType.anime => watchTotal,
                      ItemType.novel => novelTotal,
                      ItemType.music => musicTotal,
                      ItemType.game => gameTotal,
                      _ => mangaTotal,
                    },
                    perSource: switch (sectionType) {
                      ItemType.anime => watchPerSrc,
                      ItemType.novel => novelPerSrc,
                      ItemType.music => musicPerSrc,
                      ItemType.game => gamePerSrc,
                      _ => mangaPerSrc,
                    },
                    maxTotal: 20,
                    maxPerSource: 10,
                    onTotalChanged: (v) => switch (sectionType) {
                      ItemType.anime => ref
                          .read(watchSimultaneousStateProvider.notifier)
                          .set(v),
                      ItemType.novel => ref
                          .read(novelSimultaneousStateProvider.notifier)
                          .set(v),
                      ItemType.music => ref
                          .read(musicSimultaneousStateProvider.notifier)
                          .set(v),
                      ItemType.game => ref
                          .read(gameSimultaneousStateProvider.notifier)
                          .set(v),
                      _ => ref
                          .read(mangaSimultaneousStateProvider.notifier)
                          .set(v),
                    },
                    onPerSourceChanged: (v) => switch (sectionType) {
                      ItemType.anime => ref
                          .read(watchSimultaneousPerSourceStateProvider.notifier)
                          .set(v),
                      ItemType.novel => ref
                          .read(novelSimultaneousPerSourceStateProvider.notifier)
                          .set(v),
                      ItemType.music => ref
                          .read(musicSimultaneousPerSourceStateProvider.notifier)
                          .set(v),
                      ItemType.game => ref
                          .read(gameSimultaneousPerSourceStateProvider.notifier)
                          .set(v),
                      _ => ref
                          .read(mangaSimultaneousPerSourceStateProvider.notifier)
                          .set(v),
                    },
                    scheme: scheme,
                    onOpenSettings: () => setState(() => _openType = sectionType),
                  ),

                  const SizedBox(height: 20),

                  // ── Disposition des cartes ───────────────────────────────
                  _SheetSection(
                    label: l10n.queue_layout,
                    scheme: scheme,
                    icon: Icons.view_list_outlined,
                    helpText: l10n.queue_density_help,
                  ),
                  const SizedBox(height: 10),
                  // 5 layout modes — use a responsive 3-column grid
                  LayoutBuilder(
                    builder: (ctx, constraints) {
                      final itemWidth = (constraints.maxWidth - 8 * 4) / 3;
                      return Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: DownloadCardLayout.values.map((l) {
                          final selected = layout == l;
                          return SizedBox(
                            width: itemWidth,
                            child: GestureDetector(
                              onTap: () => ref
                                  .read(
                                    downloadCardLayoutStateProvider.notifier,
                                  )
                                  .set(l),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? scheme.primary.withValues(alpha: 0.15)
                                      : scheme.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: selected
                                        ? scheme.primary
                                        : scheme.outlineVariant,
                                    width: selected ? 1.5 : 1,
                                  ),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      l.icon,
                                      size: 20,
                                      color: selected
                                          ? scheme.primary
                                          : scheme.onSurfaceVariant,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      l.label,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: selected
                                            ? FontWeight.w600
                                            : FontWeight.normal,
                                        color: selected
                                            ? scheme.primary
                                            : scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      );
                    },
                  ),

                  const SizedBox(height: 20),

                  // ── Options ─────────────────────────────────────────────
                  const SizedBox(height: 4),
                  _OptionTile(
                    icon: Icons.cloud_sync_outlined,
                    label: l10n.queue_background,
                    subtitle: l10n.queue_continue_closed,
                    scheme: scheme,
                    onTap: () =>
                        botToast(l10n.queue_background_enabled),
                  ),
                  _OptionTile(
                    icon: Icons.delete_sweep_outlined,
                    label: l10n.queue_clear_completed,
                    subtitle: l10n.queue_clear_completed_subtitle,
                    scheme: scheme,
                    isDestructive: true,
                    onTap: () {
                      Navigator.pop(context);
                      isar.writeTxnSync(() {
                        final completed = isar.downloads
                            .where()
                            .findAllSync()
                            .where((download) => download.isDownload == true)
                            .toList();
                        for (final d in completed) {
                          if (d.id != null) isar.downloads.deleteSync(d.id!);
                        }
                      });
                      botToast(l10n.queue_completed_removed);
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Sheet helpers ──────────────────────────────────────────────────────────────

String _gererTypeLabel(AppLocalizations l10n, ItemType type) => switch (type) {
  ItemType.anime => l10n.watch,
  ItemType.manga => l10n.manga,
  ItemType.novel => l10n.novel,
  ItemType.music => l10n.catalog_tag_music,
  ItemType.game => l10n.catalog_tag_game,
  ItemType.short => 'Short',
  ItemType.plugin => l10n.browse_extension_word,
};

/// Per-type download settings shown *inside* the "Gérer" sheet.
///
/// Tapping the ">" on a type row swaps the sheet body for this panel — the user
/// never leaves the box, matching the Paramètres → Téléchargements sub-pages.
class _InlineTypeDownloadSettings extends ConsumerWidget {
  final ItemType type;
  final ColorScheme scheme;

  const _InlineTypeDownloadSettings({
    required this.type,
    required this.scheme,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final settings = DownloadSettingsService.instance;
    final connections = switch (type) {
      ItemType.anime => ref.watch(animeConnectionsStateProvider),
      ItemType.novel => ref.watch(novelConnectionsStateProvider),
      ItemType.music => ref.watch(musicConnectionsStateProvider),
      ItemType.game => ref.watch(gameConnectionsStateProvider),
      _ => ref.watch(mangaConnectionsStateProvider),
    };
    final simultaneous = switch (type) {
      ItemType.anime => ref.watch(watchSimultaneousStateProvider),
      ItemType.novel => ref.watch(novelSimultaneousStateProvider),
      ItemType.music => ref.watch(musicSimultaneousStateProvider),
      ItemType.game => ref.watch(gameSimultaneousStateProvider),
      _ => ref.watch(mangaSimultaneousStateProvider),
    };
    final perSource = switch (type) {
      ItemType.anime => ref.watch(watchSimultaneousPerSourceStateProvider),
      ItemType.novel => ref.watch(novelSimultaneousPerSourceStateProvider),
      ItemType.music => ref.watch(musicSimultaneousPerSourceStateProvider),
      ItemType.game => ref.watch(gameSimultaneousPerSourceStateProvider),
      _ => ref.watch(mangaSimultaneousPerSourceStateProvider),
    };
    final onlyOnWifi = switch (type) {
      ItemType.anime => ref.watch(watchOnlyOnWifiStateProvider),
      ItemType.novel => ref.watch(novelOnlyOnWifiStateProvider),
      ItemType.music => ref.watch(musicOnlyOnWifiStateProvider),
      ItemType.game => ref.watch(gameOnlyOnWifiStateProvider),
      _ => ref.watch(mangaOnlyOnWifiStateProvider),
    };
    final accent = switch (type) {
      ItemType.manga => scheme.secondary,
      ItemType.novel => scheme.tertiary,
      _ => scheme.primary,
    };

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        _SheetSection(
          label: l10n.queue_simultaneous,
          scheme: scheme,
          icon: Icons.download_for_offline_outlined,
          helpText: l10n.queue_simultaneous_for(_gererTypeLabel(l10n, type)),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Row(
            children: [
              _CounterField(
                label: l10n.anilist_total,
                value: simultaneous,
                min: 1,
                max: 20,
                onChanged: _simultaneousSetter(ref),
                scheme: scheme,
                accentColor: accent,
                compact: true,
              ),
              const Spacer(),
              _CounterField(
                label: l10n.queue_src,
                value: perSource,
                min: 1,
                max: 10,
                onChanged: _perSourceSetter(ref),
                scheme: scheme,
                accentColor: accent,
                compact: true,
              ),
            ],
          ),
        ),

        const SizedBox(height: 18),
        _SheetSection(
          label: l10n.queue_connections,
          scheme: scheme,
          icon: Icons.link_rounded,
          helpText: l10n.queue_connections_help,
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Row(
            children: [
              Text(
                type == ItemType.anime
                    ? l10n.queue_segments_per_episode
                    : l10n.queue_connections_per_chapter,
                style: TextStyle(fontSize: 12, color: scheme.onSurface),
              ),
              const Spacer(),
              _CounterField(
                label: '',
                value: connections,
                min: 1,
                max: 10,
                onChanged: _connectionsSetter(ref),
                scheme: scheme,
                accentColor: accent,
                compact: true,
              ),
            ],
          ),
        ),

        const SizedBox(height: 18),
        _SheetSection(
          label: l10n.downloads_behavior_section,
          scheme: scheme,
          icon: Icons.tune_rounded,
        ),
        const SizedBox(height: 4),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.wifi_rounded),
          title: Text(
            l10n.downloads_wifi_only,
            style: const TextStyle(fontSize: 13),
          ),
          subtitle: Text(
            l10n.downloads_wifi_only_subtitle,
            style: const TextStyle(fontSize: 11),
          ),
          value: onlyOnWifi,
          onChanged: (v) => _wifiSetter(ref)(v),
        ),

        if (type == ItemType.anime) ...[
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(Icons.auto_awesome_rounded),
            title: Text(
              l10n.downloads_new_episodes,
              style: const TextStyle(fontSize: 13),
            ),
            value: ref.watch(autoDownloadNewEpisodesStateProvider),
            onChanged: (v) => ref
                .read(autoDownloadNewEpisodesStateProvider.notifier)
                .set(v),
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(Icons.filter_alt_outlined),
            title: Text(
              l10n.downloads_filler,
              style: const TextStyle(fontSize: 13),
            ),
            value: ref.watch(downloadFillerEpisodesStateProvider),
            onChanged: (v) =>
                ref.read(downloadFillerEpisodesStateProvider.notifier).set(v),
          ),
        ],

        if (type == ItemType.manga) ...[
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(Icons.auto_awesome_rounded),
            title: Text(
              l10n.downloads_manga_new_chapters,
              style: const TextStyle(fontSize: 13),
            ),
            value: ref.watch(autoDownloadNewChaptersStateProvider),
            onChanged: (v) => ref
                .read(autoDownloadNewChaptersStateProvider.notifier)
                .set(v),
          ),
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.folder_zip_outlined),
            title: Text(
              context.l10n.downloads_archive_section,
              style: const TextStyle(fontSize: 13),
            ),
            subtitle: Text(
              settings.mangaArchiveFormat.label(context.l10n),
              style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
            ),
            trailing: Text(
              settings.mangaArchiveFormat.shortLabel,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: accent,
              ),
            ),
            onTap: () => _pickMangaArchiveFormat(ref, context),
          ),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(Icons.delete_outline_rounded),
            title: Text(
              l10n.downloads_delete_after_read,
              style: const TextStyle(fontSize: 13),
            ),
            value: ref.watch(deleteAfterMarkedReadStateProvider),
            onChanged: (v) =>
                ref.read(deleteAfterMarkedReadStateProvider.notifier).set(v),
          ),
        ],

        if (type == ItemType.anime) ...[
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.download_outlined),
            title: Text(
              context.l10n.downloads_engine_section,
              style: const TextStyle(fontSize: 13),
            ),
            subtitle: Text(
              settings.animeDownloadMode.label(context.l10n),
              style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
            ),
            onTap: () => _pickDownloadMode(ref, context),
          ),
        ],
      ],
    );
  }

  ValueChanged<int> _simultaneousSetter(WidgetRef ref) => switch (type) {
    ItemType.anime =>
      (v) => ref.read(watchSimultaneousStateProvider.notifier).set(v),
    ItemType.novel =>
      (v) => ref.read(novelSimultaneousStateProvider.notifier).set(v),
    ItemType.music =>
      (v) => ref.read(musicSimultaneousStateProvider.notifier).set(v),
    ItemType.game =>
      (v) => ref.read(gameSimultaneousStateProvider.notifier).set(v),
    _ => (v) => ref.read(mangaSimultaneousStateProvider.notifier).set(v),
  };

  ValueChanged<int> _perSourceSetter(WidgetRef ref) => switch (type) {
    ItemType.anime => (v) =>
      ref.read(watchSimultaneousPerSourceStateProvider.notifier).set(v),
    ItemType.novel => (v) =>
      ref.read(novelSimultaneousPerSourceStateProvider.notifier).set(v),
    ItemType.music => (v) =>
      ref.read(musicSimultaneousPerSourceStateProvider.notifier).set(v),
    ItemType.game => (v) =>
      ref.read(gameSimultaneousPerSourceStateProvider.notifier).set(v),
    _ => (v) =>
      ref.read(mangaSimultaneousPerSourceStateProvider.notifier).set(v),
  };

  ValueChanged<int> _connectionsSetter(WidgetRef ref) => switch (type) {
    ItemType.anime => (v) => ref.read(animeConnectionsStateProvider.notifier).set(v),
    ItemType.novel => (v) => ref.read(novelConnectionsStateProvider.notifier).set(v),
    ItemType.music => (v) => ref.read(musicConnectionsStateProvider.notifier).set(v),
    ItemType.game => (v) => ref.read(gameConnectionsStateProvider.notifier).set(v),
    _ => (v) => ref.read(mangaConnectionsStateProvider.notifier).set(v),
  };

  ValueChanged<bool> _wifiSetter(WidgetRef ref) => switch (type) {
    ItemType.anime => (v) => ref.read(watchOnlyOnWifiStateProvider.notifier).set(v),
    ItemType.novel => (v) => ref.read(novelOnlyOnWifiStateProvider.notifier).set(v),
    ItemType.music => (v) => ref.read(musicOnlyOnWifiStateProvider.notifier).set(v),
    ItemType.game => (v) => ref.read(gameOnlyOnWifiStateProvider.notifier).set(v),
    _ => (v) => ref.read(mangaOnlyOnWifiStateProvider.notifier).set(v),
  };

  Future<void> _pickMangaArchiveFormat(WidgetRef ref, BuildContext context) async {
    final current = DownloadSettingsService.instance.mangaArchiveFormat;
    final picked = await showDialog<MangaArchiveFormat>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(context.l10n.downloads_archive_section),
        children: MangaArchiveFormat.supportedFormats
            .map(
              (f) => RadioGroup<MangaArchiveFormat>(
                groupValue: current,
                onChanged: (v) {
                  if (v != null) Navigator.pop(ctx, v);
                },
                child: RadioListTile<MangaArchiveFormat>(
                  title: Text(f.label(context.l10n)),
                  subtitle: Text(
                    f.shortLabel,
                    style: const TextStyle(fontSize: 11),
                  ),
                  value: f,
                ),
              ),
            )
            .toList(),
      ),
    );
    if (picked != null) {
      await ref.read(mangaArchiveFormatStateProvider.notifier).set(picked);
    }
  }

  Future<void> _pickDownloadMode(WidgetRef ref, BuildContext context) async {
    final current = DownloadSettingsService.instance.animeDownloadMode;
    final picked = await showDialog<DownloadMode>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(context.l10n.downloads_engine_section),
        children: DownloadMode.values
            .map(
              (m) => RadioGroup<DownloadMode>(
                groupValue: current,
                onChanged: (v) {
                  if (v != null) Navigator.pop(ctx, v);
                },
                child: RadioListTile<DownloadMode>(
                  title: Text(m.label(context.l10n)),
                  subtitle: Text(
                    m.description(context.l10n),
                    style: const TextStyle(fontSize: 11),
                  ),
                  value: m,
                ),
              ),
            )
            .toList(),
      ),
    );
    if (picked != null) {
      await ref.read(downloadModeStateProvider.notifier).set(picked);
    }
  }
}


class _SheetSection extends StatelessWidget {
  final String label;
  final ColorScheme scheme;
  final IconData? icon;
  final String? helpText;
  const _SheetSection({
    required this.label,
    required this.scheme,
    this.icon,
    this.helpText,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 13, color: scheme.primary),
          const SizedBox(width: 5),
        ],
        Text(
          label.toUpperCase(),
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: scheme.primary,
            letterSpacing: 0.9,
          ),
        ),
        if (helpText != null) ...[
          const SizedBox(width: 5),
          Tooltip(
            message: helpText!,
            triggerMode: TooltipTriggerMode.tap,
            child: Icon(
              Icons.help_outline_rounded,
              size: 13,
              color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
            ),
          ),
        ],
      ],
    );
  }
}

class _ActionBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _ActionBtn({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.09),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: color.withValues(alpha: 0.28), width: 1),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 16),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SimultaneousRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color iconColor;
  final int total;
  final int perSource;
  final int maxTotal;
  final int maxPerSource;
  final ValueChanged<int> onTotalChanged;
  final ValueChanged<int> onPerSourceChanged;
  final ColorScheme scheme;

  /// Opens this type's download settings in place (inside the same sheet).
  final VoidCallback? onOpenSettings;

  const _SimultaneousRow({
    required this.icon,
    required this.label,
    required this.iconColor,
    required this.total,
    required this.perSource,
    required this.maxTotal,
    required this.maxPerSource,
    required this.onTotalChanged,
    required this.onPerSourceChanged,
    required this.scheme,
    this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: scheme.outlineVariant, width: 1),
      ),
      child: Row(
        children: [
          Icon(icon, size: 14, color: iconColor),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
          const Spacer(),
          _CounterField(
            label: context.l10n.queue_total,
            value: total,
            min: 1,
            max: maxTotal,
            onChanged: onTotalChanged,
            scheme: scheme,
            accentColor: iconColor,
            compact: true,
          ),
          const SizedBox(width: 8),
          _CounterField(
            label: context.l10n.queue_src,
            value: perSource,
            min: 1,
            max: maxPerSource,
            onChanged: onPerSourceChanged,
            scheme: scheme,
            accentColor: iconColor,
            compact: true,
          ),
          if (onOpenSettings != null) ...[
            const SizedBox(width: 6),
            _RowChevron(
              tooltip: context.l10n.queue_params_for(label),
              color: iconColor,
              onTap: onOpenSettings!,
            ),
          ],
        ],
      ),
    );
  }
}

/// Small ">" button that opens a type's settings without leaving the sheet.
class _RowChevron extends StatelessWidget {
  final String tooltip;
  final Color color;
  final VoidCallback onTap;
  const _RowChevron({
    required this.tooltip,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      triggerMode: TooltipTriggerMode.tap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color.withValues(alpha: 0.12),
            border: Border.all(color: color.withValues(alpha: 0.35), width: 1),
          ),
          child: Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: color,
            semanticLabel: tooltip,
          ),
        ),
      ),
    );
  }
}

class _CounterField extends StatelessWidget {
  final String label;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;
  final ColorScheme scheme;
  final Color accentColor;
  final bool compact;

  const _CounterField({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    required this.scheme,
    required this.accentColor,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    if (compact) {
      // Compact inline layout: label + [-] value [+]
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 10, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(width: 4),
          _CircleBtn(
            icon: Icons.remove,
            enabled: value > min,
            color: accentColor,
            onTap: value > min ? () => onChanged(value - 1) : null,
          ),
          SizedBox(
            width: 22,
            child: Center(
              child: Text(
                '$value',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
              ),
            ),
          ),
          _CircleBtn(
            icon: Icons.add,
            enabled: value < max,
            color: accentColor,
            onTap: value < max ? () => onChanged(value + 1) : null,
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            _CircleBtn(
              icon: Icons.remove,
              enabled: value > min,
              color: accentColor,
              onTap: value > min ? () => onChanged(value - 1) : null,
            ),
            Expanded(
              child: Center(
                child: Text(
                  '$value',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
              ),
            ),
            _CircleBtn(
              icon: Icons.add,
              enabled: value < max,
              color: accentColor,
              onTap: value < max ? () => onChanged(value + 1) : null,
            ),
          ],
        ),
      ],
    );
  }
}

class _CircleBtn extends StatelessWidget {
  final IconData icon;
  final bool enabled;
  final Color color;
  final VoidCallback? onTap;
  const _CircleBtn({
    required this.icon,
    required this.enabled,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: enabled ? color.withValues(alpha: 0.15) : Colors.transparent,
          border: Border.all(
            color: enabled
                ? color.withValues(alpha: 0.5)
                : Theme.of(context).colorScheme.outlineVariant,
            width: 1,
          ),
        ),
        child: Icon(
          icon,
          size: 16,
          color: enabled
              ? color
              : Theme.of(
                  context,
                ).colorScheme.onSurfaceVariant.withValues(alpha: 0.3),
        ),
      ),
    );
  }
}

class _OptionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  final ColorScheme scheme;
  final VoidCallback onTap;
  final bool isDestructive;

  const _OptionTile({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.scheme,
    required this.onTap,
    this.isDestructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = isDestructive ? Colors.redAccent : scheme.onSurface;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          children: [
            Icon(
              icon,
              size: 20,
              color: color.withValues(alpha: isDestructive ? 1 : 0.7),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: color,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 11,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right,
              size: 18,
              color: scheme.onSurfaceVariant.withValues(alpha: 0.5),
            ),
          ],
        ),
      ),
    );
  }
}

// ──────────────────────────────────────────────────────────────
// Rate-limit notice
// ──────────────────────────────────────────────────────────────

/// Banner shown above a source's logo while its host is rate limiting us.
///
/// Kept visually calm (amber, small) because it is an expected, self-healing
/// state: the queue resumes on its own when the countdown reaches zero.
class _RateLimitNotice extends StatelessWidget {
  final Duration remaining;
  const _RateLimitNotice({required this.remaining});

  @override
  Widget build(BuildContext context) {
    final seconds = remaining.inSeconds.clamp(0, 1 << 31);
    final label = seconds >= 60
        ? '${(seconds / 60).ceil()} min'
        : '$seconds s';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.amber.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.amber.withValues(alpha: 0.45)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.hourglass_top_rounded,
              size: 14,
              color: Colors.amber,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                context.l10n.queue_rate_limited(label),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Colors.amber,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ──────────────────────────────────────────────────────────────
// Tab Badge
// ──────────────────────────────────────────────────────────────

class _TabBadge extends StatelessWidget {
  final int count;
  const _TabBadge({required this.count});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primary,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        '$count',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 9,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

// ──────────────────────────────────────────────────────────────
// Download Tab List
// ──────────────────────────────────────────────────────────────

// ──────────────────────────────────────────────────────────────
// Grouped download tab list — collapsible source categories
// with drag-to-reorder between groups.
// ──────────────────────────────────────────────────────────────

extension _QueueFilterPresentation on QueueRowFilter {
  String label(AppLocalizations l10n) => switch (this) {
    QueueRowFilter.all => l10n.browse_diag_all,
    QueueRowFilter.active => l10n.download_downloading,
    QueueRowFilter.paused => l10n.queue_status_paused,
    QueueRowFilter.failed => l10n.queue_status_failed,
  };

  IconData get icon => switch (this) {
    QueueRowFilter.all => Icons.filter_alt_off_outlined,
    QueueRowFilter.active => Icons.downloading_rounded,
    QueueRowFilter.paused => Icons.pause_circle_outline_rounded,
    QueueRowFilter.failed => Icons.error_outline_rounded,
  };
}

/// Section-wide actions behind the header's overflow menu.
enum _SourceMenuAction { togglePause, retryFailed, deleteFinished }

class _GroupedDownloadTabList extends ConsumerStatefulWidget {
  final List<Download> entries;
  final List<Download> allEntries;
  final IconData emptyIcon;
  final String emptyLabel;
  final SwipeAction swipeLeft;
  final SwipeAction swipeRight;
  final void Function(Download) onPauseResume;
  final void Function(Download) onCancel;
  final void Function(Download) onDelete;
  final void Function(Download) onRetry;
  final void Function(Download) onOpen;

  /// Chapter the "Battre le challenge" notification asked to reveal, or `null`.
  final int? focusChapterId;

  /// Bumped on every challenge tap so re-tapping the same chapter re-scrolls.
  final int focusToken;

  /// Ticks once a second while a source is cooling down, so the rate-limit
  /// notice can count down without rebuilding the whole queue.
  final ValueListenable<int> cooldownTick;

  /// Called when the inline bypass panel is closed, so the screen can clear the
  /// focus and hide the panel again.
  final VoidCallback? onChallengeClosed;

  const _GroupedDownloadTabList({
    required this.entries,
    required this.allEntries,
    required this.emptyIcon,
    required this.emptyLabel,
    required this.swipeLeft,
    required this.swipeRight,
    required this.onPauseResume,
    required this.onCancel,
    required this.onDelete,
    required this.onRetry,
    required this.onOpen,
    required this.cooldownTick,
    this.focusChapterId,
    this.focusToken = 0,
    this.onChallengeClosed,
  });

  @override
  ConsumerState<_GroupedDownloadTabList> createState() =>
      _GroupedDownloadTabListState();
}

class _GroupedDownloadTabListState
    extends ConsumerState<_GroupedDownloadTabList> {
  /// Sources currently collapsed by the user (in-memory, resets on screen close).
  final _collapsed = <String>{};
  final _collapsedSeries = <String>{};

  /// Custom source order persisted in [DownloadSettingsService].
  List<String> _order = [];

  /// Rows kept visible in every section, chosen from a header's filter button.
  QueueRowFilter _filter = QueueRowFilter.all;

  /// Highest percentage each series header has shown.
  ///
  /// The page denominator grows while a chapter is being scanned, which makes
  /// the computed fraction dip; keeping the maximum stops the header from
  /// bouncing up and down on every tick.
  final _seriesProgressFloor = <String, double>{};

  /// Entries this section renders after [_filter] is applied.
  List<Download> get _visibleEntries =>
      _filter.apply(widget.entries, pausedIds: _queueState.pausedIds);

  /// Latest queue state, read here so progress ticks rebuild this list (and its
  /// visible cards) instead of the whole screen scaffold.
  DownloadQueueStateData _queueState = const DownloadQueueStateData();

  /// Drives the challenge-notification reveal (expand + scroll to the row).
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _loadOrder();
    if (widget.focusChapterId != null) {
      // Deferred: expanding the collapsed sets calls setState, which must not
      // run during initState.
      final chapterId = widget.focusChapterId!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _revealChapter(chapterId, animated: false);
      });
    }
  }

  @override
  void didUpdateWidget(_GroupedDownloadTabList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusChapterId != null &&
        (widget.focusChapterId != oldWidget.focusChapterId ||
            widget.focusToken != oldWidget.focusToken)) {
      _revealChapter(widget.focusChapterId!, animated: true);
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  /// Expands the source and series that hold [chapterId] and scrolls its row
  /// into view — the download manager equivalent of the notification tap
  /// "navigate to the concerned box".
  void _revealChapter(int chapterId, {required bool animated}) {
    Download? download;
    for (final d in widget.entries) {
      if (d.id == chapterId) {
        download = d;
        break;
      }
    }
    if (download == null) return;
    final source = downloadSourceOf(download);
    final seriesKey = _seriesKeyOf(download);
    // Mutate the collapse sets directly and rebuild from a post-frame callback:
    // this runs from initState/didUpdateWidget, where setState is not allowed.
    _collapsed.remove(source);
    if (seriesKey != null) _collapsedSeries.remove(seriesKey);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {});
      final rows = _flatten(_orderedSources(_groupBySource()));
      final index = rows.indexWhere(
        (row) => row is DownloadEntryRow && row.download.id == chapterId,
      );
      if (index >= 0) _scrollToRow(index, animated: animated, attempts: 0);
    });
  }

  /// The key attached to the focused row, so [Scrollable.ensureVisible] can
  /// measure its real (variable) height instead of guessing a row pitch.
  final _focusRowKey = GlobalKey();

  /// Series key of [download]'s parent, matching [groupDownloadsBySeries] so the
  /// reveal can expand the collapsed series that holds the focused chapter.
  String? _seriesKeyOf(Download download) => downloadSeriesKey(download);

  /// Scrolls the focused row into view.
  ///
  /// A lazy list only builds the rows on screen, so the target may not exist
  /// yet: this jumps near its estimated offset, then lets [Scrollable
  /// .ensureVisible] finish once the row has been built. The retry loop covers
  /// an estimate that landed short, nudging by a viewport at a time.
  void _scrollToRow(
    int index, {
    required bool animated,
    required int attempts,
  }) {
    final controller = _scrollController;
    if (!controller.hasClients) return;
    final context = _focusRowKey.currentContext;
    if (context != null) {
      Scrollable.ensureVisible(
        context,
        alignment: 0.15,
        duration: animated
            ? const Duration(milliseconds: 380)
            : Duration.zero,
        curve: Curves.easeOutCubic,
      );
      return;
    }
    if (attempts >= 12) return;
    final position = controller.position;
    const rowPitch = 108.0;
    final estimate = (index * rowPitch).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    // Jump (never animate) while hunting for the row so retries cannot stack
    // competing animations; the final `ensureVisible` carries the animation.
    controller.jumpTo(estimate);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _scrollToRow(index, animated: animated, attempts: attempts + 1);
    });
  }

  Future<void> _loadOrder() async {
    await DownloadSettingsService.instance.load();
    if (mounted) {
      setState(() {
        _order = List<String>.from(
          DownloadSettingsService.instance.sourceDownloadOrder,
        );
      });
    }
  }

  void _persistOrder(List<String> order) {
    _order = List<String>.from(order);
    DownloadSettingsService.instance.setSourceDownloadOrder(_order);
  }

  Map<String, List<Download>> _groupBySource() =>
      groupDownloadsBySource(_visibleEntries);

  /// Returns sources in the user's preferred order, with any new sources
  /// appended at the end.
  List<String> _orderedSources(Map<String, List<Download>> groups) =>
      orderDownloadSources(groups.keys, preferredOrder: _order);

  String _displayName(String src) {
    if (src.isEmpty || src == 'autre') return 'Autre';
    final s = src.replaceAll('-', ' ').replaceAll('_', ' ');
    return s[0].toUpperCase() + s.substring(1);
  }

  /// Applies a section-wide action picked in the header's overlay menu.
  void _applySourceAction(
    _SourceMenuAction action, {
    required List<Download> items,
    required bool allPaused,
  }) {
    switch (action) {
      case _SourceMenuAction.togglePause:
        for (final item in items) {
          final id = item.id ?? -1;
          if (item.isDownload == true || item.status == 'cancelled') continue;
          final isPaused =
              _queueState.pausedIds.contains(id) || item.status == 'paused';
          if (allPaused || !isPaused) widget.onPauseResume(item);
        }
      case _SourceMenuAction.retryFailed:
        for (final item in items) {
          if (item.isDownload == true) continue;
          final failed = item.status == 'failed' || (item.failed ?? 0) > 0;
          if (failed) widget.onRetry(item);
        }
      case _SourceMenuAction.deleteFinished:
        for (final item in items) {
          if (item.isDownload == true) widget.onDelete(item);
        }
    }
  }

  /// Flattens sources → series → chapters into the exact rows rendered.
  List<DownloadQueueRow> _flatten(List<String> sources) => flattenDownloadQueue(
    entries: _visibleEntries,
    collapsedSources: _collapsed,
    collapsedSeries: _collapsedSeries,
    preferredSourceOrder: sources,
  );

  @override
  Widget build(BuildContext context) {
    _queueState = ref.watch(downloadQueueStateProvider);
    final groups = _groupBySource();
    if (groups.isEmpty && _filter != QueueRowFilter.all) {
      // The section has rows, the filter just hides all of them: say so instead
      // of claiming the queue is empty, and offer the way back in one tap.
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                _filter.icon,
                size: 54,
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.12),
              ),
              const SizedBox(height: 14),
              Text(
                widget.emptyLabel,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 10),
              TextButton.icon(
                onPressed: () => setState(() => _filter = QueueRowFilter.all),
                icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
                label: Text(context.l10n.browse_diag_all),
              ),
            ],
          ),
        ),
      );
    }
    if (groups.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              widget.emptyIcon,
              size: 60,
              color: Theme.of(
                context,
              ).colorScheme.onSurface.withValues(alpha: 0.12),
            ),
            const SizedBox(height: 14),
            Text(
              widget.emptyLabel,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 14,
              ),
            ),
          ],
        ),
      );
    }

    final sources = _orderedSources(groups);
    final rows = flattenDownloadGroups(
      groups: groups,
      collapsedSources: _collapsed,
      collapsedSeries: _collapsedSeries,
      preferredSourceOrder: sources,
    );
    // Row index of each source header, aligned with [sources]; used to map a
    // reorderable drag back onto the source order.
    final headerRows = <int>[
      for (var i = 0; i < rows.length; i++)
        if (rows[i] is DownloadSourceHeaderRow) i,
    ];
    final scheme = Theme.of(context).colorScheme;

    // Keep source/extension sections visible even when only one is installed.
    return ReorderableListView.builder(
      padding: const EdgeInsets.only(bottom: 80),
      buildDefaultDragHandles: false,
      itemCount: rows.length,
      scrollController: _scrollController,
      proxyDecorator: (child, _, _) => Material(
        color: Colors.transparent,
        elevation: 6,
        shadowColor: scheme.shadow.withValues(alpha: 0.4),
        child: child,
      ),
      onReorderItem: (oldRow, newRow) {
        final reordered = reorderDownloadSources(
          sources: sources,
          headerRows: headerRows,
          draggedRow: oldRow,
          dropRow: newRow,
        );
        if (listEquals(reordered, sources)) return;
        setState(() => _persistOrder(reordered));
      },
      itemBuilder: (ctx, idx) {
        final row = rows[idx];
        return switch (row) {
          DownloadSourceHeaderRow() => KeyedSubtree(
            key: ValueKey('src_${row.source}'),
            child: _buildSourceHeader(row, idx),
          ),
          DownloadSeriesHeaderRow() => KeyedSubtree(
            key: ValueKey('dl_series_swipe_${row.seriesKey}'),
            child: _buildSeriesHeader(row),
          ),
          DownloadEntryRow() => KeyedSubtree(
            key: ValueKey(
              'dl_${row.download.id ?? identityHashCode(row.download)}',
            ),
            child: KeyedSubtree(
              key: row.download.id != null &&
                      row.download.id == widget.focusChapterId
                  ? _focusRowKey
                  : null,
              child: _buildDownloadRow(row),
            ),
          ),
        };
      },
    );
  }

  // ── Source header ─────────────────────────────────────────────────────────
  // The extension box (logo + name + chevron) is swipeable: right deletes the
  // whole group, left pauses / resumes every active item of the group.
  Widget _buildSourceHeader(DownloadSourceHeaderRow row, int index) {
    final src = row.source;
    final items = row.items;
    final scheme = Theme.of(context).colorScheme;
    final isCollapsed = _collapsed.contains(src);
    final firstItem = items.first;
    final itemType = downloadItemType(firstItem);
    // The icon comes from the installed extension, not from the library row:
    // the series may have been deleted while its downloads remain.
    final sourceIconUrl = getSource(
      downloadSourceLang(firstItem),
      src,
      downloadSourceId(firstItem),
    )?.iconUrl?.trim();
    final sourceFallbackIcon = itemType == ItemType.anime
        ? Icons.play_circle_outline
        : itemType == ItemType.novel
        ? Icons.auto_stories_outlined
        : Icons.menu_book_outlined;
    final unfinished = items
        .where((item) => item.isDownload != true)
        .toList(growable: false);
    final controllable = unfinished
        .where((item) => item.status != 'cancelled' && (item.failed ?? 0) == 0)
        .toList(growable: false);
    final allPaused =
        controllable.isNotEmpty &&
        controllable.every((item) {
          final id = item.id ?? -1;
          return _queueState.pausedIds.contains(id) || item.status == 'paused';
        });

    // While the source is cooling down after a rate limit, say so above the
    // logo: a batch that stops dead looks broken otherwise, and the countdown
    // makes it obvious that it will resume on its own. Only the notice listens
    // to the one-second tick, so the rest of the header is not rebuilt.

    return Dismissible(
      key: ValueKey('src_swipe_$src'),
      direction: DismissDirection.horizontal,
      dismissThresholds: const {
        DismissDirection.startToEnd: 0.30,
        DismissDirection.endToStart: 0.30,
      },
      background: _swipeBackground(
        alignment: Alignment.centerLeft,
        color: Colors.red.shade700,
        icon: Icons.delete_outline_rounded,
        label: context.l10n.delete,
      ),
      secondaryBackground: _swipeBackground(
        alignment: Alignment.centerRight,
        color: Colors.orange.shade700,
        icon: allPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
        label: allPaused ? context.l10n.resume : context.l10n.pause,
      ),
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.endToStart) {
          for (final item in controllable) {
            final id = item.id ?? -1;
            final isPaused =
                _queueState.pausedIds.contains(id) || item.status == 'paused';
            if (allPaused || !isPaused) {
              widget.onPauseResume(item);
            }
          }
        } else {
          for (final item in items) {
            widget.onDelete(item);
          }
        }
        // The header stays; the callbacks update its children and the group
        // disappears only once every entry has been deleted.
        return false;
      },
      child: ReorderableDelayedDragStartListener(
        index: index,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => setState(() {
              if (_collapsed.contains(src)) {
                _collapsed.remove(src);
              } else {
                _collapsed.add(src);
              }
            }),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: scheme.outlineVariant.withValues(alpha: 0.5),
                    width: 0.5,
                  ),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ValueListenableBuilder<int>(
                    valueListenable: widget.cooldownTick,
                    builder: (context, _, _) {
                      final cooldownLeft = HostCooldownRegistry.instance
                          .remaining(HostCooldownRegistry.keyForSource(src));
                      if (cooldownLeft == null || cooldownLeft.isNegative) {
                        return const SizedBox.shrink();
                      }
                      return _RateLimitNotice(remaining: cooldownLeft);
                    },
                  ),
                  Row(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: scheme.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: sourceIconUrl?.isNotEmpty == true
                            ? cachedNetworkImage(
                                imageUrl: sourceIconUrl!,
                                fit: BoxFit.contain,
                                width: 28,
                                height: 28,
                                useCustomNetworkImage: false,
                                errorWidget: Icon(
                                  sourceFallbackIcon,
                                  size: 15,
                                  color: scheme.primary,
                                ),
                              )
                            : Icon(
                                sourceFallbackIcon,
                                size: 15,
                                color: scheme.primary,
                              ),
                      ),
                      const SizedBox(width: 8),
                      // Name and count share the leading slot, like the library
                      // header: `Harimanga (23)`, with the action icons kept
                      // clear on the right instead of squeezing the title.
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                _displayName(src),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: scheme.onSurface,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (unfinished.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(left: 4),
                                child: Text(
                                  '(${unfinished.length})',
                                  style: TextStyle(
                                    color: scheme.primary,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      // Both menus open the same glass panel the library uses
                      // instead of a bottom sheet, so the queue never pushes a
                      // sheet up from the bottom of the screen.
                      AdaptiveOverlayMenuButton(
                        menuWidth: 210,
                        trigger: SizedBox(
                          width: 30,
                          height: 30,
                          child: Icon(
                            _filter == QueueRowFilter.all
                                ? Icons.filter_list_rounded
                                : _filter.icon,
                            size: 18,
                            color: _filter == QueueRowFilter.all
                                ? scheme.onSurfaceVariant
                                : scheme.primary,
                          ),
                        ),
                        contentBuilder: (close) => Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final option in QueueRowFilter.values)
                              AdaptiveOverlayItem(
                                icon: option.icon,
                                label: option.label(context.l10n),
                                selected: option == _filter,
                                trailing: option == _filter
                                    ? Icon(
                                        Icons.check_rounded,
                                        size: 16,
                                        color: scheme.primary,
                                      )
                                    : null,
                                onTap: () {
                                  close();
                                  if (option != _filter) {
                                    setState(() => _filter = option);
                                  }
                                },
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 2),
                      AdaptiveOverlayMenuButton(
                        menuWidth: 210,
                        trigger: SizedBox(
                          width: 30,
                          height: 30,
                          child: Icon(
                            Icons.more_vert,
                            size: 18,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        contentBuilder: (close) => Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AdaptiveOverlayItem(
                              icon: allPaused
                                  ? Icons.play_arrow_rounded
                                  : Icons.pause_rounded,
                              label: allPaused
                                  ? context.l10n.queue_resume
                                  : context.l10n.queue_pause,
                              onTap: () {
                                close();
                                _applySourceAction(
                                  _SourceMenuAction.togglePause,
                                  items: items,
                                  allPaused: allPaused,
                                );
                              },
                            ),
                            AdaptiveOverlayItem(
                              icon: Icons.refresh_rounded,
                              label: context.l10n.queue_retry,
                              onTap: () {
                                close();
                                _applySourceAction(
                                  _SourceMenuAction.retryFailed,
                                  items: items,
                                  allPaused: allPaused,
                                );
                              },
                            ),
                            AdaptiveOverlayItem(
                              icon: Icons.cleaning_services_outlined,
                              label: context.l10n.queue_clear_completed,
                              onTap: () {
                                close();
                                _applySourceAction(
                                  _SourceMenuAction.deleteFinished,
                                  items: items,
                                  allPaused: allPaused,
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 2),
                      AnimatedRotation(
                        turns: isCollapsed ? -0.25 : 0,
                        duration: const Duration(milliseconds: 200),
                        child: Icon(
                          Icons.expand_more_rounded,
                          size: 20,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Headers needed to fetch [download]'s cover.
  ///
  /// The cover lives on the extension's CDN, which is usually hotlink-protected:
  /// without the extension's Referer/UA the request goes out headerless and the
  /// card shows a placeholder. The manga row provides them normally; when the
  /// series was deleted from the library the snapshot stored on the download
  /// still names the extension.
  Map<String, String>? _coverHeadersFor(Download download) {
    final manga = download.chapter.value?.manga.value;
    final source = (manga?.source ?? download.sourceName ?? '').trim();
    if (source.isEmpty) return null;
    return ref.watch(
      headersProvider(
        source: source,
        lang: (manga?.lang ?? download.sourceLang ?? '').trim(),
        sourceId: manga?.sourceId ?? download.sourceId,
      ),
    );
  }

  // ── Series header ─────────────────────────────────────────────────────────
  Widget _buildSeriesHeader(DownloadSeriesHeaderRow row) {
    final items = row.items;
    final unfinishedItems = row.unfinishedItems;
    final firstDownload = items.first;
    // A sibling can lose its manga link while the rest of the series keeps it.
    // Resolve the parent from any entry that still knows its cover, so the
    // header never renders blank just because the first row is the broken one.
    final parentDownload = items.firstWhere(
      (download) => _resolveCover(download) != null,
      orElse: () => firstDownload,
    );
    final itemType = downloadItemType(parentDownload);
    final coverHeaders = _coverHeadersFor(parentDownload);
    // Only the series name belongs on this card: a chapter label here made the
    // header read "Chapter 1" whenever the manga link was missing.
    final title = seriesNameOf(parentDownload) ?? context.l10n.queue_transfer;
    final itemUnit = itemType == ItemType.anime
        ? context.l10n.queue_unit_episodes
        : context.l10n.queue_unit_chapters;

    final liveProgress = _queueState.liveProgress;
    final mangaChapterProgresses = itemType == ItemType.manga
        ? items
              .map((download) {
                final live = download.id == null
                    ? null
                    : liveProgress[download.id!];
                return mangaChapterProgress(
                  storedCompleted: download.succeeded,
                  storedTotal: download.total,
                  isComplete: download.isDownload == true,
                  liveCompleted: live?.completedUnits,
                  liveTotal: live?.totalUnits,
                );
              })
              .toList(growable: false)
        : const <MangaChapterProgress>[];
    final double seriesProgress;
    if (itemType == ItemType.manga) {
      // Page-weighted while the denominators are known; finished chapters
      // otherwise. Both only move up, so the header never oscillates.
      seriesProgress =
          mangaSeriesProgress(mangaChapterProgresses) ??
          equalWeightedProgress(
            items.map((download) => download.isDownload == true ? 1.0 : 0.0),
          ) ??
          0;
    } else {
      final totalBytes = items.fold<int>(
        0,
        (sum, download) => sum + (download.totalBytes ?? 0),
      );
      final downloadedBytes = items.fold<int>(
        0,
        (sum, download) => sum + (download.downloadedBytes ?? 0),
      );
      seriesProgress = totalBytes > 0
          ? (downloadedBytes / totalBytes).clamp(0.0, 1.0)
          : equalWeightedProgress(
                  items.map(
                    (download) => download.isDownload == true ? 1.0 : 0.0,
                  ),
                ) ??
                0;
    }
    final finishedCount = items
        .where((download) => download.isDownload == true)
        .length;
    final totalCount = items.length;
    final computedProgress = seriesProgress;
    final floor = _seriesProgressFloor[row.seriesKey] ?? 0;
    final stableProgress = computedProgress < floor
        ? floor
        : computedProgress;
    if (stableProgress > floor) {
      _seriesProgressFloor[row.seriesKey] = stableProgress;
    }
    final percent = (stableProgress * 100).round();
    final hasFailedChild = unfinishedItems.any(
      (download) =>
          download.status == 'failed' || (download.failed ?? 0) > 0,
    );
    final isActive = unfinishedItems.any(
      (download) =>
          download.status == 'downloading' ||
          download.status == 'initializing',
    );
    final isCollapsed = _collapsedSeries.contains(row.seriesKey);
    final scheme = Theme.of(context).colorScheme;
    final controllableItems = unfinishedItems
        .where(
          (download) =>
              download.status != 'cancelled' && (download.failed ?? 0) == 0,
        )
        .toList();
    final allUnfinishedPaused =
        controllableItems.isNotEmpty &&
        controllableItems.every((download) {
          final id = download.id ?? -1;
          return _queueState.pausedIds.contains(id) ||
              download.status == 'paused';
        });

    return Dismissible(
      key: ValueKey('dl_series_${row.seriesKey}'),
      direction: DismissDirection.horizontal,
      dismissThresholds: const {
        DismissDirection.startToEnd: 0.30,
        DismissDirection.endToStart: 0.30,
      },
      background: _swipeBackground(
        alignment: Alignment.centerLeft,
        color: Colors.red.shade700,
        icon: Icons.delete_outline_rounded,
        label: context.l10n.queue_delete_series,
      ),
      secondaryBackground: _swipeBackground(
        alignment: Alignment.centerRight,
        color: Colors.orange.shade700,
        icon: allUnfinishedPaused
            ? Icons.play_arrow_rounded
            : Icons.pause_rounded,
        label: allUnfinishedPaused
            ? context.l10n.queue_resume_series
            : context.l10n.queue_pause_series,
      ),
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.endToStart) {
          final shouldResume = allUnfinishedPaused;
          for (final download in controllableItems) {
            final id = download.id ?? -1;
            final isPaused =
                _queueState.pausedIds.contains(id) ||
                download.status == 'paused';
            if (shouldResume || !isPaused) {
              widget.onPauseResume(download);
            }
          }
        } else {
          for (final download in items) {
            widget.onDelete(download);
          }
        }
        return false;
      },
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => setState(() {
            if (isCollapsed) {
              _collapsedSeries.remove(row.seriesKey);
            } else {
              _collapsedSeries.add(row.seriesKey);
            }
          }),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
            child: Row(
              children: [
                _CoverThumbnail(
                  imageUrl: _resolveCover(parentDownload),
                  customBytes: parentDownload
                      .chapter
                      .value
                      ?.manga
                      .value
                      ?.customCoverOrNull
                      ?.cast<int>(),
                  itemType: itemType,
                  width: 56,
                  height: 78,
                  headers: coverHeaders,
                  sourceId: downloadSourceId(parentDownload),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 15,
                          height: 1.2,
                          fontWeight: FontWeight.w700,
                          color: scheme.onSurface,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 8),
                      // Percentage sits at the far right of the bar, the
                      // chapter counter under it: `12/23 chapitres`.
                      Row(
                        children: [
                          Expanded(
                            child: MbGradientProgressBar(
                              value: stableProgress,
                              height: 4,
                              active: isActive,
                              paused: allUnfinishedPaused,
                              failed: hasFailedChild,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '$percent%',
                            style: TextStyle(
                              color: hasFailedChild
                                  ? Colors.redAccent
                                  : scheme.onSurfaceVariant,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        '$finishedCount/$totalCount $itemUnit',
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (controllableItems.isNotEmpty)
                  IconButton(
                    tooltip: allUnfinishedPaused
                        ? context.l10n.queue_resume_series
                        : context.l10n.queue_pause_series_full,
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      for (final download in controllableItems) {
                        final id = download.id ?? -1;
                        final isPaused =
                            _queueState.pausedIds.contains(id) ||
                            download.status == 'paused';
                        if (allUnfinishedPaused || !isPaused) {
                          widget.onPauseResume(download);
                        }
                      }
                    },
                    icon: Icon(
                      allUnfinishedPaused
                          ? Icons.play_arrow_rounded
                          : Icons.pause_rounded,
                      color: allUnfinishedPaused
                          ? scheme.primary
                          : Colors.orange,
                    ),
                  ),
                AnimatedRotation(
                  turns: isCollapsed ? -0.25 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: Icon(
                    Icons.expand_more_rounded,
                    size: 21,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
  Widget _swipeBackground({
    required Alignment alignment,
    required Color color,
    required IconData icon,
    required String label,
  }) {
    final isLeft = alignment == Alignment.centerLeft;
    return Container(
      color: color,
      alignment: alignment,
      padding: EdgeInsets.only(left: isLeft ? 24 : 0, right: isLeft ? 0 : 24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: Colors.white, size: 26),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  /// Background revealed while swiping a download card, matching the action
  /// configured for that side. Uses the same icon, colour and label as the
  /// compact swipe panel so a gesture means the same thing everywhere.
  /// Background of one swipe side. The label follows what the gesture will
  /// actually do on this row: a finished download has nothing to pause (the
  /// same swipe opens it), and a cancelled or failed one retries.
  Widget _swipeBackgroundFor(
    SwipeAction action, {
    required Alignment alignment,
    required bool isPaused,
    required bool isCancelled,
    bool isComplete = false,
    bool isFailed = false,
  }) {
    final l10n = context.l10n;
    final (IconData icon, String label, Color color) = switch (action) {
      SwipeAction.pauseResume => isComplete
          ? (
              Icons.play_circle_outline_rounded,
              l10n.home_open,
              Colors.green.shade700,
            )
          : isCancelled || isFailed
          ? (
              Icons.replay_rounded,
              l10n.downloads_swipe_retry,
              Colors.blueGrey.shade700,
            )
          : (
              isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
              isPaused ? l10n.queue_resume : l10n.queue_pause,
              Colors.orange.shade700,
            ),
      SwipeAction.cancel => (
        Icons.close_rounded,
        l10n.downloads_swipe_cancel,
        Colors.red.shade700,
      ),
      SwipeAction.delete => (
        Icons.delete_outline_rounded,
        l10n.downloads_swipe_delete,
        Colors.red.shade900,
      ),
      SwipeAction.retry => (
        Icons.replay_rounded,
        l10n.downloads_swipe_retry,
        Colors.blueGrey.shade700,
      ),
      SwipeAction.none => (
        Icons.block_rounded,
        l10n.downloads_swipe_disabled,
        Colors.grey.shade700,
      ),
    };
    return _swipeBackground(
      alignment: alignment,
      color: color,
      icon: icon,
      label: label,
    );
  }

  Widget _buildDownloadRow(DownloadEntryRow row) {
    final dismissible = _buildDismissible(
      row.download,
      isSeriesChild: row.isSeriesChild,
    );
    final body = !row.isSeriesChild
        ? dismissible
        : Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 20,
                    child: CustomPaint(
                      painter: DownloadQueueTreeConnector(
                        color: Theme.of(
                          context,
                        ).colorScheme.outlineVariant.withValues(alpha: 0.72),
                        isLast: row.isLastChild,
                      ),
                      child: const SizedBox.expand(),
                    ),
                  ),
                  Expanded(child: dismissible),
                ],
              ),
            ),
          );
    return _withChallengePanel(row.download, body);
  }

  /// Inserts the inline Cloudflare bypass panel under the row the challenge
  /// notification targeted, so "Battre le challenge" opens the panel on the
  /// *concerned box* inside the download manager — not on the extension home.
  Widget _withChallengePanel(Download download, Widget child) {
    final id = download.id;
    if (id == null || id != widget.focusChapterId) return child;
    final target = ChallengeInbox.instance.forChapter(id);
    if (target == null) return child;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        child,
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.shield_outlined,
                    size: 16,
                    color: mbTeal,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      context.l10n.queue_cloudflare_challenge(
                        target.sourceName ?? 'source',
                      ),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    iconSize: 18,
                    icon: const Icon(Icons.close_rounded),
                    tooltip: context.l10n.queue_hide,
                    onPressed: widget.onChallengeClosed,
                  ),
                ],
              ),
              CloudflareBypassPanel(
                key: ValueKey('challenge_panel_$id'),
                url: target.url,
                sourceId: target.sourceId,
                compact: true,
                onRetry: () => widget.onRetry(download),
                onResolved: () {
                  botToast(context.l10n.queue_challenge_resolved);
                  widget.onRetry(download);
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDismissible(Download element, {bool isSeriesChild = false}) {
    final isPaused =
        _queueState.pausedIds.contains(element.id ?? -1) ||
        element.status == 'paused' ||
        element.status == 'cancelled';
    final isCancelled = element.status == 'cancelled';
    final itemType = element.chapter.value?.manga.value?.itemType;
    final defaultBadge = itemType == ItemType.manga
        ? 'ATLAS'
        : itemType == ItemType.novel
        ? 'HERMES'
        : 'HYDRA';
    final engine = _queueState.engineMap[element.id ?? -1] ?? defaultBadge;
    final retryCount = _queueState.retryCounts[element.id ?? -1] ?? 0;
    final priority = _queueState.priorities[element.id ?? -1] ?? 0;
    final liveProgress = _queueState.liveProgress[element.id ?? -1];
    final isComplete = element.isDownload ?? false;
    final isFailed = (element.failed ?? 0) > 0 && !isComplete;

    // Swipe sides follow the configured gesture actions ("Balayer à droite" =
    // startToEnd, "Balayer à gauche" = endToStart) instead of the previous
    // hardcoded delete/pause pair, which ignored the setting entirely. A side
    // set to `none` is simply not swipeable.
    final startAction = widget.swipeRight;
    final endAction = widget.swipeLeft;
    final direction = switch ((startAction, endAction)) {
      (SwipeAction.none, SwipeAction.none) => DismissDirection.none,
      (SwipeAction.none, _) => DismissDirection.endToStart,
      (_, SwipeAction.none) => DismissDirection.startToEnd,
      _ => DismissDirection.horizontal,
    };

    return Dismissible(
      key: ValueKey('dl_swipe_${element.id ?? identityHashCode(element)}'),
      direction: direction,
      dismissThresholds: const {
        DismissDirection.startToEnd: 0.30,
        DismissDirection.endToStart: 0.30,
      },
      background: _swipeBackgroundFor(
        startAction,
        alignment: Alignment.centerLeft,
        isPaused: isPaused,
        isCancelled: isCancelled,
        isComplete: isComplete,
        isFailed: isFailed,
      ),
      secondaryBackground: _swipeBackgroundFor(
        endAction,
        alignment: Alignment.centerRight,
        isPaused: isPaused,
        isCancelled: isCancelled,
        isComplete: isComplete,
        isFailed: isFailed,
      ),
      confirmDismiss: (direction) async {
        final action = direction == DismissDirection.startToEnd
            ? startAction
            : endAction;
        switch (action) {
          case SwipeAction.pauseResume:
            if (isComplete) {
              // Nothing left to pause: the useful action on a finished row is
              // opening what was downloaded.
              widget.onOpen(element);
            } else if (isCancelled || isFailed) {
              widget.onRetry(element);
            } else {
              widget.onPauseResume(element);
            }
            return false;
          case SwipeAction.cancel:
            widget.onCancel(element);
            return false;
          case SwipeAction.retry:
            widget.onRetry(element);
            return false;
          case SwipeAction.delete:
            widget.onDelete(element);
            return true;
          case SwipeAction.none:
            return false;
        }
      },
      child: GestureDetector(
        // Long-press toggles Speed Master queue priority (haute ↔ normale).
        onLongPress: () {
          final newPrio = priority > 0 ? 0 : 1;
          ref
              .read(downloadQueueStateProvider.notifier)
              .setPriority(element.id ?? -1, newPrio);
          botToast(
            newPrio > 0
                ? context.l10n.queue_priority_high
                : context.l10n.queue_priority_normal,
          );
        },
        child: _DownloadCard(
          download: element,
          isSeriesChild: isSeriesChild,
          isPaused: isPaused,
          engine: engine,
          retryCount: retryCount,
          priority: priority,
          liveProgress: liveProgress,
          speedMbs: _queueState.speeds[element.id ?? -1] ?? 0,
          swipeLeftAction: widget.swipeLeft,
          swipeRightAction: widget.swipeRight,
          onPauseResume: () => isCancelled
              ? widget.onRetry(element)
              : widget.onPauseResume(element),
          onCancel: () => widget.onCancel(element),
          onDelete: () => widget.onDelete(element),
          onRetry: () => widget.onRetry(element),
          onOpen: () => widget.onOpen(element),
          entries: widget.allEntries,
        ),
      ),
    );
  }
}
// Download Card — with cover + progressive swipe
// ──────────────────────────────────────────────────────────────

/// The best artwork available for a download: the series cover for manga,
/// the episode thumbnail for anime, then the stored poster as a last resort.
String? _resolveCover(Download download) {
  final chapter = download.chapter.value;
  final manga = chapter?.manga.value;
  // Prefer the series cover for manga: the per-download poster was captured
  // at enqueue time and can point at a stale chapter thumbnail, while
  // `manga.imageUrl` is the cover the library and detail page already show.
  final candidates = <String?>[
    if (manga?.itemType == ItemType.manga) manga?.imageUrl,
    chapter?.thumbnailUrl,
    manga?.imageUrl,
    download.posterUrl,
  ];
  for (final candidate in candidates) {
    final trimmed = candidate?.trim();
    if (trimmed != null && trimmed.isNotEmpty) {
      return normalizeCoverUrl(trimmed);
    }
  }
  return null;
}

class _DownloadCard extends ConsumerWidget {
  final Download download;
  final bool isSeriesChild;
  final bool isPaused;
  final String engine;
  final int retryCount;

  /// Speed Master: queue priority (0 = normale, 1 = haute).
  final int priority;

  final DownloadLiveProgress? liveProgress;
  final double speedMbs;
  final SwipeAction swipeLeftAction;
  final SwipeAction swipeRightAction;
  final VoidCallback onPauseResume;
  final VoidCallback onCancel;
  final VoidCallback onDelete;
  final VoidCallback onRetry;
  final VoidCallback onOpen;
  final List<Download> entries;

  const _DownloadCard({
    required this.download,
    this.isSeriesChild = false,
    required this.isPaused,
    required this.engine,
    required this.retryCount,
    this.priority = 0,
    this.liveProgress,
    this.speedMbs = 0,
    required this.swipeLeftAction,
    required this.swipeRightAction,
    required this.onPauseResume,
    required this.onCancel,
    required this.onDelete,
    required this.onRetry,
    required this.onOpen,
    required this.entries,
  });

  void _executeAction(SwipeAction action) {
    switch (action) {
      case SwipeAction.pauseResume:
        onPauseResume();
        break;
      case SwipeAction.cancel:
        onCancel();
        break;
      case SwipeAction.delete:
        onDelete();
        break;
      case SwipeAction.retry:
        onRetry();
        break;
      case SwipeAction.none:
        break;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Both stores publish a map keyed by chapter, and every card watched the
    // whole map: a single chapter advancing its archive pass, or recording a
    // failure, rebuilt every card in the queue. `select` narrows each watch to
    // this card's own entry, which is why those two models carry value
    // equality.
    final chapterId = download.id;
    final archiveProgress = chapterId == null
        ? null
        : ref.watch(
            archiveProgressProvider.select(
              (async) => async.value?[chapterId],
            ),
          );
    final isCompressing = archiveProgress != null;
    final manga = download.chapter.value?.manga.value;
    final chapter = download.chapter.value;
    final itemType = manga?.itemType ?? ItemType.manga;
    // The per-chapter thumbnail lives on the extension's CDN, which is usually
    // hotlink-protected: without the extension's headers the cover request goes
    // out headerless and the card shows a placeholder instead of the artwork.
    final coverHeaders = manga == null
        ? null
        : ref.watch(
            headersProvider(
              source: manga.source ?? '',
              lang: manga.lang ?? '',
              sourceId: manga.sourceId,
            ),
          );
    ref.watch(cardButtonsStateProvider);
    final layout = ref.watch(downloadCardLayoutStateProvider);

    // Progress calculation
    final storedSucceeded = download.succeeded ?? 0;
    final storedTotal = download.total ?? 0;
    final failed = download.failed ?? 0;
    final isComplete = download.isDownload ?? false;
    final hasFailed = failed > 0 && !isComplete;
    // The reason is stored per chapter because the failure toast is shown once
    // and is dropped entirely when no Overlay is live — the normal case for a
    // background batch, which left the user with red rows and no explanation.
    final failureReason = chapterId == null
        ? null
        : ref.watch(
            downloadFailuresProvider.select(
              (async) => async.value?[chapterId]?.message,
            ),
          );
    final isCancelled = download.status == 'cancelled';
    final isPaused = this.isPaused;
    final live = liveProgress;
    final invalidVideoCounters =
        itemType == ItemType.anime &&
        (storedSucceeded < 0 ||
            storedTotal < 0 ||
            storedSucceeded > maxTrustedDownloadBytes ~/ 1024 ||
            storedTotal > maxTrustedDownloadBytes ~/ 1024);
    final mangaProgress = itemType == ItemType.manga
        ? mangaChapterProgress(
            storedCompleted: storedSucceeded,
            storedTotal: storedTotal,
            isComplete: isComplete,
            liveCompleted: live?.completedUnits,
            liveTotal: live?.totalUnits,
          )
        : null;
    final succeeded = itemType == ItemType.manga
        ? mangaProgress!.completedPages
        : invalidVideoCounters
        ? 0
        : storedSucceeded;
    final total = itemType == ItemType.manga
        ? mangaProgress!.totalPages
        : invalidVideoCounters
        ? (storedTotal > 0 ? storedTotal : 1)
        : storedTotal;

    final liveDownloadedBytes = live != null
        ? live.downloadedBytes
        : download.downloadedBytes;
    final liveTotalBytes = live != null ? live.totalBytes : download.totalBytes;
    // Byte counters are only meaningful for video transfers. Older/corrupt
    // Isar rows could otherwise show the same impossible multi-petabyte size
    // on manga pages and episodes.
    final exactDownloadedBytes = itemType == ItemType.anime
        ? trustedDownloadByteCount(liveDownloadedBytes, allowZero: true)
        : null;
    final exactTotalBytes = itemType == ItemType.anime
        ? live?.isIndeterminate == true
              ? null
              : trustedDownloadByteCount(liveTotalBytes)
        : null;
    final hasKnownUnitProgress =
        itemType == ItemType.anime &&
        exactTotalBytes == null &&
        live != null &&
        !live.isIndeterminate &&
        live.totalUnits > 1;
    final hasObservedBytes = (exactDownloadedBytes ?? 0) > 0;
    // Engines that report percentages or segments (Aria2, ZeusDL) persist a
    // plain `succeeded/total` pair in KB or units and never emit a byte total.
    // Those counters are a real fraction, so a resumed episode can show its
    // position on the very first frame instead of sweeping until the first
    // progress event arrives.
    final storedUnitFraction =
        itemType == ItemType.anime &&
        !invalidVideoCounters &&
        exactTotalBytes == null &&
        !hasKnownUnitProgress &&
        storedTotal > 1 &&
        storedSucceeded > 0 &&
        storedSucceeded <= storedTotal
        ? (storedSucceeded / storedTotal).clamp(0.0, 1.0).toDouble()
        : null;
    final isIndeterminateTransfer =
        !isComplete &&
        !hasFailed &&
        !isPaused &&
        itemType == ItemType.anime &&
        exactTotalBytes == null &&
        !hasKnownUnitProgress &&
        storedUnitFraction == null &&
        (download.status == 'downloading' || download.status == 'initializing');
    final progress = exactTotalBytes != null && exactTotalBytes > 0
        ? ((exactDownloadedBytes ?? 0) / exactTotalBytes)
              .clamp(0.0, 1.0)
              .toDouble()
        : hasKnownUnitProgress
        ? (live!.completedUnits / live!.totalUnits).clamp(0.0, 1.0).toDouble()
        : storedUnitFraction ??
              (itemType == ItemType.manga ? mangaProgress!.value : 0.0);
    final fileMetadata = <String>[];
    if (itemType == ItemType.anime && isComplete) {
      final quality = download.quality?.trim();
      if (quality != null && quality.isNotEmpty) {
        fileMetadata.add(_displayQualityLabel(quality));
      }
      final exactBytes = trustedDownloadByteCount(download.totalBytes);
      if (exactBytes != null && exactBytes > 0) {
        fileMetadata.add(_formatBytes(exactBytes));
      }
      final duration = chapter?.duration?.trim();
      if (duration != null && duration.isNotEmpty) {
        fileMetadata.add(duration);
      }
    }
    final fileDetails = fileMetadata.join(' • ');
    final progressLabel = isComplete && itemType == ItemType.anime
        ? ''
        : _buildProgressLabel(context, itemType, succeeded, total, failed);

    final scheme = Theme.of(context).colorScheme;

    // Show metadata retrieval only after the scheduler dispatches the item.
    // A newly queued sentinel (0/1) can wait behind capacity or Wi-Fi gates.
    final isRetrievingMetadata =
        !isComplete &&
        !hasFailed &&
        !isPaused &&
        !hasObservedBytes &&
        download.status == 'fetching_metadata';
    final isPreparingDownload =
        !isComplete &&
        !hasFailed &&
        !isPaused &&
        !hasObservedBytes &&
        !isRetrievingMetadata &&
        download.status == 'initializing';
    final isMangaTransferIndeterminate =
        itemType == ItemType.manga &&
        !isComplete &&
        !hasFailed &&
        !isPaused &&
        download.status == 'downloading' &&
        mangaProgress?.isDeterminate != true;
    // A real denominator always beats the "preparing" states below. On a cold
    // start the queue restores the stored counters (and the page scan writes
    // the chapter total) *before* the transfer begins, so `initializing` and
    // `fetching_metadata` describe a row that already has a percentage. Without
    // this precedence the bar swept left→right until the first page landed,
    // which is the "progress animates forever" report.
    final hasDeterminateFraction =
        (mangaProgress?.isDeterminate == true &&
            (mangaProgress?.totalPages ?? 0) > 1) ||
        (exactTotalBytes != null && exactTotalBytes > 0) ||
        hasKnownUnitProgress ||
        storedUnitFraction != null;
    // Manga never sweeps: a page count that is still unknown shows a static 0%
    // that only fills as pages land. The looping indeterminate animation read
    // as "the bar goes up and down forever" on every queued chapter.
    final isProgressIndeterminate = itemType == ItemType.manga
        ? false
        : queueProgressIsIndeterminate(
            hasDeterminateFraction: hasDeterminateFraction,
            isRetrievingMetadata: isRetrievingMetadata,
            isPreparing: isPreparingDownload,
            isMangaTransferWithoutTotal: isMangaTransferIndeterminate,
            isByteTransferWithoutTotal: isIndeterminateTransfer,
          );

    // The bar's sweep/wave tickers run only while bytes are actually moving.
    // A queued item waiting for a concurrency slot or Wi-Fi, or an item that is
    // paused/finished, keeps a static fill. With dozens of rows in the queue
    // those per-card animations are the bulk of the frame cost.
    final isActivelyTransferring =
        !isComplete &&
        !hasFailed &&
        !isCancelled &&
        !isPaused &&
        !isCompressing &&
        !isProgressIndeterminate &&
        (download.status == 'downloading' ||
            download.status == 'initializing');

    // Queued behind a concurrency limit or Wi-Fi gate: nothing is happening yet,
    // so the card shows a grey "waiting" state instead of an active transfer.
    final isRateLimited = !isComplete && download.status == 'rate_limited';
    // A batch row reserved before its entry was analysed is neither queued nor
    // transferring yet: it waits exactly like an entry behind a slot.
    final isWaiting =
        !isComplete &&
        !hasFailed &&
        !isCancelled &&
        !isPaused &&
        !isCompressing &&
        (download.status == 'queued' ||
            download.status == 'waiting_wifi' ||
            download.status == 'waiting_network' ||
            download.status == kBulkReservationStatus ||
            isRateLimited);

    final String statusText;
    if (isCompressing) {
      // Manga packs its pages into an archive; anime concatenates the HLS
      // fragments and muxes them. Both are the golden second pass.
      statusText = itemType == ItemType.anime
          ? context.l10n.queue_status_muxing
          : context.l10n.queue_status_compressing;
    } else if (isComplete) {
      statusText = fileDetails.isNotEmpty
          ? fileDetails
          : context.l10n.queue_status_completed;
    } else if (hasFailed) {
      statusText = failureReason?.split('\n').first ??
          context.l10n.queue_status_failed;
    } else if (isCancelled) {
      statusText = context.l10n.queue_status_canceled;
    } else if (isPaused) {
      statusText = context.l10n.queue_status_paused;
    } else if (isRateLimited) {
      statusText = context.l10n.queue_status_rate_limited;
    } else if (isWaiting) {
      statusText = context.l10n.queue_status_waiting;
    } else {
      // Keep the queue quiet while idle or transferring. The bar, speed, and
      // byte counters already communicate progress without a repeated label.
      statusText = '';
    }
    final Color statusColor = isCompressing
        ? const Color(0xFFE0A800)
        : isComplete
        ? scheme.primary
        : hasFailed
        ? Colors.redAccent
        : isPaused
        ? mbGrey
        : isRateLimited
        ? mbAmber
        : isWaiting
        ? scheme.onSurfaceVariant
        : scheme.onSurface.withValues(alpha: 0.54);

    final Color actionColor = hasFailed
        ? Colors.redAccent
        : isWaiting
        ? scheme.onSurfaceVariant
        : scheme.primary;

    var srcBadge = (manga?.source ?? '')
        .replaceAll(_nonAlphanumeric, '')
        .toUpperCase();
    if (srcBadge.length > 10) srcBadge = srcBadge.substring(0, 10);

    // Progress bar — no TweenAnimationBuilder so progress never "resets to 0"
    // on each Isar stream rebuild (the regression bug). Direct value is correct.
    // During the archive-packing pass the bar turns golden and tracks the
    // persisted compression progress instead of the (now finished) transfer.
    final progressBar = isCompressing
        ? MbGradientProgressBar(
            value: archiveProgress.value,
            height: layout == DownloadCardLayout.minimal
                ? 2
                : layout == DownloadCardLayout.compact
                ? 4
                : layout == DownloadCardLayout.standard ||
                      layout == DownloadCardLayout.media
                ? 5
                : 6,
            compressing: true,
          )
        : !isComplete
        ? MbGradientProgressBar(
            value: isProgressIndeterminate ? null : progress,
            height: layout == DownloadCardLayout.minimal
                ? 2
                : layout == DownloadCardLayout.compact
                ? 4
                : layout == DownloadCardLayout.standard ||
                      layout == DownloadCardLayout.media
                ? 5
                : 6,
            paused: isPaused,
            failed: hasFailed,
            active: isActivelyTransferring,
          )
        : null;

    final actionBtn = GestureDetector(
      onTap: hasFailed || isCancelled
          ? onRetry
          : isPaused
          ? onPauseResume
          : isComplete
          ? onOpen
          : onPauseResume,
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: actionColor.withValues(alpha: 0.15),
          border: Border.all(
            color: actionColor.withValues(alpha: 0.5),
            width: 1,
          ),
        ),
        child: Icon(
          isComplete
              ? Icons.folder_open_outlined
              : hasFailed || isCancelled
              ? Icons.replay
              : isPaused
              ? Icons.play_arrow_rounded
              : isWaiting
              ? Icons.schedule_rounded
              : Icons.download_rounded,
          color: actionColor,
          size: 16,
        ),
      ),
    );

    // Child rows normally use a compact tree-row style, but the explicit
    // Médias layout must apply to every download, including grouped children.
    if (isSeriesChild && layout != DownloadCardLayout.media) {
      final childTitle = chapterDisplayName(chapter) ??
          context.l10n.queue_unit_chapter;
      final childDetails = isComplete && fileDetails.isNotEmpty
          ? fileDetails
          : hasFailed
          ? context.l10n.queue_status_failed
          : isCancelled
          ? context.l10n.queue_status_canceled
          : isPaused
          ? context.l10n.queue_status_paused
          : progressLabel;

      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            _CoverThumbnail(
              imageUrl: _resolveCover(download),
              customBytes: manga?.customCoverOrNull?.cast<int>(),
              itemType: itemType,
              width: 40,
              height: 56,
              headers: coverHeaders,
              sourceId: manga?.sourceId,
              onTap: onOpen,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    childTitle,
                    style: TextStyle(
                      color: scheme.onSurface,
                      fontSize: 12.5,
                      height: 1.15,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  if (childDetails.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      childDetails,
                      style: TextStyle(
                        color: hasFailed || isCancelled
                            ? Colors.redAccent
                            : statusColor,
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  if (progressBar != null) ...[
                    const SizedBox(height: 4),
                    progressBar,
                  ],
                  if (hasFailed && (failureReason ?? '').trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: _failureDetailsLink(context, failureReason),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 5),
            MbRowActions(
              isComplete: isComplete,
              hasFailed: hasFailed,
              isPaused: isPaused,
              isWaiting: isWaiting,
              isRateLimited: isRateLimited,
              onPauseResume: onPauseResume,
              onRetry: onRetry,
              onOpen: onOpen,
            ),
          ],
        ),
      );
    }

    // ── Minimal layout ──────────────────────────────────────────────────────
    // Ultra-dense: single row with title · chapter, status dot, and action icon.
    // Progress shown as a hairline bar at the bottom.
    if (layout == DownloadCardLayout.minimal) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${manga?.name ?? 'Inconnu'}  ·  ${chapterDisplayName(chapter) ?? ''}',
                    style: TextStyle(
                      color: scheme.onSurface,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 6),
                if ((progress > 0 ||
                        isIndeterminateTransfer ||
                        hasKnownUnitProgress) &&
                    !isComplete)
                  Text(
                    progressLabel,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 10,
                    ),
                  ),
                const SizedBox(width: 6),
                // Status dot
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: statusColor,
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: hasFailed
                      ? onRetry
                      : isPaused
                      ? onPauseResume
                      : isComplete
                      ? onOpen
                      : onPauseResume,
                  child: Icon(
                    isComplete
                        ? Icons.folder_open_outlined
                        : hasFailed
                        ? Icons.replay
                        : isPaused
                        ? Icons.play_arrow_rounded
                        : isWaiting
                        ? Icons.schedule_rounded
                        : Icons.download_rounded,
                    color: actionColor,
                    size: 14,
                  ),
                ),
              ],
            ),
            if (isComplete && fileDetails.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  fileDetails,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 10,
                  ),
                ),
              ),
            if (progressBar != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: isCompressing
                    // Reuse the golden second-pass bar so the minimal layout
                    // shows assembly/compression instead of an empty hairline.
                    ? progressBar
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(1),
                        child: LinearProgressIndicator(
                          value: isProgressIndeterminate
                              ? null
                              : progress.clamp(0.0, 1.0),
                          minHeight: 2,
                          backgroundColor: scheme.surfaceContainerHighest,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            hasFailed
                                ? Colors.redAccent
                                : isPaused
                                ? Colors.orange
                                : scheme.primary,
                          ),
                        ),
                      ),
              ),
          ],
        ),
      );
    }

    // ── Compact layout ──────────────────────────────────────────────────────
    if (layout == DownloadCardLayout.compact) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        manga?.name ?? 'Inconnu',
                        style: TextStyle(
                          color: scheme.onSurface,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        chapterDisplayName(chapter) ?? '',
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 11,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    statusText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: statusColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                actionBtn,
              ],
            ),
            if (progressBar != null) ...[
              const SizedBox(height: 4),
              progressBar,
            ],
            if (progressLabel.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                progressLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 10),
              ),
            ],
          ],
        ),
      );
    }

    // ── Full / Étendu layout ────────────────────────────────────────────────
    if (layout == DownloadCardLayout.full) {
      return Container(
        color: Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Larger cover
            _CoverThumbnail(
              imageUrl: _resolveCover(download),
              customBytes: manga?.customCoverOrNull?.cast<int>(),
              itemType: itemType,
              width: 60,
              height: 82,
              headers: coverHeaders,
              sourceId: manga?.sourceId,
              onTap: onOpen,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    manga?.name ?? 'Inconnu',
                    style: TextStyle(
                      color: scheme.onSurface,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    chapterDisplayName(chapter) ?? '',
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 12,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          priority > 0 ? '⚡ $engine' : engine,
                          style: TextStyle(
                            color: scheme.primary,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          statusText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: statusColor,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    isComplete
                        ? context.l10n.queue_download_finished
                        : progressLabel,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                      fontSize: 11,
                    ),
                  ),
                  if (progressBar != null) ...[
                    const SizedBox(height: 6),
                    progressBar,
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            actionBtn,
          ],
        ),
      );
    }

    // ── MovieBox landscape layouts ──────────────────────────────────────────
    // Both modes keep title, progress, and transfer details inside the cover's
    // height. Médias uses a larger preview; Standard stays compact.
    final finalSizeBytes = trustedDownloadByteCount(
      download.totalBytes ?? live?.totalBytes,
    );
    final String transferSizeLabel;
    if (itemType == ItemType.manga && !isComplete) {
      // The left-hand readout is the page counter, not a byte size: manga
      // pages are fetched as images, so bytes/s told the user nothing.
      transferSizeLabel = total > 1
          ? '$succeeded/$total ${context.l10n.browse_diag_pages.toLowerCase()}'
          : '';
    } else if (exactDownloadedBytes != null && exactTotalBytes != null) {
      transferSizeLabel =
          '${_formatBytes(exactDownloadedBytes)} / ${_formatBytes(exactTotalBytes)}';
    } else if (exactDownloadedBytes != null && exactDownloadedBytes > 0) {
      transferSizeLabel = context.l10n.queue_received(
        _formatBytes(exactDownloadedBytes),
      );
    } else if (finalSizeBytes != null && finalSizeBytes > 0) {
      transferSizeLabel = _formatBytes(finalSizeBytes);
    } else {
      transferSizeLabel = '';
    }
    final speedLabel =
        itemType != ItemType.manga &&
            !isComplete &&
            !hasFailed &&
            !isPaused &&
            speedMbs > 0.05
        ? '${_formatSpeed(speedMbs)}/s'
        : null;
    final bottomColor = hasFailed
        ? mbRed
        : isCancelled
        ? mbRed
        : isPaused
        ? mbAmber
        : scheme.onSurfaceVariant;

    final isMediaLayout = layout == DownloadCardLayout.media;
    final thumbnailWidth = isMediaLayout ? 120.0 : 106.0;
    final thumbnailHeight = isMediaLayout ? 68.0 : 64.0;
    final hasTransferDetails =
        transferSizeLabel.isNotEmpty || speedLabel != null || hasFailed;
    final queueProgressBar = isCompressing
        ? progressBar!
        : MbGradientProgressBar(
            value: isComplete
                ? 1
                : isProgressIndeterminate
                ? null
                : progress > 0
                ? progress
                : 0,
            height: 5,
            paused: isPaused,
            failed: hasFailed,
            active: isActivelyTransferring,
          );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          MbThumb(
            imageUrl: _resolveCover(download),
            customBytes: manga?.customCoverOrNull?.cast<int>(),
            itemType: itemType,
            badge: srcBadge,
            isVideo: itemType == ItemType.anime,
            width: thumbnailWidth,
            height: thumbnailHeight,
            headers: coverHeaders,
            sourceId: manga?.sourceId,
            onTap: onOpen,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: SizedBox(
              height: thumbnailHeight,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      if (priority > 0) ...[
                        const Icon(Icons.bolt_rounded, size: 13, color: mbAmber),
                        const SizedBox(width: 2),
                      ],
                      Expanded(
                        child: Text(
                          _cardTitle(download, chapter, manga),
                          style: TextStyle(
                            color: scheme.onSurface,
                            fontSize: 13.5,
                            height: 1.1,
                            fontWeight: FontWeight.w700,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: queueProgressBar),
                      const SizedBox(width: 8),
                      MbPlayPauseButton(
                        isComplete: isComplete,
                        hasFailed: hasFailed,
                        isPaused: isPaused,
                        isWaiting: isWaiting,
                        isRateLimited: isRateLimited,
                        onPauseResume: onPauseResume,
                        onRetry: onRetry,
                        onOpen: onOpen,
                        size: 30,
                      ),
                    ],
                  ),
                  if (hasTransferDetails)
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            hasFailed && (failureReason ?? '').trim().isNotEmpty
                                ? failureReason!.split('\n').first
                                : transferSizeLabel,
                            style: TextStyle(
                              color: bottomColor,
                              fontSize: 10.5,
                              height: 1,
                              fontWeight: FontWeight.w500,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (hasFailed &&
                            (failureReason ?? '').trim().isNotEmpty) ...[
                          const SizedBox(width: 6),
                          _failureDetailsLink(context, failureReason),
                        ],
                        if (speedLabel != null) ...[
                          const SizedBox(width: 8),
                          Text(
                            speedLabel,
                            style: TextStyle(
                              color: scheme.primary,
                              fontSize: 10.5,
                              height: 1,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// MovieBox card title: `Series [lang]… S01 E02`. Falls back to the series
  /// name for films (no episode marker in the chapter name).
  ///
  /// The pattern is a static field: `_cardTitle` runs for every visible card on
  /// every rebuild, and recompiling the RegExp per call showed up while
  /// scrolling a long queue.
  static final _episodeMarker = RegExp(
    r'(?:S\s?(\d{1,3})\s?)?[ExXÉ]\s?(\d{1,3})',
    caseSensitive: false,
  );

  /// `Voir plus` under a failed row: opens the full stored reason.
  ///
  /// The queue only keeps the first line of the reason on the card; the whole
  /// message (HTTP status, stack, retry hint) was otherwise unreachable.
  Widget _failureDetailsLink(BuildContext context, String? reason) {
    final message = (reason ?? '').trim();
    if (message.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    return InkWell(
      borderRadius: BorderRadius.circular(4),
      onTap: () => showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(l10n.queue_status_failed),
          content: SingleChildScrollView(child: SelectableText(message)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(l10n.ok),
            ),
          ],
        ),
      ),
      child: Text(
        l10n.catalog_card_see_more,
        style: const TextStyle(
          color: Colors.redAccent,
          fontSize: 10,
          fontWeight: FontWeight.w600,
          decoration: TextDecoration.underline,
        ),
      ),
    );
  }

  static String _cardTitle(Download download, Chapter? chapter, Manga? manga) {
    final label = (chapterDisplayName(chapter) ?? download.title ?? '').trim();
    final seriesName = (manga?.name ?? download.seriesName ?? '').trim();
    final series = seriesName.isNotEmpty
        ? seriesName
        : (seriesNameOf(download) ??
              (label.isNotEmpty ? label : 'Inconnu'));
    if (label.isEmpty) return series;
    final em = _episodeMarker.firstMatch(label);
    final itemType = manga?.itemType ?? downloadItemType(download);
    if (em == null) {
      // Manga rows have no season/episode marker, so keep the chapter number
      // visible next to the series instead of dropping it from the card.
      return itemType == ItemType.manga ? '$series · $label' : series;
    }
    final season = (em.group(1) ?? '1').padLeft(2, '0');
    final episode = (em.group(2) ?? '1').padLeft(2, '0');
    return '$series S$season E$episode';
  }

  /// `1.2 MB` / `688 KB` — decimal, matching the MovieBox speed readout.
  static String _formatSpeed(double mbs) {
    if (mbs >= 1) return '${mbs.toStringAsFixed(1)} MB';
    final kbs = mbs * 1024;
    if (kbs >= 1) return '${kbs.round()} KB';
    return '${(mbs * 1024 * 1024).round()} B';
  }

  /// Transfer readout under a card: bytes for video, pages for manga.
  String _buildProgressLabel(
    BuildContext context,
    ItemType itemType,
    int succeeded,
    int total,
    int failed,
  ) {
    String withSpeed(String label) {
      if (speedMbs <= 0.05) return label;
      final speed = '${speedMbs.toStringAsFixed(1)} MB/s';
      return label.isEmpty ? speed : '$label · $speed';
    }

    switch (itemType) {
      case ItemType.manga:
        // Manga has no transfer speed: show how many pages are already on disk
        // out of the chapter's total instead.
        final unit = context.l10n.browse_diag_pages.toLowerCase();
        if (total >= 1) return '$succeeded/$total $unit';
        return succeeded > 0 ? '$succeeded $unit' : '';
      case ItemType.anime || ItemType.short:
        final downloaded = trustedDownloadByteCount(
          liveProgress?.downloadedBytes ?? download.downloadedBytes,
        );
        final totalBytes = trustedDownloadByteCount(
          liveProgress?.totalBytes ?? download.totalBytes,
        );
        final details = <String>[];
        if (downloaded != null && totalBytes != null) {
          details.add(
            '${_formatBytes(downloaded)} / ${_formatBytes(totalBytes)}',
          );
        } else {
          final live = liveProgress;
          if (live != null && !live.isIndeterminate && live.totalUnits > 1) {
            details.add('${live.completedUnits}/${live.totalUnits} segments');
          }
          if (downloaded != null && downloaded > 0) {
            details.add(context.l10n.queue_received(_formatBytes(downloaded)));
          }
        }
        return withSpeed(details.join(' · '));
      case ItemType.novel:
      case ItemType.music:
      case ItemType.game:
      case ItemType.plugin:
        return '';
    }
  }

  String _formatBytes(int bytes) {
    if (bytes >= 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
    }
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    if (bytes >= 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '$bytes B';
  }

  String _displayQualityLabel(String quality) {
    final k = _qualityMarker.firstMatch(quality);
    if (k != null) return k.group(1)!.toUpperCase();
    final resolution = _resolutionMarker.firstMatch(quality);
    if (resolution == null) return quality.trim();
    final number = resolution.group(1)!;
    if (number == '4320') return '8K';
    if (number == '2160') return '4K';
    return '${number}p';
  }
}

// ──────────────────────────────────────────────────────────────
// Cover Thumbnail widget
// ──────────────────────────────────────────────────────────────

class _CoverThumbnail extends StatelessWidget {
  final String? imageUrl;
  final List<dynamic>? customBytes;
  final ItemType itemType;
  final double width;
  final double height;
  final Map<String, String>? headers;
  final int? sourceId;

  /// When set, the whole thumbnail becomes the tap target (opens the episode).
  final VoidCallback? onTap;

  const _CoverThumbnail({
    required this.imageUrl,
    required this.customBytes,
    required this.itemType,
    this.width = 46,
    this.height = 62,
    this.headers,
    this.sourceId,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final thumb = _buildThumb(context);
    if (onTap == null) return thumb;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: thumb,
    );
  }

  Widget _buildThumb(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final w = width;
    final h = height;
    final placeholder = Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Icon(
        itemType == ItemType.anime
            ? Icons.play_circle_outline
            : itemType == ItemType.novel
            ? Icons.auto_stories_outlined
            : Icons.menu_book_outlined,
        color: scheme.onSurfaceVariant.withValues(alpha: 0.4),
        size: 22,
      ),
    );

    if (customBytes != null && customBytes!.isNotEmpty) {
      try {
        final bytes = Uint8List.fromList(customBytes!.cast<int>());
        return ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Image.memory(
            bytes,
            width: w,
            height: h,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => placeholder,
          ),
        );
      } catch (_) {}
    }

    if (imageUrl != null && imageUrl!.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: MosaicAwareCover(
          url: imageUrl,
          width: w,
          height: h,
          child: cachedNetworkImage(
            imageUrl: imageUrl!,
            width: w,
            height: h,
            fit: BoxFit.cover,
            headers: headers,
            sourceId: sourceId,
            errorWidget: placeholder,
          ),
        ),
      );
    }

    return placeholder;
  }
}

// ──────────────────────────────────────────────────────────────
// Progress Row
// ──────────────────────────────────────────────────────────────

class _ProgressRow extends StatelessWidget {
  final double progress;
  final String label;
  final bool isPaused;
  final ColorScheme scheme;

  const _ProgressRow({
    required this.progress,
    required this.label,
    required this.isPaused,
    required this.scheme,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: TweenAnimationBuilder<double>(
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeInOut,
              tween: Tween<double>(begin: 0, end: progress),
              builder: (context, value, _) => LinearProgressIndicator(
                value: value,
                minHeight: 5,
                backgroundColor: scheme.outlineVariant.withValues(alpha: 0.3),
                color: isPaused ? Colors.orange : scheme.primary,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: isPaused ? Colors.orange : scheme.onSurfaceVariant,
            fontWeight: isPaused ? FontWeight.w600 : FontWeight.normal,
          ),
        ),
      ],
    );
  }
}

// ──────────────────────────────────────────────────────────────
// Engine Badge
// ──────────────────────────────────────────────────────────────

class _EngineBadge extends StatelessWidget {
  final String engine;
  final ColorScheme scheme;

  const _EngineBadge({required this.engine, required this.scheme});

  @override
  Widget build(BuildContext context) {
    final color = engine == 'ARES' ? Colors.teal : scheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        engine,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: engine == 'ARES' ? Colors.teal.shade300 : scheme.primary,
        ),
      ),
    );
  }
}

class _PausedBadge extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(4),
      ),
      child: const Text(
        'PAUSED',
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: Colors.orange,
        ),
      ),
    );
  }
}

class _FailedBadge extends StatelessWidget {
  final int count;
  const _FailedBadge({required this.count});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.red.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        '✗ $count',
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: Colors.red,
        ),
      ),
    );
  }
}

// ──────────────────────────────────────────────────────────────
// Small icon button helper
// ──────────────────────────────────────────────────────────────

class _IconBtn extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final Color color;
  final VoidCallback onTap;

  const _IconBtn({
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Icon(icon, size: 18, color: color.withValues(alpha: 0.8)),
        ),
      ),
    );
  }
}

// ──────────────────────────────────────────────────────────────
// _ProgressiveSwipeable — rewrote to fix:
//   • Both sides appearing simultaneously (was a hit-test conflict)
//   • Actions not triggering (GestureDetector inside drag GestureDetector)
//   • Overflow beyond card bounds
//
// Design:
//   Swipe RIGHT  →  reveals LEFT actions: [Pause/Resume] [Annuler]
//   Swipe LEFT   →  reveals RIGHT actions: [Ouvrir] [Supprimer]
//
// The card snaps to fully-open (max reveal) or closed on drag end.
// Each action button is an independent InkWell — no nested
// GestureDetector competing with the drag recognizer.
// ──────────────────────────────────────────────────────────────

class _ProgressiveSwipeable extends StatefulWidget {
  final Widget child;
  final bool isPaused;
  final VoidCallback onPauseResume;
  final VoidCallback onCancel;
  final VoidCallback onDelete;
  final VoidCallback onOpen;

  const _ProgressiveSwipeable({
    super.key,
    required this.child,
    required this.isPaused,
    required this.onPauseResume,
    required this.onCancel,
    required this.onDelete,
    required this.onOpen,
  });

  @override
  State<_ProgressiveSwipeable> createState() => _ProgressiveSwipeableState();
}

class _ProgressiveSwipeableState extends State<_ProgressiveSwipeable>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;
  late Animation<double> _slide;

  // +1 = left panel open, -1 = right panel open, 0 = closed
  int _direction = 0;

  // Width of a single action button
  static const double _btnW = 72.0;
  // Total width revealed for each side
  static const double _leftMax = _btnW * 2; // pause + cancel
  static const double _rightMax = _btnW * 2; // open + delete
  // Drag distance needed to snap open
  static const double _snapThreshold = 48.0;

  double _rawDelta = 0;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _slide = Tween<double>(
      begin: 0,
      end: 0,
    ).animate(CurvedAnimation(parent: _anim, curve: Curves.easeOutCubic));
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  void _onDragStart(DragStartDetails _) {
    _rawDelta = 0;
    _anim.stop();
  }

  void _onDragUpdate(DragUpdateDetails d) {
    _rawDelta += d.delta.dx;
    // Only allow dragging in one direction per gesture
    if (_direction == 0) {
      if (_rawDelta > 6) _direction = 1;
      if (_rawDelta < -6) _direction = -1;
    }
    if (_direction == 0) return;

    final max = _direction == 1 ? _leftMax : _rightMax;
    final clamped = (_rawDelta * _direction).clamp(0.0, max + 16);
    _slide = AlwaysStoppedAnimation(clamped * _direction);
    if (mounted) setState(() {});
  }

  void _onDragEnd(DragEndDetails d) {
    final absVal = _rawDelta.abs();
    final snapTo = absVal > _snapThreshold
        ? (_direction == 1 ? _leftMax : -_rightMax)
        : 0.0;

    final from = _slide.value;
    _slide = Tween<double>(
      begin: from,
      end: snapTo,
    ).animate(CurvedAnimation(parent: _anim, curve: Curves.easeOutCubic));
    _anim.forward(from: 0).then((_) {
      if (snapTo == 0) _direction = 0;
    });
  }

  void _close() {
    final from = _slide.value;
    _slide = Tween<double>(
      begin: from,
      end: 0,
    ).animate(CurvedAnimation(parent: _anim, curve: Curves.easeOutCubic));
    _anim.forward(from: 0).then((_) => _direction = 0);
  }

  void _tap(VoidCallback cb) {
    _close();
    cb();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return AnimatedBuilder(
      animation: _anim,
      builder: (context, _) {
        final offset = _slide.value;
        final leftReveal = offset > 0 ? offset.clamp(0.0, _leftMax) : 0.0;
        final rightReveal = offset < 0 ? (-offset).clamp(0.0, _rightMax) : 0.0;

        return GestureDetector(
          onHorizontalDragStart: _onDragStart,
          onHorizontalDragUpdate: _onDragUpdate,
          onHorizontalDragEnd: _onDragEnd,
          child: ClipRect(
            child: Stack(
              children: [
                // ── Left action panel (swipe right) ─────────────────
                if (leftReveal > 0)
                  Positioned.fill(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: SizedBox(
                        width: leftReveal,
                        child: Row(
                          children: [
                            // Pause / Resume
                            Expanded(
                              child: _SwipeActionItem(
                                icon: widget.isPaused
                                    ? Icons.play_arrow_rounded
                                    : Icons.pause_rounded,
                                label: widget.isPaused
                                    ? context.l10n.queue_resume
                                    : context.l10n.queue_pause,
                                color: Colors.orange.shade700,
                                onTap: () => _tap(widget.onPauseResume),
                              ),
                            ),
                            // Cancel — only shown once first button fully visible
                            if (leftReveal >= _btnW * 0.85)
                              Expanded(
                                child: _SwipeActionItem(
                                  icon: Icons.close_rounded,
                                  label: context.l10n.cancel,
                                  color: Colors.red.shade700,
                                  onTap: () => _tap(widget.onCancel),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),

                // ── Right action panel (swipe left) ──────────────────
                if (rightReveal > 0)
                  Positioned.fill(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: SizedBox(
                        width: rightReveal,
                        child: Row(
                          children: [
                            // Open — only shown once delete button fully visible
                            if (rightReveal >= _btnW * 0.85)
                              Expanded(
                                child: _SwipeActionItem(
                                  icon: Icons.folder_open_outlined,
                                  label: context.l10n.plugins_action_open,
                                  color: scheme.primary,
                                  onTap: () => _tap(widget.onOpen),
                                ),
                              ),
                            // Delete
                            Expanded(
                              child: _SwipeActionItem(
                                icon: Icons.delete_outline_rounded,
                                label: context.l10n.delete,
                                color: Colors.red.shade900,
                                onTap: () => _tap(widget.onDelete),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                // ── Main card — slides with drag ──────────────────────
                Transform.translate(
                  offset: Offset(offset.clamp(-_rightMax, _leftMax), 0),
                  child: widget.child,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SwipeActionItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _SwipeActionItem({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      child: InkWell(
        onTap: onTap,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: Colors.white, size: 22),
              const SizedBox(height: 4),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 9,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ──────────────────────────────────────────────────────────────
// Pause / Resume All FAB
// ──────────────────────────────────────────────────────────────

class _PauseResumeAllFab extends ConsumerWidget {
  final List<Download> entries;
  final DownloadQueueStateData queueState;

  const _PauseResumeAllFab({required this.entries, required this.queueState});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeEntries = entries.where(_isBulkActionable).toList();
    final activeIds = activeEntries.map((entry) => entry.id!).toList();
    bool isPaused(int id) =>
        queueState.pausedIds.contains(id) ||
        activeEntries.any(
          (entry) => entry.id == id && entry.status == 'paused',
        );
    final allPaused = activeIds.isNotEmpty && activeIds.every(isPaused);
    final anyActive = activeIds.any((id) => !isPaused(id));

    if (entries.isEmpty) return const SizedBox.shrink();

    if (allPaused) {
      return FloatingActionButton(
        tooltip: context.l10n.download_resume_all,
        onPressed: () {
          for (final id in activeIds.where(isPaused)) {
            unawaited(
              handleMediaDownloadNotificationAction(
                ref,
                id,
                MediaDownloadNotificationAction.resume,
              ),
            );
          }
        },
        backgroundColor: Colors.green.shade700,
        foregroundColor: Colors.white,
        child: const Icon(Icons.play_arrow_rounded),
      );
    } else if (anyActive) {
      return FloatingActionButton(
        tooltip: context.l10n.download_pause_all,
        onPressed: () {
          for (final id in activeIds) {
            unawaited(
              handleMediaDownloadNotificationAction(
                ref,
                id,
                MediaDownloadNotificationAction.pause,
              ),
            );
          }
        },
        backgroundColor: Colors.orange.shade700,
        foregroundColor: Colors.white,
        child: const Icon(Icons.pause_rounded),
      );
    }

    return const SizedBox.shrink();
  }
}

enum _GlobalAction {
  pauseAll,
  resumeAll,
  stopAll,
  deleteCompleted,
  retryFailed,
}

bool _isBulkActionable(Download download) =>
    download.id != null &&
    download.isDownload != true &&
    !const {'failed', 'cancelled', 'completed'}.contains(download.status);
