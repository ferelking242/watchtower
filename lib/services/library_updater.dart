import 'dart:math' show min;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:watchtower/modules/manga/detail/providers/update_manga_detail_providers.dart';
import 'package:watchtower/l10n/generated/app_localizations.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/providers/l10n_providers.dart';
import 'package:watchtower/services/update_notification_service.dart';
import 'package:watchtower/utils/log/logger.dart';
import 'package:watchtower/utils/utils.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Library updater — source-parallel, per-source sequential
//
// Architecture:
//   • Manga are grouped by source key (source name + lang).
//   • All source groups run in PARALLEL via Future.wait.
//   • Within each source group entries are processed SEQUENTIALLY (1-by-1).
//     This avoids triggering Cloudflare / rate limits on the same host.
//   • An error from one source (block, timeout, etc.) is caught locally and
//     does NOT propagate to other source groups.
//   • Global concurrency is capped at [_maxParallelSources] to avoid
//     opening too many network connections at once.
//   • Progress counter is shared across groups; Dart's single-threaded event
//     loop guarantees no race when mutating plain ints in `then` callbacks.
// ─────────────────────────────────────────────────────────────────────────────

/// Max number of source groups processed at the same time.
const int _maxParallelSources = 8;

/// Interactive library update, triggered from the Updates screen.
///
/// [context] may be null for background runs (see `library_auto_updater.dart`),
/// in which case progress is reported through [onProgress] only.
/// Signature of `ref.read`, shared by [WidgetRef] and [ProviderContainer] so
/// the updater can run headlessly from the background auto-update scheduler.
typedef LibraryUpdaterRead = T Function<T>(ProviderListenable<T> provider);

/// [WidgetRef] entry point — used by the Updates screen and library menus.
Future<void> updateLibrary({
  required WidgetRef ref,
  BuildContext? context,
  required List<Manga> mangaList,
  required ItemType itemType,
  void Function(int done, int failed, int total)? onProgress,
}) => runLibraryUpdate(
  ref: ref.read,
  context: context,
  mangaList: mangaList,
  itemType: itemType,
  onProgress: onProgress,
);

/// [ProviderContainer] entry point — used by the background auto-updater.
Future<void> updateLibraryFromContainer({
  required ProviderContainer ref,
  required List<Manga> mangaList,
  required ItemType itemType,
  void Function(int done, int failed, int total)? onProgress,
}) => runLibraryUpdate(
  ref: ref.read,
  mangaList: mangaList,
  itemType: itemType,
  onProgress: onProgress,
);

