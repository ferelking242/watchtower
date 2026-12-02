import 'dart:async';
import 'dart:ui';

import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:isar_community/isar.dart';
import 'package:watchtower/l10n/generated/app_localizations.dart';
import 'package:watchtower/main.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/models/settings.dart';
import 'package:watchtower/models/source.dart';
import 'package:watchtower/modules/more/data_and_storage/providers/mihon_backup.dart';
import 'package:watchtower/modules/more/data_and_storage/providers/restore.dart';
import 'package:watchtower/modules/more/data_and_storage/providers/restore_progress.dart';
import 'package:watchtower/modules/more/settings/browse/providers/browse_state_provider.dart';
import 'package:watchtower/services/fetch_sources_list.dart';
import 'package:watchtower/services/restore_notification_service.dart';
import 'package:watchtower/utils/log/logger.dart';

/// Outcome of a restore run.
class RestoreJobResult {
  const RestoreJobResult({
    required this.success,
    this.error,
    this.missing = const [],
    this.mangaCount = 0,
  });

  final bool success;
  final String? error;
  final List<RestoreMissingExtension> missing;
  final int mangaCount;

  int get installableCount =>
      missing.where((extension) => extension.installable).length;

  List<RestoreMissingExtension> get unavailable =>
      missing.where((extension) => !extension.installable).toList();
}

/// Drives a Mihon/Tachiyomi restore outside the settings page.
///
/// The run reports to three places at once: [restoreProgressProvider] for the
/// in-app box, the system notification for when the app is in the background,
/// and the Android foreground service that keeps the process alive. Without
/// this the restore blocked the UI isolate and stopped as soon as the user
/// left the screen.
class RestoreJob {
  RestoreJob(this._ref);

  final Ref _ref;
  bool _running = false;

  bool get isRunning => _running;

  Future<RestoreJobResult> startMihon({
    required String path,
    required Locale locale,
  }) async {
    if (_running) {
      return const RestoreJobResult(success: false, error: 'restore already running');
    }
    _running = true;
    final l10n = lookupAppLocalizations(locale);
    final progress = _ref.read(restoreProgressProvider.notifier);
    final notifications = RestoreNotificationService.instance;
    progress.start();

    try {
      await notifications.init(locale: locale);
      await notifications.start(locale: locale);

      final backup = await readMihonBackupFile(
        path,
        onPhase: (phase) {
          if (phase == 'reading') {
            progress.phase(
              RestorePhase.reading,
              detail: l10n.restore_phase_reading,
            );
            unawaited(
              notifications.progress(
                title: l10n.restore_notif_title,
                body: l10n.restore_phase_reading,
              ),
            );
          } else if (phase == 'parsing') {
            progress.phase(
              RestorePhase.parsing,
              detail: l10n.restore_phase_parsing,
            );
            unawaited(
              notifications.progress(
                title: l10n.restore_notif_title,
                body: l10n.restore_phase_parsing,
              ),
            );
          }
        },
      );

      progress.phase(
        RestorePhase.applying,
        detail: l10n.restore_phase_applying,
      );
      await applyMihonBackup(
        providerRestoreRef(_ref),
        backup,
        onProgress: (phase, done, total) {
          if (phase != 'library') return;
          progress.progress(
            phase: RestorePhase.applying,
            done: done,
            total: total,
            detail: l10n.restore_phase_applying,
          );
          unawaited(
            notifications.progress(
              title: l10n.restore_notif_title,
              body:
                  '${l10n.restore_phase_applying} · '
                  '${l10n.restore_progress_count(done, total)}',
              percent: total > 0 ? (done * 100 / total).round() : null,
            ),
          );
        },
      );

      progress.phase(
        RestorePhase.extensions,
        detail: l10n.restore_phase_extensions,
      );
      unawaited(
        notifications.progress(
          title: l10n.restore_notif_title,
          body: l10n.restore_phase_extensions,
          percent: 100,
        ),
      );
      final missing = await findMissingExtensions(backup);
      progress.setMissing(missing);
      progress.finish();

      await notifications.finish(
        title: l10n.restore_notif_done_title,
        body: l10n.restore_notif_done_body,
      );
      return RestoreJobResult(
        success: true,
        missing: missing,
        mangaCount: backup.mangas.length,
      );
    } catch (error, stack) {
      AppLogger.log(
        'Mihon backup restore failed',
        logLevel: LogLevel.error,
        tag: 'Backup',
        error: error,
        stackTrace: stack,
      );
      progress.fail('$error');
      await notifications.fail(
        title: l10n.restore_notif_failed_title,
        body: '$error',
      );
      return RestoreJobResult(success: false, error: '$error');
    } finally {
      _running = false;
    }
  }

