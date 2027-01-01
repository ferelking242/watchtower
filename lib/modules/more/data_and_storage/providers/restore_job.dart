import 'dart:async';
import 'dart:ui';

import 'package:collection/collection.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:isar_community/isar.dart';
import 'package:watchtower/eval/model/m_manga.dart';
import 'package:watchtower/l10n/generated/app_localizations.dart';
import 'package:watchtower/main.dart';
import 'package:watchtower/models/manga.dart';
import 'package:watchtower/models/settings.dart';
import 'package:watchtower/models/source.dart';
import 'package:watchtower/modules/mass_migration/services/mass_migration_service.dart';
import 'package:watchtower/modules/more/data_and_storage/providers/mihon_backup.dart';
import 'package:watchtower/modules/more/data_and_storage/providers/restore.dart';
import 'package:watchtower/modules/more/data_and_storage/providers/restore_progress.dart';
import 'package:watchtower/modules/more/data_and_storage/providers/restore_report.dart';
import 'package:watchtower/modules/more/settings/browse/providers/browse_state_provider.dart';
import 'package:watchtower/services/fetch_sources_list.dart';
import 'package:watchtower/services/get_detail.dart';
import 'package:watchtower/services/restore_notification_service.dart';
import 'package:watchtower/services/search_.dart';
import 'package:watchtower/utils/log/logger.dart';
import 'package:watchtower/utils/ref_bridge.dart';

/// Per-request ceiling for the repair pass. An extension that hangs must not
/// keep the report box open forever; the entry is left unresolved instead.
const _searchTimeout = Duration(seconds: 12);
const _detailTimeout = Duration(seconds: 15);

/// Total time the automatic migration may spend searching other extensions.
/// A dead source with hundreds of orphans must not keep the box open for
/// hours: whatever is left is reported for a manual move.
const _migrationBudget = Duration(minutes: 5);

/// How many other extensions are tried for one orphaned entry.
const _maxMigrationDestinations = 4;

/// Queries tried per destination before moving on. The full variant list is
/// for a human reviewing matches; here the first exact-ish queries win.
const _maxQueriesPerDestination = 2;

/// Below this score a title match is a guess, and migrating on a guess loses
/// the user's reading progress for the wrong series.
const _minMigrationScore = 60.0;

/// Rows whose provider id is not even in the backup have no source name to
/// cross-check, so the title match must be stronger before they are moved.
const _orphanMigrationScore = 78.0;

/// Titles kept per extension for its card and its title sheet. The rest is
/// only counted; a library of tens of thousands would otherwise hold every
/// cover URL in memory twice.
const _maxPreviews = 400;

/// Aggregates the backup rows of one extension.
class _SourceTally {
  _SourceTally(this.name, this.lang);

  final String name;
  String lang;
  int mangaCount = 0;
  int chapterCount = 0;
  int historyCount = 0;
  int readCount = 0;
  int withCoverCount = 0;
  String? iconUrl;
  final List<RestoreCoverPreview> previews = [];
  bool installed = false;
  bool installedNow = false;
  bool installable = false;
  int migratedCount = 0;
  int repairedCoverCount = 0;
  final List<RestoreUnresolvedEntry> unresolved = [];

  RestoreSourceReport toReport() => RestoreSourceReport(
    name: name,
    lang: lang,
    mangaCount: mangaCount,
    chapterCount: chapterCount,
    historyCount: historyCount,
    readCount: readCount,
    withCoverCount: withCoverCount,
    installed: installed,
    installedNow: installedNow,
    installable: installable,
    migratedCount: migratedCount,
    unresolvedCount: unresolved.length,
    repairedCoverCount: repairedCoverCount,
  );
}

/// Outcome of a restore run.
class RestoreJobResult {
  const RestoreJobResult({
    required this.success,
    this.error,
    this.missing = const [],
    this.mangaCount = 0,
    this.report,
  });