Future<void> runLibraryUpdate({
  required LibraryUpdaterRead ref,
  BuildContext? context,
  required List<Manga> mangaList,
  required ItemType itemType,
  void Function(int done, int failed, int total)? onProgress,
}) async {
  final typeLabel = itemType.name[0].toUpperCase() + itemType.name.substring(1);

  AppLogger.log(
    'Starting $typeLabel library update (${mangaList.length} items)…',
  );

  if (mangaList.isEmpty) {
    AppLogger.log('$typeLabel library is empty. Nothing to update.');
    return;
  }

  final l10n =
      context?.l10n ??
      lookupAppLocalizations(WidgetsBinding.instance.platformDispatcher.locale);
  final notifications = WatchtowerNotificationService.instance;
  final total = mangaList.length;

  Future<void> showProgress(int done, int failed) async {
    onProgress?.call(done, failed, total);
    await notifications.showLibraryUpdateProgress(
      title: l10n.update_library,
      body: l10n.updating_library(done, failed, total),
      done: done,
      total: total,
    );
  }

  await notifications.showLibraryUpdateProgress(
    title: l10n.update_library,
    body: l10n.updating_library(0, 0, total),
    done: 0,
    total: total,
  );

  // ── Group by source ─────────────────────────────────────────────────────────
  // Key = "${source}_${lang}" so entries on different sources are independent.
  final bySource = <String, List<Manga>>{};
  for (final m in mangaList) {
    final key = '${m.source ?? 'unknown'}_${m.lang ?? 'unknown'}';
    bySource.putIfAbsent(key, () => []).add(m);
  }

  final sourceGroups = bySource.values.toList();

  // Shared mutable counters — safe because Dart event loop is single-threaded.
  var done = 0;
  var failed = 0;
  final failedNames = <String>[];
  final missingSources = <String>{};
  final sourceAvailability = <String, bool>{};

  // ── Run source groups in parallel, capped at _maxParallelSources ────────────
  await _runWithPool<List<Manga>>(sourceGroups, _maxParallelSources, (
    sourceMangas,
  ) async {
    // Each source is processed sequentially (1 entry at a time).
    for (final manga in sourceMangas) {
      if (context != null && !context.mounted) break;
      final sourceKey =
          '${manga.source ?? ''}|${manga.lang ?? ''}|${manga.sourceId ?? ''}';
      final hasSource = sourceAvailability.putIfAbsent(
        sourceKey,
        () => _hasInstalledSource(manga),
      );
      if (!hasSource && !(manga.isLocalArchive ?? false)) {
        final sourceName = (manga.source ?? '').trim();
        if (sourceName.isNotEmpty) missingSources.add(sourceName);
        // A missing extension is not an update failure: the entry is dead,
        // not broken, and the library shows a badge for it.
        done++;
        await showProgress(done, failed);
        continue;
      }
      try {
        await ref(
          updateMangaDetailProvider(
            mangaId: manga.id,
            isInit: false,
            showToast: false,
          ).future,
        );
      } catch (e) {
        AppLogger.log(
          'Failed to update ${manga.name ?? manga.id}: $e',
          logLevel: LogLevel.error,
        );
        failed++;
        failedNames.add(manga.name ?? 'Unknown $typeLabel');
      }
      done++;
      await showProgress(done, failed);
    }
  });

  // ── Final notification ──────────────────────────────────────────────────────
  // Keep the same card as the progress bar: it flips from ongoing to a summary
  // instead of adding a second notification the user has to dismiss.
  final failedSuffix = failedNames.isEmpty
      ? ''
      : '\n${failedNames.take(8).map((name) => '• $name').join('\n')}';
  final missingSuffix = missingSources.isEmpty
      ? ''
      : '\n${l10n.source_not_added} ${missingSources.join(', ')}';
  await notifications.showLibraryUpdateProgress(
    title: l10n.update_library,
    body:
        '${l10n.updating_library(total, failed, total)}$missingSuffix$failedSuffix',
    done: total,
    total: total,
    finished: true,
  );

  if (missingSources.isNotEmpty && context != null && context.mounted) {
    final open = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.source_not_added),
        content: Text(missingSources.join('\n')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.nav_marketplace),
          ),
        ],
      ),
    );
    if (open == true && context.mounted) {
      context.push('/marketplace/search');
    }
  }
}

bool _hasInstalledSource(Manga manga) {
  final source = getSource(
    manga.lang ?? '',
    manga.source ?? '',
    manga.sourceId,
    installedOnly: true,
  );
  return source != null;
}

// ─────────────────────────────────────────────────────────────────────────────
// Bounded concurrency pool
//
// Runs [task] on each item in [items] with at most [maxConcurrent] tasks
// active at the same time. Uses a "worker race" pattern — each worker pulls
// the next item from the shared index until the list is exhausted.
// This is allocation-efficient and avoids explicit mutexes.
// ─────────────────────────────────────────────────────────────────────────────

Future<void> _runWithPool<T>(
  List<T> items,
  int maxConcurrent,
  Future<void> Function(T item) task,
) async {
  if (items.isEmpty) return;

  var index = 0; // shared index, safe — single-threaded event loop

  Future<void> worker() async {
    while (true) {
      final i = index++;
      if (i >= items.length) return;
      await task(items[i]);
    }
  }

  final workerCount = min(maxConcurrent, items.length);
  await Future.wait(List.generate(workerCount, (_) => worker()));
}