  /// Extensions referenced by the backup that no installed source covers.
  ///
  /// A match in a configured repository makes the entry installable; anything
  /// else is reported so the user can copy the list and ask for a port.
  Future<List<RestoreMissingExtension>> findMissingExtensions(
    MihonBackup backup,
  ) async {
    final installed = await isar.sources
        .filter()
        .itemTypeEqualTo(ItemType.manga)
        .findAll();
    final installedNames = {
      for (final source in installed) normalizeSourceName(source.name ?? ''),
    };

    final wanted = <String, MihonSource>{};
    for (final source in backup.sources) {
      final name = source.name.trim();
      if (name.isEmpty) continue;
      final key = normalizeSourceName(name);
      if (installedNames.contains(key)) continue;
      wanted.putIfAbsent(key, () => source);
    }
    if (wanted.isEmpty) return const [];

    final repos = _ref.read(extensionsRepoStateProvider(ItemType.manga));
    final catalogues = <(Repo, List<Source>)>[];
    for (final repo in repos) {
      if (repo.hidden == true) continue;
      try {
        final sources = await loadRepoCatalogue(
          repo: repo,
          itemType: ItemType.manga,
        );
        catalogues.add((repo, sources));
      } catch (error) {
        AppLogger.log(
          'Restore: could not load catalogue ${repo.name ?? repo.jsonUrl}: $error',
          logLevel: LogLevel.warning,
          tag: LogTag.repo,
        );
      }
    }

    final missing = <RestoreMissingExtension>[];
    for (final entry in wanted.values) {
      final key = normalizeSourceName(entry.name);
      Source? match;
      Repo? matchRepo;
      for (final (repo, sources) in catalogues) {
        for (final source in sources) {
          if (normalizeSourceName(source.name ?? '') == key) {
            match = source;
            matchRepo = repo;
            break;
          }
        }
        if (match != null) break;
      }
      missing.add(
        RestoreMissingExtension(
          name: entry.name,
          lang: match?.lang ?? '',
          catalogueId: match?.id,
          repoName: matchRepo?.name,
        ),
      );
    }
    missing.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return missing;
  }

  /// Looks up one extension by name in the configured repositories.
  ///
  /// Used when an imported entry is opened without its extension: unlike
  /// [findMissingExtensions], this does not filter against installed sources,
  /// because a source row can exist as an inactive catalogue entry and still
  /// be unusable.
  Future<RestoreMissingExtension?> findCatalogueExtension(String name) async {
    final key = normalizeSourceName(name);
    if (key.isEmpty) return null;
    final repos = _ref.read(extensionsRepoStateProvider(ItemType.manga));
    for (final repo in repos) {
      if (repo.hidden == true) continue;
      try {
        final sources = await loadRepoCatalogue(
          repo: repo,
          itemType: ItemType.manga,
        );
        for (final source in sources) {
          if (normalizeSourceName(source.name ?? '') != key) continue;
          return RestoreMissingExtension(
            name: source.name ?? name,
            lang: source.lang ?? '',
            catalogueId: source.id,
            repoName: repo.name,
          );
        }
      } catch (error) {
        AppLogger.log(
          'Could not search catalogue ${repo.name ?? repo.jsonUrl}: $error',
          logLevel: LogLevel.warning,
          tag: LogTag.repo,
        );
      }
    }
    return null;
  }

  /// Installs a single catalogue extension, then repairs the restored links.
  Future<bool> installCatalogueExtension(
    RestoreMissingExtension extension,
  ) async {
    final id = extension.catalogueId;
    if (id == null) return false;
    final repos = _ref.read(extensionsRepoStateProvider(ItemType.manga));
    final repo = repos
        .where((candidate) => candidate.name == extension.repoName)
        .firstOrNull;
    if (repo == null) return false;
    await fetchSourcesList(
      id: id,
      refresh: false,
      autoUpdateExtensions: false,
      itemType: ItemType.manga,
      repo: repo,
    );
    await _relinkRestoredMangas();
    _ref.invalidate(extensionsRepoStateProvider(ItemType.manga));
    return true;
  }

  /// Installs every missing extension that a repository still publishes.
  Future<int> installMissing(List<RestoreMissingExtension> missing) async {
    final repos = _ref.read(extensionsRepoStateProvider(ItemType.manga));
    var installed = 0;
    for (final extension in missing) {
      final id = extension.catalogueId;
      if (id == null) continue;
      final repo = repos
          .where((candidate) => candidate.name == extension.repoName)
          .firstOrNull;
      if (repo == null) continue;
      try {
        await fetchSourcesList(
          id: id,
          refresh: false,
          autoUpdateExtensions: false,
          itemType: ItemType.manga,
          repo: repo,
        );
        installed++;
      } catch (error) {
        AppLogger.log(
          'Restore: could not install ${extension.name}: $error',
          logLevel: LogLevel.warning,
          tag: LogTag.extension_,
        );
      }
    }
    if (installed > 0) {
      await _relinkRestoredMangas();
      _ref.invalidate(extensionsRepoStateProvider(ItemType.manga));
    }
    return installed;
  }

  /// Attaches restored entries that had no extension to the sources that were
  /// just installed.
  ///
  /// A Mihon backup stores the extension name, so an entry restored before its
  /// extension existed keeps `sourceId == null`. Installing the extension alone
  /// would leave it unusable: the link is repaired here, by name.
  Future<void> _relinkRestoredMangas() async {
    final sources = await isar.sources
        .filter()
        .itemTypeEqualTo(ItemType.manga)
        .findAll();
    final byName = <String, Source>{
      for (final source in sources)
        if (source.isAdded == true && source.id != null)
          normalizeSourceName(source.name ?? ''): source,
    };
    if (byName.isEmpty) return;

    final mangas = await isar.mangas
        .filter()
        .itemTypeEqualTo(ItemType.manga)
        .findAll();
    final orphans = mangas.where((manga) => manga.sourceId == null).toList();
    if (orphans.isEmpty) return;

    isar.writeTxnSync(() {
      for (final manga in orphans) {
        final match = byName[normalizeSourceName(manga.source ?? '')];
        if (match == null) continue;
        manga
          ..source = match.name
          ..sourceId = match.id
          ..lang = match.lang;
        isar.mangas.putSync(manga);
      }
    });
  }
}

final restoreJobProvider = Provider<RestoreJob>(RestoreJob.new);