  final bool success;
  final String? error;
  final List<RestoreMissingExtension> missing;
  final int mangaCount;
  final RestoreReport? report;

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
///
/// After the library is written the job does not stop at "done": it installs
/// every provider extension the backup references, relinks the imported rows,
/// recovers missing covers and migrates entries whose extension no longer
/// exists. The progress box stays open until that repair pass is over, because
/// a library whose covers and providers are broken is not a restored library.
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
      return const RestoreJobResult(
        success: false,
        error: 'restore already running',
      );
    }
    _running = true;
    final startedAt = DateTime.now();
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

      final tallies = _buildTallies(backup);
      progress.setSources([
        for (final tally in tallies.values)
          RestoreSourceProgress(
            name: tally.name,
            lang: tally.lang,
            mangaCount: tally.mangaCount,
            chapterCount: tally.chapterCount,
            historyCount: tally.historyCount,
            readCount: tally.readCount,
            previews: List<RestoreCoverPreview>.of(tally.previews),
            previewTotal: tally.withCoverCount,
          ),
      ]);
      progress.log(
        l10n.restore_log_imported(backup.mangas.length, tallies.length),
        level: RestoreLogLevel.success,
      );

      var missing = const <RestoreMissingExtension>[];
      RestoreReport? report;
      // The library is already written at this point. A failure in the repair
      // pass (a repository offline, an extension that never answers) must not
      // turn a successful import into a failed restore.
      try {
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
        missing = await findMissingExtensions(backup);
        progress.setMissing(missing);
        for (final extension in missing) {
          progress.sourceState(
            extension.name,
            extension.installable
                ? RestoreSourceState.pending
                : RestoreSourceState.unavailable,
          );
        }
        for (final extension in missing) {
          progress.sourceIcon(extension.name, extension.iconUrl);
        }
        if (missing.isNotEmpty) {
          progress.log(
            l10n.restore_log_missing(missing.length),
            level: RestoreLogLevel.warning,
          );
        }

        final installedNow = <String>{};
        if (missing.isNotEmpty) {
          await installMissing(
            missing,
            onProgress: (done, total, name) {
              progress.progress(
                phase: RestorePhase.extensions,
                done: done,
                total: total,
                detail: name,
              );
              unawaited(
                notifications.progress(
                  title: l10n.restore_notif_title,
                  body:
                      '${l10n.restore_phase_extensions} · '
                      '${l10n.restore_progress_count(done, total)}',
                  percent: total > 0 ? (done * 100 / total).round() : null,
                ),
              );
            },
            onInstalling: (extension) => progress.sourceState(
              extension.name,
              RestoreSourceState.installing,
            ),
            onInstalled: (extension) {
              installedNow.add(normalizeSourceName(extension.name));
              progress.sourceState(
                extension.name,
                RestoreSourceState.installed,
              );
              progress.log(
                l10n.restore_log_install_ok(extension.label),
                level: RestoreLogLevel.success,
              );
            },
            onFailed: (extension, error) {
              progress.sourceState(
                extension.name,
                RestoreSourceState.failed,
                error: error,
              );
              progress.log(
                l10n.restore_log_install_failed(extension.label),
                level: RestoreLogLevel.error,
              );
            },
          );
        }

        // Installing alone is not enough: rows restored before the extension
        // existed still carry a null `sourceId`, so the library would keep
        // showing the placeholder cover and refuse to open.
        await _relinkRestoredMangas();
        progress.log(l10n.restore_log_relinked);

        progress.phase(
          RestorePhase.migrating,
          detail: l10n.restore_phase_migrating,
        );
        unawaited(
          notifications.progress(
            title: l10n.restore_notif_title,
            body: l10n.restore_phase_migrating,
          ),
        );
        report = await _repairLibrary(
          backup: backup,
          tallies: tallies,
          missing: missing,
          installedNow: installedNow,
          startedAt: startedAt,
          l10n: l10n,
          onLog: (message, level) => progress.log(message, level: level),
          onIcon: progress.sourceIcon,
          onProgress: (done, total, detail) {
            progress.progress(
              phase: RestorePhase.migrating,
              done: done,
              total: total,
              detail: detail,
            );
            unawaited(
              notifications.progress(
                title: l10n.restore_notif_title,
                body:
                    '${l10n.restore_phase_migrating} · '
                    '${l10n.restore_progress_count(done, total)}',
                percent: total > 0 ? (done * 100 / total).round() : null,
              ),
            );
          },
        );
      } catch (error, stack) {
        AppLogger.log(
          'Restore: extension repair pass failed',
          logLevel: LogLevel.error,
          tag: 'Backup',
          error: error,
          stackTrace: stack,
        );
      }

      progress.finish(report: report);

      await notifications.finish(
        title: l10n.restore_notif_done_title,
        body: report == null
            ? l10n.restore_notif_done_body
            : '${l10n.restore_report_notif_body(
                report.mangaCount,
                report.chapterCount,
                report.installedProviderCount,
              )}\n${l10n.restore_notif_done_body}',
      );
      return RestoreJobResult(
        success: true,
        missing: missing,
        mangaCount: backup.mangas.length,
        report: report,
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

  /// Groups the parsed backup by extension.
  ///
  /// Counts come from the backup itself, not from Isar: they must describe
  /// what the file contained even if a write later fails, and reading them
  /// here avoids one query per extension.
  Map<String, _SourceTally> _buildTallies(MihonBackup backup) {
    final namesById = <int, String>{};
    for (final source in backup.sources) {
      final name = source.name.trim();
      if (name.isEmpty) continue;
      namesById[source.sourceId] = name;
    }
    final tallies = <String, _SourceTally>{};
    for (final manga in backup.mangas) {
      final name = namesById[manga.source] ?? '';
      final key = normalizeSourceName(name);
      final tally = tallies.putIfAbsent(key, () => _SourceTally(name, ''));
      tally.mangaCount++;
      tally.chapterCount += manga.chapters.length;
      tally.historyCount += manga.history.length;
      tally.readCount += manga.chapters.where((c) => c.read).length;
      final cover = (manga.thumbnailUrl ?? '').trim();
      if (cover.isNotEmpty) tally.withCoverCount++;
      // Every title is kept, with or without artwork: this list is what the
      // user checks against the backup, and a title Mihon stored without a
      // cover used to disappear from it.
      if (tally.previews.length < _maxPreviews) {
        tally.previews.add(
          RestoreCoverPreview(
            title: manga.title,
            url: cover.isEmpty ? null : cover,
          ),
        );
      }
    }
    return tallies;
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
      for (final source in installed)
        if (_isWorkingSource(source))
          normalizeSourceName(source.name ?? ''),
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

    // A Mihon restore overwrites the settings blob, and an empty repository
    // list means "no catalogue": every extension then looked unpublished.
    var repos = _ref.read(extensionsRepoStateProvider(ItemType.manga));
    if (repos.isEmpty) {
      _ref
          .read(extensionsRepoStateProvider(ItemType.manga).notifier)
          .ensureDefaults();
      repos = _ref.read(extensionsRepoStateProvider(ItemType.manga));
    }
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
      final (match, matchRepo) = _matchCatalogue(entry.name, catalogues);
      missing.add(
        RestoreMissingExtension(
          name: entry.name,
          lang: match?.lang ?? '',
          catalogueId: match?.id,
          repoName: matchRepo?.name,
          iconUrl: match?.iconUrl,
          siteUrl: match?.baseUrl ?? guessExtensionSite(entry.name),
        ),
      );
    }
    missing.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return missing;
  }

  /// Finds the catalogue entry that serves a Mihon source name.
  ///
  /// Mihon stores whatever the extension declared: `nHentai.com (unoriginal)`,
  /// `NHentai.xxx`, `Mangas-Origines.fr`, while the catalogue lists `NHentai`
  /// or `Mangas Origines`. An exact normalised match is tried first, then a
  /// version with the decorations removed (parentheses, TLD, "original"), and
  /// finally a unique containment match.
  (Source?, Repo?) _matchCatalogue(
    String name,
    List<(Repo, List<Source>)> catalogues,
  ) {
    final key = normalizeSourceName(name);
    if (key.isEmpty) return (null, null);

    for (final (repo, sources) in catalogues) {
      for (final source in sources) {
        if (normalizeSourceName(source.name ?? '') == key) {
          return (source, repo);
        }
      }
    }

    final base = baseSourceName(name);
    if (base.isEmpty) return (null, null);
    for (final (repo, sources) in catalogues) {
      for (final source in sources) {
        if (baseSourceName(source.name ?? '') == base) {
          return (source, repo);
        }
      }
    }

    // Last resort: one catalogue name contains the other, but only when the
    // containment is unambiguous — "Manga" must never swallow "MangaDex".
    final candidates = <(Source, Repo)>[];
    for (final (repo, sources) in catalogues) {
      for (final source in sources) {
        final other = baseSourceName(source.name ?? '');
        if (other.length < 5) continue;
        if (other.contains(base) || base.contains(other)) {
          candidates.add((source, repo));
        }
      }
    }
    if (candidates.length == 1) {
      return (candidates.first.$1, candidates.first.$2);
    }
    return (null, null);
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
    var repos = _ref.read(extensionsRepoStateProvider(ItemType.manga));
    if (repos.isEmpty) {
      _ref
          .read(extensionsRepoStateProvider(ItemType.manga).notifier)
          .ensureDefaults();
      repos = _ref.read(extensionsRepoStateProvider(ItemType.manga));
    }
    for (final repo in repos) {
      if (repo.hidden == true) continue;
      try {
        final sources = await loadRepoCatalogue(
          repo: repo,
          itemType: ItemType.manga,
        );
        final (match, _) = _matchCatalogue(name, [(repo, sources)]);
        if (match != null) {
          return RestoreMissingExtension(
            name: match.name ?? name,
            lang: match.lang ?? '',
            catalogueId: match.id,
            repoName: repo.name,
            iconUrl: match.iconUrl,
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
  ///
  /// The restore calls this itself: leaving the extensions to a button left
  /// the whole imported library with placeholder covers and unopenable rows
  /// until the user noticed the list at the bottom of the box.
  Future<int> installMissing(
    List<RestoreMissingExtension> missing, {
    void Function(int done, int total, String name)? onProgress,
    void Function(RestoreMissingExtension extension)? onInstalling,
    void Function(RestoreMissingExtension extension)? onInstalled,
    void Function(RestoreMissingExtension extension, String error)? onFailed,
  }) async {
    final repos = _ref.read(extensionsRepoStateProvider(ItemType.manga));
    var installed = 0;
    final total = missing.length;
    for (var index = 0; index < total; index++) {
      var extension = missing[index];
      if (extension.catalogueId == null) {
        // The first pass may have run before the repository index was
        // reachable; retry the lookup now instead of reporting "not published"
        // for a provider that does exist.
        final retry = await findCatalogueExtension(extension.name);
        if (retry != null && retry.catalogueId != null) extension = retry;
      }
      onProgress?.call(index + 1, total, extension.label);
      final id = extension.catalogueId;
      if (id == null) {
        onFailed?.call(extension, 'unpublished');
        continue;
      }
      final repo = repos
          .where((candidate) => candidate.name == extension.repoName)
          .firstOrNull;
      if (repo == null) {
        onFailed?.call(extension, 'repo-missing');
        continue;
      }
      onInstalling?.call(extension);
      try {
        await fetchSourcesList(
          id: id,
          refresh: false,
          autoUpdateExtensions: false,
          itemType: ItemType.manga,
          repo: repo,
        );
        installed++;
        onInstalled?.call(extension);
      } catch (error) {
        onFailed?.call(extension, '$error');
        AppLogger.log(
          'Restore: could not install ${extension.name}: $error',
          logLevel: LogLevel.warning,
          tag: LogTag.extension_,
        );
      }
      // Keep the notification and the page responsive between downloads.
      await Future<void>.delayed(Duration.zero);
    }
    if (installed > 0) {
      await _relinkRestoredMangas();
      _ref.invalidate(extensionsRepoStateProvider(ItemType.manga));
    }
    return installed;
  }

  /// Attaches restored entries to the sources that were just installed.
  ///
  /// A Mihon backup stores the extension name, so an entry restored before its
  /// extension existed keeps `sourceId == null` (or a stale id from a previous
  /// repository). Installing the extension alone would leave it unusable: the
  /// link is repaired here, by name.
  Future<void> _relinkRestoredMangas() async {
    final sources = await isar.sources
        .filter()
        .itemTypeEqualTo(ItemType.manga)
        .findAll();
    final byName = <String, Source>{
      for (final source in sources)
        if (_isWorkingSource(source))
          normalizeSourceName(source.name ?? ''): source,
    };
    if (byName.isEmpty) return;
    final workingIds = {
      for (final source in byName.values) source.id!,
    };

    final mangas = await isar.mangas
        .filter()
        .itemTypeEqualTo(ItemType.manga)
        .findAll();
    if (mangas.isEmpty) return;

    isar.writeTxnSync(() {
      for (final manga in mangas) {
        if (!manga.hasRealProvider) continue;
        if (manga.sourceId != null && workingIds.contains(manga.sourceId)) {
          continue;
        }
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

  /// Repairs links, covers and dead providers, then builds the final report.
  Future<RestoreReport> _repairLibrary({
    required MihonBackup backup,
    required Map<String, _SourceTally> tallies,
    required List<RestoreMissingExtension> missing,
    required Set<String> installedNow,
    required DateTime startedAt,
    required AppLocalizations l10n,
    required void Function(String message, RestoreLogLevel level) onLog,
    required void Function(String name, String? iconUrl) onIcon,
    required void Function(int done, int total, String detail) onProgress,
  }) async {
    final workingSources = await _loadWorkingSources();
    final byId = {for (final source in workingSources) source.id!: source};
    final byName = {
      for (final source in workingSources)
        normalizeSourceName(source.name ?? ''): source,
    };
    final missingKeys = {
      for (final extension in missing)
        normalizeSourceName(extension.name): extension,
    };

    for (final tally in tallies.values) {
      final key = normalizeSourceName(tally.name);
      final installedSource = byName[key];
      tally.installed = key.isNotEmpty && installedSource != null;
      tally.installedNow = tally.installed && installedNow.contains(key);
      tally.installable = missingKeys[key]?.installable ?? false;
      tally.lang = installedSource?.lang ?? tally.lang;
      tally.iconUrl =
          installedSource?.iconUrl ?? missingKeys[key]?.iconUrl ?? tally.iconUrl;
      onIcon(tally.name, tally.iconUrl);
    }

    final destinations = _rankDestinations(workingSources);
    final mangas = await isar.mangas
        .filter()
        .itemTypeEqualTo(ItemType.manga)
        .findAll();

    // `migrateLibraryItem` rewrites `manga.source`, so remember which group
    // each row came from before touching it.
    final tallyByMangaId = <int, _SourceTally>{};
    for (final manga in mangas) {
      if (manga.id == null) continue;
      final tally = _tallyFor(manga.source, tallies);
      if (tally != null) tallyByMangaId[manga.id!] = tally;
    }

    final total = mangas.length;
    final orphanUnresolved = <RestoreUnresolvedEntry>[];
    // The budget starts with the repair pass: reading and installing the
    // extensions can already take a while on a slow connection.
    final migrationDeadline = DateTime.now().add(_migrationBudget);
    var done = 0;
    for (final manga in mangas) {
      final tally = tallyByMangaId[manga.id];
      if (manga.hasRealProvider) {
        final working = _resolveWorkingSource(manga, byId, byName);
        if (working != null) {
          _repairLink(manga, working);
          if (_needsCover(manga)) {
            final repaired = await _repairCover(manga, working);
            if (repaired) tally?.repairedCoverCount++;
          }
        } else {
          final migratedTo = DateTime.now().isBefore(migrationDeadline)
              ? await _migrateDeadManga(manga, destinations, migrationDeadline)
              : null;
          if (migratedTo != null) {
            tally?.migratedCount++;
            onLog(
              l10n.restore_log_migrated(
                manga.name ?? '',
                migratedTo.name ?? '',
              ),
              RestoreLogLevel.success,
            );
          } else {
            final entry = RestoreUnresolvedEntry(
              title: manga.name ?? '',
              sourceName: manga.source ?? '',
              link: manga.link ?? '',
            );
            if (tally != null) {
              tally.unresolved.add(entry);
            } else {
              orphanUnresolved.add(entry);
            }
          }
        }
      } else if (_hasUnknownProvider(manga)) {
        // Mihon stored only an extension id that is not in the backup, so the
        // row has no source name at all. Try a stricter title match; if it
        // fails the report lists the title instead of leaving a row nobody
        // can identify.
        final migratedTo = DateTime.now().isBefore(migrationDeadline)
            ? await _migrateDeadManga(
                manga,
                destinations,
                migrationDeadline,
                minScore: _orphanMigrationScore,
              )
            : null;
        if (migratedTo != null) {
          tally?.migratedCount++;
          onLog(
            l10n.restore_log_migrated(
              manga.name ?? '',
              migratedTo.name ?? '',
            ),
            RestoreLogLevel.success,
          );
        } else {
          orphanUnresolved.add(
            RestoreUnresolvedEntry(
              title: manga.name ?? '',
              sourceName: '',
              link: manga.link ?? '',
            ),
          );
        }
      }
      done++;
      if (done % 3 == 0 || done == total) {
        onProgress(done, total, manga.name ?? '');
        await Future<void>.delayed(Duration.zero);
      }
    }

    final reports = tallies.values.map((tally) => tally.toReport()).toList()
      ..sort((a, b) {
        final byCount = b.mangaCount.compareTo(a.mangaCount);
        return byCount != 0
            ? byCount
            : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });

    final unresolved = [
      for (final tally in tallies.values) ...tally.unresolved,
      ...orphanUnresolved,
    ];

    final repairedCovers = tallies.values.fold(
      0,
      (sum, tally) => sum + tally.repairedCoverCount,
    );
    if (repairedCovers > 0) {
      onLog(l10n.restore_log_covers(repairedCovers), RestoreLogLevel.success);
    }
    if (unresolved.isNotEmpty) {
      onLog(
        l10n.restore_log_unresolved(unresolved.length),
        RestoreLogLevel.warning,
      );
    }

    return RestoreReport(
      mangaCount: backup.mangas.length,
      chapterCount: backup.mangas.fold(
        0,
        (sum, manga) => sum + manga.chapters.length,
      ),
      historyCount: backup.mangas.fold(
        0,
        (sum, manga) => sum + manga.history.length,
      ),
      readCount: backup.mangas.fold(
        0,
        (sum, manga) => sum + manga.chapters.where((c) => c.read).length,
      ),
      bookmarkedCount: backup.mangas.fold(
        0,
        (sum, manga) => sum + manga.chapters.where((c) => c.bookmark).length,
      ),
      withCoverCount: backup.mangas
          .where((manga) => (manga.thumbnailUrl ?? '').trim().isNotEmpty)
          .length,
      sources: reports,
      installedNowCount: installedNow.length,
      migratedCount: reports.fold(
        0,
        (sum, source) => sum + source.migratedCount,
      ),
      repairedCoverCount: reports.fold(
        0,
        (sum, source) => sum + source.repairedCoverCount,
      ),
      unresolved: unresolved,
      failedInstalls: [
        for (final extension in missing)
          if (!installedNow.contains(normalizeSourceName(extension.name)))
            extension.label,
      ],
      elapsed: DateTime.now().difference(startedAt),
    );
  }

  /// Tolerant group lookup: a restored row can carry the installed source name
  /// ("MangaDex (v2)") while the backup used the old one ("MangaDex"), and the
  /// repair counts must still land on the same report row.
  _SourceTally? _tallyFor(String? name, Map<String, _SourceTally> tallies) {
    final key = normalizeSourceName(name ?? '');
    final exact = tallies[key];
    if (exact != null) return exact;
    if (key.length < 4) return null;
    for (final entry in tallies.entries) {
      if (entry.key.length < 4) continue;
      if (entry.key.contains(key) || key.contains(entry.key)) {
        return entry.value;
      }
    }
    return null;
  }

  Future<List<Source>> _loadWorkingSources() async {
    final sources = await isar.sources
        .filter()
        .itemTypeEqualTo(ItemType.manga)
        .findAll();
    return sources.where(_isWorkingSource).toList();
  }

  /// Sources the repair pass may migrate an orphaned entry to.
  ///
  /// The curated order puts multi-source aggregators first: they are the ones
  /// most likely to carry a title imported from a dead single-site extension.
  List<Source> _rankDestinations(List<Source> sources) {
    final ranked = [...sources]
      ..sort((left, right) {
        final leftIndex = _destinationPreference(left.name);
        final rightIndex = _destinationPreference(right.name);
        if (leftIndex != rightIndex) return leftIndex.compareTo(rightIndex);
        return (left.name ?? '')
            .toLowerCase()
            .compareTo((right.name ?? '').toLowerCase());
      });
    return ranked.take(_maxMigrationDestinations).toList();
  }

  int _destinationPreference(String? name) {
    final key = normalizeSourceName(name ?? '');
    final index = _preferredDestinations.indexOf(key);
    return index < 0 ? _preferredDestinations.length : index;
  }

  Source? _resolveWorkingSource(
    Manga manga,
    Map<int, Source> byId,
    Map<String, Source> byName,
  ) {
    final id = manga.sourceId;
    if (id != null) {
      final bySourceId = byId[id];
      if (bySourceId != null) return bySourceId;
    }
    return byName[normalizeSourceName(manga.source ?? '')];
  }

  void _repairLink(Manga manga, Source source) {
    if (manga.sourceId == source.id &&
        manga.source == source.name &&
        manga.lang == source.lang) {
      return;
    }
    manga
      ..source = source.name
      ..sourceId = source.id
      ..lang = source.lang;
    isar.writeTxnSync(() => isar.mangas.putSync(manga));
  }

  bool _needsCover(Manga manga) => (manga.imageUrl ?? '').trim().isEmpty;

  /// Asks the extension for the title's current cover.
  Future<bool> _repairCover(Manga manga, Source source) async {
    final link = (manga.link ?? '').trim();
    if (link.isEmpty) return false;
    try {
      final detail = await _ref
          .read(getDetailProvider(url: link, source: source).future)
          .timeout(_detailTimeout);
      final imageUrl = (detail.imageUrl ?? '').trim();
      if (imageUrl.isEmpty) return false;
      manga.imageUrl = imageUrl;
      isar.writeTxnSync(() => isar.mangas.putSync(manga));
      return true;
    } catch (error) {
      AppLogger.log(
        'Restore: cover repair failed for "${manga.name}": $error',
        logLevel: LogLevel.debug,
        tag: LogTag.image,
      );
      return false;
    }
  }

  /// Moves an entry whose extension is gone to another installed source.
  ///
  /// Search is deliberately shallow (a few destinations, a few queries) and
  /// the match must clear [_minMigrationScore]: an automatic migration on a
  /// wrong match would silently replace the user's series.
  Future<Source?> _migrateDeadManga(
    Manga manga,
    List<Source> destinations,
    DateTime deadline, {
    double minScore = _minMigrationScore,
  }) async {
    final queries = buildMassMigrationQueries(manga);
    if (queries.isEmpty) return null;
    final deadKey = normalizeSourceName(manga.source ?? '');
    final tried = <String>{};

    for (final destination in destinations) {
      if (!DateTime.now().isBefore(deadline)) return null;
      final key = normalizeSourceName(destination.name ?? '');
      if (key.isEmpty || key == deadKey || !tried.add(key)) continue;

      MManga? match;
      final usedQueries = <String>[];
      for (final query in queries.take(_maxQueriesPerDestination)) {
        if (!DateTime.now().isBefore(deadline)) return null;
        usedQueries.add(query);
        try {
          final pages = await _ref
              .read(
                searchProvider(
                  source: destination,
                  page: 1,
                  query: query,
                  filterList: const [],
                ).future,
              )
              .timeout(_searchTimeout);
          final candidates = (pages?.list ?? const <MManga>[])
              .where((candidate) => (candidate.link ?? '').trim().isNotEmpty)
              .toList();
          match = pickBestMassMigrationCandidate(
            manga: manga,
            queries: usedQueries,
            candidates: candidates,
            minScore: minScore,
          );
          if (match != null) break;
        } catch (error) {
          AppLogger.log(
            'Restore: search on "${destination.name}" failed: $error',
            logLevel: LogLevel.debug,
            tag: LogTag.extension_,
          );
        }
      }
      if (match == null) continue;

      try {
        final preview = await _ref
            .read(
              getDetailProvider(
                url: match.link!,
                source: destination,
              ).future,
            )
            .timeout(_detailTimeout);
        if ((preview.imageUrl ?? '').trim().isEmpty) {
          preview.imageUrl = match.imageUrl;
        }
        if ((match.imageUrl ?? '').trim().isEmpty) {
          match.imageUrl = preview.imageUrl;
        }
        // Without a chapter list the migration would delete the restored
        // chapters and recreate none, so keep the entry for a manual move.
        if ((preview.chapters ?? const []).isEmpty) {
          AppLogger.log(
            'Restore: "${destination.name}" returned no chapters for '
            '"${manga.name}", skipping',
            logLevel: LogLevel.debug,
            tag: LogTag.extension_,
          );
          continue;
        }
        await migrateLibraryItem(
          ref: providerRefBridge(_ref),
          oldManga: manga,
          selectedManga: match,
          preview: preview,
          destinationSource: destination,
        );
        AppLogger.log(
          'Restore: migrated "${manga.name}" → "${destination.name}"',
          logLevel: LogLevel.info,
          tag: LogTag.extension_,
        );
        return destination;
      } catch (error) {
        AppLogger.log(
          'Restore: migration to "${destination.name}" failed for '
          '"${manga.name}": $error',
          logLevel: LogLevel.warning,
          tag: LogTag.extension_,
        );
      }
    }
    return null;
  }

  /// Aggregators first: they are the extensions most likely to carry a title
  /// imported from a dead single-site source. Keys are [normalizeSourceName]
  /// output, matching the extensions published by the Watchtower catalogue.
  static const _preferredDestinations = <String>[
    'mangadex',
    'comick',
    'mangafire',
    'mangapark',
    'mangakakalot',
    'mangapill',
    'weebcentral',
    'allmanga',
    'atsumaru',
    'batotov2',
    'mangakatana',
    'mangasee',
    'namicomi',
    'asurascans',
    'flamecomics',
    'harimanga',
    'mangaball',
  ];

  /// A row that is neither local nor backed by a named provider.
  static bool _hasUnknownProvider(Manga manga) {
    if (manga.isLocalArchive == true) return false;
    return (manga.source ?? '').trim().isEmpty;
  }

  static bool _isWorkingSource(Source source) =>
      (source.isAdded ?? false) &&
      (source.isActive ?? false) &&
      !(source.isObsolete ?? false) &&
      (source.sourceCode ?? '').isNotEmpty &&
      source.id != null;
}

final restoreJobProvider = Provider<RestoreJob>(RestoreJob.new);
